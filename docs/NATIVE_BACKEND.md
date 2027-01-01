# Native backend

The native backend turns verified Core into a Windows x86-64 executable without a Python runtime or the S0 seed at execution time. `compiler/llvm.x` is written in X0 and emits deterministic textual LLVM IR. `compiler/emit.x` runs the frontend, checker, lowering and verifier, then writes that IR and optionally a canonical Core dump and a C header for exported C ABI functions. `tools/build_native.py` compiles the IR and the runtime primitive layer with LLVM and links the executable, a DLL with an import library, or an executable with extra C object files. Generated C is not part of the backend path; the only C input is the small primitive layer in `runtime/xrt.c`, plus any helper object a program links for `extern fn` calls.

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

`emit.x FILE OUT.ll [OUT.core] [OUT.hdr]` prints a diagnostic to stdout and exits 2 when loading, checking or verification fails; otherwise it writes the IR and exits 0. The optional third argument writes the verified Core S-expression and the optional fourth argument writes the generated C header; `tools/build_native.py` accepts `--emit-core PATH` and `--emit-header PATH` as well. `tools/build_native.py` accepts `--opt 0` or `--opt 2`, `--emit-llvm PATH`, `--emit-core PATH`, `--emit-asm PATH`, `--emit-header PATH`, repeatable `--link-object PATH`, `--shared` and `--import-lib PATH`, and honors `X_CLANG` if clang is not on `PATH`.

The main entry wrapper passes the process arguments to the native runtime (`argc()` and `arg(i)` expose user arguments after the executable name) and truncates an `i64` main result to Windows' 32-bit process status. A `void` main returns status 0. Runtime diagnostics print to stderr in the Python S0 CLI format `source:line:column: error[CODE]: message` and exit 1; program output goes to stdout. A missing `read_file` uses the same fixed `file not found` message as the Core interpreter rather than the host OS error text.

## Core mapping

Core slots become LLVM `alloca` cells with native representations: `i64`, `i1`, `ptr` for strings, arrays, records and enums, and `i8` for void result slots. Every Core instruction writes a typed slot; parameters occupy the first slots. Core blocks become LLVM basic blocks and Core terminators become jumps, conditional branches, returns or fault blocks.

- Integer constants, copies, unary negation, addition, subtraction, multiplication, division, modulo, comparisons, boolean negation and equality compile to native LLVM operations. Checked addition, subtraction, multiplication and negation use `llvm.*.with.overflow.i64`; a fault edge calls the runtime fault primitive with the Core origin. Division and modulo check zero, and division checks `i64.min / -1`; modulo handles `-1` explicitly so the minimum dividend does not depend on target remainder edge behavior.
- Short-circuit `and`/`or`, `if`, `while`, `match` and unreachable blocks are already control flow in Core, so they become LLVM branches and labels.
- Strings, records, enums and arrays use heap-allocated runtime values; arrays whose element type is `i64` store contiguous unboxed `int64_t` elements, while other array element types remain boxed. For `[i64]` arrays, the LLVM emitter inlines length loads, negative/upper bounds checks with the `X-INDEX-BOUNDS` fault edge, element loads and index-assignment stores against the runtime header layout; array literals and `push` still call runtime helpers. Other arrays use runtime helpers for all array operations. Every aggregate operation is still type-checked by Core; boxing and unboxing preserve the X0 reference semantics for mutable arrays and immutable records, enums and strings. Runtime helpers perform UTF-8 indexing, slicing and encoding, structural equality and formatting.
- User calls become direct LLVM calls to deterministic mangled names. Record field order, field names, enum names and variant names are carried into runtime values so formatting matches the reference (`Point { x: 1, y: 2 }`, `Shape.Line(...)`, `[a, b]`).
- All 44 Core operations and all six terminators are emitted. The extra operation is `foreign-i64`, which calls the runtime's dynamic foreign helper primitive. `Open` is rejected by the verifier; the emitter keeps a defensive `unreachable` fallback.

`runtime/xrt.c` is the only C source in the link. It implements the boxed value model, UTF-8 scalar scanning, string operations, mutable arrays with `push`, contiguous `[i64]` arrays (up to four elements inline in the array allocation, larger buffers on the heap), record/enum construction and lookup, deep equality across representations, formatting, `file_exists`/`read_file`/`write_file`, user arguments, the fault printer and dynamic helper lookup through `LoadLibraryA`/`GetProcAddress`. `_Static_assert`s pin the `XValue`/`XIntArray` offsets that the LLVM emitter reads directly for `[i64]` array lengths and element pointers. It allocates with `malloc`/`realloc` and does not reclaim values before process exit.

## C ABI

The C ABI slice exports X functions to C callers and imports C functions into X. `export fn` emits a `dllexport` wrapper with the X name; `extern fn` emits a plain declaration and direct call. For records, single-`i64` records use scalar `i64` ABI and larger flat records use a pointer parameter plus hidden `sret` return, matching clang's Windows x64 lowering. `compiler/c_abi.x` renders the matching C header, `compiler/emit.x` writes it as the optional fourth output, and `tools/build_native.py --shared` builds a DLL with `/Brepro` and an import library. `--link-object` appends helper objects to a native link. Interpreter engines resolve `extern fn` calls and the `foreign_i64` built-in through `X_FOREIGN_LIB`; the native runtime uses `LoadLibraryA`/`GetProcAddress` with exact arity for 0 through 8 arguments. Export wrappers convert C values to boxed X runtime values and call the internal mangled function; contract failures surface through the runtime fault handler. The supported boundary types are `i64`, `bool`, `void` results and flat local records with at least one `i64` field and only `i64`/`bool` fields. See [C ABI](C_ABI.md) for syntax, layout rules, commands, linker inputs and diagnostics.

## Self-hosting

[compiler-sources.json](../native/compiler-sources.json) is the ordered manifest for the cold build and the native ladder: schema 1, entry `compiler/emit.x`, the 13 `compiler/*.x` files, the 9 Python seed files, `runtime/xrt.c`, `native/toolchain.json`, the target triple, optimization `-O2` and link flag `/Brepro`. Every stage gets a fresh copy of the 13 compiler sources and the runtime; native source copies contain no `bootstrap/` directory. Native stages never read the seed files; only the cold S0 emission and the S0 `run.x` reference runs in the behavior checks use them.

`tools/selfhost.py [--work DIR] [--clean]` runs the ladder and writes `report.json` with source hashes, timings, artifact hashes and every check. Without `--work` it uses a temporary directory; `--work` keeps the sources, builds and report for inspection, and `--clean` replaces a non-empty work directory. The run has five independent emissions of `compiler/emit.x` across five fresh source directories:

1. **Cold S1.** The Python-hosted S0 seed runs the X0 emitter on `compiler/emit.x` in `s1-src`, writing `s1.ll` and `s1.core`. `clang` 22.1.8 compiles the runtime and IR with `-O2`, and links `s1-build/compiler.exe` with `-Wl,/Brepro`.
2. **S2.** S1 compiles `compiler/emit.x` in fresh `s2-src`, writing `s2.ll` and `s2.core`; the same steps build `s2-build/compiler.exe`. In parallel and from a separate fresh copy `xrun-src`, S1 compiles the production interpreter `compiler/run.x`, which is linked into `xrun-build/xrun.exe`.
3. **S3.** S2 compiles `compiler/emit.x` in fresh `s3-src`; that IR and Core dump are the input to `s3-build/compiler.exe`.
4. **H1 comparison.** S2 runs again in clean directory A (`h1-s2-src`), and S3 runs in clean directory B (`h1-s3-src`). The IR and Core dumps from the S0 cold run, S1, the S2 build input, the S2 rerun and the S3 rerun are compared byte for byte. The three linked compiler executables are compared too.
5. **Behavior.** S2 and S3 compile the `hello`, `expr` and modules examples from fresh copies; each executable must produce the expected output, and S2 and S3 IR/Core dumps must match each other and the seed emitter. Six compile-error cases are run under S0, S2 and S3: diagnostics must match, exit status must be 2, and no IR or Core file may be written. `xrun.exe` is compared with `python -m bootstrap.s0 compiler/run.x` on the three examples, program arguments, a parse error and an arithmetic overflow.
6. **C ABI behavior.** S2 and S3 compile three C ABI cases: export DLL plus C caller (`export-dll`), native linking with a prebuilt helper object (`extern-helper`), and an invalid C ABI diagnostic (`invalid-cabi`). Artifacts must match the seed emission where applicable, both native compilers must build and run the programs and check their outputs or diagnostics, and failed compiles must not write outputs. See [C ABI](C_ABI.md#self-host-abi-checks).

On the pinned machine the complete tool run took 147.3 s (cold S1 emission 40.51 s and build 1.25 s; S2 emission 30.48 s and build 1.25 s; S3 emission 30.43 s and build 1.26 s; clean S2 rerun 30.62 s; clean S3 rerun 30.24 s). The compiler IR is 2,760,657 bytes with SHA-256 `8f34c19e1a2bce28cb2f4aaf006730ef908761a44cffa35ee4e3be3d099de681`; the Core dump is 1,023,843 bytes with SHA-256 `09ae4bd32856ca5dfd6d13aedac850db8fc1b0974800f3fb900b76e230ed09e8`. All five IR dumps are byte-identical, all five Core dumps are byte-identical, and the three compiler executables (505,856 bytes each) have the same SHA-256 `79e3bb709624a5415a1d4c231f26c515834dd4873702a8db5875d2fa9b32ccaa`. The native production interpreter IR is 2,378,399 bytes (`4f64ee8b175f7cd56de00f555edc748a0b24a0ca2b0cb7761ff04bd84bd4a7a2`), its executable is 455,168 bytes (`86ab625510b6b45ee78a1dc4ae14f0a3f5b6c5259b47eca9a97273088d32c79f`), and its six cases match the seed run. Positive cases pass 3/3, negative cases pass 6/6, and C ABI cases pass 3/3 (`export-dll`, `extern-helper`, `invalid-cabi`). These timings and hashes are host observations recorded in the report, not constants enforced by the test.

COFF objects embed build timestamps, so compiled object bytes vary between runs. Linking with `/Brepro` removes that variation and makes the linked compiler binaries reproducible across S1, S2 and S3 and across fresh directories. IR and Core bytes embed origin source paths; every emission compiles the same relative `compiler/emit.x` under the same source layout, so the comparisons are meaningful. H1 is compiler self-hosting: the seed, LLVM, MSVC linker and Windows SDK remain trusted build inputs. The H1 emissions compile `compiler/emit.x`; C ABI behavior is checked separately under S2 and S3 by the three ABI cases, not by H1 itself. The native daily toolchain (H2) is a later milestone.

## Verification

[test_native.py](../tests/test_native.py) builds both `-O0` and `-O2` executables and compares their stdout, stderr and status against the Python S0 reference and the X Core interpreter on:

- the `hello`, `expr` and module examples;
- arithmetic edges, truncating division/modulo, recursion, short-circuit side effects, loops, shadowing and unreachable code;
- array mutation, aliasing, nested arrays, index assignment evaluation order, record field evaluation order, enum matching, structural equality, formatting and user calls returning scalars, records, enums and arrays;
- UTF-8 string built-ins, Unicode file contents, file existence, user arguments and `argc`/`arg`;
- checked overflow, division/modulo by zero, contract failure and evaluation order, out-of-bounds reads and index assignment including negative indices, empty arrays, built-in range faults, imported faults and contracts, missing files and argument bounds;
- compile errors from parse, type checking, imported types, missing imports, value-name collisions and index assignment types;
- deterministic IR and Core dumps, the pinned target triple, the build tool, generated assembly and a native loop benchmark.
- a 200,000-iteration loop with array, record and enum literals at `-O0` and `-O2`, checking that aggregate temporaries are allocated in the entry block instead of growing the stack each iteration.
- unboxed `[i64]` array semantics at `-O0` and `-O2`: mutation through aliases, growth past inline capacity, nested arrays, record and enum payloads, structural equality, formatting, returns and `push`.

[test_selfhost.py](../tests/test_selfhost.py) invokes `tools/selfhost.py` once and checks the report, source manifest coverage and hashes, the S1/S2/S3 chain, reproducible compiler binaries, all five H1 emissions, the native production interpreter, the positive and negative cases under S2 and S3, and the three C ABI cases under S2 and S3. The self-host test takes about 150 s on the pinned machine; the full suite is 81 tests.

[test_c_abi.py](../tests/test_c_abi.py) builds the export DLL and generated header, checks the C caller's ABI assertions and contract failure, verifies COFF exports and imports, links a helper object into a native `extern fn` executable, runs the Python seed, X interpreter and native `xrun.exe` against the helper DLL, and exercises the `foreign_i64` built-in, arity limit and lookup diagnostics.

[test_benchmarks.py](../tests/test_benchmarks.py) cross-checks small-argument runs of all five benchmark programs against the Python S0 seed and the C executable, and runs the performance harness on `hello` to verify the report schema, raw samples, confidence interval, peak memory fields, artifact hashes and generated assembly.

The benchmark in [benchmarks/loop.x](../benchmarks/loop.x) sums 0 through 99,999,999 and prints `4999999950000000`. On the pinned machine, five process runs including process startup measured a minimum of 32.69 ms and median of 33.83 ms at `-O2`, compared with 174.31 ms minimum and 179.98 ms median at `-O0`. These are host observations, not guarantees; `--emit-asm` saves the generated assembly for inspection.

Performance measurements compare five checked X kernels with matched C programs at `-O2`, using 30 interleaved pairs, separate compile and startup figures, peak working sets, raw samples and saved assembly. The latest report includes round 14 unboxed `[i64]` arrays and round 15 inlined array access: `parser_tokens` fell from 108.878 ms to 10.018 ms and its peak working set from 139.17 MB to 12.13 MB; `byte_scan` fell from 112.730 ms to 18.740 ms and `dot_i64` from 127.947 ms to 14.240 ms. Process-level X/C ratios are 1.225 for `byte_scan`, 1.388 for `dot_i64`, 2.419 for `parser_tokens`, 0.990 for `int_accum` and 0.995 for `hello`. See [Performance](PERFORMANCE.md) and [benchmarks/results/perf-report.json](../benchmarks/results/perf-report.json).

## Current limits

- Only Windows x86-64 with the Microsoft ABI is supported.
- Cold start still requires the Python S0 seed. S1, S2, S3 and H1 exist and are tested, but H1 does not prove compiler correctness or remove trust in the seed, LLVM, linker or SDK.
- The compiler emits textual LLVM IR and relies on `clang` for object code. `tools/build_native.py` and `tools/selfhost.py` are Python drivers, so there is no H2 daily native toolchain yet.
- The runtime uses heap values for strings, arrays, records and enums; `[i64]` arrays store contiguous unboxed `i64` elements, while other array element types remain boxed. It never frees values before process exit and exposes only the small C ABI slice described in [C ABI](C_ABI.md): `i64`, `bool`, `void` results and flat local records of `i64`/`bool` fields.
- Array literals and `push` still call runtime helpers, and one-element loop temporaries allocate a fresh array each iteration. `byte_scan` is 1.225 times C at process level (about 1.28 net), `dot_i64` 1.388 (about 1.56 net) and `parser_tokens` 2.419 (about 6.78 net); C's fixed local arrays also let clang eliminate bounds checks and unroll loops, while X keeps dynamic-array bounds checks and does not unroll or vectorize loops yet. Hoisting invariant lengths and scalar replacement are not implemented.
- The C ABI slice does not cover strings, arrays, enums, nested records or general C layouts; self-host ABI evidence covers only the three cases described in [C ABI](C_ABI.md#self-host-abi-checks).
- Native recursion is not depth-limited like the Core interpreter, so deep-recursion `X-RUNTIME-DEPTH` behavior differs.
- Native `argv` comes from the MSVC C runtime's ANSI entry point; non-ASCII command-line arguments are not verified.
- Runtime file paths are converted from X strings to C strings for `fopen`/`_stat64`; tests use ASCII paths and UTF-8 file contents.
- Diagnostic origin source paths are embedded in the IR and Core dump, so their bytes depend on the input path. They are deterministic for a fixed input path and target triple.
- The first native backend does not optimize Core before LLVM; `-O0`/`-O2` are LLVM optimization levels on the same output. Cold S1 emission takes about 40 s and native S1/S2/S3 emission about 30 s for the compiler itself; compile speed is not optimized yet.
