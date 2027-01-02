# Python runtime

This is the third runnable slice of M4: an original-source Python subset runs without CPython on an interpreter and runtime written in X0. The current slice adds lists and tuples, indexing, list `append`, container truthiness/equality/ordering/repr, `bool()`, `for` over lists/tuples/strings, and `break`/`continue` to the earlier integer, string, function and range profile. It does not yet implement the full Python language, Python dynamic Core operations, the CPython C ABI, binary wheels or an H2 native toolchain.

The runtime has two tracked modules:

- [python/bigint.x](../python/bigint.x) implements arbitrary-precision signed integers in base 1,000,000,000 limbs. It provides canonical zero and sign handling, addition, subtraction, multiplication, binary exponentiation with non-negative `i64` exponents, comparison, exponent conversion and Python floor division/modulo.
- [python/run.x](../python/run.x) splits original Python source into indented logical lines, removes comments outside strings, parses expressions, statements, top-level functions, containers and loops with a recursive-descent parser over recursive `Expr`/`Stmt` enums, and evaluates the tree with call-frame environments, a function table and `PyVal` values backed by `Big` and list/tuple payload arrays.

The same runtime runs on three existing execution paths. It does not add a new backend or new Core operations:

```text
python -X utf8 -B -m bootstrap.s0 python/run.x examples/python/arithmetic.py
python -X utf8 -B -m bootstrap.s0 compiler/run.x python/run.x examples/python/arithmetic.py
python -X utf8 -B tools/build_native.py python/run.x py.exe
py.exe examples/python/arithmetic.py
```

The first command uses the Python-hosted S0 seed directly, the second runs the checked X Core interpreter, and the third compiles the same runtime to a Windows x86-64 executable through the native LLVM backend. In all three paths `arg(0)` is the `.py` file to execute; the runtime reads it with `read_file`, evaluates it and returns status `0`.

## Supported profile

The tracked tests and examples cover this profile:

- Source layout: blank lines, full-line and trailing `#` comments outside string literals, four-space indentation, multiple statements nested by indentation, `pass`, and top-level execution.
- Literals and values: arbitrary-precision decimal integers, single- and double-quoted strings with `\n`, `\t`, `\r`, `\\`, `\'`, `\"` and `\0` escapes, `True`, `False` and `None`; list literals `[]` and `[e1, e2, ...]` with an optional trailing comma; tuple literals `()`, `(e,)` and `(e1, e2, ...)`; nested lists, tuples and strings.
- Statements: name assignment, list index assignment `target[index] = expr`, expression statements, `print(...)` with zero or more arguments, `if` / `elif` / `else`, `while`, top-level `def name(params):` definitions, `return expr` and bare `return`, `for name in <expr>:` loops over `range(...)`, lists, tuples and strings, `break`, `continue`, and `pass`.
- Expressions: names, parentheses, unary `-`, `+` and `not`; `**` with right associativity and tighter binding than unary minus (`-2**2 == -4`, `2**3**2 == 512`); `*`, `//`, `%`, `+` and `-`; comparisons `<`, `<=`, `>`, `>=`, `==`, `!=`; short-circuit `and` / `or` returning the deciding operand; string concatenation with `+`; indexing `obj[index]` on lists, tuples and strings; the list method call `xs.append(v)`; calls to `print`, `len(str | list | tuple)`, `str(value)`, `bool([value])` and user-defined functions.
- Semantics: Python truthiness (`None`, `False`, `0`, `""`, `[]` and `()` are false; everything else is true); Python floor `//` and `%` for all sign combinations; arbitrary-precision results; `**` supports `0**0 == 1` and arbitrary-precision exponentiation. `print` separates arguments with one space, ends the line with a newline, and itself returns `None`; unused expression results are discarded.

The runtime also accepts a few tested extensions beyond that minimum profile: chained comparisons and chained `and` / `or`, boolean/integer arithmetic (`True + 1 == 2`), string ordering and repetition (`"ab" * 3`), `str(value)`, `len` counting UTF-8 code points, semicolon-separated statements, inline suites after `:`, and a parenthesis-less `print` statement form (not valid Python 3). The extension cases are covered by `extras.py` in [tests/test_python_runtime.py](../tests/test_python_runtime.py).

## Lists, tuples and indexing

`PyList([PyVal])` and `PyTuple([PyVal])` hold arrays of dynamic values. Lists are mutable with reference semantics: assigning a list to another name shares the same list, so `append` and item assignment through an alias are visible through every alias. Tuple display arrays are immutable from Python code. Lists and tuples nest arbitrarily.

- `obj[index]` reads a list, tuple or string. Indices may be integers or booleans acting as `0`/`1`; negative indices count from the end (`obj[-1]`). Reads chain, so `rows[i][j]` works. An out-of-range or non-integer index is a runtime error.
- `target[index] = value` assigns a list element for any list-valued target expression, including nested targets such as `nested[0][1] = value`. Lists are mutated in place so aliases observe the write. Assignment to a tuple or string element, or to a non-list, is a runtime error. The right-hand side is evaluated before the target and index, matching Python's assignment order.
- `len(obj)` returns the number of elements for lists and tuples and the number of UTF-8 code points for strings. String indexing returns one code-point string.
- `xs.append(v)` is the only method call in this slice. It evaluates `xs` and its argument once, appends in place, and returns `None`; calling it on a non-list or with the wrong arity is a runtime error.
- Empty lists and tuples are false and non-empty containers are true. `bool()` returns `False` with no argument and the truthiness of its single argument otherwise.
- `==` and `!=` compare lists structurally with lists and tuples structurally with tuples, recursively. A list never equals a tuple; containers never equal scalars.
- `<`, `<=`, `>` and `>=` compare two lists or two tuples lexicographically, using numeric, string and nested-container order for the first unequal element. Mixed element types that Python cannot order are a runtime error; comparing a list with a tuple for order is also a runtime error.
- Container `print`/`str` uses Python-style repr: lists render as `[1, 2, 'a']`, tuples as `(1,)` or `(1, 2)`, and nesting is recursive. Strings inside containers are single-quoted and escaped; a string containing `'` but no `"` uses double quotes, as CPython does. Backslash, the active quote, `\n`, `\r`, `\t` and ASCII control code points below 32 or 127 are escaped (`\xNN` for the latter). Top-level strings still print bare through `print("a")` and `str("a")`.

## Functions, scopes and loops

A top-level `def name(a, b):` parses zero or more positional parameters and an indented or inline body. Definitions execute in source order and append a `PyFunction` to the runtime's function table; calls resolve the latest matching function at call time, so recursion and forward references to functions defined before the call work. A call evaluates arguments left-to-right, checks arity, pushes a fresh local environment at the next frame depth, executes the body and returns its value, or `None` when the body falls through or executes bare `return`. Wrong arity, an unknown function name, a top-level `return` and a non-iterable `for` header are reported as runtime errors.

Name lookup reads the current call frame first and then module globals (frame 0). Assignment writes to the current frame, so parameters and function locals do not overwrite module globals. `return` inside nested `if`, `while` and `for` blocks stops the remaining body and unwinds through any enclosing call; a return flag and value are saved, reset and restored around nested calls. Because lookup is dynamic read-locals-then-globals, a function that reads a global and then assigns the same name sees the global on the earlier read; Python's compile-time local determination would raise `UnboundLocalError` there.

`for name in <expr>:` evaluates its header once at loop entry. A literal `range(...)` call accepts `range(stop)`, `range(start, stop)` and `range(start, stop, step)` with a nonzero positive or negative step and iterates arbitrary-precision integer values. Any other expression is evaluated once and must produce a list, tuple or string: lists and tuples yield their elements, and strings yield one-character strings in code-point order. An empty iterable runs the body zero times. The loop variable is an ordinary binding in the current frame (so a loop in a function does not change a module global of the same name), nested loops and returns inside loops work, and the loop variable keeps its last value after normal completion or break.

List iteration holds the list reference and reads its current length for each next index, so elements appended during iteration are visited, matching CPython's list iterator for append. Tuple iteration uses the fixed tuple and string iteration walks code points. `range` is recognised only as a literal call in a `for` header, not as a general iterator or value; `for` has no `else` clause, and tuple-unpacking targets (`for a, b in ...`) are not supported yet.

`break` and `continue` work in `while` and `for` bodies and inside nested `if` blocks. Each loop consumes only the innermost flag: an inner loop's `break` exits that loop and an inner loop's `continue` continues it without disturbing outer loops; `continue` in a `for` loop advances to the next element, and `continue` in a `while` loop re-evaluates the condition. `return` still propagates through loops and calls. `break` or `continue` outside a loop is a runtime error (`python: error: 'break' outside loop` or `... 'continue' outside loop`, status 1); a call resets and restores loop-control state, so a callee's stray `break` cannot break the caller's loop.

## Big integers

`Big(limbs: [i64], neg: bool)` stores little-endian base-1,000,000,000 limbs, least significant first. Zero is an empty limb array with `neg = false`; non-zero values have no trailing zero limb and canonical sign. Operations allocate fresh limb arrays and never mutate their inputs.

`big_add`, `big_sub`, `big_mul` and `big_pow` combine magnitudes and signs; intermediates fit signed `i64` because a schoolbook product digit plus carry is below `10^18 + 10^9`. `big_from_i64` divides negative values directly so `i64` minimum never needs negation. `big_pow` handles negative bases, `0**0 = 1` and non-negative exponents; `big_exponent_i64` returns `-1` for negative exponents or values outside `i64`.

`big_divmod` divides magnitudes limb by limb in base 1e9: for each high-to-low limb it computes `r = r * 1e9 + a[i]`, finds the quotient digit in `0..999999999` by binary search with a scalar multiply and magnitude comparison, subtracts `b * digit`, then reverses the quotient digits. For negative operands it applies Python's floor rule: when signs differ and the remainder is nonzero, the quotient magnitude increases by one and is negated, and the remainder takes the divisor's sign.

## Values and evaluation

`PyVal` has six variants: `PyInt(Big)`, `PyBool(bool)`, `PyStr(str)`, `PyNone`, `PyList([PyVal])` and `PyTuple([PyVal])`. Integers are always `Big`; booleans participate as `0`/`1` in arithmetic and numeric comparisons, matching Python's `True == 1` and `True < 2`. Strings are X UTF-8 strings, whose `len` and character access count Unicode code points; comparison uses code-point order. Equality is numeric across `int`/`bool`, structural for strings, lists and tuples, and true for `None` against `None`.

Evaluation walks the AST recursively. `and` and `or` evaluate the left operand first and skip the right operand when its result is already decided, returning the deciding operand rather than a coerced boolean. `if` / `elif` / `else` tests truthiness in order; `while` and `for` re-evaluate their condition or advance their iterable after each body execution. The environment uses an array of call frames indexed by depth: frame 0 holds module globals, each call gets a fresh local frame, and later assignment updates an existing binding in that frame. A flow cell (0 normal, 1 break, 2 continue) and a loop-depth counter carry loop control through nested blocks and are saved and reset around calls.

## Verification

[tests/test_python_runtime.py](../tests/test_python_runtime.py) builds `python/run.x` once through `tools/build_native.py` and runs eleven embedded scripts under S0 direct, the Core interpreter and the native executable. Every case asserts status `0`, exact stdout and empty stderr. The eleven tests pass in **218.726 s** wall time on the pinned machine in the third-slice verification run, including the CPython oracle check. A separate error test runs eleven failure scripts under all three paths and checks status `1`, empty stderr, preserved prior stdout and a `python: error:` line.

The embedded scripts cover large integers and floor division across sign combinations, `2**100`, `0**0`, `30!` in a `while` loop, truthiness and `if`/`elif`/`else`, strings and escapes, comments, multiple `print` arguments, zero-argument `print`, precedence and associativity, short-circuit side effects, the extended forms, user-defined functions and recursion (`add`, `fact(10)`, `fib(10)`), return inside `if`/`while`/`for`, local parameters and module globals, argument evaluation order, `for` over one-, two- and three-argument `range` including negative steps, nested loops, an empty range, loop-variable scoping inside a function, list and tuple literals with nesting, negative indexing, aliased mutation, `append` and index assignment, nested index assignment, `len`, truthiness, equality and lexicographic ordering, string indexing with non-ASCII code points, Python-style container repr and string quoting, `for` over list/tuple/string, append-during-iteration, `break`/`continue` in nested loops and across calls, and return values from loops.

The oracle test checks that the independent CPython 3.12.10 oracle at `.recon/python312/python.exe` produces the same expected stdout and status for every embedded script when it is available; the check is skipped when the oracle is absent and `X_PYTHON312` can point to another CPython executable. The host interpreter used for the test driver is CPython 3.14.7. The error test is a runtime-profile check, not an oracle comparison of CPython traceback text.

An independent scratch probe suite under the ignored `.audit/` area ran 21 original scripts (8 success, 11 runtime-error and 2 semantic-observation scripts) through S0, Core and native paths: 63 checks, 0 failures. It covered nested containers, alias mutation, nested index assignment, errors, repr quoting/escapes, `bool()`, iteration over empty and Unicode iterables, nested break/continue/return, and confirmed that list ordering and append-during-iteration match CPython 3.12.10 on all three paths.

Two original scripts are tracked as examples: [examples/python/arithmetic.py](../examples/python/arithmetic.py) prints a 31-digit sum, floor-division pairs with negative operands and `2**100`; [examples/python/control.py](../examples/python/control.py) prints a loop total, a two-line string and boolean/`None` formatting. Both match CPython 3.12.10 output after newline normalization on all three paths.

A separate scratch harness exercised the BigInt module directly with 2,854 checks (628 value checks, 58 decimal round trips, exhaustive small floor divisions and large CPython-checked divisions) and no failures; that harness lives under the ignored `.audit/` area and is not part of the tracked suite.

Windows note: the native X runtime's `print` emits a line feed (`\n`) between lines, while the Python-hosted S0 and Core interpreter paths and CPython's Windows text mode translate `\n` to `\r\n` on raw stdout. The tests capture text with universal newline translation, so they compare the logical lines and spaces.

## Performance baseline

[tools/python_perf.py](../tools/python_perf.py) builds `python/run.x` through the native backend and measures three original scripts under the native X runtime and the CPython 3.12.10 oracle: [startup.py](../benchmarks/python/startup.py) (minimal startup), [loop.py](../benchmarks/python/loop.py) (a `for`/`range` loop with arithmetic in one user function) and [calls.py](../benchmarks/python/calls.py) (the same arithmetic with one user-defined function call per iteration). All three produce the expected output (empty, `15000149995`, `15000149995`). The harness uses fresh processes, one warmup pair, 15 interleaved pairs for startup and 7 for loop/calls (ABBA order), pins the host to logical CPU 0 with `psutil`, records raw samples and peaked working sets, and writes [benchmarks/results/python-report.json](../benchmarks/results/python-report.json). The final report took 19.735 s; the native runtime executable was 292,864 bytes (SHA-256 `135cb8757e2ed63e…`, built in 8.84 s). This baseline was recorded before the third slice and measures startup, an integer/range loop and calls only; container workloads are not yet benchmarked.

| Workload (100,000 loop iterations) | X native median | CPython 3.12.10 median | X / CPython [95% CI] | Net of startup X / CPython | Peak working set X / CPython |
| --- | ---: | ---: | ---: | ---: | ---: |
| `startup` | 4.031 ms | 14.304 ms | 0.282 [0.271, 0.292] | — | 4.2 MB / 10.2 MB |
| `loop` | 580.080 ms | 23.184 ms | 25.021 [23.879, 26.816] | 576.050 ms / 8.880 ms (64.87×) | 700.4 MB / 10.3 MB |
| `calls` | 666.750 ms | 23.509 ms | 28.362 [26.970, 30.833] | 662.719 ms / 9.205 ms (72.00×) | 766.5 MB / 10.3 MB |

The difference between `calls` and `loop` is about 86.67 ms for X and 0.325 ms for CPython over 100,000 calls, or roughly **0.87 µs versus 0.003 µs per user call** (a median-difference approximation). Process startup is cheaper for the native X executable because it does not load CPython, but executing this interpreted Python subset is about 25–28× slower than CPython and allocates heavily: the X runtime keeps heap values and BigInt arrays without reclaiming them, so peak working set reaches about 700–767 MB while CPython stays near 10 MB. The measurements cover the generic AST interpreter only; they do not measure native wheels, NumPy, PyTorch, a model pipeline or guarded specialization. No claim of Python performance superiority is made here.

## Diagnostics and limits

The runtime reports errors without Python tracebacks:

- no script argument: `usage: run.x FILE.py` on stdout and status `2`;
- missing file: `python: can't open file 'PATH'` on stdout and status `1`;
- syntax error: `SyntaxError: MESSAGE` on stdout and status `2`;
- evaluation error: `python: error: MESSAGE` on stdout and status `1`.

Function arity errors, unknown function names, top-level `return`, invalid `range` arguments, non-iterable `for` headers, out-of-range or non-integer indices, item assignment to tuples/strings/non-lists, invalid `append` calls, and `break`/`continue` outside loops are evaluation errors in this same style. Messages are emitted with X `print` because S0 has no stderr. They are not CPython error classes, locations or tracebacks.

This slice does **not** support true division `/` (it reports `SyntaxError: true division is not supported`), floating point, complex numbers, negative exponents (`**` requires a non-negative `i64` exponent and reports a runtime error otherwise), classes, dictionaries, sets, slicing, comprehensions or generators, arbitrary attributes or methods beyond `.append`, imports, augmented or chained assignment, exceptions, tracebacks, f-strings, multi-line string literals, conditional expressions, `is`/`in` operators, or a standard library. Lists have reference semantics with no list/tuple concatenation or repetition operators; tuple and string items are read-only. Functions are top-level only and positional-only: there are no closures, nested local function definitions, defaults, `*args`/`kwargs`, annotations, `global`/`nonlocal`, `for`/`while` `else` clauses or tuple-unpacking targets; duplicate parameter names are not rejected. `range` is not a first-class value or general iterator. Its indentation accepts any consistent leading spaces with a tab counted as four, not only strict four-space multiples, and it parses one physical line at a time. `print` formats values like `str()` rather than Python `repr()`, so top-level strings print unquoted while containers use repr; container repr escapes ASCII controls and leaves other code points literal, whereas CPython also escapes some non-printable Unicode characters. Script paths are passed as X strings; the tests use ASCII paths and UTF-8 source.

Deep Python recursion is bounded by the Core interpreter's 64-frame X call-stack limit: `fact(11)` and `fib(11)` pass under `compiler/run.x`, while `fact(12)` and `fib(12)` hit the pre-existing `X-RUNTIME-DEPTH` fault; S0 and the native executable have much more headroom. Deeply nested non-recursive expressions have the same limit; a probe with ten nested parentheses passes under `compiler/run.x`, while twelve hit it.

There are no Python dynamic Core operations yet: the Python runtime is an X program interpreted or compiled through the existing backend. There is no CPython C ABI, embedding API, wheel loading, model pipeline or garbage collector. It is a partial M4 slice, not a replacement for CPython.
