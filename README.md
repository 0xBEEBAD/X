# X

X is a language design in progress. The [plan](PLAN.md) covers a readable systems language, a shared intermediate representation, self-hosting, C interop, and an in-X Python runtime. The [architecture](docs/ARCHITECTURE.md) has the technical contracts.

The full compiler is still unwritten. The first bootstrap slice now runs:

- `bootstrap/s0/` is the Python-hosted S0 interpreter for the initial X0 subset.
- `compiler/lexer.x` is an X0 tokenizer module with a small command-line driver. It returns tokens with decoded text, UTF-8 byte ranges and source positions.
- `compiler/syntax.x` defines tagged syntax nodes with source spans and renders them as a canonical S-expression.
- `compiler/parser.x` parses one X0 source file through the lexer module into that syntax tree. It is written in X0 and runs under S0.
- `compiler/loader.x` loads an entry file and its sibling imports, checks exports and collisions, qualifies names by module, stamps source paths and flattens the result into one tree.
- `compiler/checker.x` type-checks a loaded X0 program. It prints `ok` or the first diagnostic and runs under S0.
- `compiler/core.x` defines the typed Core IR: records, enums, arrays, explicit slots, basic blocks, checked operations, source origins and a stable S-expression renderer.
- `compiler/lowering.x` lowers a checked X0 program to Core with explicit temporaries, control-flow blocks, checked operations and origins.
- `compiler/verify.x` verifies Core declarations, slots, types, operations and control flow before execution.
- `compiler/interpreter.x` is the Core interpreter, written in X0 and running under S0.
- `compiler/run.x` runs the full pipeline from source files through loading, checking, lowering, verification and interpretation.

## Run it

Python 3.10 or newer is required. This was tested with CPython 3.14.7.

```text
python -B -m bootstrap.s0 examples/hello.x
python -B -m bootstrap.s0 examples/expr.x
python -B -m bootstrap.s0 examples/modules/main.x
python -B -m bootstrap.s0 compiler/lexer.x examples/hello.x
python -B -m bootstrap.s0 compiler/parser.x examples/hello.x
python -B -m bootstrap.s0 compiler/parser.x compiler/parser.x
python -B -m bootstrap.s0 compiler/loader.x examples/modules/main.x
python -B -m bootstrap.s0 compiler/checker.x examples/hello.x
python -B -m bootstrap.s0 compiler/checker.x examples/modules/main.x
python -B -m bootstrap.s0 compiler/run.x examples/hello.x
python -B -m bootstrap.s0 compiler/run.x examples/expr.x
python -B -m bootstrap.s0 compiler/run.x examples/modules/main.x
python -B -m unittest discover -s tests -v
```

The first command prints:

```text
sum = 12
-2
-1
```

## What works

X0 currently has `i64`, `bool`, `str` and `void`; nominal records, tagged enums and arrays; functions and recursion; `let`, `var`, assignment, `if`, `else`, `while` and `return`; and runtime-checked `requires` clauses. Integer arithmetic is checked, division truncates toward zero, and string literals are UTF-8. Diagnostics carry source spans; token positions count bytes.

Records and enum variants are declared with explicit types:

```x
record Point(x: i64, y: i64)
enum Expr {
    Int(i64),
    Add(Expr, Expr),
    Mul(Expr, Expr)
}
```

Construct a record with `Point(x: 1, y: 2)`, access a field with `p.x`, and construct an enum value with `Expr.Add(a, b)`. `match` is an expression. Its arms are separated by commas, and patterns bind variant fields:

```x
return match e {
    Expr.Int(n) => n,
    Expr.Add(a, b) => eval(a) + eval(b)
}
```

The checker requires every variant to be covered, unless an arm uses `_` or binds the whole value. Records, enums and `str` have structural equality. Pattern fields must currently be a binding or `_`; nested variant patterns are not supported yet.

Arrays use `[T]` types and `[...]` literals. Indexing and element assignment are checked at run time; indices start at zero and negative indices are invalid. `len` works on strings and arrays, and `push(xs, value)` appends to an array.

```x
let xs: [i64] = [1, 2, 3]
xs[1] = 9
push(xs, 7)
print(xs) // [1, 9, 3, 7]
```

Arrays are mutable reference values. `let` prevents rebinding `xs`, not changing its elements, and an alias sees element updates. An empty literal gets its type from its annotation or the surrounding parameter, return, field, constructor or match arm. `let xs = []` is rejected because there is nothing to infer the element type from.

Files can be split into modules. Each file is a module named after its file stem, and any imports come before its declarations:

```x
import shapes

pub fn greet(p: Point) str {
    return "point " + int_to_str(p.x) + "," + int_to_str(p.y)
}
```

`import shapes` loads `shapes.x` beside the importing file. Only `pub fn`, `pub record` and `pub enum` are exported, and importing a module brings those names into scope unqualified; it does not re-export modules that the imported module itself imports. All fields of an imported public record and all variants of an imported public enum are available. Missing modules, duplicate imports, import cycles, exported-name collisions and bindings that reuse a visible type name are diagnosed before the program runs. Diagnostics from imported code report the imported file.

Internally, declarations are qualified by module, so two modules can define the same local name without sharing functions or types. Printed records and enum values show that qualification for imported declarations, for example `shapes.Shape.Rect(5, 6)`.

The X0 reader, parser, loader and checker live in the compiler directory. `compiler/parser.x` runs the X0 lexer, parses functions, records, enums, statements, expressions and patterns, records source spans, and prints the tagged tree in a stable text form. It follows the bootstrap parser's precedence, literal rules and pattern forms, and reports the same diagnostics for the covered cases. `compiler/loader.x` resolves sibling imports, checks public exports and collisions, qualifies declarations by module, stamps source paths and prints the flattened tree. `compiler/checker.x` calls that loader and then checks declarations, scopes, types, mutability, empty-array contexts, records, arrays and exhaustive matching. It prints `ok` or the first diagnostic.

The X checker handles multi-file programs through the X loader; the Python S0 loader remains its reference and still runs programs. Calling `check(program)` directly on an unresolved syntax tree still rejects imports.

The compiler now also has an independent Core IR. `compiler/core.x` fixes the schema, types, operations, explicit temporaries, basic blocks and source origins. `compiler/lowering.x` turns a checked program into Core: expressions become checked instructions, control flow becomes blocks and branches, match arms become variant checks and payload reads, contracts become entry checks, and record initializers evaluate in source order while storing fields in declaration order. `compiler/verify.x` checks declarations, main, slots, operation result types, record fields, enum variants, calls, labels and block terminators before execution. `compiler/interpreter.x` executes the verified Core with checked arithmetic, bounds checks, contract failures and origin-carrying faults. `compiler/run.x` wires loading, checking, lowering, verification and execution together. It prints diagnostics through `print` and returns the program's result, 1 for a runtime fault, or 2 for a load, check or verification error. The Python S0 CLI remains the reference; it prints diagnostics to stderr with the same codes and source positions. A missing file read reports `X-IO-READ` with the same location and a fixed `file not found` message instead of the host OS error text.

The S0 built-ins cover printing, string access and UTF-8 length, integer conversion, file existence checks, file reads and writes, and command-line arguments. X identifiers are ASCII for now.

These are still missing: slices, floating point, generics and ownership. Lexing, parsing, module loading, checking, lowering, Core verification and core interpretation are now written in X0, but they run under the Python-hosted S0 seed. There is no LLVM backend, native executable, self-hosted compiler, proof checker or Python runtime yet. S0 is the compiler's bootstrap interpreter, not the Python runtime designed in the plan.

Contracts currently fail at run time with a diagnostic. They are not proofs, and the compiler does not yet report an obligation as proved.

## Documents

- [Development plan](PLAN.md)
- [Architecture](docs/ARCHITECTURE.md)
- [First milestone checklist](docs/FIRST-MILESTONE.md)
- [Compilation and native Python diagram](docs/architecture.png)
- [Bootstrap diagram](docs/bootstrap.png)

Regenerate the diagrams with `python -B tools/render_architecture.py`.
