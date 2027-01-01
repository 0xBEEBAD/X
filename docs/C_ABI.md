# C ABI

The C ABI is a working vertical slice for Windows x86-64. X can export functions to a C caller through a generated header and a DLL, and X can call prebuilt C functions either at run time from the interpreter engines or directly from a native executable linked with the helper object. The slice is deliberately small: C boundaries carry `i64`, `bool`, and flat records made of those fields.

## Declarations

Two function forms cross the C boundary:

```x
record Point(x: i64, y: i64)

pub export fn x_add(a: i64, b: i64) i64 {
    return a + b
}

extern fn c_add(a: i64, b: i64) i64
```

`export fn` exports the X function under its own name and implies `pub`; `pub export fn` is also accepted. An exported function still needs the program's `main`. `extern fn` declares a C function with `i64` parameters and an `i64` result; it has no `requires` clauses and no body. C ABI declarations must be in the entry module: importing a module that contains an `export` or `extern` function is rejected with `X-MODULE-C-ABI`.

The checker validates both forms:

- `export` and `extern` cannot be combined on one function.
- `main` cannot be exported or external.
- An `extern` parameter or result must be `i64`.
- An `export` parameter must be `i64`, `bool`, or a local record whose fields are only `i64` or `bool` and include at least one `i64` field.
- An `export` result can be `void` or any of those value types.

Strings, arrays, enums, nested records, imported qualified records, and records with only `bool` fields are not C ABI values yet. Violations report `X-TYPE-CABI`.

## Type mapping

The generated header maps X types to C types:

| X type | Header type | Boundary representation |
| --- | --- | --- |
| `i64` | `int64_t` | `i64` scalar |
| `bool` | `uint8_t` | `i8` scalar; C passes `0` or `1`, X treats nonzero as true and returns `0` or `1` |
| `void` | `void` | no result |
| record with one `i64` field | `typedef struct Name { int64_t field; } Name;` | `i64` scalar |
| other flat record | `typedef struct Name { ... } Name;` | pointer parameter and hidden `sret` pointer return |

Header structs use declaration order. `int64_t` fields sit at 8-byte alignment, `uint8_t` fields at 1-byte alignment, and the struct size is rounded to 8 bytes, matching clang's Windows x64 C layout. For example, `record Point(x: i64, y: i64)` is 16 bytes, `record Flagged(value: i64, flag: bool)` has `flag` at offset 8 and is 16 bytes, and `record Marked(flag: bool, value: i64)` has `value` at offset 8 and is 16 bytes. The generated wrappers follow clang's Windows x64 ABI: single-word structs travel as `i64`; larger structs take a `ptr` parameter and return through a `ptr sret(%struct.Name) align 8` argument. The C caller includes the generated header and does not need handwritten prototypes.

## Generated header

`emit.x FILE OUT.ll [OUT.core] [OUT.hdr]` writes the header after checking and verification succeed. `tools/build_native.py` exposes the same output as `--emit-header PATH`. The header is deterministic: it has a fixed include guard (`X_GENERATED_HEADER`), includes `<stdint.h>`, wraps declarations in `extern "C"` for C++, declares only structs used by exported signatures in program declaration order, and lists exported prototypes in program function order with parameter names omitted. An empty export set still yields the guarded header with no structs or prototypes. No output file is written when checking or verification fails.

## Exporting a DLL and calling it from C

Build the X library, header, import library, and C caller:

```text
python -B tools/build_native.py examples/c_abi/kernels.x build/kernels.dll --shared --emit-header build/kernels.h --import-lib build/kernels.lib
clang -O2 -I build examples/c_abi/c_caller.c build/kernels.lib -o build/c_caller.exe
build/c_caller.exe
```

`tools/build_native.py --shared` emits IR, compiles it with clang, links it with the X runtime object into a DLL, and passes `/Brepro` and `/implib:PATH` to the linker. `--import-lib` chooses the import library path; without it the library is written next to the DLL with a `.lib` suffix. The DLL's export table contains only the `export fn` wrappers (`x_add`, `x_swap_point`, and so on in [kernels.x](../examples/c_abi/kernels.x)); runtime primitives stay internal. The test builds the same object and links the DLL twice with `/Brepro`, compares the bytes, and checks the export table and imports with `llvm-readobj --coff-exports` and `--coff-imports`. The DLL imports only `KERNEL32.dll`; the C caller imports `kernels.dll` and `KERNEL32.dll`.

The wrappers convert between C values and the boxed X runtime values used by compiled X code. They call the internal mangled X function, then convert the result back. A failed `requires` clause inside an exported X function reaches the native runtime fault handler: the process exits 1, the diagnostic goes to stderr in the usual `source:line:column: error[CODE]: message` form, and output already written to stdout survives. [c_caller.c](../examples/c_abi/c_caller.c) checks the exported scalar, bool, void, contract, and record functions and asserts the C struct sizes and offsets. Run `build/c_caller.exe error` to exercise the contract failure.

## Calling prebuilt C helpers

[c_helper.c](../examples/c_abi/c_helper.c) defines `c_add`, `c_mul`, and `c_weighted` as `__declspec(dllexport)` functions taking `int64_t` arguments. Build both the DLL (for run-time lookup) and the object file (for native linking):

```text
clang -O2 -c examples/c_abi/c_helper.c -o build/c_helper.obj
clang -shared -o build/c_helper.dll build/c_helper.obj -Wl,/Brepro
```

[uses_helper.x](../examples/c_abi/uses_helper.x) declares `extern fn c_add`, `c_mul`, and `c_weighted` and prints `42`, `42`, and `123`.

### Native executable

Link the helper object directly. No runtime environment variable or DLL lookup is involved:

```text
python -B tools/build_native.py examples/c_abi/uses_helper.x build/uses_helper.exe --link-object build/c_helper.obj
build/uses_helper.exe
```

`--link-object PATH` can be repeated and appends objects to the link after the program and runtime objects. Emitted IR for an `extern fn` uses a plain `declare i64 @c_add(i64, i64)` and a direct call; the internal `main` remains mangled. The resulting executable imports only `KERNEL32.dll`.

### Interpreter engines

The Python S0 seed, the X Core interpreter under Python S0, and the native production interpreter `xrun.exe` resolve `extern fn` names through `X_FOREIGN_LIB`, a path to the helper DLL:

```text
$env:X_FOREIGN_LIB = "build/c_helper.dll"
python -B -m bootstrap.s0 examples/c_abi/uses_helper.x
python -B -m bootstrap.s0 compiler/run.x examples/c_abi/uses_helper.x
python -B tools/build_native.py compiler/run.x build/xrun.exe
build/xrun.exe examples/c_abi/uses_helper.x
```

The Python runtime uses `ctypes.CDLL` and attribute lookup for symbols. The native runtime in `runtime/xrt.c` uses `LoadLibraryA` and `GetProcAddress`, then invokes the symbol through an exact-arity function pointer for 0 through 8 arguments. Extern declarations and the `foreign_i64(name: str, args: [i64]) i64` built-in share this call path, so the built-in is also available directly to X programs in both engines. The library handle is kept for the process lifetime.

Foreign lookup failures use `X-FOREIGN-CALL` and these messages:

- `foreign library is not configured` when `X_FOREIGN_LIB` is unset or empty;
- `cannot load foreign library` when the library cannot be loaded;
- `cannot find foreign helper NAME` when the symbol is absent;
- `foreign function has too many arguments` when more than eight arguments are passed to `foreign_i64`.

For an `extern fn` call interpreted by `compiler/run.x`, the fault location is the `foreign_i64` built-in site in `compiler/interpreter.x`; for a direct `foreign_i64` call or a native compiled `extern fn`, the location is the X call site.

## Linker inputs

The C ABI path does not add a generated C translation unit. The linker inputs are:

| Output | Inputs |
| --- | --- |
| X DLL (`kernels.dll`) | LLVM IR compiled by clang to `program.obj`, `runtime/xrt.c` compiled by clang (`-std=c11 -O2 -c`) to `xrt.obj`, linked by `clang -shared` with `/Brepro` and `/implib` |
| X import library (`kernels.lib`) | Written by lld-link through `/implib:` during the shared link |
| C caller (`c_caller.exe`) | `examples/c_abi/c_caller.c`, the X import library, clang's Windows x64 runtime libraries; imports `kernels.dll` and `KERNEL32.dll` |
| Native X program (`uses_helper.exe`) | LLVM IR compiled to `program.obj`, `xrt.obj`, and the C helper object (`c_helper.obj`), linked by clang; imports only `KERNEL32.dll` |
| C helper DLL (`c_helper.dll`) | `c_helper.obj` linked by `clang -shared` with `/Brepro`; imports only `KERNEL32.dll` |
| Native X interpreter (`xrun.exe`) | LLVM IR emitted from `compiler/run.x` in a fresh copy of all 13 compiler sources, `program.obj`, `xrt.obj`, linked by clang; imports only `KERNEL32.dll` |

The tests record and check these inputs and imports in [test_c_abi.py](../tests/test_c_abi.py). Pure native binaries (the DLL, the native X executable, and `xrun.exe`) do not import Python, the seed, or a Python DLL; the callers and helpers import only `KERNEL32.dll` in addition to the X library where applicable.

## Self-host ABI checks

`tools/selfhost.py` also runs three C ABI cases under both the S2 and S3 native compilers, recorded under `abi` in the self-host report:

- `export-dll` compiles [kernels.x](../examples/c_abi/kernels.x) with the C caller [c_caller.c](../examples/c_abi/c_caller.c). The seed, S2 and S3 must emit byte-identical IR, Core and `kernels.h`; S2 and S3 must build the DLL and import library, run the caller to `ping` and `c calls passed` with status 0, and report the contract precondition failure with status 1 in the error mode.
- `extern-helper` compiles [uses_helper.x](../examples/c_abi/uses_helper.x), emits an empty-export header, links `c_helper.obj` into a native executable, and requires `42`, `42`, `123` from both S2 and S3.
- `invalid-cabi` checks that the seed, S2 and S3 reject an unsupported export signature with the same `X-TYPE-CABI` diagnostic, status 2, empty stderr and no IR, Core or header output.

[test_selfhost.py](../tests/test_selfhost.py) checks all three cases, their artifact hashes and their outputs.

## Limits

- Windows x86-64 only, using the pinned LLVM/MSVC/Windows SDK toolchain in [native/toolchain.json](../native/toolchain.json).
- C ABI values are limited to `i64`, `bool`, `void` results, and flat records with at least one `i64` field and only `i64`/`bool` fields. Strings, arrays, enums, nested records, and imported records are rejected with `X-TYPE-CABI`.
- `extern fn` parameters and results are `i64` only; foreign functions cannot receive structs, strings, or pointers and cannot return `void` or structs through the direct C ABI.
- C ABI declarations are limited to the entry module.
- Generated header identifiers come directly from X names. A record or field named after a C keyword can produce a header that does not compile in C; the header uses `uint8_t` for `bool`.
- C helpers called from the interpreter engines are looked up by name at each call through the shared `foreign_i64` path; libraries are not unloaded.
- H1 emissions cover `compiler/emit.x`; C ABI emission and linking are checked separately by the three self-host ABI cases under both S2 and S3. They prove only this slice, not general C ABI coverage.
