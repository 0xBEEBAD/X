# X architecture

**Revision 3, design for review.** The full compiler is still a design. The first bootstrap slice is implemented as described in the [README](../README.md). The [delivery plan](../PLAN.md) lists the evidence needed to make each claim. This document supersedes the earlier C-first design and the design that delegated Python to CPython. The [language survey](RESEARCH.md) and [repository study](../REPO_RESEARCH.md) remain unchanged.

## Start with the caller

X should let a Python user run an existing program and its libraries on X, move one expensive operation into X, and keep the project's data without changing which runtime owns its Python objects. A language author should be able to give an X operation another spelling without writing a code generator. A person or tool should be able to inspect why a call fails using the facts the compiler actually used.

| Proposed request | Owner | Observable result |
|---|---|---|
| `x run train.py -- --epochs 2` | X Python frontend and X Python runtime | X executes the original script and its package environment. Arguments, streams, working directory and exit status follow the Python profile. CPython is not started or loaded. |
| `x run -m package.module` | Same runtime | Module startup follows Python's rules without converting the package to typed X. |
| `x build app.py --release` | X backend, linker and X Python runtime | Native machine code for Python operations runs with the same dynamic behavior as the interpreter and uses X's runtime. |
| `x run scores.x --engine=interp` | X frontend and Core interpreter | X runs a typed program and calls Python through X's runtime. |
| `x build scores.x --release` | X backend and platform linker | A native executable. A pure X program has no Python runtime or foreign interpreter dependency. |
| `x build kernels.x --emit=python` | Python extension ABI | Explicitly exported X functions are callable from Python on X's runtime. |
| `x build kernels.x --emit=shared` | C ABI adapter | A shared library and header describing only declared C exports. |
| `x check scores.x --json` | Semantic output | Diagnostics and facts tied to an exact source revision. It does not execute the program. |

X owns three separate things: the meaning of its own language, the implementation of its Python compatibility runtime, and the implementation of its compiler. LLVM translates lowered code to target objects. The platform C ABI lets code call native libraries. The Python runtime implements Python's dynamic semantics and supplies the C API through which Python's native extensions call it.

**CPython is a behavioral reference, not part of X's execution paths for X or Python programs.** For a pinned profile, upstream specifications and independent CPython runs may define or check expected behavior. X never imports CPython's runtime to execute Python operations, embeds it in an X executable, spawns it for a script, or falls back to it after an unsupported feature. An independently installed CPython exists only in the test environment.

One separate use of Python deserves care: the S0 interpreter used for the compiler's cold source bootstrap is hosted by Python. S0 runs the X-written compiler once. It is neither the X Python runtime nor proof that user Python programs need a Python host. See [the bootstrap boundary](#bootstrap-ladder).

## Compilation and plugin boundary

![X compilation, X-written Python runtime, native execution and foreign interfaces](architecture.png)

### Which representation owns what?

| Representation | Owner and contents | Kept out |
|---|---|---|
| Dialect syntax tree | Each frontend keeps tokens, comments, whitespace, spelling and source locations. Its formatter prints that dialect. | Type inference, ABI decisions and backend instructions. |
| XIR High | Versioned frontend contract: modules, declarations, unresolved names, annotations, expressions, patterns, effects, contracts and origins. Python's dynamic form contains dynamic operations such as lookup, truth testing, call and iteration, plus possible-exception edges. Python values carry runtime tags; their static representation type is a runtime reference, not a claim about their Python type. | Trusted type verdicts, backend code, arbitrary pointers and ambient compiler state. |
| Checked semantic snapshot | X resolves names, checks typed X rules, and records facts and obligations by symbol and source revision. For Python, it validates the operation graph and representation types; Python's object types and attribute resolution remain dynamic. | Transport-specific JSON fields and guesses about an imported dynamic object's contents. |
| XIR Core | Typed executable operations, basic blocks, places, explicit temporaries, control-flow and exception edges, checked arithmetic, calls, dynamic Python operations, cleanup and failure paths. A verifier checks these invariants. | Dialect-specific dispatch, dependence on C or LLVM semantics, and a second Python VM. |
| Optimization form | An internal single static assignment form derived from Core. Analyses track memory effects, ranges, aliasing and possible failures. | A stable plugin API or a second set of language rules. |
| Target representation | The selected backend maps the optimized program to target instructions and objects. LLVM IR is the first choice. | Source parsing, type inference, user-visible evaluation rules and Python object semantics. |

High is the plugin contract. Core is the execution contract. Only the High exchange format and documented tool outputs need public versions. Core dumps carry a schema version for debugging and reproducible comparisons, not a promise that old dumps will always load.

### Proposed compiler interfaces

These are type sketches, not a new syntax specification. `Outcome` carries a value or structured diagnostics. Each invocation gets an immutable input snapshot.

```text
Frontend.parse(source, dialectVersion)          -> Outcome<(HighModule, Origins)>
Frontend.format(source, style)                  -> Outcome<SourceText>
PythonFrontend.parse(source, pythonProfile)     -> Outcome<(HighModule, Origins)>
PythonFrontend.compile(source, revision, profile) -> Outcome<(PythonCode, Origins)>
Core.check(modules, target, profile, imports)   -> CheckedSnapshot | DiagnosticSnapshot
Core.lower(CheckedSnapshot)                     -> Outcome<VerifiedCore>
Interpreter.run(VerifiedCore, runtimeServices)  -> ExecutionResult
Optimizer.prepare(VerifiedCore, policy)         -> VerifiedSSA
Backend.emit(VerifiedSSA, target)               -> Outcome<BackendArtifact>
Toolchain.link(artifacts, target, runtime)      -> Outcome<NativeImage>
Inspect.query(snapshot, symbolOrSpan)           -> Facts, Obligations, Diagnostics, Edits
```

`PythonFrontend.compile` is also used by Python's `compile`, `eval` and `exec`; they must not start another implementation. The production Core interpreter and native paths consume the same verified Python operations.

A diagnostic snapshot can answer local questions about valid declarations. It cannot reach a backend. Provenance is a separate mapping from operation IDs to original source and an expansion chain. Python tracebacks, generated code and macro-like expansions therefore retain distinct origins. A pass that replaces an operation preserves its diagnostic origin or identifies it as generated.

Keep one owner for target facts. `Target` includes triple, pointer width, byte order, data layout, ABI profile and floating-point policy. The interpreter, object emitter, foreign interfaces, generated headers and Python ABI layer read the relevant part of that model. An interpreter may simulate another target's integer widths. It must reject foreign calls for an incompatible host ABI.

### Dialects define syntax, not unchecked privileges

The flagship `.x` grammar is independent. Ordinary `.py` source goes to X's built-in Python frontend and profile; the Python language is not an optional plugin and cannot be replaced by a Python-shaped static subset. External dialects provide additional syntax over the shared representation.

For dialect sources, explicit selection takes precedence over `#lang`, then a registered extension. A `.py` file stays Python unless the caller explicitly selects another dialect. Report conflicts and never choose another frontend because parsing failed.

- A dialect plugin may be written in any language. The initial protocol uses one versioned JSON request and response over standard streams. Exchange protocol and High versions, requested operation, dialect identity, source revision, text and permitted options. Return a spanned High module for parsing, source text for formatting, or diagnostics. Encode wide integers as decimal strings and floats by width and exact bit pattern.
- Register each plugin by an approved executable and version. A filename or source directive must not authorize execution. Put limits on input, output, nesting, elapsed time and diagnostic volume. A subprocess is not a sandbox. Treat plugin authors as trusted for translation and use isolation for untrusted code.
- Validate versions, UTF-8 byte ranges, shapes, references, operation names, resource budgets and allowed effects. Reject malformed or unknown nodes before resolution. A plugin cannot assert that a check is proven, grant itself capabilities or submit unverified Core, LLVM or native code.
- New syntax lowers to existing operations. A language-specific behavior can lower to a declared runtime call with its own type, error, effect and lifetime contract. A new Core operation needs a specification and both execution paths. If no translation exists, return an unsupported-feature diagnostic at the original span.
- Format the lossless dialect tree, not XIR. Require a second format pass to produce identical bytes and require the reformatted program to lower to the same behavior. The compiled interface carries types, ownership, effects, visibility and ABI, not the spelling used by either caller.

**Runtime ownership follows semantics, not syntax.** Frontends that emit the same checked operations share the interpreter, native lowering and runtime implementing those operations. A new spelling, syntax sugar or small DSL needs no second runtime when existing operations and library contracts express its behavior. Another frontend emitting the same Python dynamic operations uses the same X-written Python runtime. Conversely, a Ruby-shaped frontend executing X checked integers is not an implementation of Ruby. Claiming original source or library compatibility requires that language's dynamic behavior, built-ins, libraries and, where promised, extension ABI. An optional language may reuse an existing runtime through a declared C ABI or runtime-call contract instead of implementing it from scratch; specify startup, lifecycle, error translation, threads, resource ownership and versions. Python remains an X-implemented runtime under this plan, not a borrowed one.

A small alternate static spelling is useful to test frontend independence. It does not provide Python compatibility. X and Python genuinely differ in arithmetic:

| Input | Meaning chosen by the frontend | Expected result |
|---|---|---|
| X `-7 / 3` and `-7 % 3` | Checked truncating division and dividend-signed remainder | `-2` and `-1` |
| A small static alternate spelling using floor division | Checked floor division and divisor-signed remainder | `-3` and `2` |
| Ordinary Python `-7 / 3` | Python true division, implemented by X's runtime | Approximately `-2.3333333333333335` |
| Ordinary Python `-7 // 3` and `-7 % 3` | Python floor division and modulo, implemented by X's runtime | `-3` and `2` |

Within Core, the distinction survives lowering as explicit operations, not a flag named after a dialect. Test each result against a literal expectation. Two X engines that share a bad Python frontend can agree on the wrong answer.

## Language and safety rules

The example in the [plan](../PLAN.md#what-a-user-should-be-able-to-do) proposes short declarations, brace-delimited blocks, `let` for immutable bindings, `var` for local mutation, explicit imports and ordinary statements without semicolons. Use `name: Type` for parameters and a result type after the parameter list. Avoid implicit narrowing, lifetime punctuation in everyday code and hidden operator dispatch. Test ambiguous continuations and a bare `return` before choosing the final line-break rule. These rules govern X, not Python; Python's operations keep the profile's behavior.

| Rule to specify before freezing Core | Required behavior |
|---|---|
| Evaluation | Evaluate arguments once, left to right. Short-circuit booleans. Keep side effects and the first observable failure in order. Python's own evaluation and exception order follows its profile. |
| Numbers | X checks integer overflow, invalid shifts, zero divisors and signed minimum divided by negative one. Name wrapping and saturating arithmetic explicitly. Python integers have arbitrary precision, floor division and the profile's float behavior. The two rule sets remain distinct. |
| Values and absence | X uses fixed-width values and target-width indices, separates UTF-8 text from arbitrary bytes, and makes absence explicit. Python values are tagged heap objects whose type and truthiness can depend on runtime state. |
| Memory | For X, separate copyable values from owned resources and use exclusive writes or shared reads. Reject moves while borrowed, reads after moves, escaping stack or scoped views, and use of an invalidated buffer. For Python, reference counts, cycles, weak references and finalizers define lifetime; an X handle is not an owned static value. |
| Cleanup | X represents releases explicitly on normal returns, failed calls, propagated errors and loop exits. Run each acquired cleanup once in reverse acquisition order. Python finalization and context-manager exits follow Python rules; a native export or X view has its own explicit release. |
| Errors | X models recoverable failures as typed results and failed checks as faults with codes and spans. Python exceptions are dynamic objects with tracebacks, handled inside X's runtime. A C extension signals an error by its ABI's return convention and error state. Do not unwind a native C++ exception across either ABI. |
| Contracts | Evaluate pure preconditions, postconditions and invariants at runtime unless discharged. Internal static facts concern X values. Python object contents, dynamic attribute availability and conversion failures may require runtime checks even when the representation is valid. Keep verdicts distinct. |
| Effects | X distinguishes allocation, I/O, Python calls, foreign calls and unsafe access. A Python operation can allocate, invoke arbitrary code, mutate objects and raise. Unknown foreign calls can mutate and fail. Only a declared, checked boundary narrows those assumptions. |
| Concurrency | X0 is single-threaded. Later X tasks scope, join or cancel work and specify sharing. Python threads in the first compatibility profile use the GIL and thread state exposed by X's runtime. A read-only buffer still may be mutated by another alias. |

Safe X code must not silently acquire undefined behavior when optimized. For example, plain LLVM signed addition with a no-overflow promise does not implement a checked X addition. Emit an overflow test and a failure edge unless Core analysis proves the operation safe. Python operations are compiled without assuming a fixed object type or layout where valid Python programs can change it.

## Execution and native code

The production interpreter runs verified, unoptimized Core. It is an executable reference for the optimizer and backends, not the authority on the original source language. Maintain independent fixtures for the translations from source to High and Core, including Python semantics from its profile.

For native builds, convert Core into SSA and preserve observable effect order. Start with one straightforward lowering. Only add specialization, check elimination, SIMD, vectorization, fusion or escape analysis when tests cover the transformation and a workload benefits. Keep the unoptimized path available for comparison.

Python follows both paths without a second semantic engine. The frontend emits dynamic operations with explicit success and exception edges. The Core verifier checks representation types, control flow, origins and operation invariants; the runtime decides Python types, lookup, calls and truthiness. The interpreter dispatches the operations to X-written runtime functions. Native compilation emits ordinary calls to those operations and explicit branches for failure, so Python control flow is machine code and Python semantics remain in the runtime. Records, locals and frames retain enough information for tracebacks and introspection.

The generic runtime path is the reference. A guarded specialization may assume an object type or layout only if invalidation or deoptimization restores generic behavior without repeating observable effects. Its fallback is X's generic path, never CPython. Python may be interpreted or compiled ahead of time; a JIT is an optional later backend for the same operations.

The first native backend emits deterministic textual LLVM IR. A pinned toolchain verifies and optimizes the IR, generates an object with [LLVM's static compiler](https://llvm.org/docs/CommandGuide/llc.html) and links it with platform libraries, X runtime components and optional adapters. On Windows the initial target is `x86_64-pc-windows-msvc` with COFF objects. Pin linker and SDK. Using LLVM does not require compiling LLVM from source.

**C source is not on this path.** A C compiler may still build a test caller, a native extension or a small primitive layer. List such inputs explicitly. A future C emitter is another backend, not an intermediate required by LLVM. A future direct machine-code backend must meet the same ABI and behavioral tests. Neither is needed to self-host.

## Foreign interfaces

### C ABI

X calls and exports C functions. Plain `pub` controls X module visibility. Only an explicit foreign export defines a C symbol. Header generation and call adapters share the target's layout and calling-convention rules.

Start with fixed-width integers, `double`, explicit byte booleans, opaque handles and length-delimited buffers. A plain `int` follows the target ABI. A UTF-8 slice is not a null-terminated C string. Declare length, alignment, nullability, ownership and lifetime of returned storage. Reject unsupported varargs, packed aggregates and callbacks until they have target fixtures. Add C-layout records with `sizeof`, alignment, field offsets and by-value call tests.

An infallible export may return its value directly. For fallible exports prefer an explicit status plus caller-owned result and error storage. Define which outputs are valid for each status. Do not reserve a valid return value as an error sentinel or require a global last-error lookup. A handwritten header or foreign signature is a trust boundary. Matching the ABI does not make an arbitrary C function safe.

The platform C ABI and Python's C API are different contracts. Python native extensions use reference ownership, Python exception conventions and runtime object layouts that ordinary C functions do not.

### Python compatibility implemented by X

The first profile is **Python 3.12 / Windows AMD64 / standard GIL**. It defines Python language and library behavior for source programs and a CPython 3.12 compatible C API and binary extension ABI for native wheels. Language version, CPython implementation version and wheel ABI tag are separate attributes of that profile. Free-threaded builds, other language versions and other platforms are later profiles, not implied by the first one.

Three compatibility claims need separate evidence:

| Surface | What X must provide | First evidence |
|---|---|---|
| Original Python source | Parse unchanged source, implement dynamic execution, built-ins and the supported standard-library core. A pure-Python package runs on X operations without being translated to typed X. | M4; expected values and errors from the profile, with no CPython installed or loaded. |
| C extensions built from source | Supply headers, macros, layouts, linker names and runtime behavior for a declared C API subset so a native extension can build against X. | M5; a small probe extension built from source, then named libraries. |
| Existing binary wheels | Load unmodified `.pyd` files whose build tags are in the profile and let their native code call X's runtime through the CPython 3.12 ABI. | M5; recorded wheel hashes and imports; tested NumPy, then the pinned PyTorch and Transformers stack. |

The Python runtime is an X program. Its own code, compiled into the X toolchain or executable, implements the object model, built-in types, arbitrary-precision integers, Unicode and bytes, containers, attribute and item lookup, descriptors, classes and method resolution, operator protocols, calls and closures, iterators and generators, context managers, coroutines where the profile supports them, exceptions and tracebacks, modules and imports, frame inspection, and the services for `compile`, `eval` and `exec`. It implements Python's reference counts and cycle collection, weak references and finalization rules. Thread state and the GIL belong to the same runtime.

A small primitive layer supplies what threaded, dynamic, foreign-facing code cannot get from X's ordinary typed values alone: allocation and virtual memory, OS files and clocks, threads and synchronization, dynamic loading and the exported C ABI. These are host or C ABI primitives, not interpreters. Python's meaning and algorithms remain in X. The primitive layer and the parts encoded in X are listed with the runtime sources so "written in X" can be reviewed.

Python objects exposed through the C API have stable addresses and a layout defined by the profile. The first runtime therefore uses a non-moving Python heap with reference counts and cycle collection. Moving or borrowing an X value does not replace Python ownership. A Python reference may be borrowed or owned; storing or returning it follows the ABI's loan rules. Finalizers and weak-reference callbacks can run Python code, so cleanup is observable and must not happen twice.

Core built-ins and import machinery are X implementations. Pinned upstream **pure-Python** standard-library files may be used as compatibility source and run on the X runtime; they are library code, not a CPython VM. Platform and accelerator modules may be implemented by X or compiled native extensions using the profile's C API. Record every borrowed file and version. No checkout or binary of CPython's interpreter is a dependency.

### Calling Python and borrowing its data

Both X engines call the same X Python runtime through explicit operations. `import python as py` in X refers to that runtime. Imports, attribute access, calls, conversions and buffer exports remain dynamic operations that can allocate, run arbitrary Python code and raise. Preserve a Python exception as its type, message, traceback and X origin. Do not represent the call as a source string or assume `bool` is a native integer.

`py.read_f64` requests scoped read-only buffer exports from X's runtime for each Python argument. Validate native byte order, exact `f64` format, rank one, unit element stride, contiguity, alignment, byte extent and length arithmetic before passing a slice to X. Define a valid zero-length case without dereferencing a pointer. Retain the exporter and release the export exactly once on every exit. If acquiring a later view fails, release earlier ones. Do not return or capture a view beyond its scope.

A read-only view does not freeze its owner. The first profile permits a synchronous borrow under a documented rule that no alias mutates the storage and no Python callback or suspension occurs during the kernel. Reject incompatible or concurrently mutated storage when the rule cannot be ensured, or make an explicit copy. A writable view requires exclusive access. The GIL alone cannot guarantee exclusivity against native threads that release it. Device pointers are not host buffers; a device interface needs its own lifetime and synchronization protocol.

In the inverse direction, Python executing on X can import an extension generated by `--emit=python` and call explicitly exported X functions. The extension uses the same Python runtime and ABI as other native modules. An X program initializes X's Python runtime only when needed; a library does not shut down a runtime its host owns. Tests release owned references on success, failure and repeated calls, and import again after a handled exception. The same extension may later be tested under an external CPython host as separate interoperability; that host is not part of X's Python execution path.

X supplies the Python-compatible host for script and module startup. `sys.executable` identifies that host so a child started through it returns to X's runtime. A Python program that explicitly names another interpreter can start that process, just as it can start any program; tests that claim independence from CPython inspect what was actually loaded or started.

### Python C API and native wheels

The CPython 3.12 ABI is more than ordinary C calling convention. X owns a compatibility image implemented from the X runtime. It exports the required Python symbols and implements the expected object header, reference counts, type objects and slots, number, sequence, mapping and buffer protocols, exception state, thread state and GIL, module initialization including multi-phase initialization, capsules, weak references and GC participation. The needed inline macros and structure definitions are part of the C API; header compatibility is tested by building a native probe, not assumed from exported function names.

On Windows a wheel may bind to the import name `python312.dll`. X supplies its own compatibility image under the name its loader expects and makes the wheel resolve to that image, for example by loading it by full path before the extension. The file may share a name with upstream CPython's DLL. Evidence identifies its path, build and exported implementation. A real CPython DLL reached through the same name fails the claim. Other targets resolve Python symbols under their own loader rules; they have separate tests.

The first wheel claim is for the exact tags and paths tested under `Python 3.12 / Windows AMD64 / standard GIL`. A version-specific wheel such as `cp312-cp312-win_amd64` may use versioned public API and layouts. The stable-ABI `abi3` subset is another case, not evidence for every version-specific wheel. Private CPython internals are included only for a named extension with a recorded dependency; no wheel outside the tested set is implicitly compatible. Free-threaded objects, subinterpreters and isolation domains need their own profile.

Wheels contain their own native machine code. NumPy's array kernels and BLAS, PyTorch's tensor operations, libtorch, oneDNN and CUDA libraries are allowed native dependencies. Their code executes normally; the Python-facing operations call X's runtime for Python objects, errors, ownership and lookup. This differs from delegating Python execution to an embedded CPython runtime, which the first profile excludes. Qualification follows the pinned packages' actual imports and inference path: tokenizers, safetensors, regex or other compiled helper modules loaded transitively need the same evidence when present. Device memory still has its own ownership and synchronization contract.

## Contracts, obligations and diagnostics

Semantic work has more than one output. Besides executable Core, it records facts, obligations, diagnostics and source origins. A person, editor or agent tool can make the same distinctions the compiler made:

```json
{
  "schema": 1,
  "symbol": "math.divide",
  "code": "X-ARITH-DIV-OVERFLOW",
  "severity": "info",
  "known": ["b != 0"],
  "condition": "a == i64.min and b == -1",
  "disposition": "runtime_checked",
  "fixes": []
}
```

This follows from a proposed X declaration with a precondition `b != 0` and checked division. Zero is excluded; signed overflow remains possible. The compiler keeps the runtime check and exposes the unresolved condition. It is not a rejection of valid code. The record omits location fields for brevity; real output includes source ID, revision digest and half-open UTF-8 byte span. Stable symbol keys identify module and declaration, not a transient allocation index. Inspection returns signatures, callers, effects, ownership facts, Python origins and obligations, including for declarations whose other bodies fail to check.

`runtime_checked`, `failed`, `unknown` and `proved` are different verdicts. X may prove an X obligation in a future checker, but it must not label a runtime check or a test as proved. Python's dynamic requirements usually remain runtime checked: a successful call today does not prove that an arbitrary imported object has the same attributes tomorrow. Python tracebacks add spans in original `.py` files; generated operations retain expansion origins so a diagnostic can distinguish source from generated code.

The repair loop is inspect, apply an unambiguous edit against a revision, recheck, and run affected tests. Never weaken a contract or insert an unchecked operation merely to make an edit pass. Invalidate cached facts when source, imports, dialect versions, target or relevant configuration changes.

**What Rattle contributes.** Rattle's local sources combine formal proof machinery with guidance for agent users. Its [README](../rattle/README.md#L8-L16) is motivated in part by increasing model capability, and its [agent workflow](../rattle/skills/rattle/SKILL.md#L13-L24) describes writing specifications and contracts, obtaining narrow `.dev --only PREFIX` feedback, reading open goals with available facts and paste-ready proof text, and repairing one goal without weakening a contract. AnTT's [workflow](../rattle/skills/antt/SKILL.md#L19-L30) exposes goals through checking with holes and `info` queries; its tactics discharge some proof terms automatically. These are verification features and agent instructions around them. They are not a built-in language-model service or autonomous repair loop. X adopts explicit obligations and inspectable facts as language outputs. It does not yet supply AnTT, automatic proof or automatic code repair, and no embedded model is required. The earlier label "Agent query" described a consumer of compiler facts, not a separate AI subsystem.

## The bootstrap subset

X0 is a **subset of X**, not another user-facing language. Compiler authors should represent tokens and syntax nodes without encoding them as magic offsets in parallel arrays.

| Include in X0 | Why the compiler needs it |
|---|---|
| Explicit modules, imports, private declarations and functions | Keep reader, checker, interpreter and backend separate. Start with acyclic imports and recursive functions. |
| Fixed-width integers, `f64`, booleans, bytes, UTF-8 strings and slices | Represent text, spans and numeric data. Preserve literal text until checked and support the reference interpreter's first floating-point cases. |
| Records, tagged variants and exhaustive matching | Express syntax nodes, diagnostics, optional values and success or failure without unchecked casts. |
| `let`, `var`, conditionals, loops, calls and checked indexing | Implement traversals and symbol lookup without requiring closures, macros or a scheduler. |
| Typed index handles, append-only tables and per-compilation storage | Support recursive graphs without returning raw stack pointers. Release storage at the end of one compilation, not at process exit in a long-lived tool. |
| A bounded host API for arguments, deterministic file reads, artifact output and diagnostics | Let a cold interpreter and a native compiler access the same inputs. Invoke LLVM and the linker outside the seed. |

Do not put the X parser, type checker, optimizer, native backend, Python frontend, Python runtime or plugin loader in a host intrinsic. The seed parses and executes **X0 syntax**; it does not implement the full X language or generate native code. Explicitly version the X0 grammar, runtime operations, source order and required host behavior. Reject unsupported features rather than approximating them. Dynamic Python operations are specified in Core later and are not needed to compile the X compiler.

Keep the cold path acyclic. In M2 the seed runs the X-written compiler and its Core interpreter on pure X cases. In M3 it runs the same compiler to produce S1 from the complete X0 sources. A small pinned native host library supplies file, table and allocation operations that S0 supplied during cold start. Test both host implementations against the same cases. Only the native driver needs process execution, plugin loading and optional foreign interfaces. Do not require a plugin, X package manager, Python compatibility runtime or Python extension to bootstrap the compiler.

Richer generics, user-defined destructors, general reference inference, concurrency and compile-time plugins are not needed to *write* the first compiler. The Python runtime may use richer X features later; it remains an X program compiled by the X toolchain and is not part of compiler bootstrap. Richer features still constrain Core. Change X0 only with a new seed, compatibility tests and a demonstrated rebuild from the previous release.

## Bootstrap ladder

![X0 seed, successive native builds, H1 comparison and H2 independence](bootstrap.png)

Let `K` denote the identical, ordered set of compiler and bootstrap library sources. Let `T` contain the target, backend version, host runtime, linker, SDK, paths and flags. Fix both before the first run. Build each stage in fresh storage. The X-written compiler reads `K` as data even when S0 is interpreting that same compiler as a program.

| Step | Run | Save |
|---|---|---|
| Cold start | The Python-hosted S0 interpreter executes the X0 compiler on `K`. The X compiler emits LLVM IR. Pinned tools compile and link it. | S1, the first native X compiler, and an input manifest. |
| Native rebuild | S1 compiles `K` using `T`, without the seed. | S2 and its build log. |
| Second native rebuild | S2 compiles `K` using `T`, without the seed. | S3 and its build log. |
| Comparison A | **Run S2 again** on `K` in clean directory A. | Canonical Core, deterministic backend output and the conformance report from S2. |
| Comparison B | **Run S3** on `K` in clean directory B. | The same artifacts and report from S3. |

Require byte equality of the two canonical Core dumps and the two backend outputs for this target and profile. For the LLVM backend, compare deterministic LLVM IR before invoking external tools. Define stable ordering and remapped paths in the emitter. Never strip semantically meaningful differences after the fact. Run both compilers on new inputs, negative cases and the same independent conformance suite. Compare linked binaries too when deterministic linking is supported. Preserve the first difference and do not promote a failed stage.

**H1 means compiler self-hosting.** X compiles its compiler and passes the comparison above. The seed, host runtime, LLVM, SDK and linker remain trusted build inputs. Equality for one manifest does not prove correctness or eliminate trust in the seed.

**H2 means a self-hosted daily toolchain.** A previous native X binary builds, checks, formats and tests a pure X project and rebuilds the compiler without S0. The installed toolchain needs no Python host for these operations. X's Python compatibility runtime is itself part of the X runtime, so `x run` on original Python programs works without an installed CPython once M4 and M5 pass their suites. A release binary may accelerate ordinary builds; retain the clean source path. Pinned LLVM, the linker and native libraries used by Python wheels remain trusted inputs. Implementing instruction selection and register allocation in X is an independent future project.

**S0 and X Python are different implementations.** S0 executes the compiler's X0 program and may be hosted by an installed Python interpreter. It is a one-time build tool. X Python executes user Python programs and is implemented in X. Removing S0 from native rebuilds does not remove X Python from an executable that uses Python. Testing Python independence therefore uses a native X toolchain, not S0's host, and verifies loaded images rather than assuming that the word Python in two places means the same component.

## Design choices and remaining risks

| Alternative | Decision and cost |
|---|---|
| Make C source the mandatory intermediate language | Reject. It delegates optimization but forces every X rule through another source language. Keep a C emitter optional for portability. |
| Make LLVM IR the public dialect interface | Reject. A frontend would need target details and could bypass X ownership checks, diagnostics and interpreter. Use LLVM below Core. |
| Give every plugin arbitrary executable operations | Reject. Either lower to specified operations or declare a runtime interface. Require review before extending common semantics. |
| Write a compiled seed for X0 with its own LLVM generator | Prefer an interpreter for cold start. It duplicates only subset parsing and execution, not target lowering. It may make clean builds slow. Measure before adding a compiled seed. |
| Require a prior X binary or IR snapshot | Allow only as acceleration. Keep an ordered source manifest and a cold rebuild that does not require an existing X binary. |
| Call, embed, spawn or fall back to CPython for Python programs | Reject. X owns Python semantics, runtime and the first C API/ABI profile. CPython is an oracle. The cost is a large compatibility implementation and wheel-by-wheel evidence. |
| Translate Python into statically typed X | Reject. Python objects and names stay dynamic. Representation typing in Core is not static inference about Python values. |
| Use CPython bytecode as the required semantic representation | Reject for the first profile. X emits dynamic operations from source; CPython code objects and sourceless `.pyc` compatibility are separate later surfaces. |
| Implement a separate runtime for every syntax or duplicate shared services | Reject. Share runtimes by semantic operations. Add a runtime layer for new semantics, or bind an existing runtime with a full ownership and lifecycle contract. |
| Use an Agent query service or an embedded AI as compiler architecture | Prefer inspectable semantic facts as output. A separate service would own no source truth and might be mistaken for language semantics. Agents and models are optional consumers. |

The bootstrap review favored the interpreter seed over a second compiler. Both designs contributed the pinned manifest and isolated later-stage comparison. Before freezing X0, check whether it can express a real compiler module without moving logic into Python. Cold build time, backend performance, X ergonomics, Python runtime overhead, native object-model fidelity and real wheel compatibility remain unmeasured.

### What the local projects contributed

- Rattle separates [typed bodies and explicit cleanup](../rattle/rattle/compiler/body/README.md#L3-L11) from [MIR interpretation](../rattle/rattle/compiler/interpreter/README.md#L1-L20). Its [agent workflow](../rattle/skills/rattle/SKILL.md#L13-L24) asks for named obligations. Its [trust model](../rattle/rattle/docs/THREAT_MODEL_DETAILS.md#L5-L8) explains why tests of source translation remain necessary.
- Blood centralizes [layout decisions](../blood/compiler/codegen/layout.blood#L1-L7) and documents a [Windows LLVM bootstrap](../blood/docs/windows-bootstrap.md#L32-L52). Its [benchmark rules](../blood/bench/README.md#L262-L282) distinguish uncertain results from wins.
- Gig keeps [ownership checks ahead of lowering](../gig/doc/gig-vs-zig.md#L134-L155). Its [audit](../gig/doc/audit/fable5.2-memory_safety-2026.12.17-zig-be248cc1-gig-704f13e0.md#L14-L40) makes branch merges, temporaries and library lifetimes mandatory review cases, not a basis for a safety claim.

The [board renderer](../tools/render_architecture.py) regenerates both PNGs with `python -B tools/render_architecture.py` on Windows with Pillow and Microsoft YaHei. It is documentation tooling, not part of the future compiler.
