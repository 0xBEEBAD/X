from __future__ import annotations

import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_CLANG = Path(r"C:\Program Files\LLVM\bin\clang.exe")

SCRIPTS = {
    "arithmetic.py": (
        '''# arbitrary-precision integers and Python floor division
big = 10**30 + 1
print(big)
print(big * 3)
print(big // 7, big % 7)
print(-7 // 3, -7 % 3)
print(7 // -3, 7 % -3)
print(-7 // -3, -7 % -3)
print((-10**30) // 7, (-10**30) % 7)
print(10**30 // -7, 10**30 % -7)
print(2**100)
print(0**0)
''',
        "1000000000000000000000000000001\n"
        "3000000000000000000000000000003\n"
        "142857142857142857142857142857 2\n"
        "-3 2\n"
        "-3 -2\n"
        "2 -1\n"
        "-142857142857142857142857142858 6\n"
        "-142857142857142857142857142858 -6\n"
        "1267650600228229401496703205376\n"
        "1\n",
    ),
    "control.py": (
        '''# truthiness, branches, loops and comments
total = 0
i = 1
while i <= 10:
    if i % 2 == 0:
        total = total + i
    elif i == 1:
        pass
    else:
        total = total + 100
    i = i + 1
print(total)
if 0:
    print("no")
elif "":
    print("no")
elif None:
    print("no")
else:
    print("yes")
x = 0
if not x and "ok":
    print("truthy")
''',
        "430\nyes\ntruthy\n",
    ),
    "strings.py": (
        '''print("hello", "world")
print("line1\\nline2")
print("tab\\tend")
print("quote: \\" and apostrophe: '")
print("concat" + "-" + "enated")
print("hash # inside")  # trailing comment
print(True, False, None)
print(0 and print("never"))
print(1 or print("never"))
print(0 or "fallback")
print("a" and "b")
print(len("abc"))
print()
''',
        'hello world\n'
        'line1\nline2\n'
        'tab\tend\n'
        'quote: " and apostrophe: \'\n'
        'concat-enated\n'
        'hash # inside\n'
        'True False None\n'
        '0\n'
        '1\n'
        'fallback\n'
        'b\n'
        '3\n'
        '\n',
    ),
    "precedence.py": (
        '''print(-2**2)
print(2**3**2)
print((1 + 2) * 3)
print(2 * (3 + 4) - 5)
print(1 + 2 * 3 == 7)
print(1 < 2 and 3 > 2)
print(1 < 2 or print("never"))
print(not 0, not 1, not "")
print(10 - 3 - 2)
print(100 // 10 // 2)
''',
        "-4\n512\n9\n9\nTrue\nTrue\nTrue\nTrue False True\n5\n5\n",
    ),
    "factorial.py": (
        '''n = 1
i = 1
while i <= 30:
    n = n * i
    i = i + 1
print(n)
''',
        "265252859812191058636308480000000\n",
    ),
    "extras.py": (
        '''# extra supported forms
print(1 < 2 < 3, 1 < 2 > 3, 3 >= 3 == 3, 1 != 2 != 3)
print(not 0 == 1, not (0 == 1))
print(True + 1, False * 5, True == 1, False == 0, True < 2)
print("a" < "b", "abc" == "abc", "abc" < "abd")
print("ab" * 3, 3 * "xy", "ab" * 0, "ab" * -1)
print(str(123), str(True), str(None), str("x"))
print(len("héllo"))
x = 0
if x == 0: x = 5; print("inline", x)
else: print("no")
print("semi"); print("colon")
print("tab:\\tend", "bs:\\\\")
''',
        "True False True True\n"
        "True True\n"
        "2 0 True True True\n"
        "True True True\n"
        "ababab xyxyxy  \n"
        "123 True None x\n"
        "5\n"
        "inline 5\n"
        "semi\n"
        "colon\n"
        "tab:\tend bs:\\\n",
    ),
    "functions.py": (
        '''# User-defined functions, local scopes, recursion and return.
def add(a, b):
    return a + b

def fact(n):
    if n <= 1:
        return 1
    return n * fact(n - 1)

def fib(n):
    if n < 2:
        return n
    return fib(n - 1) + fib(n - 2)

def classify(n):
    if n < 0:
        return "negative"
    elif n == 0:
        return "zero"
    return "positive"

def maybe(flag):
    if flag:
        return 42

def early(n):
    i = 0
    while i < n:
        if i == 3:
            return i * 10
        i = i + 1
    return -1

def bare_return(n):
    if n == 1:
        return
    return n + 2

def outer_global(x):
    return x + base

base = 7
print(add(2, 3))
print(fact(10))
print(fib(10))
print(classify(-5), classify(0), classify(9))
print(maybe(True), maybe(False))
print(early(10), early(2))
print(bare_return(1), bare_return(2))
print(outer_global(5))
''',
        "5\n"
        "3628800\n"
        "55\n"
        "negative zero positive\n"
        "42 None\n"
        "30 -1\n"
        "None 4\n"
        "12\n",
    ),
    "function_calls.py": (
        '''# Argument evaluation order, local parameters and global reads.
def mark(x):
    print("mark", x)
    return x

def show(a, b, c):
    print("show", a, b, c)
    return a * 100 + b * 10 + c

def bump(n):
    n = n + 1
    return n

def mutate_global(n):
    return n + x

def bound():
    print("bound")
    return 3

x = 5
print(show(mark(1), mark(2), mark(3)))
print(bump(x), x)
print(mutate_global(10))
for i in range(bound()):
    print("iter", i)
''',
        "mark 1\n"
        "mark 2\n"
        "mark 3\n"
        "show 1 2 3\n"
        "123\n"
        "6 5\n"
        "15\n"
        "bound\n"
        "iter 0\n"
        "iter 1\n"
        "iter 2\n",
    ),
    "for_range.py": (
        '''# for loops over range with one, two and three arguments.
total = 0
for i in range(5):
    total = total + i
print(total)
sum2 = 0
for i in range(2, 6):
    sum2 = sum2 + i
print(sum2)
sum3 = 0
for i in range(10, 0, -2):
    sum3 = sum3 + i
print(sum3)
sum4 = 0
for i in range(0, 7, 3):
    print("step", i)
    sum4 = sum4 + i
print(sum4)
count = 0
for i in range(3):
    for j in range(4):
        count = count + 1
print(count)
empty = 0
for i in range(5, 5):
    empty = empty + 1
print(empty)
for k in range(3):
    pass
print(k)
def sum_to(n):
    s = 0
    for i in range(1, n + 1):
        s = s + i
    return s
def first_even(n):
    for i in range(n):
        if i % 2 == 0 and i > 0:
            return i
    return -1
print(sum_to(10))
print(first_even(7), first_even(1))
i = 99
def loop_local():
    for i in range(2):
        pass
    return i
print(loop_local(), i)
''',
        "10\n"
        "14\n"
        "30\n"
        "step 0\n"
        "step 3\n"
        "step 6\n"
        "9\n"
        "12\n"
        "0\n"
        "2\n"
        "55\n"
        "2 -1\n"
        "1 99\n",
    ),
}


def find_clang() -> Path | None:
    configured = os.environ.get("X_CLANG")
    if configured and Path(configured).is_file():
        return Path(configured)
    on_path = shutil.which("clang")
    if on_path:
        return Path(on_path)
    if DEFAULT_CLANG.is_file():
        return DEFAULT_CLANG
    return None


class XPythonRuntimeTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        if os.name != "nt":
            raise unittest.SkipTest("the Python runtime native build tests target Windows x86-64")
        if find_clang() is None:
            raise unittest.SkipTest("clang was not found; install LLVM or set X_CLANG")
        cls.temp = tempfile.TemporaryDirectory(prefix="x-python-runtime-")
        cls.work = Path(cls.temp.name)
        cls.exe = cls.work / "py.exe"
        completed = subprocess.run(
            [sys.executable, "-X", "utf8", "-B", "tools/build_native.py",
             "python/run.x", str(cls.exe)],
            cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace",
        )
        if completed.returncode != 0:
            raise AssertionError(
                f"building python/run.x failed with {completed.returncode}\n"
                f"stdout:\n{completed.stdout[-2000:]}\nstderr:\n{completed.stderr[-2000:]}"
            )
        cls.scripts = {}
        for name, (source, expected) in SCRIPTS.items():
            script = cls.work / name
            script.write_text(source, encoding="utf-8", newline="\n")
            cls.scripts[name] = (script, expected)

    @classmethod
    def tearDownClass(cls) -> None:
        cls.temp.cleanup()

    def run_s0(self, script: Path) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [sys.executable, "-X", "utf8", "-B", "-m", "bootstrap.s0", "python/run.x", str(script)],
            cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace",
        )

    def run_core_interpreter(self, script: Path) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [sys.executable, "-X", "utf8", "-B", "-m", "bootstrap.s0", "compiler/run.x",
             "python/run.x", str(script)],
            cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace",
        )

    def run_native(self, script: Path) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [str(self.exe), str(script)],
            cwd=self.work, capture_output=True, text=True, encoding="utf-8", errors="replace",
        )

    def assert_script(self, name: str) -> None:
        script, expected = self.scripts[name]
        for label, run in (
            ("S0", self.run_s0(script)),
            ("Core interpreter", self.run_core_interpreter(script)),
            ("native", self.run_native(script)),
        ):
            self.assertEqual(
                (run.returncode, run.stdout, run.stderr), (0, expected, ""),
                f"{name} under {label}: rc={run.returncode} stdout={run.stdout!r} stderr={run.stderr!r}",
            )

    def test_arithmetic_and_big_integers_match_profile_expectations(self) -> None:
        self.assert_script("arithmetic.py")

    def test_control_flow_truthiness_and_strings_match_profile_expectations(self) -> None:
        self.assert_script("control.py")
        self.assert_script("strings.py")

    def test_precedence_short_circuit_and_print_forms_match_profile_expectations(self) -> None:
        self.assert_script("precedence.py")

    def test_factorial_big_integer_loop_matches_profile_expectations(self) -> None:
        self.assert_script("factorial.py")

    def test_extended_runtime_forms_match_profile_expectations(self) -> None:
        self.assert_script("extras.py")

    def test_functions_returns_and_recursion_match_profile_expectations(self) -> None:
        self.assert_script("functions.py")
        self.assert_script("function_calls.py")

    def test_for_range_loops_match_profile_expectations(self) -> None:
        self.assert_script("for_range.py")

    def test_profile_expectations_match_cpython_312_oracle_when_available(self) -> None:
        configured = os.environ.get("X_PYTHON312")
        oracle = Path(configured) if configured else ROOT / ".recon" / "python312" / "python.exe"
        if not oracle.is_file():
            self.skipTest("independent CPython 3.12 oracle not available; set X_PYTHON312")
        with tempfile.TemporaryDirectory(prefix="x-python-oracle-") as temporary:
            folder = Path(temporary)
            for name, (source, expected) in SCRIPTS.items():
                script = folder / name
                script.write_text(source, encoding="utf-8", newline="\n")
                completed = subprocess.run(
                    [str(oracle), str(script)], cwd=folder, capture_output=True, text=True,
                    encoding="utf-8", errors="replace",
                )
                self.assertEqual((completed.returncode, completed.stdout, completed.stderr),
                                 (0, expected, ""), name)


if __name__ == "__main__":
    unittest.main()
