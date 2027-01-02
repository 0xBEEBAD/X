# X

X is a language design in progress. The [plan](PLAN.md) covers a readable systems language, a shared intermediate representation, self-hosting, C interop, and an in-X Python runtime. The [architecture](docs/ARCHITECTURE.md) has the technical contracts.

The full compiler is still unwritten. The first bootstrap slice now runs, reaches a native executable and rebuilds its compiler through three native stages:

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
- `compiler/llvm.x` emits deterministic textual LLVM IR for verified Core, and `compiler/emit.x` writes that IR, an optional canonical Core dump, and an optional C header from a source file.
- `compiler/c_abi.x` renders a deterministic C header for exported C ABI functions and the flat records they use.
- `runtime/xrt.c` is the small C primitive layer for native executables (strings, arrays, records, enums, printing, files, arguments, faults and dynamic helper calls); `native/toolchain.json` pins the tested LLVM, MSVC and Windows SDK.
- `tools/build_native.py` compiles emitted IR with LLVM and links it with the runtime into a Windows x86-64 executable, a DLL with an import library, or an executable linked with C helper objects.
- `native/compiler-sources.json` lists the ordered compiler and seed sources; `tools/selfhost.py` runs the cold S1 build, the S1 to S2 to S3 chain, the H1 comparisons and S1's native production interpreter build.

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
python -X utf8 -B -m bootstrap.s0 python/run.x examples/python/arithmetic.py
python -X utf8 -B -m bootstrap.s0 compiler/run.x python/run.x examples/python/control.py
python -B tools/build_native.py python/run.x py.exe
py.exe examples/python/arithmetic.py
python -B -m bootstrap.s0 compiler/emit.x examples/hello.x hello.ll hello.core
python -B tools/build_native.py examples/hello.x hello.exe
hello.exe
python -B tools/build_native.py benchmarks/loop.x loop.exe --emit-llvm loop.ll --emit-asm loop.s
clang -O2 -c examples/c_abi/c_helper.c -o c_helper.obj
clang -shared -o c_helper.dll c_helper.obj
python -B tools/build_native.py examples/c_abi/kernels.x kernels.dll --shared --emit-header kernels.h --import-lib kernels.lib
clang -O2 -I . examples/c_abi/c_caller.c kernels.lib -o c_caller.exe
c_caller.exe
$env:X_FOREIGN_LIB = "c_helper.dll"
python -B -m bootstrap.s0 examples/c_abi/uses_helper.x
python -B tools/build_native.py examples/c_abi/uses_helper.x uses_helper.exe --link-object c_helper.obj
uses_helper.exe
python -B tools/selfhost.py --work selfhost-out
python -B tools/perf_report.py --work .audit/perf --report benchmarks/results/perf-report.json --asm-dir benchmarks/results/asm --native-compiler selfhost-out/s2-build/compiler.exe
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

Native executables store `[i64]` arrays as contiguous unboxed `i64` elements, with up to four elements inline in a small array allocation; other array element types remain boxed. The LLVM backend inlines `[i64]` length loads, bounds checks, element loads and index-assignment stores against that layout, and stack-allocates non-escaping `[i64]` array literals with the same 40-byte header layout; escaping literals and `push` call the runtime, which asserts the header offsets. It emits internal linkage for helpers, marks small functions `alwaysinline`, carries nonnegative range metadata on length loads and checks bounds with one unsigned compare, and propagates constant `[i64]` lengths through stack literals and consistent internal calls so `len` and bounds checks fold where the call graph is push-free. Both forms keep array mutability, aliasing, structural equality, formatting and bounds diagnostics, and the interpreter engines are unchanged.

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

The native backend lowers verified Core to deterministic textual LLVM IR. `compiler/llvm.x` maps slots, blocks, branches, checked integer operations, calls and every Core operation to LLVM; `compiler/emit.x` loads, checks, lowers, verifies and writes the IR. `tools/build_native.py` uses LLVM's `clang` to validate and compile the IR to a COFF object, compiles `runtime/xrt.c`, and links the result with `lld-link` into a Windows x86-64 executable. The native executable runs without S0 or a Python runtime: `i64` and `bool` operations are native LLVM values, checked arithmetic branches to fault edges, and the C primitive layer supplies UTF-8 strings, mutable arrays, records, enums, structural equality, formatting, file I/O, arguments and fault reporting. Tests compare both `-O0` and `-O2` executables against the Python S0 reference and the Core interpreter on the examples, evaluation order, short-circuiting, checked overflow, out-of-bounds access, aggregates, Unicode files and arguments, runtime faults with source origins, and compile errors. Native diagnostics go to stderr in the Python S0 CLI format; the process status is the program result truncated to Windows' 32-bit status. The toolchain is pinned in [native/toolchain.json](native/toolchain.json) and described in [Native backend](docs/NATIVE_BACKEND.md).

The compiler now bootstraps itself natively. On a fresh copy of the compiler sources, the Python S0 seed emits IR and a Core dump for S1; S1 builds S2 from another fresh copy, and S2 builds S3 from a third. `tools/selfhost.py` runs this ladder, has S1 compile the production Core interpreter `compiler/run.x` into a native executable, and checks H1: S0, S1 and S2 emissions, an S2 rerun in clean directory A and an S3 rerun in clean directory B must produce byte-identical IR and Core dumps, and the three compilers linked with `/Brepro` must be byte-identical. The same tool runs three positive examples and six compile-error cases under both S2 and S3, compares the native interpreter with the seed on six cases including arguments, a parse error and an arithmetic fault, and runs three C ABI cases under S2 and S3: an exported DLL called by a C caller, a native executable linked with a C helper object, and an invalid C ABI diagnostic. [native/compiler-sources.json](native/compiler-sources.json) records the 13 compiler sources, 9 seed files, runtime and toolchain, and all source hashes are recorded in the report. See [Self-hosting](docs/NATIVE_BACKEND.md#self-hosting) for the measured ladder and evidence.

The C ABI slice works on Windows x86-64. `export fn` exposes an X function under its name in a DLL; `compiler/c_abi.x` generates a C header with matching flat structs and prototypes, and a C caller compiles against the import library and calls the X functions, including by-value records. `extern fn` calls a prebuilt C helper: native executables link the helper object directly and import only `KERNEL32.dll`, while the Python seed, the X interpreter and the native production interpreter look up a helper DLL at run time through `X_FOREIGN_LIB`. The slice carries `i64`, `bool` and flat records made of those fields; strings, arrays, enums, nested records and general C layouts are not supported yet. See [C ABI](docs/C_ABI.md).

The fourth M4 Python runtime slice executes original-source `.py` scripts without CPython. `python/bigint.x` implements arbitrary-precision signed integers in base-1,000,000,000 limbs, and `python/run.x` is an X0 source frontend and evaluator for integer, boolean, string, `None`, list, tuple and dictionary values; indexing of lists, tuples, strings and dictionaries with negative indices for sequences; list item assignment and `append`; dictionary item assignment and `get`/`keys`/`values`/`items`; `len`, `bool` and zero-argument `dict`; container truthiness, structural equality (dictionaries order-insensitively), lexicographic list/tuple ordering and Python-style repr; `in`/`not in` membership across lists, tuples, strings and dictionaries; assignment, `print`, `if`/`elif`/`else`, `while`, top-level `def` functions with `return`, local call frames, recursion, `for` over `range(...)`, lists, tuples, strings and dictionaries, `break`/`continue`, comments and the listed arithmetic, comparison and short-circuit operators. It runs under the S0 seed directly, through the Core interpreter, and compiled natively by the same backend; the native executable takes the script path as its first argument. This is a partial slice, not full Python compatibility: there is no true division, floating point, classes, sets, slicing, comprehensions, imports or exception tracebacks, and no Python dynamic Core operations or C ABI yet. See [Python runtime](docs/PYTHON_RUNTIME.md), [tests/test_python_runtime.py](tests/test_python_runtime.py) and the first baseline in [benchmarks/results/python-report.json](benchmarks/results/python-report.json).

Performance measurements are in [Performance](docs/PERFORMANCE.md). Five checked programs in `benchmarks/perf/` compare X executables with matched C at `-O2`: process startup, `i64` accumulation, a byte scan, a token parser and an `i64` dot product. `tools/perf_report.py` builds each program through the S0 seed and the native compiler, checks outputs before timing, runs 30 interleaved pairs with two warmups, records compile phases, peak working sets, raw samples and bootstrap intervals, and saves assembly under `benchmarks/results/asm/`. On the latest run cold X compile took about 0.53–0.71 s versus 0.085–0.098 s for C because the S0 seed dominated, and median warm native compile was 0.976–1.117 times C. Warm startup was 3.171 ms for X and 3.158 ms for C (1.004 [0.989, 1.037]). `int_accum` was at parity (0.992 [0.988, 0.995]). With unboxed `[i64]` arrays in round 14, inlined array access in round 15, stack allocation plus small-function inlining and tighter bounds facts in round 16, constant-length propagation in round 17, and counted push-loop lengths in round 19, `byte_scan` fell from 112.73 ms to 15.44 ms (7.28 to 0.993 times C), `parser_tokens` from 108.88 ms to 4.85 ms (24.69 to 1.165 times C) with peak working set 139.17 to 3.94 MB, and `dot_i64` from 127.95 ms to 10.53 ms (12.29 to 1.017 times C). Round 19 changed only the `byte_scan` and `dot_i64` assembly: inferring constant lengths for push-built tables turned inner bounds compares into constants and removed them at `-O2` (`byte_scan-x.s` 5,869 to 5,349 bytes and fault call sites 5 to 4; `dot_i64-x.s` 6,482 to 6,123 bytes and 5 to 4). `parser_tokens`, `int_accum` and `hello` code was unchanged; parser's ratio moved from 1.220 to 1.165 and its absolute medians fell with the lighter host. The first Python runtime baseline is separate: native X startup was 4.031 ms versus 14.304 ms for CPython 3.12.10, while its AST-interpreted loop and call workloads were about 25–28 times slower and used about 700–767 MB peak working set; see [Python runtime](docs/PYTHON_RUNTIME.md). The native report explains the remaining gaps: dynamic-index `tokens[...]` bounds checks, recursive parser calls, the one-element `pos` array, C's loop unrolling and missing loop-range bounds-check elimination and scalar replacement in X.

The S0 built-ins cover printing, string access and UTF-8 length, integer conversion, file existence checks, file reads and writes, and command-line arguments. X identifiers are ASCII for now.

These are still missing: slices, floating point, generics and ownership. Lexing, parsing, module loading, checking, lowering, Core verification, core interpretation, LLVM IR emission and the compiler source used for self-hosting are written in X0. Cold start still requires the Python S0 seed, and the build and self-host drivers are Python scripts calling LLVM, so there is no H2 daily native toolchain yet. C ABI export and import cover only `i64`, `bool` and flat records on Windows x86-64; there is no proof checker and only a partial Python runtime slice: `python/run.x` executes the subset described in [Python runtime](docs/PYTHON_RUNTIME.md), with top-level functions, `for` over ranges and containers, list/tuple/dict indexing and mutation, dictionary methods, `in`/`not in` membership and `break`/`continue` in rounds 19–22, while full Python compatibility, Python dynamic Core operations, the CPython C ABI, wheel loading and model pipelines remain missing. The performance report covers five checked native kernels against C; a separate first baseline covers the Python AST interpreter; floating point, model pipelines, tuned or unchecked C variants and loop unrolling/vectorization are still pending. The native backend targets Windows x86-64 only, keeps non-`i64` aggregates in heap boxes without reclaiming them, uses unboxed contiguous storage and inlined access for `[i64]` arrays, stack-allocates non-escaping `[i64]` literals with the shared 40-byte header layout while escaping literals, `push` growth and non-`i64` arrays use runtime helpers, and propagates constant `[i64]` lengths through push-free functions, consistent internal calls and straight-line counted push loops whose header, body and exit are not the implicit-entry block 0. It does not yet infer lengths for push loops with unknown/conditional trip counts, reads inside the build loop, helper pushes or aliases; scalar-replace the one-element `pos` array across calls, eliminate parser bounds checks from loop ranges, unroll or vectorize loops, match the interpreter's recursion-depth fault or verify non-ASCII command-line arguments. It does not optimize compile speed either: the round 19 self-hosted ladder takes about 390 s. S0 is the compiler's bootstrap interpreter; the partial M4 Python runtime lives in `python/run.x`.

Contracts currently fail at run time with a diagnostic. They are not proofs, and the compiler does not yet report an obligation as proved.

## Documents

- [Development plan](PLAN.md)
- [Architecture](docs/ARCHITECTURE.md)
- [C ABI](docs/C_ABI.md)
- [Python runtime](docs/PYTHON_RUNTIME.md)
- [Native backend](docs/NATIVE_BACKEND.md)
- [Performance](docs/PERFORMANCE.md)
- [Python performance report](benchmarks/results/python-report.json)
- [Native toolchain manifest](native/toolchain.json)
- [Compiler source manifest](native/compiler-sources.json)
- [First milestone checklist](docs/FIRST-MILESTONE.md)
- [Compilation and native Python diagram](docs/architecture.png)
- [Bootstrap diagram](docs/bootstrap.png)

Regenerate the diagrams with `python -B tools/render_architecture.py`.
