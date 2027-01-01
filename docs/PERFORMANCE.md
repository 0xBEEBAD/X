# Performance

This is the second performance report for the native X backend. It compares checked X kernels with C programs that implement the same algorithms, build with the same clang and `-O2`, and run on the same machine. The X executable is produced from the X frontend through Core and LLVM IR; no Python or seed code runs inside it.

The harness, raw samples, medians, confidence intervals and generated assembly are in [benchmarks/results/perf-report.json](../benchmarks/results/perf-report.json) and [benchmarks/results/asm](../benchmarks/results/asm). This report covers the native-kernel slice only. Python dynamic workloads, model pipelines, floating-point kernels and tuned or unchecked C variants are pending; see [Scope and caveats](#scope-and-caveats).

## Method

### Environment

| Item | Value |
| --- | --- |
| CPU | AMD Ryzen 9 9955HX3D 16-Core Processor, 32 logical CPUs |
| OS | Windows 11, version 10.0.26100, AMD64 |
| LLVM / clang | 22.1.8 (`clang version 22.1.8`, commit `ca7933e47d3a3451d81e72ac174dcb5aa28b59d1`) |
| Python host | CPython 3.14.7 |
| Native X compiler (warm compile) | `.audit/selfhost/s2-build/compiler.exe`, SHA-256 `0d7980ec494c131ced23dd4a15f7a8ec63cc07dac0be26cbf4bc4e8284d2f12d` |
| Affinity | Harness and child processes pinned to logical CPU 0 with `psutil` |
| Toolchain | [native/toolchain.json](../native/toolchain.json): Microsoft x64 ABI, LLVM 22.1.8, MSVC toolset 14.51.36231, Windows SDK 10.0.26100.0 |
| Optimization | `-O2` for both X and C |
| Threads | One process and one thread per run |
| Harness run | 28.5 s wall time |

The native compiler inputs are the self-hosted S2 compiler from the round 14 ladder; it is built from the same 13 compiler sources and produces the same IR as the S0 seed for each benchmark. The standalone Python S0 seed is used only for cold compilation.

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
python -X utf8 -B tools/perf_report.py --work .audit/perf-round14 \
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

That runtime compile took **195.1 ms** and peaked at **74.7 MB** working set. The X link uses the same prebuilt runtime object for every program; a one-shot `tools/build_native.py` build additionally compiles `xrt.c` for every invocation.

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
| Cold startup (`hello`, first invocation after build) | 6.600 ms | 5.785 ms |
| Cold startup peak working set | 3.94 MB | 3.92 MB |
| Warm startup median (`hello`, 30 timed runs) | 3.096 ms | 3.115 ms |
| Warm startup ratio (X/C, 95% CI) | 0.994 [0.966, 1.026] | |
| `hello` executable size | 199,680 bytes | 146,944 bytes |

The cold numbers are single observations and include the first-run overhead in this harness, not a purged file-cache measurement. Warm startup is indistinguishable at this resolution; the interval straddles 1.0.

There is no Python interpreter in the native executables, so Python runtime overhead is not present in the kernel times. The Python S0 seed is used to compile the X programs in the cold path. Its compile-time overhead compared with the native X emitter is:

| Workload | S0 emit (ms) | Native X emit (ms) | S0 emit overhead (ms) |
| --- | ---: | ---: | ---: |
| `hello` | 379.9 | 4.3 | 375.6 |
| `int_accum` | 405.1 | 5.1 | 399.9 |
| `byte_scan` | 431.7 | 6.6 | 425.1 |
| `parser_tokens` | 519.4 | 14.7 | 504.6 |
| `dot_i64` | 433.7 | 6.5 | 427.2 |

Python-hosted execution of the benchmarks through `python -m bootstrap.s0` is checked for correctness only; it is not part of the native timing table. Python script runtime, dynamic-call overhead, Python operations and a real model pipeline are M4 work and are not measured here.

## Runtime results

All times are milliseconds and include process startup. "Net" subtracts the warm `hello` median (X 3.096 ms, C 3.115 ms) and is approximate. Peak working set is in MB.

| Workload | X median [min, max] | C median [min, max] | X/C ratio [95% CI] | X net | C net | Net ratio | Peak X / C |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `hello` | 3.096 [2.996, 3.866] | 3.115 [2.991, 3.420] | 0.994 [0.966, 1.026] | — | — | — | 3.94 / 3.92 |
| `int_accum` | 42.735 [42.471, 44.899] | 43.119 [42.855, 43.472] | 0.991 [0.989, 0.993] | 39.639 | 40.004 | 0.99 | 3.94 / 3.91 |
| `byte_scan` | 67.295 [66.857, 69.492] | 15.509 [14.983, 16.188] | 4.339 [4.303, 4.382] | 64.199 | 12.394 | 5.18 | 3.95 / 3.91 |
| `parser_tokens` | 24.834 [24.409, 25.534] | 4.162 [4.016, 4.447] | 5.966 [5.880, 6.007] | 21.739 | 1.048 | 20.75 | 12.14 / 3.92 |
| `dot_i64` | 78.326 [77.786, 79.649] | 10.434 [10.191, 10.673] | 7.507 [7.455, 7.573] | 75.230 | 7.319 | 10.28 | 3.96 / 3.92 |

`parser_tokens` has a very small C runtime (4.2 ms total, about 1.0 ms net), so its net ratio is especially sensitive to the startup subtraction. The process-level ratio and its interval are the direct measurements; the net columns are context.

Under the plan's proposed rule, a win requires the entire X/C interval to be below 0.98. None of these intervals qualifies: `int_accum` matches C closely (0.991 [0.989, 0.993]) and `hello` is within startup noise, so this report calls them parity rather than a win. No universal speed claim follows from these five programs.

## Unboxed `[i64]` arrays

The round 13 report identified boxed arrays and retained allocations as the main causes of the gaps on `byte_scan`, `dot_i64` and `parser_tokens`. Round 14 added an unboxed native representation for arrays whose element type is `i64`:

- LLVM array literals, indexing, assignment and `push` on `[i64]` dispatch to raw `i64` runtime helpers (`x_i64_array_new`, `x_i64_array_index`, `x_i64_array_set`, `x_i64_array_push`) instead of boxing elements.
- The runtime stores those arrays as `XV_I64_ARRAY` with contiguous `int64_t` elements. Small arrays keep up to four elements inline in the same allocation as the box header; larger arrays use a separate heap buffer.
- Arrays of other element types (strings, records, enums, nested arrays) still use boxed elements. Both forms share the same X semantics: mutable reference arrays, aliasing, structural equality, formatting, `len`, `push`, bounds and index-assignment diagnostics. Equality handles either representation, and the runtime foreign-call path reads either form.
- The interpreter engines are unchanged; the specialization is in the native LLVM emitter and runtime. The new [test_native.py](../tests/test_native.py) case `test_i64_arrays_preserve_semantics` checks mutation, aliasing, nested arrays, records and enum payloads, equality, returns and growth past the inline capacity at `-O0` and `-O2` against the reference.

Two harness runs on the same machine and settings, before and after this change:

| Workload | Round 13 X median | Round 14 X median | X speedup | Round 13 X/C | Round 14 X/C | Round 13 -> 14 peak X |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `hello` | 3.078 ms | 3.096 ms | — | 1.004 | 0.994 | 3.95 -> 3.94 MB |
| `int_accum` | 42.743 ms | 42.735 ms | 1.00× | 0.992 | 0.991 | 3.94 -> 3.94 MB |
| `byte_scan` | 112.730 ms | 67.295 ms | 1.68× | 7.282 | 4.339 | 3.96 -> 3.95 MB |
| `parser_tokens` | 108.878 ms | 24.834 ms | 4.38× | 24.692 | 5.966 | 139.17 -> 12.14 MB |
| `dot_i64` | 127.947 ms | 78.326 ms | 1.63× | 12.292 | 7.507 | 4.07 -> 3.96 MB |

The rounds were separate runs, not a same-session A/B; C medians also moved slightly between runs (`parser_tokens` C 4.410 -> 4.162 ms, `dot_i64` C 10.409 -> 10.434 ms), so compare the ratios with that caveat. `parser_tokens` improves most: no `x_box_int` on each `pos[0]` write and no boxed `[0]` literal remain, and its peak drops from 139.17 MB to 12.14 MB. The remaining parser memory is dominated by allocating a fresh `pos` array each round. Compile times, startup and `int_accum` are unchanged within noise.

## Compilation results

All compile times are milliseconds and are medians of 5 interleaved rounds. X cold uses the Python S0 seed; X warm uses the native `compiler.exe`. Peak working set is in MB.

| Workload | X cold total | S0 emit | Clang IR | Link | Cold peak | X warm total | Native emit | Clang IR | Link | Warm peak | C compile | C peak | Cold / C | Warm / C |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `hello` | 465.0 | 379.9 | 27.2 | 59.0 | 32.3 | 83.1 | 4.3 | 22.6 | 56.2 | 27.4 | 81.3 | 18.8 | 5.719 [5.330, 5.803] | 1.022 [0.952, 1.038] |
| `int_accum` | 495.3 | 405.1 | 31.0 | 58.7 | 32.2 | 89.2 | 5.1 | 26.8 | 57.4 | 31.0 | 86.8 | 18.8 | 5.703 [5.602, 5.846] | 1.027 [1.004, 1.065] |
| `byte_scan` | 523.6 | 431.7 | 32.8 | 59.4 | 32.2 | 91.5 | 6.6 | 28.4 | 56.1 | 31.8 | 89.6 | 18.8 | 5.841 [5.782, 5.948] | 1.021 [1.008, 1.064] |
| `parser_tokens` | 616.8 | 519.4 | 38.2 | 59.6 | 32.7 | 105.8 | 14.7 | 33.9 | 56.5 | 32.4 | 95.9 | 18.8 | 6.431 [6.335, 6.472] | 1.103 [1.071, 1.121] |
| `dot_i64` | 527.8 | 433.7 | 34.2 | 59.5 | 32.2 | 91.3 | 6.5 | 28.7 | 56.2 | 31.9 | 90.4 | 18.8 | 5.842 [5.786, 6.027] | 1.011 [0.992, 1.070] |

Cold X compile is dominated by S0 emission (380–519 ms, 4.7–5.4 times the whole C compile); total cold X compile is 5.7–6.4 times C. With the native compiler, total X compile time is within about 11% of the C compile time; native X emission itself is only 4–15 ms and clang IR compilation plus link accounts for the rest. Peak compile memory is roughly 27–33 MB for X versus 19 MB for C.

## Where X is still slower than C

Four of the five workloads still show a gap above the plan's 1.25× target; the assembly and runtime show what remains.

- **`int_accum` (0.991):** The checked loop compiles to native integer adds with `jo` overflow branches. C uses the same checked addition for the sum (and a plain counter increment). There are no runtime helper calls or allocations in the loop. X is at parity with C.
- **`byte_scan` (4.339):** Each element read in the inner loop now calls `x_i64_array_index` instead of `x_array_index` plus `x_unbox_int`; there is no boxing. The loop still makes one helper call per iteration (tag check, bounds check, return), so it cannot keep the table in registers or vectorize like C's contiguous `int64_t` array. See [byte_scan-x.s](../benchmarks/results/asm/byte_scan-x.s) and [byte_scan-c.s](../benchmarks/results/asm/byte_scan-c.s). The runtime peak stays near 4 MB because the loop does not allocate.
- **`dot_i64` (7.507):** The inner loop calls `x_i64_array_index` twice per iteration and calls `x_array_len` on every loop-condition check (`j < len(a)`), then performs checked multiply and add. C uses a compile-time length, keeps the contiguous arrays in its optimized loop and hoists the length. There are no per-iteration heap allocations. See [dot_i64-x.s](../benchmarks/results/asm/dot_i64-x.s) and [dot_i64-c.s](../benchmarks/results/asm/dot_i64-c.s).
- **`parser_tokens` (5.966, peak 12.14 MB):** Writes to `pos[0]` call `x_i64_array_set` with raw `i64`, reads call `x_i64_array_index` with no unboxing, and the `[0]` literal is a compact unboxed array. The parser still makes helper calls for every array read, write and `check-index` (14/7/8 static call sites in the generated assembly), and each round allocates a fresh `pos` array; C keeps the position in a scalar and performs no allocation. See [parser_tokens-x.s](../benchmarks/results/asm/parser_tokens-x.s) and [parser_tokens-c.s](../benchmarks/results/asm/parser_tokens-c.s).

The next candidates are inlining array length, bounds checks and element loads for the known `[i64]` layout, hoisting invariant lengths in Core or LLVM, scalar replacement for one-element loop temporaries, and reclamation for boxed values. Those changes must preserve the checked semantics and the interpreter agreement tested by the suite. The unboxed array step shows the approach works: it turned two helper calls per element into one and removed per-write box allocations, with the measured gains above.

## Scope and caveats

- **Not yet measured:** a contiguous `f64` dot product (X0 has no floating-point type yet; `dot_i64` is an `i64` substitute), a Python script with dynamic calls, a real model pipeline, NumPy/PyTorch library time, Python setup/call/conversion overhead, and tuned or unchecked C variants. The C here is clang `-O2` with the same checked semantics, not hand-tuned C. Blood was not compared because no working Blood compiler build and equivalent benchmark setup were established for this run.
- **No supplied library:** none of these workloads calls a supplied library, so library time is zero and the X kernel accounts for the timed work.
- **Layout:** `[i64]` arrays use contiguous unboxed elements; other arrays use boxed heap elements; C arrays are contiguous `int64_t` arrays. That difference is part of the runtime being measured and is the main cause of the remaining gaps.
- **Single machine, single CPU:** Timings come from one pinned logical CPU on one host. Confidence intervals describe this run's variation, not a hardware-independent guarantee.
- **Cold startup:** The cold start is a first invocation without a purged OS file cache. It is not a power-cycle or cold-cache measurement.
- **Net times:** Startup subtraction is approximate because startup and kernel are timed in different processes. The process-level medians and ratios are the primary results.
- **Memory:** Peak working set measures resident pages, not virtual allocation or total allocator churn. X's runtime retains boxed values and arrays until process exit; parser memory reflects the per-round `pos` allocations.
- **Reproducibility:** The JSON report records the exact commands, hashes, raw samples, settings, compiler versions, CPU and affinity, and points at the saved assembly. Rerunning on a loaded machine will move timings and intervals; compare configurations on the same machine and under the same affinity.
