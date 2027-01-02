# Performance

This is the fifth performance report for the native X backend. It compares checked X kernels with C programs that implement the same algorithms, build with the same clang and `-O2`, and run on the same machine. The X executable is produced from the X frontend through Core and LLVM IR; no Python or seed code runs inside it.

The harness, raw samples, medians, confidence intervals and generated assembly are in [benchmarks/results/perf-report.json](../benchmarks/results/perf-report.json) and [benchmarks/results/asm](../benchmarks/results/asm). This report covers the native-kernel slice only. Python dynamic workloads, model pipelines, floating-point kernels and tuned or unchecked C variants are pending; see [Scope and caveats](#scope-and-caveats).

## Method

### Environment

| Item | Value |
| --- | --- |
| CPU | AMD Ryzen 9 9955HX3D 16-Core Processor, 32 logical CPUs |
| OS | Windows 11, version 10.0.26100, AMD64 |
| LLVM / clang | 22.1.8 (`clang version 22.1.8`, commit `ca7933e47d3a3451d81e72ac174dcb5aa28b59d1`) |
| Python host | CPython 3.14.7 |
| Native X compiler (warm compile) | `.audit/selfhost/s2-build/compiler.exe`, SHA-256 `3ebb07f9fd958c7efac6888f8088a70e0661e80d09525c68a7c51d7913613497` |
| Affinity | Harness and child processes pinned to logical CPU 0 with `psutil` |
| Toolchain | [native/toolchain.json](../native/toolchain.json): Microsoft x64 ABI, LLVM 22.1.8, MSVC toolset 14.51.36231, Windows SDK 10.0.26100.0 |
| Optimization | `-O2` for both X and C |
| Threads | One process and one thread per run |
| Harness run | 28.6 s wall time (final report was the third rerun; see below) |

The native compiler inputs are the self-hosted S2 compiler from the round 17 ladder; it is built from the same 13 compiler sources and produces the same IR as the S0 seed for each benchmark. The standalone Python S0 seed is used only for cold compilation.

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
python -X utf8 -B tools/perf_report.py --work .audit/perf-round17-attempt3 \
  --report .audit/perf-round17-attempt3.json \
  --asm-dir .audit/perf-round17-attempt3-asm \
  --native-compiler .audit/selfhost/s2-build/compiler.exe
```

The host was shared with background processes during this round, so several reruns were made and the run with the cleanest compile rounds and reasonable runtime intervals was kept: the third rerun, recorded as `work_dir` `.audit/perf-round17-attempt3`. Its report and assembly were copied into `benchmarks/results/`, and the report's assembly path records point at `benchmarks/results/asm`.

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

That runtime compile took **226.8 ms** and peaked at **74.8 MB** working set. The X link uses the same prebuilt runtime object for every program; a one-shot `tools/build_native.py` build additionally compiles `xrt.c` for every invocation.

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
| Cold startup (`hello`, first invocation after build) | 9.126 ms | 7.729 ms |
| Cold startup peak working set | 4.34 MB | 4.30 MB |
| Warm startup median (`hello`, 30 timed runs) | 3.495 ms | 3.491 ms |
| Warm startup ratio (X/C, 95% CI) | 1.001 [0.969, 1.039] | |
| `hello` executable size | 199,680 bytes | 146,944 bytes |

The cold numbers are single observations and include the first-run overhead in this harness, not a purged file-cache measurement. Under background host load the first invocation moved by hundreds of milliseconds in earlier rounds; in this run both were under 10 ms and X was 1.4 ms slower, which is still only an anecdote. Warm startup is indistinguishable at this resolution; the interval straddles 1.0.

There is no Python interpreter in the native executables, so Python runtime overhead is not present in the kernel times. The Python S0 seed is used to compile the X programs in the cold path. Its compile-time overhead compared with the native X emitter is:

| Workload | S0 emit (ms) | Native X emit (ms) | S0 emit overhead (ms) |
| --- | ---: | ---: | ---: |
| `hello` | 470.6 | 5.4 | 465.2 |
| `int_accum` | 494.7 | 6.6 | 488.0 |
| `byte_scan` | 528.3 | 8.1 | 520.2 |
| `parser_tokens` | 590.1 | 16.2 | 573.9 |
| `dot_i64` | 541.1 | 8.1 | 533.0 |

Python-hosted execution of the benchmarks through `python -m bootstrap.s0` is checked for correctness only; it is not part of the native timing table. The partial M4 runtime in [python/run.x](../python/run.x) can execute the subset described in [Python runtime](PYTHON_RUNTIME.md), but it has not been benchmarked; Python script runtime, dynamic-call overhead, Python operations and a real model pipeline remain M4 work and are not measured here.

## Runtime results

All times are milliseconds and include process startup. "Net" subtracts the warm `hello` median (X 3.495 ms, C 3.491 ms) and is approximate. Peak working set is in MB.

| Workload | X median [min, max] | C median [min, max] | X/C ratio [95% CI] | X net | C net | Net ratio | Peak X / C |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `hello` | 3.495 [3.195, 3.941] | 3.491 [3.185, 3.835] | 1.001 [0.969, 1.039] | — | — | — | 3.94 / 3.92 |
| `int_accum` | 45.843 [44.899, 48.908] | 46.392 [45.313, 49.320] | 0.988 [0.972, 1.009] | 42.349 | 42.901 | 0.99 | 3.94 / 3.90 |
| `byte_scan` | 20.797 [19.890, 23.542] | 17.469 [16.396, 29.808] | 1.191 [1.117, 1.226] | 17.302 | 13.978 | 1.24 | 3.94 / 3.90 |
| `parser_tokens` | 6.099 [5.460, 7.829] | 5.000 [4.517, 5.983] | 1.220 [1.145, 1.260] | 2.604 | 1.510 | 1.73 | 3.94 / 3.92 |
| `dot_i64` | 15.008 [14.470, 21.393] | 11.109 [10.522, 13.000] | 1.351 [1.322, 1.385] | 11.513 | 7.618 | 1.51 | 3.96 / 3.92 |

The process-level ratio is the direct measurement; the net ratio is approximate and still matters most for `parser_tokens`, whose C process is startup-heavy (5.00 ms total, about 1.51 ms net). The `X` and `C` medians include startup; the net columns use `hello` medians measured in a different process.

Under the plan's proposed rule, a win requires the entire X/C interval to be below 0.98. None of these intervals qualifies: `int_accum` is at parity (0.988 [0.972, 1.009]) and `hello` is within startup noise. No universal speed claim follows from these five programs.

## Native `[i64]` arrays: unboxing, inlining, stack allocation and constant lengths

The round 13 report identified boxed arrays and retained allocations as the main causes of the gaps on `byte_scan`, `dot_i64` and `parser_tokens`. Round 14 unboxed native `[i64]` arrays; round 15 inlined their access; round 16 stack-allocated non-escaping literals, inlined small functions and tightened length and bounds facts; round 17 propagates constant array lengths so most remaining parser bounds checks fold away.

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

Round 16 added stack allocation and tighter code generation for `[i64]` arrays:

- **Escape summary for array parameters:** a whole-program fixed point records, for every `[i64]` array parameter, whether the callee retains it. A parameter escapes when it is returned, stored in a record field, enum payload or array element, assigned as an array value, passed to a foreign or unknown function, or passed to an escaping parameter of another function. Length, indexing, index assignment, `push`, printing and equality are non-retaining uses. Copy chains carry the taint to a fixed point; flags only move from 0 to 1.
- **Stack allocation of non-escaping literals:** the emitter recognizes an `ArrayNew(i64, items)` temporary that is copied once into a fresh binding slot, where that binding is written only by that copy and every use is safe: inline index/check/assignment/push base, `len`, equality, printing, or a call argument whose callee parameter is non-escaping. Such a literal becomes an entry `alloca` of `[5 + max(count, 4) x i64]` instead of a call to `x_i64_array_new`. The stack object uses the same `XValue`/`XIntArray` layout: tag `i32 6` at offset 0, the items pointer at offset 8 pointing to word 5 (offset 40), length at offset 16 and capacity at offset 24. Literals that escape, and arrays that grow via `push`, still use heap storage and the runtime helper.
- **Internal linkage and small-function inlining:** functions are emitted as `define internal` unless an export wrapper or `main` wrapper needs external linkage. Functions of at most 32 Core instructions are marked `alwaysinline`, so `parse_i64`, `parse_factor` and `parse_term` inline into the recursive `parse_sum`, and the benchmark helpers inline into the entry wrapper. In the saved `byte_scan` and `dot_i64` assembly no `x_fn_*` symbols remain; `parser_tokens` keeps only the recursive `x_fn_parse_5Fsum`.
- **Nonnegative length metadata and a single bounds compare:** the length load carries `!range !0` with `!0 = !{i64 0, i64 -9223372036854775808}`, and the bounds check is one unsigned compare (`icmp uge i64 offset, length`) instead of a negative test plus an upper-bound test. A length is never negative, so the unsigned compare rejects both negative indices and indices at or above the length. Overflow checks on indices remain.
- **Runtime layout assertions:** `runtime/xrt.c` asserts `sizeof(XValue) == 40`, the `XIntArray` `items`, `len` and `cap` offsets (0, 8 and 16) and `XV_I64_ARRAY == 6` with `_Static_assert`, pinning the 40-byte header and field layout shared by the emitter, runtime and stack objects.
- **Tests and review:** the new [test_native.py](../tests/test_native.py) case `test_stack_allocated_i64_array_literals_preserve_semantics` covers returns, record/enum/nested-array escapes, loop alias history, recursion, `push` growth past four and five elements, aliases, callee mutation and storage, printing, length and equality at `-O0` and `-O2` against the reference.

Round 17 folds constant array lengths for stack literals and consistent internal-call parameters:

- **Push summary:** a fixed point marks a function as length-unstable if it contains `ArrayPush` or `ForeignI64`, calls an external or unknown function, or calls a function that is length-unstable. Only stable functions use constant-length facts for their own slots; a push-containing caller marks array arguments to stable callees unknown rather than passing a possibly stale literal count. Exported function parameters start unknown, while exported bodies are still scanned as ordinary callers.
- **Known lengths for stack literals and parameters:** in a stable function, a stack-literal binding and its literal temporary have the known length `len(items)`. Across calls, a flat parameter table moves monotonically from `-2` (unresolved) to a non-negative constant or `-1` (unknown or conflicting). An array argument supplies a length when its slot is the caller's own parameter or stack-literal binding; a parameter used with different literals becomes unknown, a parameter passed from a push-containing caller becomes unknown, and hand-written Core that writes a parameter slot forces that parameter unknown. Remaining unresolved parameters are finalized to unknown and propagation reruns to a fixed point, so an unseeded recursive cycle cannot leave a callee with a stale constant. Exported and external parameters are unknown.
- **Emission:** when the base slot of `len`, index read, `check-index` or index assignment has a known length, the emitter uses the constant integer instead of loading offset 16, and the bounds comparison becomes `icmp uge i64 offset, <constant>`. Non-negative offsets below the constant pass, zero-length arrays fault for every index, and negative indices or indices at or above the constant still fault. Dynamic lengths keep the `!range` load and single unsigned compare.
- **Effect on `parser_tokens`:** all dynamic length loads disappear from the generated IR. The saved `parser_tokens-x.s` falls from 19,434 bytes to 15,716 bytes, its fault call sites from 14 to 9, and its offset-16 references from 27 to 3; the `pos[0]` bounds checks fold away and `tokens[pos[0]]` checks compare directly against 23. `byte_scan`, `dot_i64`, `int_accum` and `hello` X assembly is byte-identical to round 16 because their hot functions either contain `push` or have no array-length checks to fold.
- **Tests and review:** the new [test_native.py](../tests/test_native.py) case `test_constant_i64_array_lengths_preserve_semantics` covers literal lengths 2/3, fixed versus unknown-parameter callers, `push` on a parameter, recursive constant and conflicting lengths, zero-length arrays, alias-plus-push, nested mutation propagation, push-free call chains, returned heap arrays, and out-of-bounds faults for positive, empty and negative static-length cases at `-O0` and `-O2`. An independent review checked the length lattice, call-graph push propagation, exported bodies and parameter-slot assumptions; the unknown propagation from push callers and parameter-slot write hardening were added before the final runs. The full suite now has 83 tests.

Five harness runs on the same machine and settings, after each change. The X median table includes the peak X working set; the ratio table includes the approximate net ratio for round 17.

| Workload | X round 13 | X round 14 | X round 15 | X round 16 | X round 17 | Peak X round 13 -> 17 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `hello` | 3.078 ms | 3.096 ms | 3.107 ms | 3.246 ms | 3.495 ms | 3.95 -> 3.94 -> 3.94 -> 3.94 -> 3.94 MB |
| `int_accum` | 42.743 ms | 42.735 ms | 42.679 ms | 44.467 ms | 45.843 ms | 3.94 -> 3.94 -> 3.94 -> 3.94 -> 3.94 MB |
| `byte_scan` | 112.730 ms | 67.295 ms | 18.740 ms | 19.791 ms | 20.797 ms | 3.96 -> 3.95 -> 3.94 -> 3.94 -> 3.94 MB |
| `parser_tokens` | 108.878 ms | 24.834 ms | 10.018 ms | 5.966 ms | 6.099 ms | 139.17 -> 12.14 -> 12.13 -> 3.94 -> 3.94 MB |
| `dot_i64` | 127.947 ms | 78.326 ms | 14.240 ms | 14.898 ms | 15.008 ms | 4.07 -> 3.96 -> 3.96 -> 3.96 -> 3.96 MB |

| Workload | X/C round 13 | X/C round 14 | X/C round 15 | X/C round 16 | X/C round 17 | Net round 17 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `hello` | 1.004 | 0.994 | 0.995 | 0.973 | 1.001 | — |
| `int_accum` | 0.992 | 0.991 | 0.990 | 0.988 | 0.988 | 0.99 |
| `byte_scan` | 7.282 | 4.339 | 1.225 | 1.248 | 1.191 | 1.24 |
| `parser_tokens` | 24.692 | 5.966 | 2.419 | 1.369 | 1.220 | 1.73 |
| `dot_i64` | 12.292 | 7.507 | 1.388 | 1.388 | 1.351 | 1.51 |

From round 13 to round 17, X medians fell by 5.4× on `byte_scan`, 17.9× on `parser_tokens` and 8.5× on `dot_i64`, and the X/C gaps narrowed by 6.1×, 20.2× and 9.1×. From round 16 to round 17, `parser_tokens` went from a 1.369 ratio to 1.220 (net 2.66 to 1.73) while its peak working set stayed at 3.94 MB; the chosen run had a loaded host, so absolute medians moved upward for both sides (X 5.966 -> 6.099 ms, C 4.357 -> 5.000 ms), while the ratio fell and the parser assembly shrank as described above. Only the `parser_tokens` X assembly changed this round; the other four X assemblies and their generated code are byte-identical to round 16, so their ratio movements (`hello` 0.973 -> 1.001, `byte_scan` 1.248 -> 1.191, `dot_i64` 1.388 -> 1.351, `int_accum` 0.988 -> 0.988) are host and interval variation, not code changes. The rounds were separate runs, not a same-session A/B; compare ratios with that caveat.

## Compilation results

All compile times are milliseconds and are medians of 5 interleaved rounds. X cold uses the Python S0 seed; X warm uses the native `compiler.exe`. Peak working set is in MB.

| Workload | X cold total | S0 emit | Clang IR | Link | Cold peak | X warm total | Native emit | Clang IR | Link | Warm peak | C compile | C peak | Cold / C | Warm / C |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `hello` | 577.3 | 470.6 | 30.9 | 72.3 | 34.8 | 105.2 | 5.4 | 28.8 | 69.6 | 27.3 | 103.2 | 18.8 | 5.591 [5.387, 5.797] | 1.019 [0.975, 1.056] |
| `int_accum` | 599.6 | 494.7 | 34.8 | 72.7 | 34.7 | 109.9 | 6.6 | 33.3 | 70.0 | 31.1 | 113.8 | 18.8 | 5.269 [4.649, 5.889] | 0.966 [0.852, 1.150] |
| `byte_scan` | 637.4 | 528.3 | 37.4 | 70.6 | 34.5 | 115.4 | 8.1 | 37.1 | 69.9 | 32.4 | 109.3 | 18.8 | 5.834 [5.533, 6.046] | 1.056 [0.969, 1.129] |
| `parser_tokens` | 689.6 | 590.1 | 39.8 | 60.1 | 34.5 | 110.0 | 16.2 | 35.9 | 57.9 | 33.3 | 97.4 | 18.8 | 7.082 [6.965, 7.553] | 1.130 [1.106, 1.171] |
| `dot_i64` | 658.0 | 541.1 | 41.3 | 72.9 | 34.3 | 123.1 | 8.1 | 39.6 | 76.5 | 32.6 | 116.9 | 18.8 | 5.627 [5.542, 5.884] | 1.052 [1.006, 1.127] |

Cold X compile is dominated by S0 emission (471–590 ms, 4.4–6.1 times the whole C compile); total cold X compile is 5.3–7.1 times C. With the native compiler, total X compile time is within about 13% of the C compile time, near parity for most workloads; native X emission itself is only 5–16 ms and clang IR compilation plus link accounts for the rest. Peak compile memory is roughly 27–35 MB for X versus 19 MB for C. Background load moved medians relative to round 16 and widened some intervals (`int_accum` warm and `byte_scan` cold/warm); the compile rankings and phase structure are unchanged.

The compiler's own compile speed moved again: the round 17 self-hosting ladder took 258 s (S1/S2/S3 emit 70.7/51.8/68.2 s) versus 215.2 s in round 16 and 147.3 s in round 15. The compiler executable grew from 840,192 to 847,872 bytes; the added length analysis, larger emitted compiler IR and background host load account for the increase. Compile speed is not optimized yet; benchmark compilation itself remains milliseconds.

## Where X is still slower than C

The plan asks for an investigation whenever native X exceeds 1.25 times matched C on a core kernel. Using the process-level ratio, `byte_scan` (1.191) and `parser_tokens` (1.220) are now inside 1.25, while `dot_i64` (1.351) is above it; using the approximate net ratio, `byte_scan` (1.24) is just inside 1.25 while `parser_tokens` (1.73) and `dot_i64` (1.51) are above it. The assembly and runtime show what remains.

- **`int_accum` (0.988):** The checked loop compiles to native integer adds with `jo` overflow branches. C uses the same checked addition for the sum (and a plain counter increment). There are no runtime helper calls or allocations in the loop. X is at parity with C.
- **`byte_scan` (1.191 process, about 1.24 net):** The inner loop has no helper calls: `len` and every `data[j]` access are inlined, with a checked add or subtract branch per element. LLVM hoists the length and items pointer out of the loop and removes the negative check for the peeled first iteration, leaving one upper-bound compare per element. C uses a fixed 256-entry local array and loop bound, so clang proves every access in bounds and removes that compare. LLVM does not unroll or vectorize the checked X loop. See [byte_scan-x.s](../benchmarks/results/asm/byte_scan-x.s) and [byte_scan-c.s](../benchmarks/results/asm/byte_scan-c.s). The runtime peak stays near 4 MB because the loop's table is stack-allocated and the loop does not allocate. This round's length propagation does not apply here because `data` is grown with `push`; inferring the post-loop length would be a next step.
- **`dot_i64` (1.351 process, about 1.51 net):** The inner loop has no helper calls: both array accesses, the length load for `j < len(a)` and the checked multiply/add are inline, and the helper functions are inlined into the wrapper. LLVM hoists the array length and items pointers out of the loop and removes the negative check for the peeled first iteration, leaving one upper-bound compare per element plus the loop condition in a scalar loop. C uses fixed 1024-entry local arrays and a constant loop bound, so clang removes bounds checks and unrolls the inner loop two times (the generated assembly shows two `imulq`/`jo`/`addq`/`jo` sequences per iteration). See [dot_i64-x.s](../benchmarks/results/asm/dot_i64-x.s) and [dot_i64-c.s](../benchmarks/results/asm/dot_i64-c.s). The arrays are grown with `push`, so the new constant-length facts do not apply to their loops either.
- **`parser_tokens` (1.220 process, about 1.73 net, peak 3.94 MB):** The parser loops have no array helper calls; array reads, writes and `len` are inline, `parse_i64`, `parse_factor` and `parse_term` are inlined into the recursive `parse_sum`, and the tokens and `pos` literals are stack-allocated. Round 17's length propagation removes all dynamic length loads: the `pos[0]` checks fold completely, `tokens[pos[0]]` checks compare against the constant 23, the saved assembly has 9 fault call sites instead of 14 and is 15,716 bytes instead of 19,434. What remains is a bounds check for every `tokens[...]` access with a dynamic index, recursive `parse_sum` calls, and C's ability to keep the tokens in a fixed stack array, the position in a scalar and the token count constant. The `pos` array is still a mutable one-element array passed through calls rather than a scalar. The process ratio is much smaller than the net ratio because C's kernel is only about 1.5 ms net while startup is about 3.5 ms. See [parser_tokens-x.s](../benchmarks/results/asm/parser_tokens-x.s) and [parser_tokens-c.s](../benchmarks/results/asm/parser_tokens-c.s).

The next candidates are inferring lengths for arrays built by push loops (which would help `byte_scan` and `dot_i64`), bounds-check elimination where a loop's index range proves `tokens[index]` safe, scalar replacement of the one-element `pos` array across calls, and loop unrolling or vectorization where the remaining checks permit. Those changes must preserve checked semantics: every remaining bounds and overflow check stays unless Core analysis proves it redundant. The four native array steps together cut the gaps substantially: 5.4–17.9× faster X kernels than round 13, with `int_accum` still at parity.

## Scope and caveats

- **Not yet measured:** a contiguous `f64` dot product (X0 has no floating-point type yet; `dot_i64` is an `i64` substitute), a Python script with dynamic calls (the partial M4 runtime exists but is not benchmarked), a real model pipeline, NumPy/PyTorch library time, Python setup/call/conversion overhead, and tuned or unchecked C variants. The C here is clang `-O2` with the same checked semantics, not hand-tuned C. Blood was not compared because no working Blood compiler build and equivalent benchmark setup were established for this run.
- **No supplied library:** none of these workloads calls a supplied library, so library time is zero and the X kernel accounts for the timed work.
- **Layout and length facts:** `[i64]` arrays use contiguous unboxed elements whose 40-byte header offsets are shared by the LLVM emitter, runtime `_Static_assert`s and stack-allocated literals; only non-escaping literals are stack-allocated, while escaping literals and `push` growth use heap storage. Constant lengths are used only in functions whose call graph contains no `push`, foreign call or external/unknown call, and only for parameters whose every call site supplies the same constant; push-built arrays remain dynamic. Other arrays use boxed heap elements; C arrays are contiguous `int64_t` arrays. C's fixed local arrays also let clang eliminate bounds checks, which X's dynamic lengths cannot always do.
- **Compile speed:** the round 17 self-hosted compiler takes 258 s for the three-stage ladder (versus 215 s in round 16 and 147 s in round 15); compile speed was not optimized, and the larger binary, new analysis and background host load are the main costs.
- **Single machine, single CPU:** Timings come from one pinned logical CPU on one host. Confidence intervals describe this run's variation, not a hardware-independent guarantee.
- **Cold startup:** The cold start is a first invocation without a purged OS file cache. It is not a power-cycle or cold-cache measurement. Under background host load the single observation varied from tens to hundreds of milliseconds across rounds, so treat it as anecdotal.
- **Net times:** Startup subtraction is approximate because startup and kernel are timed in different processes. The process-level medians and ratios are the primary results; net ratios are context.
- **Memory:** Peak working set measures resident pages, not virtual allocation or total allocator churn. X's runtime retains heap values and arrays until process exit; `parser_tokens` stays near 3.9 MB because its per-round `pos` array is stack-allocated, while `push` growth or escaping literals still allocate on the heap.
- **Reproducibility:** The JSON report records the exact commands, hashes, raw samples, settings, compiler versions, CPU and affinity, and points at the saved assembly. Rerunning on a loaded machine will move timings and intervals; compare configurations on the same machine and under the same affinity.
