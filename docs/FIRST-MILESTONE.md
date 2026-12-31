# X language contract and conformance plan

M1 follows explicit approval of the [architecture](ARCHITECTURE.md). D1 specifies the observable rules of X0, High and Core, plus the first X-executed Python profile and its native extension ABI. D2 supplies independent test cases. The owner stops before implementing a parser, interpreter, compiler or runtime. Nothing is scheduled or authorized by this checklist.

## How to read this

One box is one unit of work. Each box names the evidence for its result. Check a box only when its evidence exists. D1 and D2 are proposed review units, not opened pull requests. The [roadmap](../PLAN.md#delivery-order) owns later milestones.

The operator reviews D1 before D2 and controls landing. If a repository and push permission are later provided, follow [the review-first stack playbook](../dsh-pstack/content/skills/poteto-mode/playbooks/autopilot-stack.md). For local review use the same order and dated evidence directories. No branch or remote exists for X today.

Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

## Program checklist

### Arm the program

- [ ] Confirm scope in writing. Start only after explicit approval of M1. If the operator separately requests an autonomous `/goal`, bound it to D1 and D2, the verification rule above and a handoff without merge. Do not start implementation.
- [ ] Record the starting revision. With Git, read the approved baseline with `git show origin/main:PLAN.md`. Otherwise save the original file hashes beside the report. Record which playbook revision applies.
- [ ] For an explicitly authorized unattended run only, agree a 30-minute audit cadence and a status message with the current unit, evidence and blockers. Do not arm a schedule as part of this plan. A hold stops all writes.

### Spawn owners

- [ ] Give the D1 owner only `spec/` and the D2 owner only `conformance/`. D2 starts against the reviewed D1 version. Return any change to a rule to the D1 owner.
- [ ] Assign independent reviewers for the source examples and expected results. Each records its own calculation before looking at another reviewer's answer.

### PR mechanics, for every PR

- [ ] Keep evidence separate from source. Record the change list and the exact revision reviewed. If GitHub is authorized, check `gh auth status`, use a D1 then D2 stack and review the diff before pushing. Otherwise hand back local changes only.
- [ ] Run the document and fixture checks below. Record the commands, inputs, outputs and tool versions. A missing command or missing control is a recorded gap, never a pass.

### Verdict and merge, for every PR

- [ ] Inspect each report against the same revision. A changed rule invalidates the dependent expected results. Only the operator can accept and land the reviewed units in order.

### Boot recipe, for every live lane

- [ ] Open the proposed documents and machine-readable fixtures from the reviewed checkout. Capture the revision, exact input, actual output and expected answer in `evidence/M1/<unit>/<lane>/`. The named images are captures of a rendered table or terminal result, not evidence that X runs.
- [ ] Use separate directories for the ten cases. The reference playbook names a model, not an X dependency. Use available reviewers in capacity-limited batches and record the actual tools. The real interfaces at M1 are Markdown, schemas and data files. Run the compiler and interoperability checks only in the later milestones that introduce them.

## Define observable language rules (D1)

**Depends on.** M0 design approval.

**Files.**

- [ ] Create `spec/x0.md`, `spec/dialects.md`, `spec/core.md`, `spec/high-v1.schema.json`, `spec/host.md`, `spec/python-profile.md` and `spec/python-abi.md`. Link each definition to a stable rule ID.

**Build.**

- [ ] Write the examples before the rules. Cover X, a small alternate static spelling and original Python. Show shared operations through different syntax and the intended difference between X truncating arithmetic and Python floor and true division. Specify UTF-8 positions and retain comments in each syntax tree.
- [ ] Define a minimal versioned High schema. Give every Core operation its operand types, normal result, possible faults, effects and cleanup rules. Include Python dynamic operations and their success or exception edges. Their static representation types describe runtime references, not Python object types. Distinguish invalid source from unknown proof obligations.
- [ ] Describe the X0 compiler manifest, host operations, ABI layouts and the buffer borrow contract. Separate the cold seed from the production Core interpreter and from the X-written Python runtime. For Python, state the 3.12 / Windows AMD64 / standard-GIL profile, pure-source execution, C API source compatibility and binary wheel compatibility as separate claims. Require X execution with CPython only as an oracle. Record target and toolchain assumptions.

**You see.**

- [ ] A reviewer can locate one rule each for X and Python division, Python arbitrary-precision integers, borrow release, overflow, dialect selection, no CPython fallback and plugin rejection, then predict exact results without a compiler. Save the annotated answers.

**Verify, unit.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] Parse the proposed schema with `python -m json.tool spec/high-v1.schema.json`. Check it against its declared JSON Schema metaschema using a pinned validator. Record both results. Parsing alone cannot demonstrate that the schema is sound.

**Verify, live.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked. Ten lanes on `grok-4.6-fast-xhigh` at the PR head are the reference playbook configuration. Use the boot recipe above for the actual review.

- [ ] Lane 1. Regression lane against trunk. Follow the old and new native paths. Save `native.png`. Pass when D1 needs no generated C and still names the C ABI owner. Record an absent baseline explicitly.
- [ ] Lane 2. Trace the X spelling of negative division. Save `quotient.png`. Pass when `-7 / 3` yields `-2` and the remainder is `-1`.
- [ ] Lane 3. Trace original Python division on X's intended path. Save `floor.png`. Pass when `-7 // 3` yields `-3`, `-7 % 3` yields `2`, and `-7 / 3` is true division. CPython defines the expected behavior but is not the executor.
- [ ] Lane 4. Follow a file named `demo.py` containing a `#lang` comment. Save `route.png`. Pass when it still uses X's built-in Python frontend and runtime, not CPython and not a static subset.
- [ ] Lane 5. Inspect a failed second buffer acquisition. Save `release.png`. Pass when the first export is released once with no escaping view.
- [ ] Lane 6. Trace a signed minimum divided by `-1` under `b != 0`. Save `overflow.png`. Pass when the overflow check remains.
- [ ] Lane 7. Check the X0 host operation list. Save `host.png`. Pass when no intrinsic performs resolution, optimization or LLVM emission for X.
- [ ] Lane 8. Give a plugin an unsupported operation version. Save `version.png`. Pass when validation refuses it before resolution and identifies its origin.
- [ ] Lane 9. Compare an immutable handle and an immutable view. Save `alias.png`. Pass when neither implies that foreign storage has no writable aliases.
- [ ] Lane 10. Identify the two comparison producers. Save `bootstrap.png`. Pass when S2 and S3 each run on the identical compiler inputs in fresh directories.

**Verify, perf.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] Metric. Measure time to locate the correct rule and its expected result for each of five lookup tasks. No compiler speed is being measured.
- [ ] Probe. Alternate the prior documents and D1 for different reviewers. Use identical prompts and record wrong answers as failures.
- [ ] Baseline. Time the previous plan first. If it has no answer, record missing coverage and time a lookup in a new rule separately.
- [ ] Rule. Fail on any wrong answer, a median lookup over 90 seconds, or a matched median regression over 20 percent. Without a baseline require each new rule to be locatable within 60 seconds and both references within 90 seconds. These are review budgets, not observations.

**Review gate.** The operator approves the source examples and language rules before D2.

- [ ] Provide the operator with the two syntax screenshots and a short video of the comparison if reviewing the proposed user interaction. Record explicit approval before landing.

**Merge.**

- [ ] Deliver the D1 evidence and exact revision to the operator. Begin D2 only on the accepted revision. No automatic merge.

## Write the independent conformance cases (D2)

**Depends on.** D1, with its approved rule IDs.

**Files.**

- [ ] Create `conformance/manifest.json`, paired `conformance/dialects/` cases, hand-written `conformance/high/` and `conformance/core/` cases, original-source `conformance/python/` expectations, and `conformance/interop/` specifications. Include `conformance/README.md` for replay instructions.

**Build.**

- [ ] Give each case a rule ID, source bytes, engine applicability, dependencies, expected value or fault, ordered effects and cleanup, and a span if relevant. Keep architecture-specific and Python-version-specific expectations separate. State whether a Python fixture is a language expectation, a host-only oracle observation or a future native-wheel test.
- [ ] Author the answers independently. Add an invalid or boundary case for every checked rule. Do not generate the reference answers by running the future compiler.

**You see.**

- [ ] A reviewer follows a rule to its positive and negative inputs and can explain why a deliberately wrong answer fails. Save the manifest and independent corrections together.

**Verify, unit.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] Run `python -m json.tool conformance/manifest.json` and validate every High and Python-profile fixture against D1. Record the failing property for each intentionally rejected case. Check unique IDs and that every referenced file exists.

**Verify, live.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked. Ten lanes on `grok-4.6-fast-xhigh` at the PR head are the reference playbook configuration. Use the boot recipe above for the actual review.

- [ ] Lane 1. Regression lane against trunk. Locate the paired division examples with and without D2. Save `pairs.png`. Pass when D2 adds independent expected answers for X truncation, Python floor/true division and the alternate static spelling, and records missing prior coverage.
- [ ] Lane 2. Look up an X and alternate-spelling addition pair with its hand-written High form. Save `sum.png`. Pass when all three require `19 + 23` to give `42`.
- [ ] Lane 3. Review Python's dynamic arithmetic and truth rules. Save `dynamic.png`. Pass when `10**30 + 1` has the literal expected arbitrary-precision result and a truthiness fixture does not assume every Python value fits an `i64`. Record the separate multibyte edit fixture and its stale-revision refusal.
- [ ] Lane 4. Inspect the arithmetic boundary pair. Save `checked.png`. Pass when one case faults and its explicitly wrapping counterpart has the literal wrapped value.
- [ ] Lane 5. Trace `false and side_effect()` in the fixture. Save `short.png`. Pass when the expected result is false with no call, and a true control records exactly one call.
- [ ] Lane 6. Trace an owner moved on one branch then read at the join. Save `move.png`. Pass when the rejected case includes both spans and a valid control reaches a defined return.
- [ ] Lane 7. Recompute the NumPy view and copy control from Appendix A. Save `buffer.png`. Pass when the expected live result is `23.0` and the copy stays `11.0`. This is host evidence for an expectation, not an X borrow.
- [ ] Lane 8. Run the plain Python fixture with an independent CPython as the host-only oracle. Save `script.png`. Pass when the documented argument list, streams and intentional status `7` match the literal expectations and the observed control. Do not count the CPython process as X execution.
- [ ] Lane 9. Review the C export example. Save `status.png`. Pass when successful zero and a failed call are distinguishable without guessing from a sentinel.
- [ ] Lane 10. Alter one expected output in a disposable copy. Save `counterexample.png`. Pass when the reviewer detects the exact difference using the rule and input without relying on another compiler.

**Verify, perf.** Tests alone are not sufficient verification. A PR is verified only when its unit, live, and perf boxes are all checked.

- [ ] Metric. Measure manifest parse time and total time to parse, open and validate all cases in the fixed D2 corpus.
- [ ] Probe. Alternate 30 runs of the same pinned validator on the same fixtures at baseline and head. Report startup separately. Record fixture count, bytes and median elapsed time.
- [ ] Baseline. Record the prior validator and corpus first. If either is absent, mark the comparison unavailable and time the added manifest parsing separately from the end-to-end check.
- [ ] Rule. Fail a matched median regression over 20 percent. For the first corpus of at most 100 small fixtures require a median under 100 ms for parsing and under 5 seconds for validation. Never extrapolate this to X performance.

**Review gate.** None. D2 is not review-gated.

**Merge.**

- [ ] Give the operator the D2 evidence alongside D1. Only the operator lands the reviewed stack. Stop before M2.

## Close the program

- [ ] Report checked and unchecked cases with their artifact locations, unresolved choices and the first rule that needs clarification. No implementation or performance claim follows from specification review.

## Appendix A. Prototype evidence

The following observations were made on Windows AMD64 using CPython 3.14.7 and NumPy 2.5.4. They concern the host only. The first target profile is Python 3.12 / Windows AMD64 / standard GIL; an independently installed CPython 3.12 is its test oracle, and the 3.14 observations here are provisional references, not results from that profile or from X. No X compiler, repository branch, commit or X benchmark exists for this review. Reproduce the view and copy distinction in Python:

```python
import numpy as np
a = np.array([1.0, 2.0], dtype=np.float64)
b = np.array([3.0, 4.0], dtype=np.float64)
view = memoryview(a).toreadonly()
copy = a.copy()
print(sum(x*y for x,y in zip(view,b)), np.dot(copy,b))
a[0] = 5.0
print(sum(x*y for x,y in zip(view,b)), np.dot(copy,b))
view.release()
```

Observed `11.0 11.0`, then `23.0 11.0`. Access after release raised `ValueError`. A strided view had stride 16 rather than 8. These controls distinguish the data layout and reveal stale copies. They do not prove that X can borrow an array. M5 additionally checks addresses, copy volume, a native wheel loaded by X and an actual X kernel call.

CPython's `ast.unparse(ast.parse(source))` discarded a trailing `# keep` comment in the review example. Keep original syntax for formatting. On `金额 = 1; total = 金额 + 2` the second `金额` occupied bytes `[20,26)`. Python `divmod(-7, 3)` returned `(-3, 2)`. These are reference observations for D1 and D2, not results from an X frontend or X Python runtime. A formatted Python source must preserve its own comments; X's formatter for X is a separate writer.

The host check found the Microsoft x64 linker and CPython 3.14 development headers. It did not find `opt`, `llc` or `lld-link` on `PATH`. The inspected Python environments lacked `torch` and `transformers`. Before M3 select a pinned LLVM distribution. Before M4 prepare an independent CPython 3.12 oracle and a clean environment with no CPython for the actual X execution check. Before M5 prepare matching Windows x64 wheels and an offline model fixture. None of these installations belongs to M1.

## Appendix B. Alternatives rejected

Do not derive the reference answers from generated LLVM IR. Do not use the interpreter as the sole oracle for source lowering. Keep one independent hand-authored case for every translation that both engines share. Do not use CPython's runtime output as the specification or as the executor of X's Python profile; a pinned independent oracle is evidence, and a recorded disagreement follows the profile decision. See the [architecture decisions](ARCHITECTURE.md#design-choices-and-remaining-risks).

## Appendix C. Risks

D1 may specify an X0 subset that cannot express a compiler without hidden host code. D2 may accidentally bless an implementation detail. Inspect the host list and mutate expected answers. D1's Python profile is a contract, not evidence that X has an object model or ABI. M4 must prove pure-source execution without CPython; M5 must prove the C API and wheel claims on recorded paths. A wheel may depend on CPython internal layouts not covered by its tag, so each tested path matters. There is no project CLI or control skill yet. M2 must add a real CLI verification path before claiming an end-to-end pass. An unavailable validator, wheel, oracle or target must be reported as unavailable. Never turn a skipped case into a pass.

## Appendix D. Links and reading list

Read the [architecture](ARCHITECTURE.md), [delivery order](../PLAN.md#delivery-order), [language survey](RESEARCH.md) and [repository evidence](../REPO_RESEARCH.md). Trace D1 against the chosen language examples. Have an independent reviewer challenge D2's expected results. Retain the rule revision and the evidence behind every acceptance decision.
