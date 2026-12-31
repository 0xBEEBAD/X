# X research: what to borrow and what to avoid

Evidence date: 2026-12-31. This document supports [PLAN.md](../PLAN.md).

## Method

The local evidence covers the three language repositories in this workspace: Blood, Gig, and Rattle. I read their primary documentation and implementation seams, not only the summary in [REPO_RESEARCH.md](../REPO_RESEARCH.md). No local language was built or benchmarked for this survey. Statements about their maturity are therefore document and source evidence, not measured speed.

The wider survey covers 30 languages across the major design families. "All existing languages" cannot be an exhaustive list. The table is a decision aid, not a rating claim. Scores are directional judgment for X's requirements. Facts marked "model knowledge" come from general language knowledge; selected facts have primary-source links fetched during this research.

## Local languages

| Repository | What it is | Maturity in this checkout | Most useful idea for X | Main cost to avoid |
|---|---|---|---|---|
| [Blood](../blood/README.md) | General-purpose native and WebAssembly language with a self-hosted compiler, ownership, effects, and a broad ecosystem | Early pre-alpha, version 0.0.28, large and active; known ownership gaps | Self-host discipline, inspectable diagnostics, testability through services, honest benchmark harness | One-person-scale compiler and ecosystem before the core works |
| [Gig](../gig/README.md) | Memory-safe systems language forked from Zig with affine ownership, regions, and structured concurrency | Early; compiler still Zig, self-hosting not started, later audits found safe-code holes | Readable syntax, explicit unsafe boundary, canonical formatting, written invariants, small-bootstrap goal | Forking a huge compiler, removing `var`, and checking ownership before the language can build itself |
| [Rattle](../rattle/README.md) | Rust-like verified language with contracts, MIR semantics, a proof assistant, and an x86 model | Research preview, one squashed commit; not maintained; narrow platform and expensive bootstrap | Dialect as sugar over one core, per-module policy, fixed-point bootstrap, agent skill and compiler-printed goals | Rust surface, AnTT proof stack, and a multi-hour bootstrap |

### Blood

Blood is the broadest of the three. Its compiler has about 2,463 source files and roughly two million lines including tests, and the compiler itself is written in Blood ([compiler/README.md](../blood/compiler/README.md)). It proves that a language with ownership, effects, derives, native and WebAssembly targets, and a broad library can become self-hosted. It also shows the maintenance cost.

Strengths worth taking:

- Self-hosting uses a seed. The compiler is Blood source, and the bootstrap driver builds a seed compiler, then a self-built compiler, and requires later stages to match ([bootstrap.blood](../blood/apps/bdev/main/bootstrap.blood), [windows-bootstrap.md](../blood/docs/windows-bootstrap.md)). X makes the same idea a permanent, small, owned seed.
- Effects and services are typed. A function can say it needs the filesystem, and tests replace the real service with a memory filesystem or deterministic clock ([effects.md](../blood/docs/guide/effects.md)). This helps agents write tests without real I/O. X will borrow the testability goal through explicit capability values, not Blood's full bundle and ordering rules.
- Tests are designed for diagnosis. Seeds, generated inputs, shrinking, replay tokens, captured output, and deterministic time are part of the workflow ([testing.md](../blood/docs/guide/testing.md)). X should borrow shrinking and replay later, after the core has a stable semantics.
- Agent tooling is concrete. The Blood skill documents a full command set for checking, testing, inspecting definitions, callers, generated code, and JSON output ([skills/blood/SKILL.md](../blood/skills/blood/SKILL.md)). X's skill should be shorter and generated against stable command names.
- Benchmarks require evidence. The local benchmark guide asks for output parity, repeated timings, sample counts, and a minimum effect before naming a winner ([bench/README.md](../blood/bench/README.md)). That discipline matters more than a headline speed number.
- The compiler distinguishes a portable emitted artifact from the host toolchain. Its IR emission path allows a Windows compiler to be built from artifacts produced elsewhere ([windows-bootstrap.md](../blood/docs/windows-bootstrap.md)). X gets a related property from C output, which any suitable C compiler can consume.

Weaknesses worth avoiding:

- It is pre-alpha with no compatibility promise before 1.0. The ownership checker accepts some unsafe programs, and contracts are runtime checks, not proofs ([SECURITY.md](../blood/.github/SECURITY.md)).
- The compiler is enormous. A fixed point exists, but the cost to bootstrap and review it is high. X's compiler source must fit in a frozen small kernel.
- The surface is still incomplete: no imports, no `dyn`, no associated types, no arithmetic overloading, and no casts are listed in the language guide's limitations ([language.md](../blood/docs/guide/language.md)). The language accumulates rules while earlier rules are still moving.
- Different execution paths can change behavior. Some testing, tracing, and fuzzing features require the VM and are not available on native code ([testing.md](../blood/docs/guide/testing.md), [concurrency.md](../blood/docs/guide/concurrency.md)). X uses the interpreter as an oracle for the same typed core, so a feature is not complete until both modes implement its semantics.
- Python is not a demonstrated bridge. The documented foreign boundary is C ABI and generated bindings, with no CPython object or exception model described in the inspected guides. A no-GC ownership language needs explicit rules for Python-owned values.
- Some headline claims have no checked-in reproduction. The README names an incremental-check time, while the benchmark docs mark large suites planned and the Wasm page says its speed numbers await remeasurement ([README.md](../blood/README.md), [bench/README.md](../blood/bench/README.md)). X reports only measured rows.

### Gig

Gig starts from Zig 0.17.1 and adds ownership, regions, and structured concurrency. Its syntax is much closer to what X wants than Rust's. Its implementation also shows how quickly safety rules can outrun a bootstrap.

Strengths worth taking:

- It states the model before implementing it. [PLAN.md](../gig/PLAN.md) names regions, destination passing, affine uniqueness, deep immutability, cancellation, tail calls, and the unsafe boundary as explicit requirements. X should have an equally explicit semantic contract, starting with the kernel.
- The syntax is calm. Zig-like declarations, explicit allocators, no hidden allocation, and direct C interop make the source readable without lifetime annotations. X borrows that spirit, while keeping `var` because ordinary mutation should stay natural.
- Formatting belongs to the compiler. Gig has a canonical AST renderer and `fmt --check`, not an unrelated style tool. X derives its formatter from the same tree it compiles.
- Safety has an escape hatch. Raw pointers, casts, inline assembly, and unsafe calls are gated. X will gate unsafe arithmetic, pointers, and C access similarly after bootstrap.
- Regions are a useful memory idea. X's first memory model is an arena, which gives the compiler stable allocations without a borrow checker. Lexical regions and checked escape rules come after self-hosting.
- The standard library was ported into the new language before the compiler was. That proves the target language can express real library code. It did not make the compiler self-hosted, so X measures compiler progress by self-built binaries, not ported library lines.

Weaknesses worth avoiding:

- Gig is not self-hosted. The stage-0 compiler is still Zig 0.17.1, self-hosting is Phase 9, and the build runner and several tools are still missing ([README.md](../gig/README.md), [PLAN.md](../gig/PLAN.md)).
- Removed mutable variables are a large ergonomic and implementation bet. Functional updates use `with(move s, .{ ... })`; the current implementation rebuilds fields rather than updating storage in place. X keeps `var` and does not inherit this constraint.
- Safe-code memory safety was still broken at this checkout. The Fable audit found nine ways for safe Gig to corrupt memory or double-free, plus one false rejection ([fable audit](../gig/doc/audit/fable5.2-memory_safety-2026.12.17-zig-be248cc1-gig-704f13e0.md)). A later review found remaining holes in the proposed fixes ([follow-up audit](../gig/doc/audit/2-gemini4carbon-on-fable5.2-memory_safety-2026.12.17.md)). The repository added reproducers without applying the full remedy ([README.md](../gig/README.md)).
- The holes cross several stages. Comptime values bypassed the unsafe gate; branch joins lost moved fields; result-location copies acted as aliases; function-pointer coercion strengthened lifetime promises. A checker spread across semantic analysis, IR annotations, lowering, and library annotations is expensive to keep sound. X tests one ownership model over one core or leaves it out.
- Most concurrency and OS support is Linux x86-64. Threaded tasks use one OS thread per task and cooperative suspension points; other systems are unported or untested ([README.md](../gig/README.md), [stdlib-port.md](../gig/doc/stdlib-port.md)). This narrows the value for a Windows-first local project.
- The source language reference still describes Zig, and tooling lags the language. Stale references are especially costly to agents that rely on exact language facts.
- Runtime safety stays on in all optimization modes. That is a reasonable safety choice, but it makes peak performance a separate claim from C's unchecked `ReleaseFast` builds.

Gig's best lesson for X is a warning: a large ownership system is not a bootstrap prerequisite. The first fixed point should use an arena and checked operations. Ownership and lifetime inference can follow once the compiler can rebuild itself.

### Rattle

Rattle is the deepest study. Its README calls it a Rust-like, dependently-typed language that enables end-to-end verification down to executable bytes ([README.md](../rattle/README.md)). It is explicitly AI-oriented. The README says its design should scale with increasing model intelligence, where models help mechanize proofs, and the repository ships agent skills for writing and proving programs.

#### What Rattle gets right for AI-oriented design

The agent workflow is part of the compiler design. The Rattle skill gives a loop: build with the development rule, narrow to one function, read the open goals and facts, repair one goal, repeat. It tells agents to copy printed names instead of guessing, to distinguish a proof about a contract from a proof about an implementation, and to expect many short runs. The skill names the mistakes that common Rust habits cause under Rattle's rules ([skills/rattle/SKILL.md](../rattle/skills/rattle/SKILL.md)).

Compiler output supports that loop. Error and goal output includes IDs, local facts, and paste-ready declarations. The point is not friendly prose alone. The tool gives the agent the exact names and obligations that currently exist.

Rattle also makes dialect policy explicit. The Rust dialect is described as "sugar for ordinary Rattle"; the borrow checker, MIR, logic, and backends never see it ([tests/dialect/README.md](../rattle/rattle/tests/dialect/README.md)). A `Settings` record holds 13 independent semantic policies: implicit drop, checked operations, lossy casts, unsized syntax, loose comparisons, and others ([settings.rt](../rattle/rattle/compiler/types/src/settings.rt)). The Rust dialect selects values for those flags ([options.rt](../rattle/rattle/compiler/resolve/src/collect/options.rt)). Dialect selection is per module and inherited from the enclosing module. Macro output takes the caller's settings ([tests/dialect/README.md](../rattle/rattle/tests/dialect/README.md)).

That architecture has two lessons for X.

A dialect can change surface meaning without becoming a second compiler. X's version is stricter than Rattle's flags: the dialect lowers its semantic choices into explicit XIR operations, and typed XIR contains no dialect name. The backends do not even read a policy table.

Source position and naming must survive lowering. Rattle's diagnostics carry item and goal names through its proof passes. X's XIR spans and declaration IDs do the same for interpreter, native, Python, and plugin errors.

#### What Rattle gets right about self-hosting

Rattle's compiler is written in Rattle. Its bootstrap needs another system to make stage 1: Cargo builds AnTT, AnTT builds a slow compiler, and later stages rebuild the fast compiler. Stage 4 builds another optimized compiler and stage 5 must match it byte for byte ([bootstrap/README.md](../rattle/rattle/bootstrap/README.md)). The fixed point is a real gate, not a marketing word.

The bootstrap also exposes the cost. A full build takes four to six hours on 12 cores with 32 GiB of memory and needs Rust, Bazel, GCC, and network access ([README.md](../rattle/rattle/README.md)). Ordinary rebuilds take about 45 minutes; tests take roughly another 90 and 45 minutes.

X takes the fixed point and takes ownership of a much smaller seed. Python, already required for the Python bridge, is an easier seed to write and inspect than a proof assistant. The seed does not enter the normal compiler path after H1.

#### What Rattle gets wrong or makes too expensive

- The proved program may differ from the program the engineer read. Rattle has no formal semantics for the source language, so lowering from source to MIR is trusted. The threat model says the frontend silently miscompiles some programs and accepts some invalid ones; an audit found dozens of frontend bugs, some still open ([THREAT_MODEL_DETAILS.md](../rattle/rattle/docs/THREAT_MODEL_DETAILS.md), [THREAT_MODEL.md](../rattle/rattle/docs/THREAT_MODEL.md)). A proof about the wrong MIR remains valid. X should not claim formal correctness, and it should make the source-to-XIR lowering small and heavily tested.
- The dialect is sugar, but the desugaring has no specification and only tests check it. Rust compatibility is approximate. The dialect document describes silent method-resolution surprises and limits that fill hundreds of lines ([tests/dialect/README.md](../rattle/rattle/tests/dialect/README.md)). X's Pythonesque dialect must publish its supported subset and reject the rest, not chase Python compatibility silently.
- Contracts and proofs live in a second language, AnTT. That adds imports, tactics, proof naming, and a separate error vocabulary to an AI's context. X can later offer runtime contracts in X itself. A proof assistant is optional and never required for ordinary code.
- FFI breaks the proof boundary. Foreign calls are axioms, and callbacks from foreign code can require unproved builds ([THREAT_MODEL.md](../rattle/rattle/docs/THREAT_MODEL.md), [ffi/README.md](../rattle/rattle/compiler/backend/abi/ffi/README.md)). CPython would sit outside any proof. X treats C and Python as explicit trust boundaries with their own lifetime and error rules.
- Panics abort without running destructors in plain Rattle, debug information is thin, and some large generic types abort at run time even in verified code ([GUIDE.md](../rattle/rattle/docs/GUIDE.md)). Verification does not make the runtime simple. X separates safety guarantees from checking and does not adopt abort-only cleanup globally.
- The language is Rust-shaped. The user's readability requirement rejects Rust's lifetime vocabulary and punctuation as the sole surface. Rattle's own dialect idiom shows the answer: keep the core, put a cleaner grammar in front of it.

#### What X copies from Rattle

X copies the idea that a dialect is policy and syntax lowered into one core with one semantics. It copies per-module dialect selection and source-preserving lowering. It copies the fixed point as a release gate. It copies the agent skill and compiler-printed identifiers, then adds machine-readable diagnostics, an IR dump, a formatter, and a single command.

X does not copy the proof assistant, 25-compiler-crate layout, Bazel requirement, Rust surface, or multi-hour bootstrap. Rattle's proof obligations make every arithmetic operation a proof target in its plain language. X's ordinary code has checked runtime semantics instead.

## Wider language survey

The matrix compares fit for X, not general quality. H means strong fit, M mixed, L weak, and ? unverified. `Syn` is syntax and readability. `Mem` is memory model fit. `Typ` is type-system leverage. `Meta` is metaprogramming and dialect power. `Cmp` is compile speed. `Run` is runtime performance. `Eco` is ecosystem, tooling, and portability. `Py` is Python bridge ergonomics. `AI` is suitability for AI-authored code, not AI workloads. `Boot` is bootstrap convenience for a compiler written in the language.

| Language | Syn | Mem | Typ | Meta | Cmp | Run | Eco | Py | AI | Boot |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| C | M | M | L | L | H | H | H | H | M | H |
| C++ | M | M | M | H | L | H | H | H | M | H |
| Rust | M | H | H | H | L | H | H | H | M | H |
| Zig | M | H | M | H | M | H | M | L | M | M |
| Odin | H | M | M | M | H | H | M | L | L | L |
| Nim | H | M | M | H | M | M | M | H | M | H |
| D | M | M | M | H | M | H | M | L | L | M |
| Go | H | M | M | L | H | M | H | L | H | H |
| Swift | H | H | H | M | M | H | H | L | M | L |
| Java | M | H | H | M | M | H | H | M | H | M |
| C# | M | H | H | H | M | H | H | M | H | M |
| Python | H | H | L | H | H | L | H | H | H | L |
| Julia | M | M | H | H | L | H | M | H | M | M |
| Mojo | H | M | H | H | M | H | L | H | M | ? |
| JavaScript, TypeScript | H | H | M | M | H | H | H | M | H | M |
| Lua | H | H | L | M | H | M | M | M | M | L |
| Ruby | H | H | L | H | M | L | H | M | M | L |
| Elixir, Erlang | M | H | M | H | M | M | M | L | M | M |
| Haskell | M | H | H | H | L | H | M | L | M | H |
| OCaml | M | H | H | M | H | H | M | M | M | H |
| Lisp, Scheme, Racket | M | H | M | H | H | M | M | L | M | H |
| Forth | L | M | L | H | H | M | L | L | L | H |
| Ada | M | H | H | M | M | H | M | L | L | H |
| Carbon | M | M | H | M | L | H | L | L | L | L |
| V | H | M | M | M | H | M | L | L | L | H |
| C3 | M | M | M | H | M | H | L | L | L | L |
| Hare | H | M | M | L | H | H | L | L | L | M |
| Jai | M | M | M | H | H | H | L | L | L | L |
| Crystal | H | M | M | M | L | H | M | L | M | H |
| Pony | M | H | H | M | M | H | L | L | L | M |

The scores are model judgment. Representative primary sources are [Zig's overview](https://ziglang.org/learn/overview/), [Rust ownership](https://doc.rust-lang.org/book/ch04-01-what-is-ownership.html), and [Go's FAQ](https://go.dev/doc/faq). Compiler implementation languages and niche language properties not linked here are model knowledge.

### What each family teaches

| Family | Concrete strengths | Concrete weaknesses | What X borrows and rejects |
|---|---|---|---|
| C, C++ | C gives a universal ABI and a tiny bootstrap substrate. C++ gives RAII, zero-cost abstraction, and compile-time work. | C has undefined behavior, manual lifetime bugs, a preprocessor, and no algebraic data. C++ adds compile time, template diagnostics, header and ABI complexity. | Borrow the C ABI, small core, RAII idea, and compile-time evaluation. Reject undefined behavior as the default, textual macros, template metaprogramming, and C++ ABI promises. |
| Rust | Ownership and borrow checking, algebraic data types, traits, Cargo, and strong diagnostics. | Lifetime annotations, borrow errors, compile-time cost, async and trait-solving complexity. | Borrow ownership, pattern matching, checked error values, and Cargo-like discipline after bootstrap. Keep lifetime noise out of the ordinary surface. |
| Zig, Odin | Clean declarations, explicit allocators, compile-time parameters, C interop. Odin adds data-oriented arrays and fast builds. | Zig's syntax has many sigils and new semantics; Odin has a C++/LLVM compiler and is not self-hosted. | Borrow readable syntax, allocators, no hidden allocation, C interop, and simple compile-time work. Reject a large LLVM bootstrap and missing dialect support. |
| Nim, D | Python-like readability or C-like familiarity, macros and templates, optional GC, and native code through C. | Legacy compilers, several memory modes, macro hygiene and typing edge cases, template bloat. | Borrow staged compile-time work and C output. Reject a menu of memory modes and macro-wide compiler source. |
| Go | Very fast builds, one formatter, simple deployment, and high model familiarity. | GC-only core, weak algebraic types, cgo friction, and deliberately limited language. | Borrow tooling discipline, simple concurrency, and simple syntax. Reject GC as the only memory model and weak sum types. |
| Swift, Java, C# | Optionals, value types, generics, pattern matching, mature tooling, and managed concurrency. C# adds source generators. | VM or GC runtime, warm-up, framework weight, and limited native Python interop. | Borrow options, exhaustive matching, records, and tooling. Reject a VM and GC as the core execution model. |
| Python, Ruby, Lua | Readable syntax, libraries, DSLs, and embedding. Lua is tiny and easy to host. | Dynamic errors, slow kernels, packaging, and Python's GIL or free-threading split. | Borrow Python's surface and ecosystem, and Lua's embed-small idea. Put dynamic behavior in CPython, not X's typed core. |
| Julia, Mojo | Numeric and AI focus, staged compilation, Python familiarity. Mojo combines a Pythonic surface with native compilation and ownership. | JIT latency and GC in Julia; Mojo is young and compatibility with dynamic Python remains incomplete. | Borrow Pythonic surface, staged work, and AI workload focus. Reject JIT-default latency and a promise to be a Python superset. |
| JavaScript, TypeScript | Ubiquity, tooling, structural types. | Erased types do not make runtime behavior safe; dynamic coercion and event-loop semantics dominate. | Borrow editor and formatting ergonomics. Reject dynamic coercion in X core. |
| Elixir, Erlang | Fault isolation, lightweight processes, hot reload, pattern matching. | VM footprint and narrower raw compute. | Borrow actor isolation and hot-reload ideas for plugin experiments. Do not put a VM under X. |
| Haskell, OCaml | Algebraic data, exhaustive matching, modules, strong inference, native compilers. | Haskell laziness and type wizardry; OCaml's ecosystem and Python bridge are smaller. | Borrow algebraic data, matching, modules, and a fast native compiler. Reject lazy evaluation as the default. |
| Lisp, Scheme, Racket | Hygienic macros, `#lang` dialects, compile-time evaluation, tiny self-hosting cores. | Parentheses, fragmented implementations, weak static typing. | Borrow hygienic expansion, language-oriented dialects, and staged compile-time work. Keep them out of the bootstrap kernel. |
| Forth | Minimal metacircular bootstrap and direct extensibility. | Unreadable stack code, weak types and tooling. | Borrow the tiny seed principle. Reject stack syntax. |
| Ada | Range types, contracts, packages, generics, tasking, and a verified subset. | Verbose and niche, with a heavy toolchain. | Borrow range and contract ideas. Reject verbosity. |
| Carbon, C3, Hare, V, Jai | Carbon explores checked generics and C++ migration. C3 has C ABI and semantic macros. Hare has a tiny C/QBE bootstrap. V has a fast C snapshot and self-host path. Jai emphasizes compile-time execution and data layout. | Experimental, closed, small ecosystem, or immature semantics. | Borrow C ABI, semantic macros, C backend, snapshot bootstrap, and compile-time work. Reject a C++ toolchain and closed seeds. |
| Crystal, Pony | Ruby-like native syntax with self-hosting; Pony combines capabilities and actors with GC. | Slow type inference or GC overhead; niche ecosystems. | Borrow readability and data-race reasoning ideas. Do not make a collector core. |

### Python's special position

Python is the ecosystem answer for AI work. NumPy, ONNX Runtime, tokenizers, transformers, and PyTorch expose native extensions and Python APIs that X cannot replace quickly. CPython's C API is also the native extension boundary. The bridge therefore needs as much design attention as the C ABI.

CPython's stable ABI now distinguishes GIL builds and free-threaded builds. Free-threading is opt-in in current CPython lines. The bridge must pin an installation, handle references explicitly, translate exceptions, acquire thread state, and test wheel compatibility. A Python-looking syntax alone does not provide that compatibility.

For `.py` programs, the safest semantics are CPython's own startup. A compiled launcher initializes CPython with the original script path and lets CPython run it. Reimplementing `__main__`, imports, argv, tracebacks, and `sys.executable` behavior would create a second Python environment to maintain. For X native programs, embedded CPython with a persistent module namespace is the right boundary, with the limitation that programs which spawn Python workers may depend on a real `sys.executable` and importable source.

## Self-hosting evidence

Self-hosting means the compiler is written in the language and can compile its own source. It does not mean every component is written in the language. OCaml keeps a C runtime. Hare's compiler stays C. Rattle's final compiler still trusts AnTT, Rust, Cargo, and its bootstrap scripts. X will state the layer.

| System | Seed and chain | Lesson for X |
|---|---|---|
| GCC | A native compiler performs a three-stage bootstrap and compares stage 2 with stage 3 ([GCC build](https://gcc.gnu.org/install/build.html)). | Compare later stages and run tests. A matching binary alone is not a correctness proof. |
| Rust | Bootstrap downloads a prebuilt stage 0 compiler; stage 0 builds stage 1; stage 1 builds the standard library and stage 2 ([Rust bootstrap](https://github.com/rust-lang/rust/blob/master/src/bootstrap/README.md)). | Even a mature self-hosted compiler maintains a bootstrap binary and bootstrap-only code. X should own a small seed rather than accumulate compatibility shims. |
| Go | Go 1.5 translated the C compiler and runtime into Go and needed Go 1.4 to build it. Builds became roughly twice as slow at first ([Go 1.5](https://go.dev/doc/go1.5)). | Moving the compiler and runtime together is expensive. Keep the first self-host claim to the compiler. |
| OCaml | The build uses checked-in bytecode images plus a C runtime to build the standard library and a fresh compiler ([OCaml HACKING](https://github.com/ocaml/ocaml/blob/trunk/HACKING.adoc)). | A C runtime can remain. A portable seed plus a small runtime is coherent. |
| Nim | A Pascal-derived compiler is translated into C; `koch boot` rebuilds it; C sources must be refreshed for new platforms ([Nim internals](https://nim-lang.org/docs/intern.html)). | A compiled seed can work, but it creates compatibility and platform maintenance. |
| V | A C snapshot builds `v`; later builds compile the compiler with itself ([V README](https://github.com/vlang/v/blob/master/README.md)). | A fast C seed is possible. Keep multi-hop semantic tests so old snapshots do not quietly become a second language. |
| Rattle | AnTT built from Rust builds a slow compiler; later stages build optimized compilers, and the final two must match bytes ([Rattle bootstrap](../rattle/rattle/bootstrap/README.md)). | Fixed point is valuable. A multi-hour proof stack is too expensive for X's daily loop. |
| Zig | From-source bootstrap needs a C++ compiler, CMake, Python, and LLVM, Clang, and LLD sources ([zig-bootstrap](https://github.com/ziglang/zig-bootstrap)). | Self-hosted does not imply a small bootstrap if the backend depends on LLVM. C backend first. |
| Blood | The compiler is Blood source built from a pinned release seed; later builds prove a chain; Windows has a portable IR-derived bootstrap path ([docs](../blood/docs/compiler-workflow.md), [bootstrap driver](../blood/apps/bdev/main/bootstrap.blood)). | Keep bootstrap artifacts portable. Do not force user-facing syntax growth to wait for a seed release when compiler source can stay in a frozen kernel. |
| Gig | Stage 0 is Zig; self-hosting is a late phase and has not started ([README.md](../gig/README.md)). | Porting a library does not make a compiler self-hosted. |
| Hare | C and QBE build the C-written compiler; the standard library and tools are written in Hare ([Hare bootstrap](https://harelang.org/documentation/install/bootstrap.html)). | Partial self-hosting can be honest. X chooses a stronger compiler-only milestone first. |

X's chain is S0 Python seed, S1 compiler written in X, S2 built by S1, and S3 built by S2. S2 and S3 must emit the same C and pass the same behavior suite. The normal compiler build after S1 no longer invokes Python. H4, direct native output without a C compiler, is a later project.

## Synthesis

X should adopt:

- Readable, brace-based flagship syntax from the Zig family, with no mandatory semicolons and no Rust lifetime vocabulary.
- A dialect seam from Rattle: many grammars, one typed core, explicit semantic lowering, per-module selection, and source-preserving positions.
- A small macro-free bootstrap kernel and an owned seed. Compiler source stays in that kernel; user-facing features grow outside it.
- A C backend first and a fixed-point gate. Later backends do not control the bootstrap.
- C ABI exports, C headers, and a C-runtime trust boundary. C compatibility does not mean C++ compatibility.
- Python via CPython embedding and launchers, with a typed static Python-like dialect as a separate proof of the grammar seam.
- Checked default arithmetic, checked indexing, no null, no exceptions in core, no GC in X core, and explicit unsafe paths.
- Simple checked generics, algebraic data, exhaustive matching, explicit allocators, and deterministic ownership after bootstrap.
- A single toolchain command, canonical formatting, stable diagnostics, and an agent skill written from tested facts.

X should reject:

- Rust's surface complexity as the only grammar.
- A proof assistant as a prerequisite for ordinary code.
- Forking a large compiler, adding ownership before bootstrap, or porting a large library before self-hosting.
- Multiple memory modes chosen per program, GC-only core, JIT-default execution, and a Python-superset promise.
- C undefined behavior, textual macros, C++ template metaprogramming, and C++ ABI compatibility.
- Dialect policy read by backends, mutable global compiler state, and unbounded plugin trust.

X's hardest requirements are not independent. Self-hosting pushes toward a small kernel. Dialects push toward one canonical core. Python pushes toward a runtime boundary with different ownership and errors. Performance pushes toward checks that disappear when proven redundant. AI-agent use pushes toward diagnostics and deterministic builds. The plan resolves these by ordering them: freeze the kernel and core semantics, prove the C/Python boundaries in the seed, reach the fixed point, then grow the full language around the verified seam.
