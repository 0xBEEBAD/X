from __future__ import annotations

import io
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from bootstrap.s0.checker import check as check_reference
from bootstrap.s0.diagnostics import RuntimeFault, XDiagnostic
from bootstrap.s0.loader import load
from bootstrap.s0.runtime import Interpreter


ROOT = Path(__file__).resolve().parents[1]
DIAGNOSTIC = re.compile(r"^(.*):(\d+):(\d+): error\[([^\]]+)\]: (.*)$")


def write_files(folder: Path, files: dict[str, str]) -> None:
    for name, source in files.items():
        (folder / name).write_text(source, encoding="utf-8", newline="")


def normalize(text: str, folder: Path) -> str:
    return text.replace(str(folder), "<dir>")


def fault_record(error: XDiagnostic, folder: Path, target: Path) -> tuple[str, int, int, str, str]:
    source = error.span.source or str(target)
    return (
        normalize(source, folder),
        error.span.line,
        error.span.column,
        error.code,
        normalize(error.message, folder),
    )


def run_reference(folder: Path, entry: str, args: tuple[str, ...]) -> dict[str, object]:
    target = folder / entry
    output = io.StringIO()
    try:
        program = load(target)
        check_reference(program)
        code = Interpreter(program, args, folder, output).run()
        return {"kind": "ok", "code": code, "output": output.getvalue(), "fault": None}
    except RuntimeFault as error:
        return {
            "kind": "fault",
            "code": None,
            "output": output.getvalue(),
            "fault": fault_record(error, folder, target),
        }
    except XDiagnostic as error:
        return {
            "kind": "compile",
            "code": None,
            "output": output.getvalue(),
            "fault": fault_record(error, folder, target),
        }


class XPipelineTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.program = load(ROOT / "compiler" / "run.x")
        check_reference(cls.program)

    def run_pipeline(self, folder: Path, entry: str, args: tuple[str, ...]) -> dict[str, object]:
        output = io.StringIO()
        target = folder / entry
        code = Interpreter(self.program, (str(target), *args), folder, output).run()
        text = output.getvalue()
        lines = text.splitlines(keepends=True)
        if lines:
            last = lines[-1]
            body = last[:-1] if last.endswith("\n") else last
            match = DIAGNOSTIC.match(body)
            if match is not None:
                fault = (
                    normalize(match.group(1), folder),
                    int(match.group(2)),
                    int(match.group(3)),
                    match.group(4),
                    normalize(match.group(5), folder),
                )
                return {
                    "kind": "diag",
                    "code": code,
                    "output": "".join(lines[:-1]),
                    "fault": fault,
                }
        return {"kind": "ran", "code": code, "output": text, "fault": None}

    def run_both(
        self,
        files: dict[str, str],
        entry: str = "main.x",
        args: tuple[str, ...] = (),
    ) -> tuple[dict[str, object], dict[str, object]]:
        with tempfile.TemporaryDirectory() as reference_temp, tempfile.TemporaryDirectory() as x_temp:
            reference_dir = Path(reference_temp)
            x_dir = Path(x_temp)
            write_files(reference_dir, files)
            write_files(x_dir, files)
            expected = run_reference(reference_dir, entry, args)
            actual = self.run_pipeline(x_dir, entry, args)
        return expected, actual

    def assert_same(self, expected: dict[str, object], actual: dict[str, object]) -> None:
        if expected["kind"] == "ok":
            self.assertEqual(actual["kind"], "ran", actual)
            self.assertEqual(actual["code"], expected["code"], actual)
            self.assertEqual(actual["output"], expected["output"], actual)
            return
        self.assertEqual(actual["kind"], "diag", actual)
        self.assertEqual(actual["code"], 1 if expected["kind"] == "fault" else 2, actual)
        self.assertEqual(actual["output"], expected["output"], actual)
        self.assertEqual(actual["fault"], expected["fault"])

    def test_pipeline_matches_reference_on_examples(self) -> None:
        hello = (ROOT / "examples" / "hello.x").read_text(encoding="utf-8")
        expr = (ROOT / "examples" / "expr.x").read_text(encoding="utf-8")
        modules = (ROOT / "examples" / "modules")
        cases = [
            ("hello", {"main.x": hello}, (0, "sum = 12\n-2\n-1\n")),
            ("expr", {"main.x": expr}, (0, "61\n")),
            (
                "modules",
                {
                    "main.x": (modules / "main.x").read_text(encoding="utf-8"),
                    "shapes.x": (modules / "shapes.x").read_text(encoding="utf-8"),
                    "greet.x": (modules / "greet.x").read_text(encoding="utf-8"),
                },
                (0, "point 3,4\n30\n11\n"),
            ),
        ]
        for name, files, (expected_code, expected_output) in cases:
            with self.subTest(case=name):
                expected, actual = self.run_both(files)
                self.assert_same(expected, actual)
                self.assertEqual((actual["code"], actual["output"]), (expected_code, expected_output))

    def test_pipeline_matches_reference_on_semantics(self) -> None:
        cases = {
            "arithmetic and control": r'''fn mark(label: str) bool {
    print(label)
    return true
}
fn fib(n: i64) i64 {
    if n < 2 { return n }
    return fib(n - 1) + fib(n - 2)
}
fn dead() i64 {
    return 4
    print("unreachable")
}
fn main() i64 {
    let low = -9223372036854775807 - 1
    let high = 9223372036854775807
    print(-7 / 3)
    print(7 / -3)
    print(-7 % 3)
    print(7 % -3)
    print(low % -1)
    print(high * 1)
    print(low * 1)
    print(4294967296 * 2147483647)
    print(-4294967296 * 2147483648)
    print((1 + 2) * 3 - 4 / 2)
    print(true and mark("left"))
    print(false and mark("never"))
    print(false or mark("right"))
    print(true or mark("never"))
    print(fib(10))
    var total = 0
    var i = 1
    while i <= 10 {
        total = total + i
        i = i + 1
    }
    print(total)
    let x = 1
    if true { let x = "inner"; print(x) } else { print("no") }
    print(x)
    var flag = false
    if not flag { flag = true } else if flag { flag = false } else { flag = false }
    print(flag)
    print(dead())
    return 0
}
''',
            "arrays records enums": r'''record Point(x: i64, y: i64)
record Pair(label: str, value: Point)
enum Shape { Dot, Line(Point, Point), Many([i64]) }
record Ordered(first: i64, second: i64)
fn bump(xs: [i64], value: i64) void {
    push(xs, value)
    xs[0] = xs[0] + 10
}
fn log(label: str, value: i64) i64 {
    print(label)
    return value
}
fn index_one() i64 {
    print("idx")
    return 1
}
fn value_nine() i64 {
    print("val")
    return 9
}
fn sum3(a: i64, b: i64, c: i64) i64 {
    return a + b + c
}
fn main() i64 {
    var xs = [1, 2, 3]
    let alias = xs
    push(alias, 4)
    xs[0] = 9
    print(xs)
    print(alias)
    print(len(xs))
    print(xs == alias)
    var empty: [i64] = []
    push(empty, 5)
    print(empty)
    var grid: [[i64]] = [[1, 2], [3]]
    grid[0][1] = 7
    print(grid)
    xs[index_one()] = value_nine()
    print(xs)
    bump(xs, 11)
    print(xs)
    let p = Point(x: 1, y: 2)
    let q = Point(y: 4, x: 3)
    print(p)
    print(p == Point(x: 1, y: 2))
    print(p != q)
    let pair = Pair(label: "pt", value: Point(x: 5, y: 6))
    print(pair)
    let ordered = Ordered(second: log("second", 2), first: log("first", 1))
    print(ordered)
    print(sum3(log("arg1", 1), log("arg2", 2), log("arg3", 3)))
    let line = Shape.Line(Point(x: 0, y: 0), Point(x: 3, y: 4))
    print(line)
    print(Shape.Many([1, 2]) == Shape.Many([1, 2]))
    print(match line {
        Shape.Dot => 0,
        Shape.Line(a, b) => a.x + b.x + a.y + b.y,
        Shape.Many(items) => len(items),
    })
    print(match Shape.Many([1, 2, 3]) {
        Shape.Dot => 0,
        Shape.Line(a, b) => 1,
        Shape.Many(items) => len(items),
    })
    print(match line { other => 7 })
    let picked = match line {
        Shape.Dot => [0],
        Shape.Line(a, b) => [a.x, b.y],
        Shape.Many(items) => [],
    }
    print(picked)
    match Shape.Dot {
        Shape.Dot => print("dot"),
        Shape.Line(a, b) => print("line"),
        Shape.Many(items) => print("many"),
    }
    return 0
}
''',
            "empty array contexts": r'''record P(a: [i64], b: [[str]])
enum B { Wrap([i64]) }
fn e() [i64] { return [] }
fn take(xs: [i64]) [i64] { return xs }
fn main() i64 {
    let p = P(a: [], b: [[], ["x"]])
    let x: [i64] = []
    let y = take([])
    print(match B.Wrap([]) { B.Wrap(v) => len(v) })
    print(len(e()) + len(x) + len(y) + len(p.a))
    print(p)
    return 0
}
''',
            "strings": r'''fn main() i64 {
    let greeting = "héllo 金额"
    print(len(greeting))
    print(utf8_len(greeting))
    print(char_at(greeting, 1))
    print(char_at(greeting, 7))
    print(substring(greeting, 1, 6))
    print(substring(greeting, 0, 0) == "")
    print(ord("A"))
    print(chr(9731))
    print(int_to_str(-42))
    print("ab" + "cd" + "额")
    print("abc" == "abc")
    print("abc" != "abd")
    return 0
}
''',
        }
        for name, source in cases.items():
            with self.subTest(case=name):
                expected, actual = self.run_both({"main.x": source})
                self.assertEqual(expected["kind"], "ok", expected)
                self.assert_same(expected, actual)

    def test_pipeline_matches_reference_on_files_and_arguments(self) -> None:
        source = r'''fn main() i64 {
    print(file_exists("data.txt"))
    write_file("data.txt", "héllo 金额\n")
    print(file_exists("data.txt"))
    print(file_exists("missing.txt"))
    print(read_file("data.txt"))
    print(argc())
    print(arg(0))
    print(arg(1))
    return 0
}
'''
        expected, actual = self.run_both({"main.x": source}, args=("alpha", "beta"))
        self.assertEqual(expected["kind"], "ok", expected)
        self.assert_same(expected, actual)
        self.assertEqual(actual["code"], 0)
        self.assertEqual(actual["output"], "false\ntrue\nfalse\nhéllo 金额\n\n2\nalpha\nbeta\n")

    def test_pipeline_matches_reference_on_exit_values(self) -> None:
        cases = [
            ("value", r'''fn main() i64 { print("ok"); return 7 }
''', 7, "ok\n"),
            ("negative", r'''fn main() i64 { return 0 - 3 }
''', -3, ""),
            ("void", r'''fn main() void { print("void") }
''', 0, "void\n"),
        ]
        for name, source, expected_code, expected_output in cases:
            with self.subTest(case=name):
                expected, actual = self.run_both({"main.x": source})
                self.assertEqual(expected["kind"], "ok", expected)
                self.assert_same(expected, actual)
                self.assertEqual((actual["code"], actual["output"]), (expected_code, expected_output))

    def check_fault(
        self,
        name: str,
        files: dict[str, str],
        code: str,
        message: str | None = None,
        output: str = "",
        reference_message_exact: bool = True,
    ) -> None:
        with self.subTest(case=name):
            expected, actual = self.run_both(files)
            self.assertEqual(expected["kind"], "fault", expected)
            self.assertEqual(actual["code"], 1, actual)
            self.assertEqual(actual["output"], output)
            self.assertEqual(expected["output"], output)
            self.assertEqual(actual["fault"][:4], expected["fault"][:4])
            self.assertEqual(actual["fault"][3], code)
            if message is not None:
                self.assertEqual(actual["fault"][4], message)
                if reference_message_exact:
                    self.assertEqual(expected["fault"][4], message)
            else:
                self.assertEqual(actual["fault"], expected["fault"])

    def test_pipeline_matches_reference_on_runtime_faults(self) -> None:
        cases = [
            (
                "overflow add",
                {"main.x": r'''fn main() i64 {
    let a = 9223372036854775807
    let b = 1
    return a + b
}
'''},
                "X-ARITH-OVERFLOW", "i64 arithmetic overflow", "",
            ),
            (
                "overflow subtract",
                {"main.x": r'''fn main() i64 {
    let a = -9223372036854775807 - 1
    let b = 1
    return a - b
}
'''},
                "X-ARITH-OVERFLOW", "i64 arithmetic overflow", "",
            ),
            (
                "overflow multiply",
                {"main.x": r'''fn main() i64 {
    let a = 4294967296
    let b = 4294967296
    return a * b
}
'''},
                "X-ARITH-OVERFLOW", "i64 arithmetic overflow", "",
            ),
            (
                "overflow negate",
                {"main.x": r'''fn main() i64 {
    let a = -9223372036854775807 - 1
    return -a
}
'''},
                "X-ARITH-OVERFLOW", "i64 arithmetic overflow", "",
            ),
            (
                "overflow divide",
                {"main.x": r'''fn main() i64 {
    let a = -9223372036854775807 - 1
    return a / -1
}
'''},
                "X-ARITH-OVERFLOW", "i64 arithmetic overflow", "",
            ),
            (
                "divide by zero",
                {"main.x": r'''fn main() i64 {
    print("before")
    return 1 / 0
}
'''},
                "X-ARITH-DIV-ZERO", "division by zero", "before\n",
            ),
            (
                "modulo by zero",
                {"main.x": r'''fn main() i64 {
    return 1 % 0
}
'''},
                "X-ARITH-DIV-ZERO", "division by zero", "",
            ),
            (
                "precondition",
                {"main.x": r'''fn need_positive(x: i64) i64 requires x > 0 {
    return x
}
fn main() i64 {
    print("before")
    return need_positive(0)
}
'''},
                "X-CONTRACT-REQUIRES", "precondition failed in need_positive", "before\n",
            ),
            (
                "contract order",
                {"main.x": r'''fn mark(n: i64) bool {
    print(n)
    return n > 0
}
fn need(x: i64) i64 requires mark(1) requires mark(0) {
    return x
}
fn main() i64 {
    print("before")
    return need(5)
}
'''},
                "X-CONTRACT-REQUIRES", "precondition failed in need", "before\n1\n0\n",
            ),
            (
                "index bounds",
                {"main.x": r'''fn main() i64 {
    let xs = [1, 2]
    print("start")
    return xs[3]
}
'''},
                "X-INDEX-BOUNDS", "array index is out of range", "start\n",
            ),
            (
                "index assignment bounds order",
                {"main.x": r'''fn rhs() i64 {
    print("rhs")
    return 5
}
fn main() i64 {
    var xs = [1]
    print("start")
    xs[3] = rhs()
    return 0
}
'''},
                "X-INDEX-BOUNDS", "array index is out of range", "start\n",
            ),
            (
                "empty index",
                {"main.x": r'''fn main() i64 {
    let xs: [i64] = []
    return xs[0]
}
'''},
                "X-INDEX-BOUNDS", "array index is out of range", "",
            ),
            (
                "char_at",
                {"main.x": r'''fn main() i64 {
    print(char_at("abc", 3))
    return 0
}
'''},
                "X-VALUE-RANGE", "char_at index is out of range", "",
            ),
            (
                "substring",
                {"main.x": r'''fn main() i64 {
    print(substring("abc", 2, 1))
    return 0
}
'''},
                "X-VALUE-RANGE", "substring bounds are out of range", "",
            ),
            (
                "ord",
                {"main.x": r'''fn main() i64 {
    print(ord("ab"))
    return 0
}
'''},
                "X-VALUE-RANGE", "ord needs exactly one character", "",
            ),
            (
                "chr",
                {"main.x": r'''fn main() i64 {
    print(chr(55296))
    return 0
}
'''},
                "X-VALUE-RANGE", "chr argument is not a Unicode scalar", "",
            ),
            (
                "arg index",
                {"main.x": r'''fn main() i64 {
    print(argc())
    print(arg(0))
    return 0
}
'''},
                "X-VALUE-RANGE", "argument index is out of range", "0\n",
            ),
            (
                "imported fault",
                {
                    "lib.x": r'''pub fn fail(x: i64) i64 {
    return x + 9223372036854775807
}
''',
                    "main.x": r'''import lib
fn main() i64 {
    print("start")
    return fail(1)
}
''',
                },
                "X-ARITH-OVERFLOW", "i64 arithmetic overflow", "start\n",
            ),
            (
                "imported contract",
                {
                    "lib.x": r'''pub fn need_positive(x: i64) i64 requires x > 0 {
    return x
}
''',
                    "main.x": r'''import lib
fn main() i64 {
    return need_positive(0)
}
''',
                },
                "X-CONTRACT-REQUIRES", None, "",
            ),
        ]
        for name, files, code, message, output in cases:
            self.check_fault(name, files, code, message, output)

        self.check_fault(
            "missing file",
            {"main.x": r'''fn main() i64 {
    print(read_file("missing.txt"))
    return 0
}
'''},
            "X-IO-READ",
            "cannot read missing.txt: file not found",
            "",
            reference_message_exact=False,
        )
        expected, actual = self.run_both(
            {"main.x": r'''fn main() i64 {
    print(read_file("missing.txt"))
    return 0
}
'''}
        )
        self.assertTrue(expected["fault"][4].startswith("cannot read missing.txt: "), expected)
        self.assertEqual(actual["fault"], expected["fault"][:4] + ("cannot read missing.txt: file not found",))

    def test_pipeline_matches_reference_on_compile_errors(self) -> None:
        cases = [
            (
                "parse error",
                {"main.x": "fn main() i64 { let x = }\n"},
                "X-PARSE-EXPRESSION",
            ),
            (
                "type error",
                {"main.x": 'fn main() i64 { return "s" }\n'},
                "X-TYPE-MISMATCH",
            ),
            (
                "imported type error",
                {
                    "lib.x": 'pub fn value() i64 { return "s" }\n',
                    "main.x": "import lib\nfn main() i64 { return value() }\n",
                },
                "X-TYPE-MISMATCH",
            ),
            (
                "missing import",
                {"main.x": "import absent\nfn main() i64 { return 0 }\n"},
                "X-MODULE-NOT-FOUND",
            ),
            (
                "value name collision",
                {
                    "lib.x": "pub record Point(x: i64)\n",
                    "main.x": "import lib\nfn main() i64 { let Point = 1\n return Point }\n",
                },
                "X-MODULE-VALUE-NAME",
            ),
            (
                "index assignment type",
                {"main.x": 'fn main() i64 { var xs = [1]\n xs[0] = "s"\n return 0 }\n'},
                "X-TYPE-MISMATCH",
            ),
        ]
        for name, files, code in cases:
            with self.subTest(case=name):
                expected, actual = self.run_both(files)
                self.assertEqual(expected["kind"], "compile", expected)
                self.assertEqual(actual["kind"], "diag", actual)
                self.assertEqual(actual["code"], 2, actual)
                self.assertEqual(actual["output"], expected["output"])
                self.assertEqual(actual["output"], "")
                self.assertEqual(actual["fault"], expected["fault"])
                self.assertEqual(actual["fault"][3], code)

    def test_cli_matches_reference_exit_codes_and_streams(self) -> None:
        cases = [
            ("exit.x", 'fn main() i64 { print("ok"); return 7 }\n', (), 7, "ok\n"),
            ("void.x", 'fn main() void { print("void") }\n', (), 0, "void\n"),
            (
                "args.x",
                'fn main() i64 { print(argc()); print(arg(0)); return 0 }\n',
                ("hello", "world"), 0, "2\nhello\n",
            ),
            (
                "fault.x",
                'fn main() i64 { print("before"); let xs = [1]; return xs[3] }\n',
                (), 1, None,
            ),
            ("compile.x", 'fn main() i64 { return "s" }\n', (), 2, None),
        ]
        with tempfile.TemporaryDirectory() as temporary:
            folder = Path(temporary)
            for name, source, args, expected_code, expected_output in cases:
                target = folder / name
                target.write_text(source, encoding="utf-8", newline="")
                reference = subprocess.run(
                    [sys.executable, "-X", "utf8", "-B", "-m", "bootstrap.s0", str(target), *args],
                    cwd=ROOT, capture_output=True, text=True, encoding="utf-8",
                )
                pipeline = subprocess.run(
                    [sys.executable, "-X", "utf8", "-B", "-m", "bootstrap.s0", "compiler/run.x",
                     str(target), *args],
                    cwd=ROOT, capture_output=True, text=True, encoding="utf-8",
                )
                with self.subTest(case=name):
                    self.assertEqual(reference.returncode, expected_code, reference.stderr)
                    self.assertEqual(pipeline.returncode, expected_code, pipeline.stderr)
                    self.assertEqual(pipeline.stderr, "")
                    if expected_output is not None:
                        self.assertEqual(reference.stdout, expected_output)
                        self.assertEqual(pipeline.stdout, expected_output)
                    else:
                        self.assertEqual(pipeline.stdout, reference.stdout + reference.stderr)
                        self.assertNotEqual(reference.stderr, "")
                        if name == "fault.x":
                            self.assertEqual(reference.stdout, "before\n")
                            self.assertTrue(pipeline.stdout.startswith("before\n"))
                            self.assertIn("error[X-INDEX-BOUNDS]: array index is out of range", pipeline.stdout)
                        else:
                            self.assertEqual(reference.stdout, "")
                            self.assertIn("error[X-TYPE-MISMATCH]: return value: expected i64, found str",
                                          pipeline.stdout)

        usage = subprocess.run(
            [sys.executable, "-X", "utf8", "-B", "-m", "bootstrap.s0", "compiler/run.x"],
            cwd=ROOT, capture_output=True, text=True, encoding="utf-8",
        )
        self.assertEqual(usage.returncode, 2, usage.stderr)
        self.assertEqual(usage.stdout, "usage: run.x FILE [ARGS...]\n")
        self.assertEqual(usage.stderr, "")


if __name__ == "__main__":
    unittest.main()
