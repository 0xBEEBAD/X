# Python runtime

This is the first runnable slice of M4: an original-source Python subset runs without CPython on an interpreter and runtime written in X0. It does not yet implement the full Python language, Python dynamic Core operations, the CPython C ABI, binary wheels or an H2 native toolchain.

The runtime has two tracked modules:

- [python/bigint.x](../python/bigint.x) implements arbitrary-precision signed integers in base 1,000,000,000 limbs. It provides canonical zero and sign handling, addition, subtraction, multiplication, binary exponentiation with non-negative `i64` exponents, comparison, exponent conversion and Python floor division/modulo.
- [python/run.x](../python/run.x) splits original Python source into indented logical lines, removes comments outside strings, parses expressions and statements with a recursive-descent parser over recursive `Expr`/`Stmt` enums, and evaluates the tree with a `PyEnv` of names and `PyVal` values backed by `Big`.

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
- Statements: name assignment `name = expr`, expression statements, `print(...)` with zero or more arguments, `if` / `elif` / `else`, and `while`.
- Expressions: names, parentheses, unary `-`, `+` and `not`; `**` with right associativity and tighter binding than unary minus (`-2**2 == -4`, `2**3**2 == 512`); `*`, `//`, `%`, `+` and `-`; comparisons `<`, `<=`, `>`, `>=`, `==`, `!=`; short-circuit `and` / `or` returning the deciding operand; string concatenation with `+`; calls to `print` and `len(str)`.
- Semantics: Python truthiness (`None`, `False`, `0` and `""` are false; everything else is true); Python floor `//` and `%` for all sign combinations; arbitrary-precision results; `**` supports `0**0 == 1` and arbitrary-precision exponentiation. `print` separates arguments with one space, ends the line with a newline, and itself returns `None`; unused expression results are discarded.

The runtime also accepts a few tested extensions beyond that minimum profile: chained comparisons and chained `and` / `or`, boolean/integer arithmetic (`True + 1 == 2`), string ordering and repetition (`"ab" * 3`), `str(value)`, `len` counting UTF-8 code points, semicolon-separated statements, inline suites after `:`, and a parenthesis-less `print` statement form (not valid Python 3). The extension cases are covered by `extras.py` in [tests/test_python_runtime.py](../tests/test_python_runtime.py).

## Big integers

`Big(limbs: [i64], neg: bool)` stores little-endian base-1,000,000,000 limbs, least significant first. Zero is an empty limb array with `neg = false`; non-zero values have no trailing zero limb and canonical sign. Operations allocate fresh limb arrays and never mutate their inputs.

`big_add`, `big_sub`, `big_mul` and `big_pow` combine magnitudes and signs; intermediates fit signed `i64` because a schoolbook product digit plus carry is below `10^18 + 10^9`. `big_from_i64` divides negative values directly so `i64` minimum never needs negation. `big_pow` handles negative bases, `0**0 = 1` and non-negative exponents; `big_exponent_i64` returns `-1` for negative exponents or values outside `i64`.

`big_divmod` divides magnitudes limb by limb in base 1e9: for each high-to-low limb it computes `r = r * 1e9 + a[i]`, finds the quotient digit in `0..999999999` by binary search with a scalar multiply and magnitude comparison, subtracts `b * digit`, then reverses the quotient digits. For negative operands it applies Python's floor rule: when signs differ and the remainder is nonzero, the quotient magnitude increases by one and is negated, and the remainder takes the divisor's sign.

## Values and evaluation

`PyVal` has four variants: `PyInt(Big)`, `PyBool(bool)`, `PyStr(str)` and `PyNone`. Integers are always `Big`; booleans participate as `0`/`1` in arithmetic and numeric comparisons, matching Python's `True == 1` and `True < 2`. Strings are X UTF-8 strings, whose `len` and character access count Unicode code points; comparison uses code-point order. Equality is numeric across `int`/`bool`, structural for strings, and true for `None` against `None`.

Evaluation walks the AST recursively. `and` and `or` evaluate the left operand first and skip the right operand when its result is already decided, returning the deciding operand rather than a coerced boolean. `if` / `elif` / `else` tests truthiness in order; `while` re-evaluates its condition after each body execution. The environment stores parallel arrays of names and values and updates an existing binding in place, so later assignment changes the value observed by subsequent reads.

## Verification

[tests/test_python_runtime.py](../tests/test_python_runtime.py) builds `python/run.x` once through `tools/build_native.py` and runs six embedded scripts under S0 direct, the Core interpreter and the native executable. Every case asserts status `0`, exact stdout and empty stderr. The six tests pass in **44.576 s** on the pinned machine.

The scripts cover large integers and floor division across sign combinations, `2**100`, `0**0`, `30!` in a `while` loop, truthiness and `if`/`elif`/`else`, strings and escapes, comments, multiple `print` arguments, zero-argument `print`, precedence and associativity, short-circuit side effects, and the extended forms described above. `tests/test_python_runtime.py` also checks that the independent CPython 3.12.10 oracle at `.recon/python312/python.exe` produces the same expected stdout when it is available; the check is skipped when the oracle is absent and `X_PYTHON312` can point to another CPython executable. The host interpreter used for the test driver is CPython 3.14.7.

Two original scripts are tracked as examples: [examples/python/arithmetic.py](../examples/python/arithmetic.py) prints a 31-digit sum, floor-division pairs with negative operands and `2**100`; [examples/python/control.py](../examples/python/control.py) prints a loop total, a two-line string and boolean/`None` formatting. Both match CPython 3.12.10 output after newline normalization on all three paths.

A separate scratch harness exercised the BigInt module directly with 2,854 checks (628 value checks, 58 decimal round trips, exhaustive small floor divisions and large CPython-checked divisions) and no failures; that harness lives under the ignored `.audit/` area and is not part of the tracked suite.

Windows note: the native X runtime's `print` emits a line feed (`\n`) between lines, while the Python-hosted S0 and Core interpreter paths and CPython's Windows text mode translate `\n` to `\r\n` on raw stdout. The tests capture text with universal newline translation, so they compare the logical lines and spaces.

## Diagnostics and limits

The runtime reports errors without Python tracebacks:

- no script argument: `usage: run.x FILE.py` on stdout and status `2`;
- missing file: `python: can't open file 'PATH'` on stdout and status `1`;
- syntax error: `SyntaxError: MESSAGE` on stdout and status `2`;
- evaluation error: `python: error: MESSAGE` on stdout and status `1`.

Messages are emitted with X `print` because S0 has no stderr. They are not CPython error classes, locations or tracebacks.

This slice does **not** support true division `/` (it reports `SyntaxError: true division is not supported`), floating point, complex numbers, negative exponents (`**` requires a non-negative `i64` exponent and reports a runtime error otherwise), functions/`def`, classes, lists/tuples/dicts/sets, slicing, attributes, imports, augmented or chained assignments, exceptions, tracebacks, f-strings, multi-line string literals, conditional expressions or a standard library. Its indentation accepts any consistent leading spaces with a tab counted as four, not only strict four-space multiples, and it parses one physical line at a time. `print` formats values like `str()` rather than Python `repr()`, so container formatting is absent. Script paths are passed as X strings; the tests use ASCII paths and UTF-8 source. Deeply nested expressions can hit the Core interpreter's 64-frame call-depth limit: a probe with ten nested parentheses passes under `compiler/run.x`, while twelve hit the pre-existing `X-RUNTIME-DEPTH` fault; S0 and the native executable handle deeper nesting.

There are no Python dynamic Core operations yet: the Python runtime is an X program interpreted or compiled through the existing backend. There is no CPython C ABI, embedding API, wheel loading, model pipeline or garbage collector, and the runtime has not been benchmarked. It is a partial M4 slice, not a replacement for CPython.
