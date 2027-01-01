# Native backend

The native backend turns verified Core into a Windows x86-64 executable without a Python runtime or the S0 seed at execution time. `compiler/llvm.x` is written in X0 and emits deterministic textual LLVM IR. `compiler/emit.x` runs the frontend, checker, lowering and verifier, then writes that IR. `tools/build_native.py` compiles the IR and the runtime primitive layer with LLVM and links the executable. Generated C is not part of the backend path; the only C input is the small primitive layer in `runtime/xrt.c`.

## Pinned toolchain

The tested configuration is recorded in [toolchain.json](../native/toolchain.json):

- Target: `x86_64-pc-windows-msvc19.51.36257`, Microsoft x64 ABI, COFF objects.
- LLVM: clang 22.1.8, lld-link 22.1.8.
- MSVC toolset 14.51.36231, compiler 19.51.36257, Windows SDK 10.0.26100.0.
- Backend output: `compiler/emit.x` produces textual IR; `-O0` and `-O2` are both built and tested.

This LLVM installation provides `clang` and `lld-link` but not `llc` or `opt`. `clang` accepts the textual IR directly, runs the LLVM verifier and optimizer, and emits the object; `clang` then invokes `lld-link` with the MSVC and Windows SDK libraries. The manifest lists those paths and versions. A missing LLVM installation is a prerequisite failure; the native tests report themselves as skipped when no clang is found.

The round trip was checked first with a minimal target-triple probe (`target triple = "x86_64-pc-windows-msvc19.51.36257"`), then with complete X programs. Compiling the emitted `.ll` directly with clang at both `-O0` and `-O2` validates the IR before linking `runtime/xrt.c` and the generated object into a console executable.

## Building a program

```text
python -B -m bootstrap.s0 compiler/emit.x examples/hello.x hello.ll
python -B tools/build_native.py examples/hello.x hello.exe
./hello.exe
```

`emit.x FILE OUT.ll` prints a diagnostic to stdout and exits 2 when loading, checking or verification fails; otherwise it writes the IR and exits 0. `tools/build_native.py` accepts `--opt 0` or `--opt 2`, `--emit-llvm PATH` and `--emit-asm PATH`, and sets `X_CLANG` if clang is not on `PATH`.

The main entry wrapper passes the process arguments to the native runtime (`argc()` and `arg(i)` expose user arguments after the executable name) and truncates an `i64` main result to Windows' 32-bit process status. A `void` main returns status 0. Runtime diagnostics print to stderr in the Python S0 CLI format `source:line:column: error[CODE]: message` and exit 1; program output goes to stdout. A missing `read_file` uses the same fixed `file not found` message as the Core interpreter rather than the host OS error text.

## Core mapping

Core slots become LLVM `alloca` cells with native representations: `i64`, `i1`, `ptr` for strings, arrays, records and enums, and `i8` for void result slots. Every Core instruction writes a typed slot; parameters occupy the first slots. Core blocks become LLVM basic blocks and Core terminators become jumps, conditional branches, returns or fault blocks.

- Integer constants, copies, unary negation, addition, subtraction, multiplication, division, modulo, comparisons, boolean negation and equality compile to native LLVM operations. Checked addition, subtraction, multiplication and negation use `llvm.*.with.overflow.i64`; a fault edge calls the runtime fault primitive with the Core origin. Division and modulo check zero, and division checks `i64.min / -1`; modulo handles `-1` explicitly so the minimum dividend does not depend on target remainder edge behavior.
- Short-circuit `and`/`or`, `if`, `while`, `match` and unreachable blocks are already control flow in Core, so they become LLVM branches and labels.
- Strings, arrays, records and enums use heap-allocated boxed runtime values. Every aggregate operation is still type-checked by Core; boxing preserves the X0 reference semantics for mutable arrays and immutable records, enums and strings. Runtime helpers perform bounds checks, UTF-8 indexing, slicing and encoding, structural equality and formatting.
- User calls become direct LLVM calls to deterministic mangled names. Record field order, field names, enum names and variant names are carried into runtime values so formatting matches the reference (`Point { x: 1, y: 2 }`, `Shape.Line(...)`, `[a, b]`).
- All 43 Core operations and all six terminators are emitted. `Open` is rejected by the verifier; the emitter keeps a defensive `unreachable` fallback.

`runtime/xrt.c` is the only C source in the link. It implements the boxed value model, UTF-8 scalar scanning, string operations, mutable arrays with `push`, record/enum construction and lookup, deep equality, formatting, `file_exists`/`read_file`/`write_file`, user arguments, and the fault printer. It allocates with `malloc`/`realloc` and does not reclaim values before process exit.

## Verification

[test_native.py](../tests/test_native.py) builds both `-O0` and `-O2` executables and compares their stdout, stderr and status against the Python S0 reference and the X Core interpreter on:

- the `hello`, `expr` and module examples;
- arithmetic edges, truncating division/modulo, recursion, short-circuit side effects, loops, shadowing and unreachable code;
- array mutation, aliasing, nested arrays, index assignment evaluation order, record field evaluation order, enum matching, structural equality, formatting and user calls returning scalars, records, enums and arrays;
- UTF-8 string built-ins, Unicode file contents, file existence, user arguments and `argc`/`arg`;
- checked overflow, division/modulo by zero, contract failure and evaluation order, out-of-bounds reads and index assignment, empty arrays, built-in range faults, imported faults and contracts, missing files and argument bounds;
- compile errors from parse, type checking, imported types, missing imports, value-name collisions and index assignment types;
- deterministic IR, the pinned target triple, the build tool, generated assembly and a native loop benchmark.

The benchmark in [benchmarks/loop.x](../benchmarks/loop.x) sums 0 through 99,999,999 and prints `4999999950000000`. On the pinned machine, five process runs including process startup measured a minimum of 32.69 ms and median of 33.83 ms at `-O2`, compared with 174.31 ms minimum and 179.98 ms median at `-O0`. These are host observations, not guarantees; `--emit-asm` saves the generated assembly for inspection.

## Current limits

- Only Windows x86-64 with the Microsoft ABI is supported.
- The compiler pipeline, including LLVM emission, still runs under the Python S0 seed; there is no native self-hosted compiler stage (S1/S2/S3) yet.
- The runtime uses boxed heap values for strings, arrays, records and enums, never frees them, and does not expose C ABI layouts or exports yet.
- Native recursion is not depth-limited like the Core interpreter, so deep-recursion `X-RUNTIME-DEPTH` behavior differs.
- Native `argv` comes from the MSVC C runtime's ANSI entry point; non-ASCII command-line arguments are not verified.
- Runtime file paths are converted from X strings to C strings for `fopen`/`_stat64`; tests use ASCII paths and UTF-8 file contents.
- Diagnostic origin source paths are embedded in the IR, so IR bytes depend on the input path. The emitted IR is deterministic for a fixed input path and target triple.
- The first native backend does not optimize Core before LLVM; `-O0`/`-O2` are LLVM optimization levels on the same output.
