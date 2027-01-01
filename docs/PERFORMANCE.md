# Performance

This is the fourth performance report for the native X backend. It compares checked X kernels with C programs that implement the same algorithms, build with the same clang and `-O2`, and run on the same machine. The X executable is produced from the X frontend through Core and LLVM IR; no Python or seed code runs inside it.

The harness, raw samples, medians, confidence intervals and generated assembly are in [benchmarks/results/perf-report.json](../benchmarks/results/perf-report.json) and [benchmarks/results/asm](../benchmarks/results/asm). This report covers the native-kernel slice only. Python dynamic workloads, model pipelines, floating-point kernels and tuned or unchecked C variants are pending; see [Scope and caveats](#scope-and-caveats).

## Method

### Environment

| Item | Value |
| --- | --- |
| CPU | AMD Ryzen 9 9955HX3D 16-Core Processor, 32 logical CPUs |
| OS | Windows 11, version 10.0.26100, AMD64 |
| LLVM / clang | 22.1.8 (`clang version 22.1.8`, commit `ca7933e47d3a3451d81e72ac174dcb5aa28b59d1`) |
| Python host | CPython 3.14.7 |
| Native X compiler (warm compile) | `.audit/selfhost/s2-build/compiler.exe`, SHA-256 `c336ad1b651258e915b325b3dca31a6ba1d9fd1853ae85fbe97bc705f4e78476` |
| Affinity | Harness and child processes pinned to logical CPU 0 with `psutil` |
| Toolchain | [native/toolchain.json](../native/toolchain.json): Microsoft x64 ABI, LLVM 22.1.8, MSVC toolset 14.51.36231, Windows SDK 10.0.26100.0 |
| Optimization | `-O2` for both X and C |
| Threads | One process and one thread per run |
| Harness run | 33.6 s wall time (final report was the second rerun; see below) |

The native compiler inputs are the self-hosted S2 compiler from the round 16 ladder; it is built from the same 13 compiler sources and produces the same IR as the S0 seed for each benchmark. The standalone Python S0 seed is used only for cold compilation.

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
python -X utf8 -B tools/perf_report.py --work .audit/perf-attempt-2 \
  --report .audit/perf-attempt-2.json \
  --asm-dir .audit/perf-attempt-2-asm \
  --native-compiler .audit/selfhost/s2-build/compiler.exe
```

The host was shared with background processes during this round, so several reruns were made and the cleanest run without transient single-round spikes was kept: the second rerun, recorded as `work_dir` `.audit/perf-attempt-2`. Its report and assembly were copied into `benchmarks/results/`, and the report's assembly path records point at `benchmarks/results/asm`.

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

That runtime compile took **193.4 ms** and peaked at **74.7 MB** working set. The X link uses the same prebuilt runtime object for every program; a one-shot `tools/build_native.py` build additionally compiles `xrt.c` for every invocation.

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
| Cold startup (`hello`, first invocation after build) | 255.021 ms | 400.307 ms |
| Cold startup peak working set | 4.34 MB | 4.30 MB |
| Warm startup median (`hello`, 30 timed runs) | 3.246 ms | 3.335 ms |
| Warm startup ratio (X/C, 95% CI) | 0.973 [0.913, 1.048] | |
| `hello` executable size | 199,680 bytes | 146,944 bytes |

The cold numbers are single observations and include the first-run overhead in this harness, not a purged file-cache measurement. Under background host load the first invocation moved by hundreds of milliseconds in different reruns (other runs saw 19.8 ms for X and 7.1 ms for C, and 646.4 ms for X and 64.3 ms for C), so this run's cold pair (X faster than C) is not a stable comparison. Warm startup is indistinguishable at this resolution; the interval straddles 1.0.

There is no Python interpreter in the native executables, so Python runtime overhead is not present in the kernel times. The Python S0 seed is used to compile the X programs in the cold path. Its compile-time overhead compared with the native X emitter is:

| Workload | S0 emit (ms) | Native X emit (ms) | S0 emit overhead (ms) |
| --- | ---: | ---: | ---: |
| `hello` | 409.5 | 4.4 | 405.2 |
| `int_accum` | 434.5 | 5.2 | 429.3 |
| `byte_scan` | 473.0 | 7.1 | 465.8 |
| `parser_tokens` | 569.3 | 15.8 | 553.5 |
| `dot_i64` | 473.1 | 7.0 | 466.0 |

Python-hosted execution of the benchmarks through `python -m bootstrap.s0` is checked for correctness only; it is not part of the native timing table. Python script runtime, dynamic-call overhead, Python operations and a real model pipeline are M4 work and are not measured here.

## Runtime results

All times are milliseconds and include process startup. "Net" subtracts the warm `hello` median (X 3.246 ms, C 3.335 ms) and is approximate. Peak working set is in MB.

| Workload | X median [min, max] | C median [min, max] | X/C ratio [95% CI] | X net | C net | Net ratio | Peak X / C |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `hello` | 3.246 [3.131, 4.076] | 3.335 [3.026, 4.228] | 0.973 [0.913, 1.048] | — | — | — | 3.94 / 3.92 |
| `int_accum` | 44.467 [43.576, 46.858] | 45.020 [44.313, 46.464] | 0.988 [0.978, 0.995] | 41.221 | 41.685 | 0.99 | 3.94 / 3.90 |
| `byte_scan` | 19.791 [19.266, 21.883] | 15.854 [15.374, 19.007] | 1.248 [1.231, 1.261] | 16.545 | 12.519 | 1.32 | 3.94 / 3.91 |
| `parser_tokens` | 5.966 [5.552, 7.685] | 4.357 [4.097, 5.125] | 1.369 [1.327, 1.428] | 2.720 | 1.022 | 2.66 | 3.94 / 3.92 |
| `dot_i64` | 14.898 [14.377, 15.984] | 10.736 [10.353, 11.699] | 1.388 [1.362, 1.396] | 11.652 | 7.401 | 1.57 | 3.96 / 3.92 |

The process-level ratio is the direct measurement; the net ratio is approximate and matters most for `parser_tokens`, whose C process is dominated by startup (4.36 ms total, about 1.02 ms net). The `X` and `C` medians include startup; the net columns use `hello` medians measured in a different process.

Under the plan's proposed rule, a win requires the entire X/C interval to be below 0.98. None of these intervals qualifies: `int_accum` is at parity (0.988 [0.978, 0.995]; its lower bound dips just below 0.98 but its upper bound is above it) and `hello` is within startup noise. No universal speed claim follows from these five programs.

## Native `[i64]` arrays: unboxing, inlining and stack allocation

The round 13 report identified boxed arrays and retained allocations as the main causes of the gaps on `byte_scan`, `dot_i64` and `parser_tokens`. Round 14 unboxed native `[i64]` arrays; round 15 inlined their access; round 16 stack-allocates non-escaping literals, inlines small functions and tightens length and bounds facts.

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

Round 16 adds stack allocation and tighter code generation for `[i64]` arrays:

- **Escape summary for array parameters:** a whole-program fixed point records, for every `[i64]` array parameter, whether the callee retains it. A parameter escapes when it is returned, stored in a record field, enum payload or array element, assigned as an array value, passed to a foreign or unknown function, or passed to an escaping parameter of another function. Length, indexing, index assignment, `push`, printing and equality are non-retaining uses. Copy chains carry the taint to a fixed point; flags only move from 0 to 1.
- **Stack allocation of non-escaping literals:** the emitter recognizes an `ArrayNew(i64, items)` temporary that is copied once into a fresh binding slot, where that binding is written only by that copy and every use is safe: inline index/check/assignment/push base, `len`, equality, printing, or a call argument whose callee parameter is non-escaping. Such a literal becomes an entry `alloca` of `[5 + max(count, 4) x i64]` instead of a call to `x_i64_array_new`. The stack object uses the same `XValue`/`XIntArray` layout: tag `i32 6` at offset 0, the items pointer at offset 8 pointing to word 5 (offset 40), length at offset 16 and capacity at offset 24. Literals that escape, and arrays that grow via `push`, still use heap storage and the runtime helper.
- **Internal linkage and small-function inlining:** functions are emitted as `define internal` unless an export wrapper or `main` wrapper needs external linkage. Functions of at most 32 Core instructions are marked `alwaysinline`, so `parse_i64`, `parse_factor` and `parse_term` inline into the recursive `parse_sum`, and the benchmark helpers inline into the entry wrapper. In the saved `byte_scan` and `dot_i64` assembly no `x_fn_*` symbols remain; `parser_tokens` keeps only the recursive `x_fn_parse_5Fsum`.
- **Nonnegative length metadata and a single bounds compare:** the length load carries `!range !0` with `!0 = !{i64 0, i64 -9223372036854775808}`, and the bounds check is one unsigned compare (`icmp uge i64 offset, length`) instead of a negative test plus an upper-bound test. A length is never negative, so the unsigned compare rejects both negative indices and indices at or above the length. Overflow checks on indices remain.
- **Runtime layout assertions:** `runtime/xrt.c` now also asserts `sizeof(XValue) == 40`, the `XIntArray` `items`, `len` and `cap` offsets (0, 8 and 16) and `XV_I64_ARRAY == 6` with `_Static_assert`, pinning the 40-byte header and field layout shared by the emitter, runtime and stack objects.
- **Tests and review:** the new [test_native.py](../tests/test_native.py) case `test_stack_allocated_i64_array_literals_preserve_semantics` covers returns, record/enum/nested-array escapes, loop alias history, recursion, `push` growth past four and five elements, aliases, callee mutation and storage, printing, length and equality at `-O0` and `-O2` against the reference. An independent read-only review checked the escape summary and stack layout against lowering and runtime; the `GetPayload` literal-index collision and the literal-temporary terminator check it found were fixed before the final runs. The full suite now has 82 tests.

Four harness runs on the same machine and settings, after each change:

| Workload | X round 13 | X round 14 | X round 15 | X round 16 | X/C round 13 | X/C round 14 | X/C round 15 | X/C round 16 | Net round 16 | Peak X round 13 -> 14 -> 15 -> 16 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `hello` | 3.078 ms | 3.096 ms | 3.107 ms | 3.246 ms | 1.004 | 0.994 | 0.995 | 0.973 | — | 3.95 -> 3.94 -> 3.94 -> 3.94 MB |
| `int_accum` | 42.743 ms | 42.735 ms | 42.679 ms | 44.467 ms | 0.992 | 0.991 | 0.990 | 0.988 | 0.99 | 3.94 -> 3.94 -> 3.94 -> 3.94 MB |
| `byte_scan` | 112.730 ms | 67.295 ms | 18.740 ms | 19.791 ms | 7.282 | 4.339 | 1.225 | 1.248 | 1.32 | 3.96 -> 3.95 -> 3.94 -> 3.94 MB |
| `parser_tokens` | 108.878 ms | 24.834 ms | 10.018 ms | 5.966 ms | 24.692 | 5.966 | 2.419 | 1.369 | 2.66 | 139.17 -> 12.14 -> 12.13 -> 3.94 MB |
| `dot_i64` | 127.947 ms | 78.326 ms | 14.240 ms | 14.898 ms | 12.292 | 7.507 | 1.388 | 1.388 | 1.57 | 4.07 -> 3.96 -> 3.96 -> 3.96 MB |

From round 13 to round 16, X medians fell by 5.7× on `byte_scan`, 18.2× on `parser_tokens` and 8.6× on `dot_i64`, and the X/C gaps narrowed by 5.8×, 18.0× and 8.9×. From round 15 to round 16, `parser_tokens` fell from 10.018 ms to 5.966 ms (about 1.68× faster X) and its ratio from 2.419 to 1.369, while its peak working set fell from 12.13 MB to 3.94 MB because both the token and `pos` literals are now stack-allocated; the saved `parser_tokens-x.s` contains no `x_i64_array_new` or `x_i64_array_push` call. The other kernels moved by a few percent: this round ran under heavier background host load and C medians moved too (for example `int_accum` C 43.101 -> 45.020 ms and `dot_i64` C 10.260 -> 10.736 ms), so unchanged kernels moved with the machine. Their ratios are stable (`int_accum` 0.990 -> 0.988, `dot_i64` 1.388 -> 1.388; `byte_scan` 1.225 -> 1.248 is within the variation between reruns this round, which saw 1.201–1.248 for the same binaries). The rounds were separate runs, not a same-session A/B; compare ratios with that caveat.

The stack allocation also uses the changed internal linkage and small-function inlining: `hello` and `int_accum` assembly changed because all helper functions are now inlined into the `main` wrapper, and `byte_scan` and `dot_i64` no longer have separate function symbols. This reduces call overhead in the computed loops; the array-index and bounds fast paths themselves are unchanged from round 15 apart from the single unsigned compare.

## Compilation results

All compile times are milliseconds and are medians of 5 interleaved rounds. X cold uses the Python S0 seed; X warm uses the native `compiler.exe`. Peak working set is in MB.

| Workload | X cold total | S0 emit | Clang IR | Link | Cold peak | X warm total | Native emit | Clang IR | Link | Warm peak | C compile | C peak | Cold / C | Warm / C |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `hello` | 497.0 | 409.5 | 25.4 | 59.0 | 33.8 | 82.5 | 4.4 | 22.1 | 56.4 | 27.2 | 80.0 | 18.8 | 6.213 [5.906, 12.221] | 1.031 [0.982, 7.416] |
| `int_accum` | 526.2 | 434.5 | 30.3 | 59.3 | 33.5 | 86.0 | 5.2 | 25.6 | 55.2 | 31.1 | 86.9 | 18.8 | 6.053 [5.588, 8.381] | 0.990 [0.914, 1.072] |
| `byte_scan` | 568.9 | 473.0 | 34.7 | 60.6 | 33.5 | 93.7 | 7.1 | 29.8 | 56.8 | 32.5 | 91.3 | 18.8 | 6.233 [6.070, 11.224] | 1.026 [1.010, 1.054] |
| `parser_tokens` | 684.7 | 569.3 | 44.4 | 63.6 | 34.1 | 116.6 | 15.8 | 40.0 | 61.0 | 33.8 | 99.7 | 18.9 | 6.870 [6.563, 10.818] | 1.170 [1.110, 1.206] |
| `dot_i64` | 570.5 | 473.1 | 35.9 | 61.3 | 33.5 | 97.3 | 7.0 | 31.3 | 58.9 | 32.6 | 96.1 | 18.8 | 5.935 [5.748, 6.076] | 1.013 [0.981, 1.070] |

Cold X compile is dominated by S0 emission (410–569 ms, 4.1–5.7 times the whole C compile); total cold X compile is 5.9–6.9 times C. With the native compiler, total X compile time is within about 17% of the C compile time and near parity for most workloads; native X emission itself is only 4–16 ms and clang IR compilation plus link accounts for the rest. Peak compile memory is roughly 27–34 MB for X versus 19 MB for C. Background load also widened some compile intervals and moved medians relative to round 15 (cold X total was 468–631 ms then); warm ratios stayed in the same range.

The compiler's own compile speed moved more clearly: the round 16 self-hosting ladder took 215.2 s (S1/S2/S3 emit 55.5/43.8/48.3 s) versus 147.3 s in round 15, because the emitter now carries the stack/escape analysis and emits a larger compiler binary (840,192 bytes versus 505,856 bytes). Compile speed is not optimized yet; benchmark compilation itself remains milliseconds.

## Where X is still slower than C

The plan asks for an investigation whenever native X exceeds 1.25 times matched C on a core kernel. Using the process-level ratio, `byte_scan` is just inside 1.25 and `parser_tokens` and `dot_i64` are above it; using the approximate net kernel ratio, all three are above 1.25. The assembly and runtime show what remains.

- **`int_accum` (0.988):** The checked loop compiles to native integer adds with `jo` overflow branches. C uses the same checked addition for the sum (and a plain counter increment). There are no runtime helper calls or allocations in the loop. X is at parity with C.
- **`byte_scan` (1.248 process, about 1.32 net):** The inner loop has no helper calls: `len` and every `data[j]` access are inlined, with a checked add or subtract branch per element. LLVM hoists the length and items pointer out of the loop and removes the negative check for the peeled first iteration, leaving one upper-bound compare per element. C uses a fixed 256-entry local array and loop bound, so clang proves every access in bounds and removes that compare. LLVM does not unroll or vectorize the checked X loop. See [byte_scan-x.s](../benchmarks/results/asm/byte_scan-x.s) and [byte_scan-c.s](../benchmarks/results/asm/byte_scan-c.s). The runtime peak stays near 4 MB because the loop's table is stack-allocated and the loop does not allocate.
- **`dot_i64` (1.388 process, about 1.57 net):** The inner loop has no helper calls: both array accesses, the length load for `j < len(a)` and the checked multiply/add are inline, and the helper functions are inlined into the wrapper. LLVM hoists the array length and items pointers out of the loop and removes the negative check for the peeled first iteration, leaving one upper-bound compare per element plus the loop condition in a scalar loop. C uses fixed 1024-entry local arrays and a constant loop bound, so clang removes bounds checks and unrolls the inner loop two times (the generated assembly shows two `imulq`/`jo`/`addq`/`jo` sequences per iteration). See [dot_i64-x.s](../benchmarks/results/asm/dot_i64-x.s) and [dot_i64-c.s](../benchmarks/results/asm/dot_i64-c.s).
- **`parser_tokens` (1.369 process, about 2.66 net, peak 3.94 MB):** The parser loops have no array helper calls; array reads, writes, bounds checks and `len` are inline, and `parse_i64`, `parse_factor` and `parse_term` are inlined into the recursive `parse_sum`. The tokens and `pos` literals are stack-allocated, so there is no per-round allocation: the saved assembly has an entry frame holding both stack arrays and no `x_i64_array_new` or `x_i64_array_push` calls. What remains is a bounds check for every `tokens[...]` and `pos[...]` access, recursive `parse_sum` calls, and C's ability to keep the tokens in a fixed stack array, the position in a scalar and the token count constant. The process ratio is much smaller than the net ratio because C's kernel is only about 1.02 ms net while startup is about 3.3 ms. See [parser_tokens-x.s](../benchmarks/results/asm/parser_tokens-x.s) and [parser_tokens-c.s](../benchmarks/results/asm/parser_tokens-c.s).

The next candidates are constant-length propagation or specialization for stack arrays and callees (so the emitter can drop bounds checks where Core proves lengths), scalar replacement for one-element loop temporaries, and loop unrolling or vectorization where the remaining checks permit. Those changes must preserve checked semantics: every remaining bounds and overflow check stays unless Core analysis proves it redundant. The three native array steps together cut the gaps substantially: 5.7–18.2× faster X kernels than round 13, with `int_accum` still at parity.

## Scope and caveats

- **Not yet measured:** a contiguous `f64` dot product (X0 has no floating-point type yet; `dot_i64` is an `i64` substitute), a Python script with dynamic calls, a real model pipeline, NumPy/PyTorch library time, Python setup/call/conversion overhead, and tuned or unchecked C variants. The C here is clang `-O2` with the same checked semantics, not hand-tuned C. Blood was not compared because no working Blood compiler build and equivalent benchmark setup were established for this run.
- **No supplied library:** none of these workloads calls a supplied library, so library time is zero and the X kernel accounts for the timed work.
- **Layout:** `[i64]` arrays use contiguous unboxed elements whose 40-byte header offsets are shared by the LLVM emitter, runtime `_Static_assert`s and stack-allocated literals; only non-escaping literals are stack-allocated, while escaping literals and `push` growth use heap storage. Other arrays use boxed heap elements; C arrays are contiguous `int64_t` arrays. C's fixed local arrays also let clang eliminate bounds checks, which X's dynamic lengths cannot currently do.
- **Compile speed:** the round 16 self-hosted compiler takes 215.2 s for the three-stage ladder (versus 147.3 s in round 15); compile speed was not optimized, and the larger binary and new whole-program analysis are the main costs.
- **Single machine, single CPU:** Timings come from one pinned logical CPU on one host. Confidence intervals describe this run's variation, not a hardware-independent guarantee.
- **Cold startup:** The cold start is a first invocation without a purged OS file cache. It is not a power-cycle or cold-cache measurement. Under background host load the single observation varied from tens to hundreds of milliseconds across reruns, so treat it as anecdotal.
- **Net times:** Startup subtraction is approximate because startup and kernel are timed in different processes. The process-level medians and ratios are the primary results; net ratios are context.
- **Memory:** Peak working set measures resident pages, not virtual allocation or total allocator churn. X's runtime retains heap values and arrays until process exit; `parser_tokens` peak fell to about 3.9 MB because its per-round `pos` array is now stack-allocated, while `push` growth or escaping literals still allocate on the heap.
- **Reproducibility:** The JSON report records the exact commands, hashes, raw samples, settings, compiler versions, CPU and affinity, and points at the saved assembly. Rerunning on a loaded machine will move timings and intervals; compare configurations on the same machine and under the same affinity.
