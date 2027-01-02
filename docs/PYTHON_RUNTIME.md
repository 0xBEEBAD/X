# Python runtime

This is the second runnable slice of M4: an original-source Python subset runs without CPython on an interpreter and runtime written in X0. The current slice adds top-level user-defined functions, `return`, local call frames, recursion and `for ... in range(...)` loops to the first profile. It does not yet implement the full Python language, Python dynamic Core operations, the CPython C ABI, binary wheels or an H2 native toolchain.

The runtime has two tracked modules:

- [python/bigint.x](../python/bigint.x) implements arbitrary-precision signed integers in base 1,000,000,000 limbs. It provides canonical zero and sign handling, addition, subtraction, multiplication, binary exponentiation with non-negative `i64` exponents, comparison, exponent conversion and Python floor division/modulo.
- [python/run.x](../python/run.x) splits original Python source into indented logical lines, removes comments outside strings, parses expressions, statements, top-level functions and loops with a recursive-descent parser over recursive `Expr`/`Stmt` enums, and evaluates the tree with call-frame environments, a function table and `PyVal` values backed by `Big`.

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
- Literals and values: arbitrary-precision decimal integers, single- and double-quoted strings with `\n`, `\t`, `\\`, `\'` and `\"` escapes, `True`, `False` and `None`.
- Statements: name assignment `name = expr`, expression statements, `print(...)` with zero or more arguments, `if` / `elif` / `else`, `while`, top-level `def name(params):` definitions, `return expr` and bare `return`, and `for name in range(...):` loops.
- Expressions: names, parentheses, unary `-`, `+` and `not`; `**` with right associativity and tighter binding than unary minus (`-2**2 == -4`, `2**3**2 == 512`); `*`, `//`, `%`, `+` and `-`; comparisons `<`, `<=`, `>`, `>=`, `==`, `!=`; short-circuit `and` / `or` returning the deciding operand; string concatenation with `+`; calls to `print`, `len(str)`, `str(value)` and user-defined functions.
- Semantics: Python truthiness (`None`, `False`, `0` and `""` are false; everything else is true); Python floor `//` and `%` for all sign combinations; arbitrary-precision results; `**` supports `0**0 == 1` and arbitrary-precision exponentiation. `print` separates arguments with one space, ends the line with a newline, and itself returns `None`; unused expression results are discarded.

The runtime also accepts a few tested extensions beyond that minimum profile: chained comparisons and chained `and` / `or`, boolean/integer arithmetic (`True + 1 == 2`), string ordering and repetition (`"ab" * 3`), `str(value)`, `len` counting UTF-8 code points, semicolon-separated statements, inline suites after `:`, and a parenthesis-less `print` statement form (not valid Python 3). The extension cases are covered by `extras.py` in [tests/test_python_runtime.py](../tests/test_python_runtime.py).

## Functions, scopes and loops

A top-level `def name(a, b):` parses zero or more positional parameters and an indented or inline body. Definitions execute in source order and append a `PyFunction` to the runtime's function table; calls resolve the latest matching function at call time, so recursion and forward references to functions defined before the call work. A call evaluates arguments left-to-right, checks arity, pushes a fresh local environment at the next frame depth, executes the body and returns its value, or `None` when the body falls through or executes bare `return`. Wrong arity, an unknown function name, a top-level `return` and a non-range `for` header are reported as runtime errors.

Name lookup reads the current call frame first and then module globals (frame 0). Assignment writes to the current frame, so parameters and function locals do not overwrite module globals. `return` inside nested `if` and `while` blocks stops the remaining body and unwinds through any enclosing call; a return flag and value are saved, reset and restored around nested calls. Because lookup is dynamic read-locals-then-globals, a function that reads a global and then assigns the same name sees the global on the earlier read; Python's compile-time local determination would raise `UnboundLocalError` there.

`for name in range(...)` evaluates `range` arguments once at loop entry, accepts `range(stop)`, `range(start, stop)` and `range(start, stop, step)` with a nonzero positive or negative step, and iterates arbitrary-precision integer values. The loop variable is an ordinary binding in the current frame (so a loop in a function does not change a module global of the same name), nested loops and returns inside loops work, and the loop variable keeps its last value after normal completion. `range` is recognised only as a literal call in a `for` header, not as a general iterator or value, and `for` has no `else` clause.

## Big integers

`Big(limbs: [i64], neg: bool)` stores little-endian base-1,000,000,000 limbs, least significant first. Zero is an empty limb array with `neg = false`; non-zero values have no trailing zero limb and canonical sign. Operations allocate fresh limb arrays and never mutate their inputs.

`big_add`, `big_sub`, `big_mul` and `big_pow` combine magnitudes and signs; intermediates fit signed `i64` because a schoolbook product digit plus carry is below `10^18 + 10^9`. `big_from_i64` divides negative values directly so `i64` minimum never needs negation. `big_pow` handles negative bases, `0**0 = 1` and non-negative exponents; `big_exponent_i64` returns `-1` for negative exponents or values outside `i64`.

`big_divmod` divides magnitudes limb by limb in base 1e9: for each high-to-low limb it computes `r = r * 1e9 + a[i]`, finds the quotient digit in `0..999999999` by binary search with a scalar multiply and magnitude comparison, subtracts `b * digit`, then reverses the quotient digits. For negative operands it applies Python's floor rule: when signs differ and the remainder is nonzero, the quotient magnitude increases by one and is negated, and the remainder takes the divisor's sign.

## Values and evaluation

`PyVal` has four variants: `PyInt(Big)`, `PyBool(bool)`, `PyStr(str)` and `PyNone`. Integers are always `Big`; booleans participate as `0`/`1` in arithmetic and numeric comparisons, matching Python's `True == 1` and `True < 2`. Strings are X UTF-8 strings, whose `len` and character access count Unicode code points; comparison uses code-point order. Equality is numeric across `int`/`bool`, structural for strings, and true for `None` against `None`.

Evaluation walks the AST recursively. `and` and `or` evaluate the left operand first and skip the right operand when its result is already decided, returning the deciding operand rather than a coerced boolean. `if` / `elif` / `else` tests truthiness in order; `while` and `for` re-evaluate their condition or advance their range after each body execution. The environment uses an array of call frames indexed by depth: frame 0 holds module globals, each call gets a fresh local frame, and later assignment updates an existing binding in that frame.

## Verification

[tests/test_python_runtime.py](../tests/test_python_runtime.py) builds `python/run.x` once through `tools/build_native.py` and runs nine embedded scripts under S0 direct, the Core interpreter and the native executable. Every case asserts status `0`, exact stdout and empty stderr. The eight tests pass in **116.680 s** wall time on the pinned machine in the dedicated round 19 run, and also pass in the final 92-test suite.

The scripts cover large integers and floor division across sign combinations, `2**100`, `0**0`, `30!` in a `while` loop, truthiness and `if`/`elif`/`else`, strings and escapes, comments, multiple `print` arguments, zero-argument `print`, precedence and associativity, short-circuit side effects, the extended forms, user-defined functions and recursion (`add`, `fact(10)`, `fib(10)`), return inside `if`/`while`/`for`, local parameters and module globals, argument evaluation order, `for` over one-, two- and three-argument `range` including negative steps, nested loops, an empty range, and loop-variable scoping inside a function. `tests/test_python_runtime.py` also checks that the independent CPython 3.12.10 oracle at `.recon/python312/python.exe` produces the same expected stdout when it is available; the check is skipped when the oracle is absent and `X_PYTHON312` can point to another CPython executable. The host interpreter used for the test driver is CPython 3.14.7.

Two original scripts are tracked as examples: [examples/python/arithmetic.py](../examples/python/arithmetic.py) prints a 31-digit sum, floor-division pairs with negative operands and `2**100`; [examples/python/control.py](../examples/python/control.py) prints a loop total, a two-line string and boolean/`None` formatting. Both match CPython 3.12.10 output after newline normalization on all three paths.

A separate scratch harness exercised the BigInt module directly with 2,854 checks (628 value checks, 58 decimal round trips, exhaustive small floor divisions and large CPython-checked divisions) and no failures; that harness lives under the ignored `.audit/` area and is not part of the tracked suite.

Windows note: the native X runtime's `print` emits a line feed (`\n`) between lines, while the Python-hosted S0 and Core interpreter paths and CPython's Windows text mode translate `\n` to `\r\n` on raw stdout. The tests capture text with universal newline translation, so they compare the logical lines and spaces.

## Performance baseline

[tools/python_perf.py](../tools/python_perf.py) builds `python/run.x` through the native backend and measures three original scripts under the native X runtime and the CPython 3.12.10 oracle: [startup.py](../benchmarks/python/startup.py) (minimal startup), [loop.py](../benchmarks/python/loop.py) (a `for`/`range` loop with arithmetic in one user function) and [calls.py](../benchmarks/python/calls.py) (the same arithmetic with one user-defined function call per iteration). All three produce the expected output (empty, `15000149995`, `15000149995`). The harness uses fresh processes, one warmup pair, 15 interleaved pairs for startup and 7 for loop/calls (ABBA order), pins the host to logical CPU 0 with `psutil`, records raw samples and peaked working sets, and writes [benchmarks/results/python-report.json](../benchmarks/results/python-report.json). The final report took 19.735 s; the native runtime executable was 292,864 bytes (SHA-256 `135cb8757e2ed63e…`, built in 8.84 s).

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

Function arity errors, unknown function names, top-level `return`, invalid `range` arguments and `for` headers that are not a literal `range(...)` are evaluation or syntax errors in this same style. Messages are emitted with X `print` because S0 has no stderr. They are not CPython error classes, locations or tracebacks.

This slice does **not** support true division `/` (it reports `SyntaxError: true division is not supported`), floating point, complex numbers, negative exponents (`**` requires a non-negative `i64` exponent and reports a runtime error otherwise), classes, lists/tuples/dicts/sets, slicing, attributes, imports, augmented or chained assignments, exceptions, tracebacks, f-strings, multi-line string literals, conditional expressions or a standard library. Functions are top-level only and positional-only: there are no closures, nested local function definitions, defaults, `*args`/`kwargs`, annotations, `global`/`nonlocal`, `break`/`continue`, `for`/`while` `else` clauses or tuple targets; duplicate parameter names are not rejected. `range` is not a first-class value or general iterator. Its indentation accepts any consistent leading spaces with a tab counted as four, not only strict four-space multiples, and it parses one physical line at a time. `print` formats values like `str()` rather than Python `repr()`, so container formatting is absent. Script paths are passed as X strings; the tests use ASCII paths and UTF-8 source.

Deep Python recursion is bounded by the Core interpreter's 64-frame X call-stack limit: `fact(11)` and `fib(11)` pass under `compiler/run.x`, while `fact(12)` and `fib(12)` hit the pre-existing `X-RUNTIME-DEPTH` fault; S0 and the native executable have much more headroom. Deeply nested non-recursive expressions have the same limit; a probe with ten nested parentheses passes under `compiler/run.x`, while twelve hit it.

There are no Python dynamic Core operations yet: the Python runtime is an X program interpreted or compiled through the existing backend. There is no CPython C ABI, embedding API, wheel loading, model pipeline or garbage collector. It is a partial M4 slice, not a replacement for CPython.
