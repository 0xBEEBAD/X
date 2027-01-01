# Performance

This is the first performance report for the native X backend. It compares checked X kernels with C programs that implement the same algorithms, build with the same clang and `-O2`, and run on the same machine. The X executable is produced from the X frontend through Core and LLVM IR; no Python or seed code runs inside it.

The harness, raw samples, medians, confidence intervals and generated assembly are in [benchmarks/results/perf-report.json](../benchmarks/results/perf-report.json) and [benchmarks/results/asm](../benchmarks/results/asm). This report covers the M3 native-kernel slice only. Python dynamic workloads, model pipelines, floating-point kernels and tuned or unchecked C variants are pending; see [Scope and caveats](#scope-and-caveats).

## Method

### Environment

| Item | Value |
| --- | --- |
| CPU | AMD Ryzen 9 9955HX3D 16-Core Processor, 32 logical CPUs |
| OS | Windows 11, version 10.0.26100, AMD64 |
| LLVM / clang | 22.1.8 (`clang version 22.1.8`, commit `ca7933e47d3a3451d81e72ac174dcb5aa28b59d1`) |
| Python host | CPython 3.14.7 |
| Native X compiler (warm compile) | `.audit/selfhost/s2-build/compiler.exe`, SHA-256 `5aaf04566eeb7afe610d006e179c9ffdff592ef958e82ca3de43777a09fdaa33` |
| Affinity | Harness and child processes pinned to logical CPU 0 with `psutil` |
| Toolchain | [native/toolchain.json](../native/toolchain.json): Microsoft x64 ABI, LLVM 22.1.8, MSVC toolset 14.51.36231, Windows SDK 10.0.26100.0 |
| Optimization | `-O2` for both X and C |
| Threads | One process and one thread per run |
| Harness run | 34.6 s wall time |

The native compiler inputs are the self-hosted S2 compiler from the round 13 ladder; it is built from the same 13 compiler sources and produces the same IR as the S0 seed for each benchmark. The standalone Python S0 seed is used only for cold compilation.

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
python -X utf8 -B tools/perf_report.py --work .audit/perf-round13 \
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

That runtime compile took **185.0 ms** and peaked at **74.4 MB** working set. The X link uses the same prebuilt runtime object for every program; a one-shot `tools/build_native.py` build additionally compiles `xrt.c` for every invocation.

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
| Cold startup (`hello`, first invocation after build) | 6.430 ms | 5.520 ms |
| Cold startup peak working set | 3.94 MB | 3.92 MB |
| Warm startup median (`hello`, 30 timed runs) | 3.078 ms | 3.067 ms |
| Warm startup ratio (X/C, 95% CI) | 1.004 [0.987, 1.022] | |
| `hello` executable size | 198,144 bytes | 146,944 bytes |

The cold numbers are single observations and include the first-run overhead in this harness, not a purged file-cache measurement. Warm startup is indistinguishable at this resolution; the interval straddles 1.0.

There is no Python interpreter in the native executables, so Python runtime overhead is not present in the kernel times. The Python S0 seed is used to compile the X programs in the cold path. Its compile-time overhead compared with the native X emitter is:

| Workload | S0 emit (ms) | Native X emit (ms) | S0 emit overhead (ms) |
| --- | ---: | ---: | ---: |
| `hello` | 377.3 | 4.3 | 373.0 |
| `int_accum` | 403.8 | 5.2 | 398.6 |
| `byte_scan` | 430.6 | 6.6 | 424.0 |
| `parser_tokens` | 522.0 | 15.0 | 507.0 |
| `dot_i64` | 432.1 | 6.4 | 425.7 |

Python-hosted execution of the benchmarks through `python -m bootstrap.s0` is checked for correctness only; it is not part of the native timing table. Python script runtime, dynamic-call overhead, Python operations and a real model pipeline are M4 work and are not measured here.

## Runtime results

All times are milliseconds and include process startup. "Net" subtracts the warm `hello` median (X 3.078 ms, C 3.067 ms) and is approximate. Peak working set is in MB.

| Workload | X median [min, max] | C median [min, max] | X/C ratio [95% CI] | X net | C net | Net ratio | Peak X / C |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `hello` | 3.078 [2.975, 3.470] | 3.067 [2.981, 3.609] | 1.004 [0.987, 1.022] | — | — | — | 3.95 / 3.92 |
| `int_accum` | 42.743 [42.464, 43.272] | 43.105 [42.763, 43.383] | 0.992 [0.989, 0.994] | 39.665 | 40.038 | 0.99 | 3.94 / 3.91 |
| `byte_scan` | 112.730 [112.301, 113.699] | 15.482 [14.952, 16.255] | 7.282 [7.234, 7.333] | 109.652 | 12.415 | 8.83 | 3.96 / 3.91 |
| `parser_tokens` | 108.878 [104.292, 112.897] | 4.410 [4.044, 4.789] | 24.692 [24.155, 25.500] | 105.800 | 1.343 | 78.80 | 139.17 / 3.92 |
| `dot_i64` | 127.947 [127.343, 129.356] | 10.409 [10.191, 10.689] | 12.292 [12.199, 12.361] | 124.869 | 7.342 | 17.01 | 4.07 / 3.92 |

`parser_tokens` has a very small C runtime (4.4 ms total, about 1.3 ms net), so its net ratio is especially sensitive to the startup subtraction. The process-level ratio and its interval are the direct measurements; the net columns are context.

Under the plan's proposed rule, a win requires the entire X/C interval to be below 0.98. `int_accum` matches C closely (0.992, interval 0.989–0.994), but its interval is not below 0.98, so this report calls it parity rather than a win. No universal speed claim follows from these five programs.

## Compilation results

All compile times are milliseconds and are medians of 5 interleaved rounds. X cold uses the Python S0 seed; X warm uses the native `compiler.exe`. Peak working set is in MB.

| Workload | X cold total | S0 emit | Clang IR | Link | Cold peak | X warm total | Native emit | Clang IR | Link | Warm peak | C compile | C peak | Cold / C | Warm / C |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `hello` | 462.4 | 377.3 | 26.6 | 58.4 | 32.4 | 83.7 | 4.3 | 22.4 | 56.5 | 27.3 | 82.7 | 18.8 | 5.59 [5.37, 5.66] | 1.013 [0.972, 1.030] |
| `int_accum` | 494.3 | 403.8 | 30.5 | 59.5 | 32.1 | 88.1 | 5.2 | 26.2 | 56.6 | 30.8 | 87.2 | 18.8 | 5.67 [5.62, 5.81] | 1.010 [0.988, 1.079] |
| `byte_scan` | 522.8 | 430.6 | 33.4 | 59.1 | 32.4 | 91.5 | 6.6 | 28.5 | 56.3 | 31.8 | 91.3 | 18.8 | 5.73 [5.69, 5.90] | 1.003 [0.984, 1.035] |
| `parser_tokens` | 619.5 | 522.0 | 38.6 | 59.1 | 32.6 | 106.9 | 15.0 | 34.8 | 56.9 | 32.4 | 98.2 | 18.8 | 6.31 [6.15, 6.44] | 1.089 [1.061, 1.133] |
| `dot_i64` | 526.8 | 432.1 | 33.8 | 59.3 | 32.5 | 92.7 | 6.4 | 28.6 | 56.4 | 32.0 | 89.8 | 18.8 | 5.87 [5.45, 5.96] | 1.033 [0.959, 1.053] |

Cold X compile is dominated by S0 emission (377–522 ms), which is 5.4–6.3 times the whole C compile. With the native compiler, total X compile time is near the C compile time; native X emission itself is only 4–15 ms and clang IR compilation plus link accounts for the rest. The warm interval for `parser_tokens` is above 1.0 because its larger IR takes longer to compile and link than the C translation unit. Peak compile memory is roughly 27–33 MB for X versus 19 MB for C.

## Where X is slower than C

The plan asks for an investigation whenever native X exceeds 1.25 times matched C on a core kernel. Four of the five workloads show a gap; the assembly and runtime explain it.

- **`int_accum` (0.992):** The checked loop compiles to native integer adds with `jo` overflow branches. C uses the same checked addition for the sum (and a plain counter increment). There are no runtime helper calls or allocations in the loop. X is at parity with C.
- **`byte_scan` (7.28):** X represents `[i64]` as a boxed array. Each element read in the inner loop calls `x_array_index` and then `x_unbox_int`, and each iteration has checked arithmetic; the generated loop cannot keep the table in registers or vectorize like C's contiguous `int64_t` array. See [byte_scan-x.s](../benchmarks/results/asm/byte_scan-x.s) and [byte_scan-c.s](../benchmarks/results/asm/byte_scan-c.s). The runtime peak stays near 4 MB because this loop does not allocate.
- **`dot_i64` (12.29):** The inner loop calls `x_array_index` and `x_unbox_int` twice per iteration, once for each 1024-entry boxed array, then performs checked multiply and add. C reads contiguous arrays and clang optimizes the loop aggressively. There are no per-iteration heap allocations. See [dot_i64-x.s](../benchmarks/results/asm/dot_i64-x.s) and [dot_i64-c.s](../benchmarks/results/asm/dot_i64-c.s).
- **`parser_tokens` (24.69, peak 139.17 MB):** Every write to `pos[0]` boxes the new integer with `x_box_int` before `x_array_set`, and each round creates a new boxed `[0]` array literal (`x_array_new`); every token and position read calls `x_array_index`, `x_check_index` and `x_unbox_int`. The runtime never frees boxes, so 100,000 rounds retain about 139 MB and make allocator traffic part of the measurement. C keeps the position in a scalar and performs no allocation. See [parser_tokens-x.s](../benchmarks/results/asm/parser_tokens-x.s) and [parser_tokens-c.s](../benchmarks/results/asm/parser_tokens-c.s).

The main follow-up candidates are unboxed or specialized integer arrays, inlining bounds checks and unboxing in the LLVM backend, scalar replacement or escape analysis for one-element loop temporaries, and reclamation for boxed values. Those are backend and runtime changes for later rounds; they do not change the checked semantics. `int_accum` shows the code generator already reaches C parity when values stay in native `i64` registers.

## Scope and caveats

- **Not yet measured:** a contiguous `f64` dot product (X0 has no floating-point type yet; `dot_i64` is an `i64` substitute), a Python script with dynamic calls, a real model pipeline, NumPy/PyTorch library time, Python setup/call/conversion overhead, and tuned or unchecked C variants. The C here is clang `-O2` with the same checked semantics, not hand-tuned C. Blood was not compared because no working Blood compiler build and equivalent benchmark setup were established for this run.
- **No supplied library:** none of these workloads calls a supplied library, so library time is zero and the X kernel accounts for the timed work.
- **Layout:** X arrays are boxed heap arrays; C arrays are contiguous `int64_t` arrays. That difference is part of the runtime being measured and is a main cause of the gaps above.
- **Single machine, single CPU:** Timings come from one pinned logical CPU on one host. Confidence intervals describe this run's variation, not a hardware-independent guarantee.
- **Cold startup:** The cold start is a first invocation without a purged OS file cache. It is not a power-cycle or cold-cache measurement.
- **Net times:** Startup subtraction is approximate because startup and kernel are timed in different processes. The process-level medians and ratios are the primary results.
- **Memory:** Peak working set measures resident pages, not virtual allocation or total allocator churn. X's runtime retains boxed values until process exit; parser memory reflects that.
- **Reproducibility:** The JSON report records the exact commands, hashes, raw samples, settings, compiler versions, CPU and affinity, and points at the saved assembly. Rerunning on a loaded machine will move timings and intervals; compare configurations on the same machine and under the same affinity.
