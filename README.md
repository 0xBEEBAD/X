# X

X is a language design in progress. The [plan](PLAN.md) covers a readable systems language, a shared intermediate representation, self-hosting, C interop, and an in-X Python runtime. The [architecture](docs/ARCHITECTURE.md) has the technical contracts.

The full compiler is still unwritten. The first bootstrap slice now runs:

- `bootstrap/s0/` is the Python-hosted S0 interpreter for the initial X0 subset.
- `compiler/lexer.x` is written in X0 and executed by S0. It tokenizes X source and prints each token's kind and UTF-8 byte range.

## Run it

Python 3.10 or newer is required. This was tested with CPython 3.14.7.

```text
python -B -m bootstrap.s0 examples/hello.x
python -B -m bootstrap.s0 compiler/lexer.x examples/hello.x
python -B -m unittest discover -s tests -v
```

The first command prints:

```text
sum = 12
-2
-1
```

## What works

X0 currently has `i64`, `bool`, `str` and `void`; functions and recursion; `let`, `var`, assignment, `if`, `else`, `while` and `return`; and runtime-checked `requires` clauses. Integer arithmetic is checked, division truncates toward zero, and string literals are UTF-8. Diagnostics carry source spans; token positions count bytes.

The S0 built-ins cover printing, string access and UTF-8 length, integer conversion, file reads and writes, and command-line arguments. X identifiers are ASCII for now.

These are still missing: records, tagged variants, arrays and slices, modules and imports, floating point, generics and ownership. There is no Core lowering, LLVM backend, native executable, self-hosted compiler, proof checker or Python runtime yet. S0 is the compiler's bootstrap interpreter, not the Python runtime designed in the plan.

Contracts currently fail at run time with a diagnostic. They are not proofs, and the compiler does not yet report an obligation as proved.

## Documents

- [Development plan](PLAN.md)
- [Architecture](docs/ARCHITECTURE.md)
- [First milestone checklist](docs/FIRST-MILESTONE.md)
- [Compilation and native Python diagram](docs/architecture.png)
- [Bootstrap diagram](docs/bootstrap.png)

Regenerate the diagrams with `python -B tools/render_architecture.py`.
