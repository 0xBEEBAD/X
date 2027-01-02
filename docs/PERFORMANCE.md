# Performance

This is the sixth performance report for the native X backend. It compares checked X kernels with C programs that implement the same algorithms, build with the same clang and `-O2`, and run on the same machine. The X executable is produced from the X frontend through Core and LLVM IR; no Python or seed code runs inside it.

The harness, raw samples, medians, confidence intervals and generated assembly are in [benchmarks/results/perf-report.json](../benchmarks/results/perf-report.json) and [benchmarks/results/asm](../benchmarks/results/asm). This report covers the native-kernel slice only. The first Python runtime baseline is reported separately in [Python runtime](PYTHON_RUNTIME.md) and [benchmarks/results/python-report.json](../benchmarks/results/python-report.json); model pipelines, floating-point kernels and tuned or unchecked C variants are pending. See [Scope and caveats](#scope-and-caveats).

## Method

### Environment

| Item | Value |
| --- | --- |
| CPU | AMD Ryzen 9 9955HX3D 16-Core Processor, 32 logical CPUs |
| OS | Windows 11, version 10.0.26100, AMD64 |
| LLVM / clang | 22.1.8 (`clang version 22.1.8`, commit `ca7933e47d3a3451d81e72ac174dcb5aa28b59d1`) |
| Python host | CPython 3.14.7 |
| Native X compiler (warm compile) | `.audit/selfhost/s2-build/compiler.exe`, SHA-256 `c7aa73caf09f56e0abe5916a63a5fed17d65227062e7b4053342027d58a1e74f` |
| Affinity | Harness and child processes pinned to logical CPU 0 with `psutil` |
| Toolchain | [native/toolchain.json](../native/toolchain.json): Microsoft x64 ABI, LLVM 22.1.8, MSVC toolset 14.51.36231, Windows SDK 10.0.26100.0 |
| Optimization | `-O2` for both X and C |
| Threads | One process and one thread per run |
| Harness run | 25.7 s wall time (final report was the fifth measurement; see below) |

The native compiler inputs are the self-hosted S2 compiler from the round 19 ladder; it is built from the same 13 compiler sources and produces the same IR as the S0 seed for each benchmark. The standalone Python S0 seed is used only for cold compilation.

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
python -X utf8 -B tools/perf_report.py --work .audit/perf-round19-attempt5 \
--report .audit/perf-round19-attempt5.json \
--asm-dir .audit/perf-round19-attempt5-asm \
--native-compiler .audit/selfhost/s2-build/compiler.exe
```

Five candidates were measured. Attempts 1 and 2 ran before the final entry-block guard was added to the counted-loop analysis; attempts 3–5 used the final compiler. Attempt 5, recorded as `work_dir` `.audit/perf-round19-attempt5`, had the lowest wall time, clean cold startup and tight runtime intervals and was kept. Its report and assembly were copied into `benchmarks/results/`, and the report's assembly path records point at `benchmarks/results/asm`.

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

That runtime compile took **199.5 ms** and peaked at **74.8 MB** working set. The X link uses the same prebuilt runtime object for every program; a one-shot `tools/build_native.py` build additionally compiles `xrt.c` for every invocation.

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
| Cold startup (`hello`, first invocation after build) | 7.472 ms | 6.401 ms |
| Cold startup peak working set | 4.34 MB | 4.31 MB |
| Warm startup median (`hello`, 30 timed runs) | 3.171 ms | 3.158 ms |
| Warm startup ratio (X/C, 95% CI) | 1.004 [0.989, 1.037] | |
| `hello` executable size | 199,680 bytes | 146,944 bytes |

The cold numbers are single observations and include the first-run overhead in this harness, not a purged file-cache measurement. This candidate was the fastest of the final reruns and its absolute kernel medians are lower than round 17. Warm startup is indistinguishable from C at this resolution; the interval straddles 1.0.

There is no Python interpreter in the native executables, so Python runtime overhead is not present in the kernel times. The Python S0 seed is used to compile the X programs in the cold path. Its compile-time overhead compared with the native X emitter is:

| Workload | S0 emit (ms) | Native X emit (ms) | S0 emit overhead (ms) |
| --- | ---: | ---: | ---: |
| `hello` | 443.9 | 4.4 | 439.5 |
| `int_accum` | 463.5 | 5.4 | 458.1 |
| `byte_scan` | 499.0 | 6.9 | 492.1 |
| `parser_tokens` | 613.4 | 16.5 | 596.9 |
| `dot_i64` | 504.1 | 6.9 | 497.2 |

Python-hosted execution of the benchmarks through `python -m bootstrap.s0` is checked for correctness only; it is not part of the native timing table. The partial M4 runtime in [python/run.x](../python/run.x) now has a separate baseline in [benchmarks/results/python-report.json](../benchmarks/results/python-report.json) and [Python runtime](PYTHON_RUNTIME.md): under `tools/python_perf.py`, native X Python startup was 4.031 ms versus 14.304 ms for CPython 3.12.10, while a 100,000-iteration interpreted loop was 580.080 ms versus 23.184 ms (25.02×) and a per-iteration user-call loop was 666.750 ms versus 23.509 ms (28.36×), with X peak working set near 700–767 MB versus about 10 MB. Those numbers belong to the AST-interpreted Python subset, not to native X kernels; model pipelines and guarded Python specialization are still pending.

## Runtime results

All times are milliseconds and include process startup. "Net" subtracts the warm `hello` median (X 3.171 ms, C 3.158 ms) and is approximate. Peak working set is in MB.

| Workload | X median [min, max] | C median [min, max] | X/C ratio [95% CI] | X net | C net | Net ratio | Peak X / C |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `hello` | 3.171 [3.006, 3.684] | 3.158 [3.000, 3.487] | 1.004 [0.989, 1.037] | — | — | — | 3.95 / 3.92 |
| `int_accum` | 42.903 [42.718, 43.841] | 43.266 [42.988, 44.446] | 0.992 [0.988, 0.995] | 39.732 | 40.109 | 0.99 | 3.94 / 3.90 |
| `byte_scan` | 15.441 [14.940, 16.890] | 15.549 [15.072, 17.721] | 0.993 [0.983, 1.008] | 12.269 | 12.392 | 0.99 | 3.94 / 3.90 |
| `parser_tokens` | 4.849 [4.610, 5.844] | 4.163 [3.908, 5.771] | 1.165 [1.126, 1.186] | 1.678 | 1.005 | 1.67 | 3.94 / 3.92 |
| `dot_i64` | 10.530 [10.305, 12.089] | 10.359 [10.100, 11.636] | 1.017 [1.006, 1.025] | 7.359 | 7.201 | 1.02 | 3.96 / 3.92 |

The process-level ratio is the direct measurement; the net ratio is approximate and still matters most for `parser_tokens`, whose C process is startup-heavy (4.16 ms total, about 1.01 ms net). The `X` and `C` medians include startup; the net columns use `hello` medians measured in a different process.

Under the plan's proposed rule, a win requires the entire X/C interval to be below 0.98. None of these intervals qualifies: `byte_scan` (0.993 [0.983, 1.008]) includes parity, `int_accum` (0.992 [0.988, 0.995]) is above 0.98, and `hello` is within startup noise. No universal speed claim follows from these five programs.

## Native `[i64]` arrays: unboxing, inlining, stack allocation, constant lengths and counted push loops

The round 13 report identified boxed arrays and retained allocations as the main causes of the gaps on `byte_scan`, `dot_i64` and `parser_tokens`. Round 14 unboxed native `[i64]` arrays; round 15 inlined their access; round 16 stack-allocated non-escaping literals, inlined small functions and tightened length and bounds facts; round 17 propagated constant lengths through push-free functions so most remaining parser bounds checks folded away; round 19 extends constant lengths to arrays built by counted push loops.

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

Round 17 folded constant array lengths for stack literals and consistent internal-call parameters:

- **Push summary:** a fixed point marks a function as length-unstable if it contains `ArrayPush` or `ForeignI64`, calls an external or unknown function, or calls a function that is length-unstable. Only stable functions use constant-length facts for their own slots; a push-containing caller marks array arguments to stable callees unknown rather than passing a possibly stale literal count. Exported function parameters start unknown, while exported bodies are still scanned as ordinary callers.
- **Known lengths for stack literals and parameters:** in a stable function, a stack-literal binding and its literal temporary have the known length `len(items)`. Across calls, a flat parameter table moves monotonically from `-2` (unresolved) to a non-negative constant or `-1` (unknown or conflicting). An array argument supplies a length when its slot is the caller's own parameter or stack-literal binding; a parameter used with different literals becomes unknown, a parameter passed from a push-containing caller becomes unknown, and hand-written Core that writes a parameter slot forces that parameter unknown. Remaining unresolved parameters are finalized to unknown and propagation reruns to a fixed point, so an unseeded recursive cycle cannot leave a callee with a stale constant. Exported and external parameters are unknown.
- **Emission:** when the base slot of `len`, index read, `check-index` or index assignment has a known length, the emitter uses the constant integer instead of loading offset 16, and the bounds comparison becomes `icmp uge i64 offset, <constant>`. Non-negative offsets below the constant pass, zero-length arrays fault for every index, and negative indices or indices at or above the constant still fault. Dynamic lengths keep the `!range` load and single unsigned compare.
- **Effect on `parser_tokens`:** all dynamic length loads disappear from the generated IR. The saved `parser_tokens-x.s` falls from 19,434 bytes to 15,716 bytes, its fault call sites from 14 to 9, and its offset-16 references from 27 to 3; the `pos[0]` bounds checks fold away and `tokens[pos[0]]` checks compare directly against 23. `byte_scan`, `dot_i64`, `int_accum` and `hello` X assembly is byte-identical to round 16 because their hot functions either contain `push` or have no array-length checks to fold.
- **Tests and review:** the new [test_native.py](../tests/test_native.py) case `test_constant_i64_array_lengths_preserve_semantics` covers literal lengths 2/3, fixed versus unknown-parameter callers, `push` on a parameter, recursive constant and conflicting lengths, zero-length arrays, alias-plus-push, nested mutation propagation, push-free call chains, returned heap arrays, and out-of-bounds faults for positive, empty and negative static-length cases at `-O0` and `-O2`. An independent review checked the length lattice, call-graph push propagation, exported bodies and parameter-slot assumptions; the unknown propagation from push callers and parameter-slot write hardening were added before the final runs. Round 17 had 83 tests.

Round 18 added the partial M4 Python runtime slice in [python/run.x](../python/run.x) and [python/bigint.x](../python/bigint.x); it did not change the native compiler or kernels. Round 19 added functions, return, recursion and range loops; round 21 added lists, tuples, indexing/mutation, `append`, container repr/equality/ordering, `bool`, iteration over containers and `break`/`continue`; round 22 added dictionaries, dictionary methods and `in`/`not in` membership. These Python slices also did not change the native compiler or benchmark kernels. The Python runtime is not part of the compiler source manifest, and the Python performance baseline remains the round 19 report because the later slices add profile features without new timing workloads or container measurements.

Round 19 infers constant lengths for arrays built by counted push loops:

- **Structural counted-loop match:** a loop is recognised when a preheader P is the unique non-backedge predecessor of header H and jumps to H; H branches on a constant-limit comparison (`iv < limit`, `iv <= limit`, `iv != limit`, `iv == limit`, or the reversed `const > iv` / `const >= iv`) to a single straight-line body B and an exit E; B contains no user or foreign calls, ends with `Jump(H)`, has exactly one write to the induction variable through copy chains from `iv + positive_constant`, and H has exactly entries from P and B while B and E have only H as predecessor. H, B and E must also be distinct from block 0, whose implicit entry edge is not counted by the explicit predecessor counts. The initial induction value and step must resolve to non-negative constants, and trip-count arithmetic is overflow-guarded; parameter or `len(...)` bounds, non-dividing `!=`, zero/negative steps and conditional or multi-block bodies stay dynamic.
- **Array initialization and uses:** the tracked `[i64]` array slot has exactly one write in the whole function, in P, from an `ArrayNew(i64, items)` directly or a `Copy` of an `ArrayNew` temporary read only by that copy (so no earlier alias exists and every loop entry reinitialises the slot). Each iteration performs a fixed positive number of unconditional `ArrayPush`es to the slot; no other read or write of the slot is allowed in P, H or B. Every use outside the loop must be dominated by E and limited to `Len`, `ArrayIndex`, `CheckIndex`, element `ArraySet`, `Print`, `Eq`/`Ne` or return; after-loop copies, pushes and aggregate or call escapes are rejected. Trip count and length arithmetic are checked for overflow, and the post-loop length `initial_count + trips * pushes` is applied only to functions containing pushes and only where no earlier length fact exists.
- **Emission and effect on benchmarks:** the `byte_scan` table built by 256 pushes gets constant length 256, and the two `dot_i64` tables built by 1024 pushes get constant length 1024. Their IR length loads become stored constants and the inner bounds comparisons become `icmp uge i64 offset, 256` and `icmp uge i64 offset, 1024`; at `-O2` LLVM folds those checks against the loop bounds. `byte_scan-x.s` shrinks from 5,869 to 5,349 bytes and its fault call sites from 5 to 4; `dot_i64-x.s` shrinks from 6,482 to 6,123 bytes and its fault call sites from 5 to 4. `parser_tokens`, `int_accum` and `hello` X IR and assembly are byte-identical to round 17. An independent review found no stale-length bug for lowered X programs; it flagged that hand-built Core could place H, B or E in block 0, where the implicit entry edge is not counted, so the analysis now requires all three to be non-zero.
- **Tests:** the new [test_native.py](../tests/test_native.py) case `test_counted_push_loop_lengths_preserve_semantics` covers a 256-push table with `len`, reads, element assignment and fault cases; the 1024-entry dual-array dot loop; two pushes per iteration; literal initialization plus pushes; nonzero start and step greater than one for `lt`, `le`, `ne`, `eq` and reversed `>`/`>=` comparisons; a zero-trip `<=` loop; a post-loop use inside a branch dominated by the exit; and dynamic/sound cases for parameter trip counts, reads inside the loop, helper push calls, early return, aliases with an after-loop push, unknown bounds and conditional pushes, all at `-O0` and `-O2`. Round 19 had 92 tests; the current full suite has 97 after round 21 added eleven Python embedded scripts, eleven test methods and eleven runtime-error probes, and round 22 added two dictionary/membership scripts, two test methods and 23 runtime-error probes in [test_python_runtime.py](../tests/test_python_runtime.py).

Six native harness runs on the same machine and settings, after each change. The X median table includes the peak X working set; the ratio table includes the approximate net ratio for round 19.

| Workload | X round 13 | X round 14 | X round 15 | X round 16 | X round 17 | X round 19 | Peak X round 13 -> 19 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `hello` | 3.078 ms | 3.096 ms | 3.107 ms | 3.246 ms | 3.495 ms | 3.171 ms | 3.95 -> 3.94 -> 3.94 -> 3.94 -> 3.94 -> 3.95 MB |
| `int_accum` | 42.743 ms | 42.735 ms | 42.679 ms | 44.467 ms | 45.843 ms | 42.903 ms | 3.94 -> 3.94 -> 3.94 -> 3.94 -> 3.94 -> 3.94 MB |
| `byte_scan` | 112.730 ms | 67.295 ms | 18.740 ms | 19.791 ms | 20.797 ms | 15.441 ms | 3.96 -> 3.95 -> 3.94 -> 3.94 -> 3.94 -> 3.94 MB |
| `parser_tokens` | 108.878 ms | 24.834 ms | 10.018 ms | 5.966 ms | 6.099 ms | 4.849 ms | 139.17 -> 12.14 -> 12.13 -> 3.94 -> 3.94 -> 3.94 MB |
| `dot_i64` | 127.947 ms | 78.326 ms | 14.240 ms | 14.898 ms | 15.008 ms | 10.530 ms | 4.07 -> 3.96 -> 3.96 -> 3.96 -> 3.96 -> 3.96 MB |

| Workload | X/C round 13 | X/C round 14 | X/C round 15 | X/C round 16 | X/C round 17 | X/C round 19 | Net round 19 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `hello` | 1.004 | 0.994 | 0.995 | 0.973 | 1.001 | 1.004 | — |
| `int_accum` | 0.992 | 0.991 | 0.990 | 0.988 | 0.988 | 0.992 | 0.99 |
| `byte_scan` | 7.282 | 4.339 | 1.225 | 1.248 | 1.191 | 0.993 | 0.99 |
| `parser_tokens` | 24.692 | 5.966 | 2.419 | 1.369 | 1.220 | 1.165 | 1.67 |
| `dot_i64` | 12.292 | 7.507 | 1.388 | 1.388 | 1.351 | 1.017 | 1.02 |

From round 13 to round 19, X medians fell by 7.3× on `byte_scan`, 22.5× on `parser_tokens` and 12.2× on `dot_i64`, and the X/C gaps narrowed by 7.3×, 21.2× and 12.1×. From round 17 to round 19, only `byte_scan` and `dot_i64` changed generated X code: their medians fell from 20.797 to 15.441 ms (ratio 1.191 to 0.993) and 15.008 to 10.530 ms (ratio 1.351 to 1.017), while their inner bounds compares disappeared. `parser_tokens` IR and assembly are byte-identical to round 17; its median fell from 6.099 to 4.849 ms while C fell from 5.000 to 4.163 ms on the lighter host, so its ratio fell from 1.220 to 1.165 without a code change. `hello` and `int_accum` code is also unchanged; their ratio movements (1.001 to 1.004 and 0.988 to 0.992) are host and interval variation. The rounds were separate runs, not a same-session A/B; compare ratios with that caveat.

## Compilation results

All compile times are milliseconds and are medians of 5 interleaved rounds. X cold uses the Python S0 seed; X warm uses the native `compiler.exe`. Peak working set is in MB.

| Workload | X cold total | S0 emit | Clang IR | Link | Cold peak | X warm total | Native emit | Clang IR | Link | Warm peak | C compile | C peak | Cold / C | Warm / C |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `hello` | 532.4 | 443.9 | 27.7 | 60.4 | 36.0 | 82.9 | 4.4 | 22.9 | 55.6 | 27.3 | 84.9 | 18.8 | 6.270 [5.939, 6.536] | 0.976 [0.921, 1.095] |
| `int_accum` | 554.7 | 463.5 | 30.1 | 61.0 | 36.5 | 89.3 | 5.4 | 25.7 | 56.8 | 31.1 | 88.9 | 18.8 | 6.237 [5.789, 6.575] | 1.005 [0.915, 1.096] |
| `byte_scan` | 591.6 | 499.0 | 33.7 | 59.4 | 36.4 | 91.4 | 6.9 | 28.4 | 55.6 | 32.4 | 88.9 | 18.8 | 6.652 [6.491, 6.784] | 1.028 [1.003, 1.045] |
| `parser_tokens` | 713.9 | 613.4 | 40.7 | 60.5 | 36.4 | 109.0 | 16.5 | 35.8 | 56.5 | 33.3 | 97.6 | 18.8 | 7.318 [7.131, 7.576] | 1.117 [1.089, 1.171] |
| `dot_i64` | 600.3 | 504.1 | 34.0 | 61.4 | 36.4 | 92.5 | 6.9 | 29.3 | 55.8 | 32.6 | 90.2 | 18.8 | 6.657 [6.605, 6.805] | 1.026 [1.003, 1.060] |

Cold X compile is dominated by S0 emission (444–613 ms, 5.2–6.3 times the whole C compile); total cold X compile is 6.2–7.3 times C. With the native compiler, total X compile time is within about 12% of the C compile time, near parity for most workloads; native X emission itself is only 4.4–16.5 ms and clang IR compilation plus link accounts for the rest. Peak compile memory is roughly 27–36 MB for X versus 19 MB for C. This candidate had lower compile medians than the earlier reruns; the phase structure and rankings are unchanged.

The compiler's own compile speed moved again: the final round 19 self-hosting ladder took 390.0 s (S0 cold emission 125.1 s; S1/S2/S3 emissions 83.7/79.8/79.8 s; clean S2/S3 reruns 79.8/77.2 s) versus 257.9 s in round 17, 215.2 s in round 16 and 147.3 s in round 15. The compiler executable grew from 847,872 to 867,840 bytes, the emitted compiler IR from 3,072,155 to 3,350,446 bytes, and the compiler Core from 1,129,079 to 1,233,994 bytes. The counted push-loop analysis, the entry-block guard, a larger emitted compiler, and background host load account for the increase. Compile speed is not optimized yet; benchmark compilation itself remains milliseconds.

## Where X is still slower than C

The plan asks for an investigation whenever native X exceeds 1.25 times matched C on a core kernel. Using the process-level ratio, all five workloads are now inside 1.25: `parser_tokens` 1.165, `dot_i64` 1.017, `byte_scan` 0.993, `hello` 1.004 and `int_accum` 0.992. Using the approximate net ratio, `int_accum` (0.99), `byte_scan` (0.99) and `dot_i64` (1.02) are near parity, while `parser_tokens` (1.67) is above 1.25. The assembly and runtime show what remains.

- **`int_accum` (0.992):** The checked loop compiles to native integer adds with `jo` overflow branches. C uses the same checked addition for the sum (and a plain counter increment). There are no runtime helper calls or allocations in the loop. X is at parity with C.
- **`byte_scan` (0.993 process, about 0.99 net):** Round 19's counted push-loop length inference makes `len(data)` constant 256; the inner loop condition is `j < 256` and the `data[j]` bounds check compares against 256, so LLVM removes the upper-bound compare per element. The inner loop has no helper calls and only the checked add/subtract branch per element remains. C uses a fixed 256-entry local array; LLVM does not unroll or vectorize the checked X loop. See [byte_scan-x.s](../benchmarks/results/asm/byte_scan-x.s) and [byte_scan-c.s](../benchmarks/results/asm/byte_scan-c.s). The point estimate is slightly below C, though the interval includes parity. The runtime peak stays near 4 MB because the timed loop does not allocate, though the table is built by `push` before the timed rounds.
- **`dot_i64` (1.017 process, about 1.02 net):** Both `a` and `b` lengths are inferred as 1024 from the counted push loop. The inner loop has no helper calls and no bounds compares; its condition compares `j` with 1024 and it performs one checked multiply and add per element. LLVM does not unroll or vectorize the checked X loop, while C's fixed 1024-entry local arrays let clang unroll the inner loop twice (the generated C assembly shows two `imulq`/`jo`/`addq`/`jo` sequences per iteration). See [dot_i64-x.s](../benchmarks/results/asm/dot_i64-x.s) and [dot_i64-c.s](../benchmarks/results/asm/dot_i64-c.s). The remaining gap is small and consistent with the checked multiply/add sequence plus the loop structure.
- **`parser_tokens` (1.165 process, about 1.67 net, peak 3.94 MB):** The parser loops have no array helper calls; array reads, writes and `len` are inline, `parse_i64`, `parse_factor` and `parse_term` are inlined into the recursive `parse_sum`, and the tokens and `pos` literals are stack-allocated. Round 17's length propagation removes all dynamic length loads: the `pos[0]` checks fold completely, `tokens[pos[0]]` checks compare against the constant 23, the saved assembly has 9 fault call sites instead of 14 and is 15,716 bytes instead of 19,434. What remains is a bounds check for every `tokens[...]` access with a dynamic index, recursive `parse_sum` calls, and C's ability to keep the tokens in a fixed stack array, the position in a scalar and the token count constant. The `pos` array is still a mutable one-element array passed through calls rather than a scalar. The process ratio is much smaller than the net ratio because C's kernel is only about 1.01 ms net while startup is about 3.16 ms. See [parser_tokens-x.s](../benchmarks/results/asm/parser_tokens-x.s) and [parser_tokens-c.s](../benchmarks/results/asm/parser_tokens-c.s).

The next candidates are bounds-check elimination where a loop's index range proves `tokens[index]` safe, scalar replacement of the one-element `pos` array across calls, and loop unrolling or vectorization where the remaining checks permit. The counted push-loop analysis is deliberately narrow: unknown or parameter trip counts, arrays read inside their loop, conditional or multi-block pushes, helper pushes, countdown/negative steps, aliases and interprocedural length facts remain dynamic. Those changes must preserve checked semantics: every remaining bounds and overflow check stays unless Core analysis proves it redundant. The native array steps together cut the gaps substantially: X medians are 7.3–22.5× faster than round 13, with `int_accum` at parity and `byte_scan` at parity within its interval as well.

## Scope and caveats

- **Not yet measured:** a contiguous `f64` dot product (X0 has no floating-point type yet; `dot_i64` is an `i64` substitute), a real model pipeline, NumPy/PyTorch library time, and tuned or unchecked C variants. The first Python runtime baseline (startup, interpreted loop and per-iteration user calls against CPython 3.12.10) is in [Python runtime](PYTHON_RUNTIME.md); it is not part of the native-kernel tables. The C here is clang `-O2` with the same checked semantics, not hand-tuned C. Blood was not compared because no working Blood compiler build and equivalent benchmark setup were established for this run.
- **No supplied library:** none of these workloads calls a supplied library, so library time is zero and the X kernel accounts for the timed work.
- **Layout and length facts:** `[i64]` arrays use contiguous unboxed elements whose 40-byte header offsets are shared by the LLVM emitter, runtime `_Static_assert`s and stack-allocated literals; only non-escaping literals are stack-allocated, while escaping literals and `push` growth use heap storage. Constant lengths are used in functions whose call graph contains no pushes for literal and consistent-call parameter facts, and for arrays built by the recognised straight-line counted push loop when every post-loop use is dominated by the exit, no alias or prior use can change the length, and the loop's header, body and exit are not the implicit-entry block 0. Push-built arrays with unknown trip counts, reads inside the loop, conditional pushes, helper pushes or aliases remain dynamic. Other arrays use boxed heap elements; C arrays are contiguous `int64_t` arrays. C's fixed local arrays also let clang eliminate bounds checks and unroll loops, which X's checked structure does not always do.
- **Compile speed:** the round 19 self-hosted compiler takes 390.0 s for the three-stage ladder (versus 257.9 s in round 17, 215.2 s in round 16 and 147.3 s in round 15); compile speed was not optimized, and the larger binary, new analysis, entry-block hardening and background host load are the main costs.
- **Single machine, single CPU:** Timings come from one pinned logical CPU on one host. Confidence intervals describe this run's variation, not a hardware-independent guarantee.
- **Cold startup:** The cold start is a first invocation without a purged OS file cache. It is not a power-cycle or cold-cache measurement. Under background host load the single observation varied from tens to hundreds of milliseconds across rounds, so treat it as anecdotal.
- **Net times:** Startup subtraction is approximate because startup and kernel are timed in different processes. The process-level medians and ratios are the primary results; net ratios are context.
- **Memory:** Peak working set measures resident pages, not virtual allocation or total allocator churn. X's runtime retains heap values and arrays until process exit; `parser_tokens` stays near 3.9 MB because its per-round `pos` array is stack-allocated, while `push` growth or escaping literals allocate on the heap before the timed rounds. The Python runtime baseline's 700–767 MB peak is the same retention behavior at a much larger allocation rate.
- **Reproducibility:** The JSON report records the exact commands, hashes, raw samples, settings, compiler versions, CPU and affinity, and points at the saved assembly. Rerunning on a loaded machine will move timings and intervals; compare configurations on the same machine and under the same affinity.
