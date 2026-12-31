# X development plan

**Final revised plan, revision 3. Implementation has started with the bootstrap slice described in the [README](README.md); there is no complete compiler or release yet.** This plan and the linked [architecture](docs/ARCHITECTURE.md) are ready for approval. Approval does not itself start a build, install a toolchain or publish a release.

X is a language framework with its own readable systems language, a shared executable intermediate representation and interchangeable backends. X also includes its **own Python-compatible implementation, written in X**. Original Python programs and libraries run on that runtime; CPython is not embedded, started, imported or used as a fallback. An independently installed CPython is only a test oracle. The compiler's cold-bootstrap seed has a separate Python host, described below.

[Compilation and native Python execution](docs/architecture.png) · [Self-hosting](docs/bootstrap.png) · [First milestone checklist](docs/FIRST-MILESTONE.md) · [Language research](docs/RESEARCH.md) · [Local repository study](REPO_RESEARCH.md)

## What changed after review

| Decision | Revised design | How to tell if it works |
|---|---|---|
| Own X semantics | Dialects submit XIR High. The compiler checks it and lowers it to XIR Core. The reference interpreter executes Core. The optimizer works on a derived representation. | Two syntaxes express the same operation. Both engines match independently specified results, including errors. |
| Separate code generation and interoperability | Use LLVM for the first native backend. Keep the C ABI and header generation independent. A C source emitter is optional. | A C host calls an X library and X calls a C library. Compiling pure X produces an object without translating X to C. |
| Own Python execution | X's frontend and runtime execute original `.py` programs. Python values stay dynamic; their operations run through Core and the X-written runtime. CPython is an oracle, not a component. | An unchanged script produces the specified values and errors in a clean process with no CPython installed or loaded. |
| Run existing Python packages | X provides a Python 3.12 C API and Windows x64 ABI implementation. Existing native wheels keep their own machine code and call into that compatible runtime. | Unmodified NumPy, PyTorch and Transformers run a CPU inference fixture under X. Native dependencies are allowed; an embedded CPython runtime is not. |
| Share runtimes by semantics | Frontends lower to shared Core operations and reuse the runtime that implements those semantics. A new spelling needs no second runtime; every frontend targeting Python operations uses the same X-written Python runtime. | Adding syntax does not duplicate an interpreter. A claim to run another original language states the semantics, libraries and ABI it supports and tests the required runtime. |
| Self-host with one compiler | A Python-hosted X0 interpreter runs the X-written compiler once during cold start. The compiler owns checking, layout and LLVM emission. The Python seed is not the Python compatibility runtime. | Subsequent builds use native X compilers. S2 and S3 each recompile the same sources in fresh directories and their results match. |
| Expose facts for people and tools | Contracts, proof obligations, diagnostics and source origins come from semantic work as versioned output. Agent tools are consumers; X needs no embedded model or AI service. | A tool resolves the failing declaration, inspects what is checked or unknown, and validates an edit against the source revision. |
| Measure before expanding | Collect correctness and performance data for both X programs and Python workloads before adding backends or optimizations. | Report X kernels, Python interpreter overhead and work inside a supplied native library separately. |

The two research reports remain as originally written. Their recommendations describe the earlier design, including C-first compilation. This plan controls delivery order. The [architecture](docs/ARCHITECTURE.md) controls the technical contracts. Neither a research recommendation nor a diagram overrides those contracts.

## What a user should be able to do

These are proposed commands and syntax, not commands that work today.

```text
x run train.py -- --epochs 2          # Execute original Python on X's Python runtime
x run -m package.module              # Execute a module on the same runtime
x build app.py --release             # Compile Python operations through Core to a native executable
x run scores.x --engine=interp       # Execute XIR Core
x build scores.x --release           # Produce a native executable
x build kernels.x --emit=python      # Expose explicit X exports to Python on the X runtime
x build kernels.x --emit=shared      # Expose explicit C exports and generate a header
x check scores.x --json              # Retrieve semantic facts without running the program
```

`x run` executes the Python generic path on the X runtime. Native compilation is a second engine for the same Python operations, not a translation into statically typed X. A Python program compiled to an executable carries or locates the X runtime and its native libraries. A pure X program that does not import Python has neither the Python runtime nor CPython.

X code can call its own Python runtime and pass borrowed buffers to X kernels. These imports are served by X, not by an installed interpreter.

```x
import python as py
import python.numpy as np

fn dot(a: []f64, b: []f64) f64
    requires a.len == b.len
{
    var sum = 0.0
    for i in 0..a.len {
        sum += a[i] * b[i]
    }
    return sum
}

fn main() void fails PyError {
    let a = try np.array([1.0, 2.0])
    let b = try np.array([3.0, 4.0])

    var score = 0.0
    with (xs, ys) = try py.read_f64(a, b) {
        score = dot(xs, ys)
    }
    print(score)
}
```

The expected value is `11.0`. `np.array` creates Python objects on X's runtime; NumPy's native code supplies the array implementation. `with` borrows typed views and releases them on every exit. Changing `a[0]` to `5.0` between borrows makes the next X dot product read `23.0`, while a copied control stays at `11.0`. The [Python contract](docs/ARCHITECTURE.md#python-compatibility-implemented-by-x) defines the profile, object lifetime and copy policy. Syntax is open to readability review; the observable behavior is not.

## Delivery order

| ID | Deliverable | Requires | Exit evidence |
|---|---|---|---|
| M0 | Review and settle this design | None | Decisions on the open questions below. No implementation in this step. |
| M1 | Specify X and the first Python compatibility profile | M0 approval | Rule IDs, independent expected results, negative cases, a bootstrap manifest and separate language and binary-ABI claims. See [D1 and D2](docs/FIRST-MILESTONE.md). |
| M2 | Run the compiler as X0 and execute Core | M1 | An X-written frontend and Core interpreter, initially run by the seed, agree on pure X cases. |
| M3 | Generate native objects and test the C ABI | M2 | First native compiler S1, matching interpreter and native outputs, bidirectional C calls and the first benchmark report. |
| M4 | Execute original Python on the X runtime | M3 | Python source, dynamic semantics and a defined standard-library core run on X under both engines without CPython. |
| M5 | Load existing Python libraries | M4 | X's Python ABI layer loads real NumPy and PyTorch wheels; Transformers performs an offline CPU inference; X kernels exchange buffers with Python. |
| M6 | Rebuild the compiler and use a native toolchain | M3 | H1 passes. H2 uses a previous native X toolchain without the seed; the Python part is checked once M4 is available. This can proceed alongside M4 and M5. |
| M7 | Qualify the first release | M4, M5 and M6 | A self-hosted toolchain runs Python on X without an installed CPython, supports a real external frontend and mixed X/Python, and publishes its measured support matrix. |
| M8 | Extend targets, assurance and performance | M7 | Each addition has a specification, negative cases and measured results on its supported targets. |

M4 and M5 are sequential. Both, and H1, are required for the first release. A toolchain that runs X but handles Python by starting CPython does not qualify, and Python support that requires an installed CPython at run time does not qualify either. Do not delay the first self-build for a package manager, a GPU backend or a proof assistant.

### M0. Review the architecture first

- [ ] Trace the paths for a checked X expression, a C import, an original Python script and an extension wheel. Confirm that source semantics, code generation and foreign ABI ownership remain separate.
- [ ] Review the [bootstrap subset](docs/ARCHITECTURE.md#the-bootstrap-subset) against a parser, symbol table and emitter. Reject a design that hides these components in a host helper. Confirm that S0 does not execute user Python.
- [ ] Approve the first Python profile and the distinction between source compatibility, extension C API source compatibility and binary wheel compatibility. Record what remains a test oracle.

### M1. Specify the smallest useful system

- [ ] D1. Write the X grammar examples, module rules, High schema draft, Core operations and target data model. Describe moves, borrows, failures, effects and cleanup before choosing a binary encoding. Add stable rule IDs for the Python profile and its C API claim.
- [ ] D2. Give every rule an independent positive or negative fixture. Include an original Python script, hand-authored High and Core inputs, and a small alternate spelling showing that syntax can change while the shared operation does not. Keep X truncating division distinct from Python floor division and true division.
- [ ] Show the runtime boundary with that alternate spelling: it contributes a frontend over existing semantics, so it needs no new runtime. For every other language name, state whether the claim is syntax over X semantics or compatibility with original source and libraries. Name the runtime, standard library and extension ABI the stronger claim needs.
- [ ] Describe the Python compatibility boundary without using CPython as a component. Specify what X must implement for the pinned version: dynamic types, arbitrary-precision integers, exception paths, lookups, lifetimes and the wheel ABI surface. Cite upstream definitions instead of copying Python's whole language specification.
- [ ] Describe the C ABI, native Python wheel ABI and X-to-Python calls as three contracts. Specify the first profile's version, platform and thread model and the evidence that a wheel bound to X rather than CPython.
- [ ] Inspect syntax with a person and an agent on the same tasks. Keep comments in each frontend's lossless syntax tree. Freeze neither spelling nor the plugin wire format until a second frontend round-trips its commented source.

### M2. Give X a reference execution path

- [ ] Implement only the frozen X0 subset in the seed. Begin the X compiler in X0 with a reader, parser, resolver, checker and lowering for a small slice. Run those components under the seed. Use records and tagged nodes in the parser as the first test of X0's expressiveness.
- [ ] Write the production interpreter in X against verified Core, not the bootstrap syntax tree. Check hand-authored Core first, then the end-to-end frontend path. Require matching values, side effects, fault codes and originating spans.
- [ ] Exercise a real repair loop. Misspell a reference after a multibyte identifier, request the declaration and byte-range edit, apply it, then recheck. Change the source before applying the same edit and require rejection. Do not modify source during `check`.
- [ ] Keep Python semantics out of the seed. Dynamic Python operations belong to the later Python frontend and runtime, not to a special host intrinsic added for convenience.

### M3. Deliver the first native backend

- [ ] Pin LLVM, the target triple, linker, SDK and runtime versions in a manifest. Start with Windows x86-64 and the Microsoft ABI. Validate an LLVM IR to object to executable round trip first. A missing tool is a prerequisite failure, not permission to silently use C emission or CPython.
- [ ] Lower pure Core cases to LLVM IR. Verify the IR and compare debug and optimized executables to the interpreter. Include evaluation order, short-circuiting, checked overflow and out-of-bounds access. Capture assembly and timings for the first working loop.
- [ ] Expand the X-written compiler to accept all of X0. Under S0, run it on its own ordered sources and link S1 with native host primitives. Use S1 to run the production interpreter and native builds. Include cleanup after a failed foreign call. S1 alone is not a fixed point.
- [ ] Compile a C caller against a generated header, link to X, and verify return values, layout and errors. Call a prebuilt C helper from both X engines. Confirm that a pure X binary imports neither the Python runtime nor the seed. Record all linker inputs.
- [ ] Publish the [first performance measurements](#performance-evidence) before adding another backend. Capture compiler time, runtime and memory separately.

### M4. Execute original Python on the X runtime

- [ ] Build the Python frontend in X for the pinned language profile. Accept original source bytes, preserve indentation and spans, and emit Python dynamic operations, explicit possible-exception edges and checked representation types into the shared Core. Do not infer static Python object types or reject valid dynamic code.
- [ ] Implement the Python runtime in X: object model, built-in types, arbitrary-precision integers, Unicode strings, containers, lookups and descriptors, calls and closures, iterators, generators, context managers, exceptions and tracebacks, imports, and the runtime services used by `exec`, `eval`, `compile` and introspection. Reference counts and cyclic collection are part of Python lifetime behavior; X's static ownership does not govern Python values.
- [ ] Pin and test the standard-library core. Core built-ins and machinery are X implementations. Pure-Python library modules may be used as compatibility source and run on the X runtime; no CPython executable, VM or runtime library is imported for them. Record the origins and exact version of any borrowed standard-library files.
- [ ] Run scripts and modules under both the Core interpreter and native compilation. Cover command-line arguments, environment, working directory, standard streams, Unicode, exit status, tracebacks, failure and recovery, and a child started with `sys.executable` that returns to the X runtime. Outputs and errors must follow the Python profile, not X's truncating arithmetic.
- [ ] Run the acceptance cases in an environment with no CPython installed. Inspect process creation and loaded modules to reject a hidden Python process or runtime. Use an independently invoked CPython 3.12 as the differential oracle and record where its observations differ from the target profile.

### M5. Load existing Python libraries on X

- [ ] Implement an X-owned **CPython 3.12 compatible C API and Windows AMD64 binary ABI** for the standard-GIL profile. Provide matching headers and runtime symbols for the surface used by the target wheels: object and type layouts, reference ownership, type slots and protocols, errors, thread state and GIL, buffers, import and extension initialization, capsules, weak references and GC integration. Private internals are included only by a named wheel's recorded requirements. This is ABI compatibility, not the CPython implementation.
- [ ] Supply the runtime image that wheels bind to on Windows. Wheels may name `python312.dll`; X's image exports those symbols from X's runtime. Preload it by path and verify the loaded image's origin and contents. A CPython DLL with the same name is not interchangeable evidence, and a wheel that reaches a real CPython runtime fails the test.
- [ ] Build a small native probe extension against X's headers, then load unmodified wheels. Record wheel filenames, hashes, tags, imported runtime symbols and their native dependencies. Start with a NumPy wheel; `cp312-cp312-win_amd64` and tested `abi3` wheels are different claims. Do not call every wheel compatible until its path is tested.
- [ ] Under X, create NumPy arrays, read and mutate them through Python, and pass them to an X kernel. Compare the borrowed address with the exporter, count copied bytes and verify release on success, failure and repeated calls. Changing `a[0]` between borrows must make X read the changed value; an explicit copy remains unchanged. Test mismatched dtype, rank, stride, alignment, released exports and a failure acquiring the second view.
- [ ] Run a pinned offline CPU inference fixture with NumPy, PyTorch and Transformers on X. Compare inputs, dtype, shape and output with independent CPython 3.12 runs under a declared tolerance, and trace one preprocessing or postprocessing X kernel. All three packages execute through X's Python runtime and ABI layer. Trace the imports and inference path for transitive native extensions as well; tokenizers, safetensors and regex may load compiled modules that need the same ABI evidence when present. BLAS, oneDNN, libtorch and other native libraries are allowed; a nested CPython runtime is not. A skipped package, mocked model or CPython side process cannot pass.
- [ ] Import a compiled X extension into Python running on X, call it with a NumPy array, propagate a contract failure into Python and call it successfully again. Verify releases on failure, repeated calls and shutdown. A writable view needs exclusive access under the documented contract.

### M6. Rebuild with X and use a native toolchain

- [ ] Reproduce the M3 cold build of S1 from a clean source checkout. Use S1 to build S2 and S2 to build S3 with the same source manifest, target, runtime primitives and tools. Exclude the Python seed and previous compilation caches from the native rebuilds.
- [ ] **Run both S2 and S3** on the compiler source in separate empty directories. Compare canonical Core and deterministic backend artifacts byte for byte. Run independent positive, negative, ABI and compiler tests under both. Fail on the first mismatch and retain both artifacts. Compare linked compiler binaries where reproducible. This is H1.
- [ ] With a previous native X toolchain, build, check, format and test a pure X workspace and rebuild the compiler without the seed. The installed toolchain must require no Python host. This is H2. Once the compatibility runtime exists, also run a Python acceptance script on the shipped X runtime without an installed CPython. Pinned LLVM and the linker remain trusted; generated C and direct machine code are not required.

### M7. Qualify the first release

- [ ] Rerun H1 on the final compiler sources. Assemble a native X installation whose `x` runs, tests and rebuilds pure X and executes Python programs on its own runtime. On a clean host with no CPython installed, pass the M4 and M5 suites; inspect loaded images by path and build identity, not only by filename.
- [ ] Run mixed examples in both directions: Python on X calling an X kernel, X calling NumPy through its own runtime, and Python importing an X extension with borrowed NumPy storage. Check errors, repeated calls, shutdown and a trace spanning X and Python.
- [ ] Load a trusted third-party frontend without rebuilding the compiler. Reject malformed, oversized, unsupported or incompatible plugin responses and source-selected plugins without prior authorization. Import one X function from another dialect and call across the boundary.
- [ ] Ship symbol, caller, effect and obligation inspection, a versioned diagnostic schema, deterministic formatting and test replay. Run documented agent tasks with and without a short guide; record correct repairs, attempts, elapsed time and regressions. These results test tools built on language facts, not an AI feature inside X.
- [ ] Exercise locks and cache invalidation for a changed import, plugin, target, compiler, Python profile, wheel or previously missing file. Clean and incremental results must agree. Publish exact versions, platform, supported package paths and known failures. Prose that says "Python compatible" without a profile does not qualify.

### M8. Grow only where evidence supports it

- [ ] Add target and Python profiles individually: Linux x86-64, ARM64, other Python language versions, free-threaded builds and standalone embedding. Each has ABI fixtures, wheel tests and a distinct support claim.
- [ ] Extend the checked X language with richer algebraic types, generics, scoped allocators, affine ownership and structured tasks. Specify cancellation, aliasing and escapes first. Include branch-merge, loop, partial-move and foreign-borrow cases before advertising safety.
- [ ] Optimize Python with guarded specialization only where Python behavior is preserved and invalidation or deoptimization is tested. A slow path is the X generic path, never CPython. Consider a JIT, faster compiler backend, direct machine code, Wasm or accelerator lowering separately with a named workload and maintenance budget. Optional formal proofs are a separate goal.

## Performance evidence

Run supplied libraries at full speed; do not credit their time to X's compiler. Report cold and warm startup, Python interpreter overhead, native time for Python operations, time in an X kernel, time inside the supplied library, compilation time and peak memory in separate columns.

1. Start with checked integer accumulation, an indexed byte scan, a branch-heavy parser and a contiguous `f64` dot product. Add a Python script with dynamic calls and a real model pipeline. Use runtime inputs and consume results so the optimizer cannot remove the work.
2. Compare X kernels to C with the **same semantics** first. Report unchecked or tuned C separately. Use the same target CPU, floating-point policy, thread count, data layout and input. Record commands, compiler versions and CPU. Compare Blood only if a working compiler and equivalent program are available. Keep generated assembly beside a tuned reference for small kernels.
3. Check outputs and failures before timing. Use exact integer comparisons and define floating-point tolerance per workload. Report startup separately. Warm up and use at least 30 interleaved pairs per timed case. Save raw samples, medians and a 95 percent confidence interval for the time ratio.
4. Investigate when native X takes more than 1.25 times matched C on a core kernel. Aim for at most 1.05 times tuned C on named kernels. Call a win only when the entire interval for X time divided by rival time is below 0.98. These are proposed targets, not results. No universal speed claim follows from one workload.
5. For Python, publish correctness and runtime separately. An X interpreter or native build is not faster merely because its implementation language is X. NumPy dot products and PyTorch kernels are already native code; measure Python setup, call and conversion overhead, plus separately the X kernel that replaces a named library operation. Do not claim a win over CPython, PyPy or another runtime without a pinned version, the same workload and measured intervals.

## Decisions still requiring evidence

| Question | Preferred starting point | What would change it |
|---|---|---|
| Can X0 stay small and readable? | Records, tagged data, modules and indexed storage. | A representative compiler component needs unsafe aliasing, opaque host logic or repeated hand-encoded layouts. Revisit before freezing it. |
| Will interpreting X0 make cold builds too slow? | Keep one X-written backend. Use a prior native toolchain for ordinary builds. | Measure clean cold build and peak memory. Evaluate a compiled seed later while retaining source rebuild. |
| Which Python behavior is the first contract? | Python 3.12 language behavior, plus CPython 3.12 compatible C API and Windows AMD64 standard-GIL binary profile. An independent CPython 3.12 is an oracle only. | Add a language version or ABI profile only with its own observable cases and wheels. Free-threaded builds are a separate profile. |
| Where does the standard library come from? | Implement language core, built-ins and imports in X. Run pinned upstream pure-Python library modules on X where they are suitable; replace host-specific or accelerator modules with X-owned equivalents. | A pure module that depends on unsupported C internals gets an X implementation or is listed as unsupported. Never include a CPython VM to run it. |
| Which Python packages qualify? | Tested unmodified wheels with exact versions on Windows x64. NumPy first, then the pinned PyTorch and Transformers fixture. | Every additional wheel, ABI tag, accelerator or platform needs a recorded path. Private CPython internals are added only for a named requirement. |
| How fast should dynamic Python be? | Generic X runtime operations first. Optimize only after semantics agree across both engines. | A guarded specialization needs invalidation or deoptimization tests, side-effect equality and a named measured benefit. |
| When can an X check disappear? | Keep every check unless Core analysis proves it redundant. | A verified range or ownership fact and a regression case permit removal. A benchmark cannot change meaning. |
| How extensible should dialects be? | Share runtimes by semantic operations. A spelling over existing operations needs only a frontend. A new behavior lowers to an existing runtime through a declared contract or adds an operation. | Add a runtime layer only when its semantics are not already available. Binding an existing runtime still specifies startup, ownership, errors, threads, resource release and versions. New Core operations require a written rule, validation, interpreter support, native support and cross-dialect tests. |

## Review now

Review the [architecture and design alternatives](docs/ARCHITECTURE.md), especially the shared Core path, runtime sharing by semantics, the X-written Python runtime, its three compatibility claims, the bootstrap boundary and what plugins can express. The next authorized deliverable would be the M1 specification and its conformance cases. No implementation, release or production safety claim follows from this plan.
