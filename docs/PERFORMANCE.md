# Performance

This is the third performance report for the native X backend. It compares checked X kernels with C programs that implement the same algorithms, build with the same clang and `-O2`, and run on the same machine. The X executable is produced from the X frontend through Core and LLVM IR; no Python or seed code runs inside it.

The harness, raw samples, medians, confidence intervals and generated assembly are in [benchmarks/results/perf-report.json](../benchmarks/results/perf-report.json) and [benchmarks/results/asm](../benchmarks/results/asm). This report covers the native-kernel slice only. Python dynamic workloads, model pipelines, floating-point kernels and tuned or unchecked C variants are pending; see [Scope and caveats](#scope-and-caveats).

## Method

### Environment

| Item | Value |
| --- | --- |
| CPU | AMD Ryzen 9 9955HX3D 16-Core Processor, 32 logical CPUs |
| OS | Windows 11, version 10.0.26100, AMD64 |
| LLVM / clang | 22.1.8 (`clang version 22.1.8`, commit `ca7933e47d3a3451d81e72ac174dcb5aa28b59d1`) |
| Python host | CPython 3.14.7 |
| Native X compiler (warm compile) | `.audit/selfhost/s2-build/compiler.exe`, SHA-256 `79e3bb709624a5415a1d4c231f26c515834dd4873702a8db5875d2fa9b32ccaa` |
| Affinity | Harness and child processes pinned to logical CPU 0 with `psutil` |
| Toolchain | [native/toolchain.json](../native/toolchain.json): Microsoft x64 ABI, LLVM 22.1.8, MSVC toolset 14.51.36231, Windows SDK 10.0.26100.0 |
| Optimization | `-O2` for both X and C |
| Threads | One process and one thread per run |
| Harness run | 24.3 s wall time |

The native compiler inputs are the self-hosted S2 compiler from the round 15 ladder; it is built from the same 13 compiler sources and produces the same IR as the S0 seed for each benchmark. The standalone Python S0 seed is used only for cold compilation.

### Workloads

All programs are in [benchmarks/perf](../benchmarks/perf). Inputs are runtime command-line arguments and the result is printed, so the optimizer cannot remove the work. The harness checks the exact exit status (`0`), stdout (the expected value) and empty stderr before it records any timing.

| Workload | Args | Expected stdout | What it measures |
| --- | --- | --- | --- |
| `hello` | none | `42` | Process startup and printing `19 + 23` |
| `int_accum` | `200000000` | `20000000100000000` | Checked `i64` accumulation; `arg(0)`/`argv[1]` parsed at run time |
| `byte_scan` | `200000` | `8000000` | 200,000 rounds of a checked indexed scan over a 256-entry byte table |
| `parser_tokens` | `100000` | `129965767` | 100,000 rounds of a recursive-descent expression parser over a mutated 23-token array |
| `dot_i64` | `30000` | `2214390000` | 30,000 rounds of a checked contiguous `i64` dot product over 1024-entry arrays |

The C references use `__builtin_add_overflow` for checked integer addition and explicit checks for the other integer operations, matching X's checked `i64` semantics. In `int_accum` the C loop counter increment is a plain C signed increment, while X also checks the counter increment; the input cannot overflow either way. `dot_i64` is an `i64` substitute because X0 has no floating-point type yet; the `f64` dot product, floating-point policy and tolerance rule will be added with floating point.

Small-argument runs of every benchmark are cross-checked against both the Python S0 seed and the C executable in [test_benchmarks.py](../tests/test_benchmarks.py).

### Commands

The full run, after building the native compiler with `python -X utf8 -B tools/selfhost.py --work .audit/selfhost --clean`, is:

```text
python -X utf8 -B tools/perf_report.py --work .audit/perf-round15 \
  --report benchmarks/results/perf-report.json \
  --asm-dir benchmarks/results/asm \
  --native-compiler .audit/selfhost/s2-build/compiler.exe
```

For each workload the harness executes these steps, alternating X and C order across compile rounds:

```text
# Cold X compile (Python S0 seed)
python -X utf8 -B -m bootstrap.s0 compiler/emit.x benchmarks/perf/NAME.x OUT.ll
# Warm X compile (native compiler)
.audit/selfhost/s2-build/compiler.exe benchmarks/perf/NAME.x OUT.ll
# IR to object and link with the shared runtime object
clang -O2 -c OUT.ll -o program.obj
clang -O2 -o NAME.exe program.obj xrt.obj
# C reference
clang -O2 benchmarks/perf/NAME.c -o NAME.exe
# Assembly for inspection
clang -O2 -S OUT.ll -o benchmarks/results/asm/NAME-x.s
clang -O2 -S benchmarks/perf/NAME.c -o benchmarks/results/asm/NAME-c.s
```

The runtime object is compiled once before the workload loop, separately from the per-program compile timings:

```text
clang -std=c11 -c -O2 runtime/xrt.c -o xrt.obj
```

That runtime compile took **194.9 ms** and peaked at **74.7 MB** working set. The X link uses the same prebuilt runtime object for every program; a one-shot `tools/build_native.py` build additionally compiles `xrt.c` for every invocation.

Each executable is then invoked directly with its workload arguments, for example `int_accum.exe 200000000`.

### Timing and memory

- **Runtime:** 2 warmup pairs, then 30 timed pairs. Pair order alternates ABBA: even pairs run X then C, odd pairs run C then X. Every run is a fresh process invocation and includes process startup and driver launch overhead. Raw samples are saved in the JSON report.
- **Startup:** Reported separately as cold and warm values for `hello`. Cold is the first invocation of the built executable in the harness after linking; the OS file cache is not purged. Warm startup is the median of `hello`'s 30 timed runs. Startup includes process creation and runtime initialization. Net kernel times in the tables are **approximate**: workload median minus `hello` median. Startup and kernel time are measured in different processes, so net values are an estimate, not a decomposition.
- **Compile:** 5 interleaved compile rounds per workload. X cold is S0 emit plus clang IR compile plus link; X warm is native emit plus clang IR compile plus link; C is one `clang -O2` compile-and-link. X compile peak memory is the maximum peak working set across its phase processes; C compile peak memory is the single clang process.
- **Memory:** Peak working set for each child process comes from Windows `GetProcessMemoryInfo` after the process exits. Runtime memory is the maximum over timed runs for that side; it includes the runtime's retained heap allocations. Compile memory is the maximum over compile rounds.
- **Intervals:** The ratio is median X time divided by median C time. The 95% interval is a bootstrap percentile interval over 5,000 resamples of the raw samples, with fixed seed `20270101`. It reflects run-to-run variation on this machine, not uncertainty about other CPUs, builds or inputs.

## Startup and Python overhead

| Metric | X | C |
| --- | ---: | ---: |
| Cold startup (`hello`, first invocation after build) | 6.960 ms | 5.758 ms |
| Cold startup peak working set | 3.94 MB | 3.92 MB |
| Warm startup median (`hello`, 30 timed runs) | 3.107 ms | 3.122 ms |
| Warm startup ratio (X/C, 95% CI) | 0.995 [0.978, 1.013] | |
| `hello` executable size | 199,680 bytes | 146,944 bytes |

The cold numbers are single observations and include the first-run overhead in this harness, not a purged file-cache measurement. Warm startup is indistinguishable at this resolution; the interval straddles 1.0.

There is no Python interpreter in the native executables, so Python runtime overhead is not present in the kernel times. The Python S0 seed is used to compile the X programs in the cold path. Its compile-time overhead compared with the native X emitter is:

| Workload | S0 emit (ms) | Native X emit (ms) | S0 emit overhead (ms) |
| --- | ---: | ---: | ---: |
| `hello` | 382.5 | 4.3 | 378.3 |
| `int_accum` | 409.3 | 5.2 | 404.1 |
| `byte_scan` | 432.8 | 6.8 | 426.0 |
| `parser_tokens` | 532.0 | 16.1 | 515.9 |
| `dot_i64` | 436.1 | 6.5 | 429.6 |

Python-hosted execution of the benchmarks through `python -m bootstrap.s0` is checked for correctness only; it is not part of the native timing table. Python script runtime, dynamic-call overhead, Python operations and a real model pipeline are M4 work and are not measured here.

## Runtime results

All times are milliseconds and include process startup. "Net" subtracts the warm `hello` median (X 3.107 ms, C 3.122 ms) and is approximate. Peak working set is in MB.

| Workload | X median [min, max] | C median [min, max] | X/C ratio [95% CI] | X net | C net | Net ratio | Peak X / C |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `hello` | 3.107 [2.997, 5.058] | 3.122 [2.988, 3.284] | 0.995 [0.978, 1.013] | — | — | — | 3.94 / 3.92 |
| `int_accum` | 42.679 [42.497, 45.107] | 43.101 [42.816, 43.588] | 0.990 [0.986, 0.993] | 39.572 | 39.979 | 0.99 | 3.94 / 3.91 |
| `byte_scan` | 18.740 [18.494, 20.480] | 15.296 [14.960, 16.181] | 1.225 [1.211, 1.236] | 15.633 | 12.174 | 1.28 | 3.94 / 3.91 |
| `parser_tokens` | 10.018 [9.734, 10.470] | 4.141 [3.946, 4.497] | 2.419 [2.380, 2.466] | 6.911 | 1.020 | 6.78 | 12.13 / 3.92 |
| `dot_i64` | 14.240 [14.027, 14.514] | 10.260 [10.076, 10.975] | 1.388 [1.378, 1.394] | 11.133 | 7.138 | 1.56 | 3.96 / 3.92 |

The process-level ratio is the direct measurement; the net ratio is approximate and matters most for `parser_tokens`, whose C process is dominated by startup (4.14 ms total, about 1.02 ms net). The `X` and `C` medians include startup; the net columns use `hello` medians measured in a different process.

Under the plan's proposed rule, a win requires the entire X/C interval to be below 0.98. None of these intervals qualifies: `int_accum` is at parity (0.990 [0.986, 0.993]) and `hello` is within startup noise. No universal speed claim follows from these five programs.

## Native `[i64]` arrays: unboxing and inlining

The round 13 report identified boxed arrays and retained allocations as the main causes of the gaps on `byte_scan`, `dot_i64` and `parser_tokens`. Round 14 unboxed native `[i64]` arrays; round 15 inlined their access.

Round 14 added an unboxed native representation for arrays whose element type is `i64`:

- LLVM array literals, indexing, assignment and `push` on `[i64]` dispatch to raw `i64` runtime helpers instead of boxing elements.
- The runtime stores those arrays as `XV_I64_ARRAY` with contiguous `int64_t` elements. Small arrays keep up to four elements inline in the same allocation as the box header; larger arrays use a separate heap buffer.
- Arrays of other element types (strings, records, enums, nested arrays) still use boxed elements. Both forms share the same X semantics: mutable reference arrays, aliasing, structural equality, formatting, `len`, `push`, bounds and index-assignment diagnostics. Equality handles either representation, and the runtime foreign-call path reads either form.

Round 15 removed the per-access runtime calls for `[i64]` arrays in the LLVM emitter:

- `len` loads the array length directly from the runtime header.
- Reading an element checks `index < 0` and `index >= len` inline, branches to an `X-INDEX-BOUNDS` fault with the Core origin when needed, loads the items pointer and loads the `i64` element.
- Index assignment repeats the inline bounds check and stores the raw `i64`; `check-index` also uses the inline check.
- Array literals and `push` still call the runtime (`x_i64_array_new`, `x_i64_array_push`), because they allocate or grow storage.
- The emitter reads the `XV_I64_ARRAY` header at fixed offsets (`XValue` union at 8, `XIntArray.items` at union offset 0, `XIntArray.len` at union offset 8). `runtime/xrt.c` asserts those offsets with `_Static_assert`, so a layout change fails the runtime build rather than silently corrupting native code.
- The interpreter engines are unchanged. The new [test_native.py](../tests/test_native.py) case `test_i64_arrays_preserve_semantics` checks mutation, aliasing, nested arrays, records and enum payloads, equality, returns and growth past the inline capacity at `-O0` and `-O2` against the reference; the runtime fault cases also check out-of-bounds reads, assignment order, empty arrays and negative indices.

Three harness runs on the same machine and settings, after each change:

| Workload | Round 13 X | Round 14 X | Round 15 X | Round 13 X/C | Round 14 X/C | Round 15 X/C | Round 15 net ratio | Peak X round 13 -> 14 -> 15 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `hello` | 3.078 ms | 3.096 ms | 3.107 ms | 1.004 | 0.994 | 0.995 | — | 3.95 -> 3.94 -> 3.94 MB |
| `int_accum` | 42.743 ms | 42.735 ms | 42.679 ms | 0.992 | 0.991 | 0.990 | 0.99 | 3.94 -> 3.94 -> 3.94 MB |
| `byte_scan` | 112.730 ms | 67.295 ms | 18.740 ms | 7.282 | 4.339 | 1.225 | 1.28 | 3.96 -> 3.95 -> 3.94 MB |
| `parser_tokens` | 108.878 ms | 24.834 ms | 10.018 ms | 24.692 | 5.966 | 2.419 | 6.78 | 139.17 -> 12.14 -> 12.13 MB |
| `dot_i64` | 127.947 ms | 78.326 ms | 14.240 ms | 12.292 | 7.507 | 1.388 | 1.56 | 4.07 -> 3.96 -> 3.96 MB |

From round 13 to round 15, X medians fell by 6.0× on `byte_scan`, 10.9× on `parser_tokens` and 9.0× on `dot_i64`; from round 14 to round 15 they fell by 3.6×, 2.5× and 5.5×. `parser_tokens` peak working set fell from 139.17 MB to 12.13 MB because per-write boxing and the boxed `[0]` literal are gone; the remaining memory is the fresh `pos` array allocated each round. `int_accum`, startup and compile times are unchanged within noise. The rounds were separate runs, not a same-session A/B, and C medians also moved slightly; compare ratios with that caveat.

## Compilation results

All compile times are milliseconds and are medians of 5 interleaved rounds. X cold uses the Python S0 seed; X warm uses the native `compiler.exe`. Peak working set is in MB.

| Workload | X cold total | S0 emit | Clang IR | Link | Cold peak | X warm total | Native emit | Clang IR | Link | Warm peak | C compile | C peak | Cold / C | Warm / C |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `hello` | 468.3 | 382.5 | 27.1 | 60.1 | 32.1 | 84.3 | 4.3 | 23.2 | 57.1 | 27.3 | 84.6 | 18.8 | 5.538 [5.289, 5.827] | 0.997 [0.952, 1.074] |
| `int_accum` | 500.3 | 409.3 | 31.3 | 59.1 | 32.6 | 88.7 | 5.2 | 26.8 | 57.2 | 30.8 | 87.3 | 18.8 | 5.734 [5.646, 5.763] | 1.017 [0.999, 1.056] |
| `byte_scan` | 526.6 | 432.8 | 34.5 | 59.3 | 32.4 | 94.9 | 6.8 | 29.8 | 57.9 | 32.3 | 91.5 | 18.8 | 5.758 [5.455, 5.924] | 1.038 [0.983, 1.068] |
| `parser_tokens` | 630.7 | 532.0 | 38.0 | 60.3 | 32.8 | 106.7 | 16.1 | 33.5 | 57.0 | 32.6 | 98.0 | 18.8 | 6.439 [6.191, 6.593] | 1.089 [1.047, 1.124] |
| `dot_i64` | 530.2 | 436.1 | 34.2 | 59.1 | 32.4 | 92.0 | 6.5 | 29.5 | 56.0 | 32.3 | 90.2 | 18.8 | 5.880 [5.649, 6.010] | 1.020 [0.980, 1.047] |

Cold X compile is dominated by S0 emission (383–532 ms, 4.5–5.4 times the whole C compile); total cold X compile is 5.5–6.4 times C. With the native compiler, total X compile time is within about 9% of the C compile time; native X emission itself is only 4–16 ms and clang IR compilation plus link accounts for the rest. Peak compile memory is roughly 27–33 MB for X versus 19 MB for C.

## Where X is still slower than C

The plan asks for an investigation whenever native X exceeds 1.25 times matched C on a core kernel. Using the process-level ratio, `byte_scan` is just inside 1.25 and `parser_tokens` and `dot_i64` are above it; using the approximate net kernel ratio, all three are above 1.25. The assembly and runtime show what remains.

- **`int_accum` (0.990):** The checked loop compiles to native integer adds with `jo` overflow branches. C uses the same checked addition for the sum (and a plain counter increment). There are no runtime helper calls or allocations in the loop. X is at parity with C.
- **`byte_scan` (1.225 process, about 1.28 net):** The inner loop has no helper calls: `len` and every `data[j]` access are inlined, with a checked add or subtract branch per element. LLVM hoists the length and items pointer out of the loop and removes the negative check for the peeled first iteration, leaving one upper-bound compare per element. C uses a fixed 256-entry local array and loop bound, so clang proves every access in bounds and removes that compare. See [byte_scan-x.s](../benchmarks/results/asm/byte_scan-x.s) and [byte_scan-c.s](../benchmarks/results/asm/byte_scan-c.s). The runtime peak stays near 4 MB because the loop does not allocate.
- **`dot_i64` (1.388 process, about 1.56 net):** The inner loop has no helper calls: both array accesses, the length load for `j < len(a)` and the checked multiply/add are inline. LLVM hoists the array length and items pointers out of the loop and removes the negative check for the peeled first iteration, leaving one upper-bound compare per element and a scalar loop. C uses fixed 1024-entry local arrays and a constant loop bound, so clang removes bounds checks and unrolls the inner loop two times (the generated assembly shows two `imulq`/`jo`/`addq`/`jo` sequences per iteration). See [dot_i64-x.s](../benchmarks/results/asm/dot_i64-x.s) and [dot_i64-c.s](../benchmarks/results/asm/dot_i64-c.s).
- **`parser_tokens` (2.419 process, about 6.78 net, peak 12.13 MB):** The parser loops have no array helper calls; array reads, writes, bounds checks and `len` are inline. What remains is a bounds check for every `tokens[...]` and `pos[...]` access, a fresh `pos` array allocation each round (`x_i64_array_new` with inline storage), and recursive function calls. C keeps the tokens in a fixed stack array, the position in a scalar and knows the token count, so it has no allocation or bounds checks. The process ratio is much smaller than the net ratio because C's kernel is only about 1.02 ms net while startup is about 3.1 ms. See [parser_tokens-x.s](../benchmarks/results/asm/parser_tokens-x.s) and [parser_tokens-c.s](../benchmarks/results/asm/parser_tokens-c.s).

The next candidates are scalar replacement for one-element loop temporaries (the `pos` array in `parser_tokens`), hoisting invariant array lengths and loop unrolling or vectorization where the checks permit, and reclamation for boxed values. Those changes must preserve checked semantics: every remaining bounds and overflow check stays unless Core analysis proves it redundant. The two native array steps together cut the gaps substantially: 6–11× faster X kernels than round 13, with `int_accum` still at parity.

## Scope and caveats

- **Not yet measured:** a contiguous `f64` dot product (X0 has no floating-point type yet; `dot_i64` is an `i64` substitute), a Python script with dynamic calls, a real model pipeline, NumPy/PyTorch library time, Python setup/call/conversion overhead, and tuned or unchecked C variants. The C here is clang `-O2` with the same checked semantics, not hand-tuned C. Blood was not compared because no working Blood compiler build and equivalent benchmark setup were established for this run.
- **No supplied library:** none of these workloads calls a supplied library, so library time is zero and the X kernel accounts for the timed work.
- **Layout:** `[i64]` arrays use contiguous unboxed elements whose header offsets are shared by the LLVM emitter and runtime `_Static_assert`s; other arrays use boxed heap elements; C arrays are contiguous `int64_t` arrays. C's fixed local arrays also let clang eliminate bounds checks, which X's dynamic arrays cannot currently do.
- **Single machine, single CPU:** Timings come from one pinned logical CPU on one host. Confidence intervals describe this run's variation, not a hardware-independent guarantee.
- **Cold startup:** The cold start is a first invocation without a purged OS file cache. It is not a power-cycle or cold-cache measurement.
- **Net times:** Startup subtraction is approximate because startup and kernel are timed in different processes. The process-level medians and ratios are the primary results; net ratios are context.
- **Memory:** Peak working set measures resident pages, not virtual allocation or total allocator churn. X's runtime retains boxed values and arrays until process exit; parser memory reflects the per-round `pos` allocations.
- **Reproducibility:** The JSON report records the exact commands, hashes, raw samples, settings, compiler versions, CPU and affinity, and points at the saved assembly. Rerunning on a loaded machine will move timings and intervals; compare configurations on the same machine and under the same affinity.
