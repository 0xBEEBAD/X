from __future__ import annotations

import io
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from bootstrap.s0.checker import check as check_reference
from bootstrap.s0.diagnostics import XDiagnostic
from bootstrap.s0.loader import load
from bootstrap.s0.runtime import Interpreter


ROOT = Path(__file__).resolve().parents[1]
DIAGNOSTIC = re.compile(r"^.*:(\d+):(\d+): error\[([^\]]+)\]: (.*)$")


class XCheckerTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.program = load(ROOT / "compiler" / "checker.x")
        check_reference(cls.program)

    def run_x_checker(self, argument: str, cwd: Path) -> tuple[int, str]:
        output = io.StringIO()
        code = Interpreter(self.program, (argument,), cwd, output).run()
        return code, output.getvalue()

    def check_source(self, source: str) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            folder = Path(temporary)
            target = folder / "case.x"
            target.write_text(source, encoding="utf-8", newline="")
            code, output = self.run_x_checker(str(target), ROOT)
            try:
                check_reference(load(target))
                expected: tuple[object, ...] = ("ok",)
            except XDiagnostic as diagnostic:
                expected = (
                    diagnostic.code,
                    diagnostic.span.line,
                    diagnostic.span.column,
                    diagnostic.message,
                )
        if code == 0 and output == "ok\n":
            actual: tuple[object, ...] = ("ok",)
        else:
            match = DIAGNOSTIC.match(output.strip())
            self.assertIsNotNone(match, output)
            assert match is not None
            self.assertEqual(code, 1, output)
            actual = (match.group(3), int(match.group(1)), int(match.group(2)), match.group(4))
        self.assertEqual(actual, expected)

    def test_checker_accepts_the_examples(self) -> None:
        for relative in [
            "examples/hello.x",
            "examples/expr.x",
            "examples/modules/main.x",
            "examples/c_abi/kernels.x",
            "examples/c_abi/uses_helper.x",
            "compiler/checker.x",
            "compiler/loader.x",
            "compiler/run.x",
            "compiler/emit.x",
        ]:
            with self.subTest(path=relative):
                code, output = self.run_x_checker(relative, ROOT)
                self.assertEqual((code, output), (0, "ok\n"))

    def test_checker_matches_reference_on_valid_programs(self) -> None:
        cases = {
            "complex": '''
record Point(x: i64, y: i64)
record Bag(items: [i64], label: str, p: Point)
enum Tree { Leaf, Node(Tree, [Tree]) }
fn sum(xs: [i64]) i64 requires len(xs) >= 0 {
    var total = 0
    var i = 0
    while i < len(xs) { total = total + xs[i]; i = i + 1 }
    return total
}
fn main() i64 {
    let p = Point(x: 1, y: 2)
    var items: [i64] = []
    push(items, p.x + p.y)
    let bag = Bag(items: items, label: "b" + "ag", p: p)
    let xs = [1, 2, 3]
    xs[0] = 5
    print(sum(xs) + sum(bag.items))
    print(bag.p.x)
    let t = Tree.Node(Tree.Leaf, [Tree.Leaf])
    print(match t { Tree.Leaf => 0, Tree.Node(a, b) => len(b), })
    if true { print(1) } else if false { print(2) } else { print(3) }
    return 0
}
''',
            "shadowing": '''
fn main() i64 {
    let x = 1
    if true { let x = "inner"; print(x) }
    while false { var y = 2; y = 3 }
    print(x)
    return 0
}
''',
            "shadow parameter": 'fn f(x: i64) i64 { let x = "s"; print(x); return 0 } fn main() i64 { return f(1) }',
            "requires scope": "fn f(x: i64) i64 requires x > 0 { return x } fn main() i64 { return f(2) }",
            "record value and enum": (
                "record R(x: i64) enum E { A } "
                "fn main() i64 { let item = R(x: 5)\n print(item.x)\n return 0 }"
            ),
            "empty array contexts": '''
record P(a: [i64], b: [[str]])
enum B { Wrap([i64]) }
fn e() [i64] { return [] }
fn take(xs: [i64]) [i64] { return xs }
fn main() i64 {
    let p = P(a: [], b: [[], ["x"]])
    let x: [i64] = []
    let y = take([])
    print(match B.Wrap([]) { B.Wrap(v) => len(v) })
    print(len(e()) + len(x) + len(y) + len(p.a))
    return 0
}
''',
            "strings and builtins": (
                'fn main() i64 { let s = "a" + "b"; print(len(s)); print(char_at(s, 0));'
                " print(substring(s, 0, 1)); print(ord(s)); print(chr(65)); print(utf8_len(s));"
                " print(int_to_str(4)); print(file_exists(\"unused\")); print(argc()); print(arg(0)); return 0 }"
            ),
            "enum equality and booleans": (
                "enum E { A, B } fn main() i64 { let a = E.A; let b = E.B;"
                " print(a == b); print(a != b); print(true and false or not true); return 0 }"
            ),
            "whole value pattern": "enum E { A } fn main() i64 { return match E.A { x => 1 } }",
            "void match arms": (
                "enum E { A } fn main() i64 { match E.A { E.A => print(1) }\n return 0 }"
            ),
            "returns from if and else": (
                "fn f(x: bool) i64 { if x { return 1 } else { return 2 } }"
                " fn main() i64 { return f(true) }"
            ),
            "returns from else if": (
                "fn f(x: i64) i64 { if x == 0 { return 1 } else if x == 1 { return 2 }"
                " else { return 3 } } fn main() i64 { return f(0) }"
            ),
            "c abi exports and externs": '''
record Point(x: i64, y: i64)
record Flagged(value: i64, flag: bool)
record Tick(value: i64)
extern fn helper(a: i64, b: i64) i64
pub export fn add(a: i64, b: i64) i64 { return helper(a, b) }
export fn swap(p: Point) Point { return Point(x: p.y, y: p.x) }
export fn flag(f: Flagged) bool { return f.flag }
export fn tick(t: Tick) i64 { return t.value }
export fn ping() void { print("ping") }
export fn helper_plus(a: i64) i64 { return helper(a, 1) }
fn main() i64 { return add(1, 2) }
''',
        }
        for name, source in cases.items():
            with self.subTest(case=name):
                self.check_source(source)

    def test_checker_matches_reference_on_errors(self) -> None:
        cases = {
            "duplicate records": "record P(x: i64) record P(y: i64) fn main() i64 { return 0 }",
            "duplicate record and enum": "record P(x: i64) enum P { A } fn main() i64 { return 0 }",
            "duplicate enums": "enum E { A } enum E { B } fn main() i64 { return 0 }",
            "duplicate field": "record P(x: i64, x: i64) fn main() i64 { return 0 }",
            "bad field type": "record P(x: Nope) fn main() i64 { return 0 }",
            "void field type": "record P(x: void) fn main() i64 { return 0 }",
            "bad payload type": "enum E { A(Nope) } fn main() i64 { return 0 }",
            "duplicate variant": "enum E { A, A } fn main() i64 { return 0 }",
            "bad parameter type": "fn f(x: Nope) i64 { return 0 } fn main() i64 { return 0 }",
            "bad return type": "fn f() Nope { return 0 } fn main() i64 { return 0 }",
            "duplicate function": "fn f() i64 { return 0 } fn f() i64 { return 1 } fn main() i64 { return 0 }",
            "builtin function print": "fn print() i64 { return 0 } fn main() i64 { return 0 }",
            "builtin function arg": "fn arg() i64 { return 0 } fn main() i64 { return 0 }",
            "duplicate parameter": "fn f(x: i64, x: i64) i64 { return 0 } fn main() i64 { return 0 }",
            "missing main empty": "",
            "missing main": "fn f() i64 { return 0 }",
            "main with parameters": "fn main(x: i64) i64 { return x }",
            "main wrong return": 'fn main() str { return "x" }',
            "bad requires": "fn f(x: i64) i64 requires x { return x } fn main() i64 { return 0 }",
            "bad binding annotation": "fn main() i64 { let x: Nope = 1\n return 0 }",
            "void binding": "fn main() i64 { let x: void = 1\n return 0 }",
            "bad let initializer": 'fn main() i64 { let x: str = 1\n return 0 }',
            "bad assignment type": 'fn main() i64 { var x = 1\n x = "s"\n return 0 }',
            "assignment to let": "fn main() i64 { let x = 1\n x = 2\n return 0 }",
            "assignment to unknown": "fn main() i64 { x = 2\n return 0 }",
            "duplicate variable": "fn main() i64 { let x = 1\n let x = 2\n return 0 }",
            "unary minus string": 'fn main() i64 { print(-"s")\n return 0 }',
            "unary not integer": "fn main() i64 { print(not 1)\n return 0 }",
            "add integer and string": 'fn main() i64 { print(1 + "s")\n return 0 }',
            "and integer": "fn main() i64 { print(1 and true)\n return 0 }",
            "equality mismatch": 'fn main() i64 { print(1 == "s")\n return 0 }',
            "void equality": "fn main() i64 { print(print(1) == print(2))\n return 0 }",
            "bad array element": 'fn main() i64 { let xs = [1, "s"]\n return 0 }',
            "empty array without context": "fn main() i64 { let xs = []\n return 0 }",
            "index non-array": "fn main() i64 { print(1[0])\n return 0 }",
            "index type": 'fn main() i64 { let xs = [1]\n print(xs["a"])\n return 0 }',
            "index assignment base": "fn main() i64 { var x = 1\n x[0] = 2\n return 0 }",
            "index assignment index": 'fn main() i64 { let xs = [1]\n xs["a"] = 2\n return 0 }',
            "index assignment value": 'fn main() i64 { let xs = [1]\n xs[0] = "s"\n return 0 }',
            "member on integer": "fn main() i64 { print(1.x)\n return 0 }",
            "missing member field": "record P(x: i64) fn main() i64 { let p = P(x: 1)\n print(p.y)\n return 0 }",
            "member on integer variable": "fn main() i64 { let v = 1\n return v.x }",
            "unknown record literal": "fn main() i64 { let p = Nope(x: 1)\n return 0 }",
            "duplicate record initializer": "record P(x: i64) fn main() i64 { let p = P(x: 1, x: 2)\n return 0 }",
            "unknown record initializer": "record P(x: i64) fn main() i64 { let p = P(x: 1, y: 2)\n return 0 }",
            "missing record fields": "record P(a: i64, b: str, c: bool) fn main() i64 { let p = P(a: 1)\n return 0 }",
            "missing fields in declaration order": (
                "record P(z: i64, m: str, a: bool)\nfn main() i64 { let p = P(z: 1)\n return 0 }"
            ),
            "record initializer type": 'record P(x: i64) fn main() i64 { let p = P(x: "s")\n return 0 }',
            "payload variant without call": "enum E { A(i64), B } fn main() i64 { let x = E.A\n return 0 }",
            "unknown member variant": "enum E { A } fn main() i64 { let x = E.Z\n return 0 }",
            "unknown call variant": "enum E { A } fn main() i64 { let x = E.Z(1)\n return 0 }",
            "constructor arity": "enum E { A(i64), B } fn main() i64 { let x = E.A(1, 2)\n return 0 }",
            "constructor argument": 'enum E { A(i64) } fn main() i64 { let x = E.A("s")\n return 0 }',
            "call integer variable": "fn main() i64 { let v = 1\n return v() }",
            "unknown function": "fn main() i64 { return nope() }",
            "user function arity": "fn f(x: i64) i64 { return x } fn main() i64 { return f(1, 2) }",
            "user function argument": 'fn f(x: i64) i64 { return x } fn main() i64 { return f("s") }',
            "call integer literal": "fn main() i64 { return 1(2) }",
            "call member not enum": "record P(x: i64) fn main() i64 { let p = P(x: 1)\n return p.x(2) }",
            "print no arguments": "fn main() i64 { print()\n return 0 }",
            "print two arguments": "fn main() i64 { print(1, 2)\n return 0 }",
            "print void": "fn main() i64 { print(print(1))\n return 0 }",
            "len arity": 'fn main() i64 { return len("a", "b") }',
            "len argument": "fn main() i64 { return len(1) }",
            "push arity": "fn main() i64 { let xs = [1]\n push(xs)\n return 0 }",
            "push array": "fn main() i64 { push(1, 2)\n return 0 }",
            "push value": 'fn main() i64 { let xs = [1]\n push(xs, "s")\n return 0 }',
            "builtin arity": 'fn main() i64 { return char_at("abc") }',
            "builtin argument": 'fn main() i64 { return chr("x") }',
            "match integer": "fn main() i64 { return match 1 { _ => 0 } }",
            "unknown pattern variant": "enum E { A, B } fn main() i64 { return match E.A { E.Z => 0, _ => 1 } }",
            "pattern enum mismatch": "enum E { A } enum F { B } fn main() i64 { return match E.A { F.B => 0, _ => 1 } }",
            "nested variant pattern": (
                "enum T { L, N(T, T) } fn main() i64 { return match T.L { T.L => 0, T.N(T.L, x) => 1 } }"
            ),
            "pattern field count": "enum E { A(i64), B } fn main() i64 { return match E.B { E.A(x, y) => 0, _ => 1 } }",
            "pattern field unbound": "enum T { L, N(T) } fn main() i64 { return match T.L { T.N(T.L) => 0, _ => 1 } }",
            "duplicate pattern binding": (
                "enum E { A(i64, i64), B } fn main() i64 { return match E.B { E.A(x, x) => 0, _ => 1 } }"
            ),
            "unreachable variant": "enum E { A, B } fn main() i64 { return match E.A { E.A => 0, E.A => 1, _ => 2 } }",
            "nonexhaustive match": (
                "enum E { Zeta, Alpha, Middle } fn main() i64 { return match E.Zeta { E.Zeta => 0 } }"
            ),
            "match arm type": 'enum E { A } fn main() i64 { return match E.A { E.A => 1, _ => "s" } }',
            "match expected type": (
                "enum E { A } fn main() i64 { let x: str = match E.A { E.A => 1, _ => 2 }\n return 0 }"
            ),
            "missing return": "fn f() i64 { print(1) } fn main() i64 { return 0 }",
            "missing return if": "fn f(x: bool) i64 { if x { return 1 } } fn main() i64 { return 0 }",
            "missing return while": "fn f(x: bool) i64 { while x { return 1 } } fn main() i64 { return 0 }",
            "return value in void": "fn f() void { return 1 } fn main() i64 { return 0 }",
            "return no value in i64": "fn f() i64 { return } fn main() i64 { return 0 }",
            "return wrong type": 'fn f() i64 { return "s" } fn main() i64 { return 0 }',
            "missing import": "import x\nfn main() i64 { return 0 }",
            "export and extern together": (
                "export extern fn f(a: i64) i64 fn main() i64 { return 0 }"
            ),
            "exported main": "export fn main() i64 { return 0 }",
            "external main": "extern fn main() i64",
            "extern parameter type": "extern fn f(a: bool) i64 fn main() i64 { return 0 }",
            "extern return type": "extern fn f() bool fn main() i64 { return 0 }",
            "export parameter string": 'export fn f(a: str) i64 { return 0 } fn main() i64 { return 0 }',
            "export parameter array": (
                "export fn f(a: [i64]) i64 { return 0 } fn main() i64 { return 0 }"
            ),
            "export parameter nested record": (
                "record Inner(x: i64) record Outer(inner: Inner) "
                "export fn f(o: Outer) i64 { return o.inner.x } fn main() i64 { return 0 }"
            ),
            "export parameter enum": (
                "enum E { A } export fn f(e: E) i64 { return 0 } fn main() i64 { return 0 }"
            ),
            "export return string": 'export fn f() str { return "s" } fn main() i64 { return 0 }',
            "export return bool-only record": (
                "record Flag(flag: bool) export fn f() Flag { return Flag(flag: true) } "
                "fn main() i64 { return 0 }"
            ),
            "export return enum": (
                "enum E { A } export fn f() E { return E.A } fn main() i64 { return 0 }"
            ),
        }
        for name, source in cases.items():
            with self.subTest(case=name):
                self.check_source(source)

    def test_cli_checks_examples_and_reports_errors(self) -> None:
        for relative in ["examples/hello.x", "examples/expr.x", "examples/modules/main.x"]:
            completed = subprocess.run(
                [sys.executable, "-X", "utf8", "-B", "-m", "bootstrap.s0", "compiler/checker.x", relative],
                cwd=ROOT, capture_output=True, text=True, encoding="utf-8",
            )
            self.assertEqual((completed.returncode, completed.stdout), (0, "ok\n"), completed.stderr)
        with tempfile.TemporaryDirectory() as temporary:
            folder = Path(temporary)
            target = folder / "bad.x"
            target.write_text('fn main() i64 { return "s" }\n', encoding="utf-8", newline="")
            completed = subprocess.run(
                [sys.executable, "-X", "utf8", "-B", "-m", "bootstrap.s0", "compiler/checker.x", str(target)],
                cwd=ROOT, capture_output=True, text=True, encoding="utf-8",
            )
            self.assertEqual(completed.returncode, 1, completed.stderr)
            self.assertIn(f"{target}:1:", completed.stdout)
            self.assertIn("error[X-TYPE-MISMATCH]: return value: expected i64, found str", completed.stdout)

            target.write_text("fn main() i64 { let x = }\n", encoding="utf-8", newline="")
            completed = subprocess.run(
                [sys.executable, "-X", "utf8", "-B", "-m", "bootstrap.s0", "compiler/checker.x", str(target)],
                cwd=ROOT, capture_output=True, text=True, encoding="utf-8",
            )
            self.assertEqual(completed.returncode, 1, completed.stderr)
            self.assertIn("error[X-PARSE-EXPRESSION]: expected an expression, found }", completed.stdout)

            target.write_text("fn main() i64 { print(\"open) }\n", encoding="utf-8", newline="")
            completed = subprocess.run(
                [sys.executable, "-X", "utf8", "-B", "-m", "bootstrap.s0", "compiler/checker.x", str(target)],
                cwd=ROOT, capture_output=True, text=True, encoding="utf-8",
            )
            self.assertEqual(completed.returncode, 1, completed.stderr)
            self.assertIn("error[X-LEX-STRING]: newline in string literal", completed.stdout)

    def test_checker_reports_imported_module_diagnostics(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            folder = Path(temporary)
            util = folder / "util.x"
            util.write_text('pub fn value() i64 { return "s" }\n', encoding="utf-8", newline="")
            target = folder / "main.x"
            target.write_text("import util\nfn main() i64 { return value() }\n", encoding="utf-8", newline="")
            try:
                check_reference(load(target))
                self.fail("expected util.x to fail type checking")
            except XDiagnostic as diagnostic:
                expected = (
                    f"{diagnostic.span.source}:{diagnostic.span.line}:{diagnostic.span.column}: "
                    f"error[{diagnostic.code}]: {diagnostic.message}\n"
                )
            completed = subprocess.run(
                [sys.executable, "-X", "utf8", "-B", "-m", "bootstrap.s0", "compiler/checker.x", str(target)],
                cwd=ROOT, capture_output=True, text=True, encoding="utf-8",
            )
            self.assertEqual(completed.returncode, 1, completed.stderr)
            self.assertEqual(completed.stdout, expected)
            self.assertTrue(completed.stdout.startswith(f"{util}:1:"), completed.stdout)

            target.write_text("import absent\nfn main() i64 { return 0 }\n", encoding="utf-8", newline="")
            try:
                check_reference(load(target))
                self.fail("expected main.x to fail module loading")
            except XDiagnostic as diagnostic:
                expected = (
                    f"{diagnostic.span.source}:{diagnostic.span.line}:{diagnostic.span.column}: "
                    f"error[{diagnostic.code}]: {diagnostic.message}\n"
                )
            completed = subprocess.run(
                [sys.executable, "-X", "utf8", "-B", "-m", "bootstrap.s0", "compiler/checker.x", str(target)],
                cwd=ROOT, capture_output=True, text=True, encoding="utf-8",
            )
            self.assertEqual(completed.returncode, 1, completed.stderr)
            self.assertEqual(completed.stdout, expected)
            self.assertTrue(completed.stdout.startswith(f"{target}:1:"), completed.stdout)


if __name__ == "__main__":
    unittest.main()
