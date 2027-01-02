from __future__ import annotations

import io
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

from bootstrap.s0.checker import check as check_reference
from bootstrap.s0.diagnostics import RuntimeFault, XDiagnostic
from bootstrap.s0.loader import load
from bootstrap.s0.runtime import Interpreter


ROOT = Path(__file__).resolve().parents[1]
DIAGNOSTIC = re.compile(r"^(.*):(\d+):(\d+): error\[([^\]]+)\]: (.*)$")
DEFAULT_CLANG = Path(r"C:\Program Files\LLVM\bin\clang.exe")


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


def write_files(folder: Path, files: dict[str, str]) -> None:
    for name, source in files.items():
        (folder / name).write_text(source, encoding="utf-8", newline="")


def fault_record(error: XDiagnostic, target: Path) -> tuple[str, int, int, str, str]:
    source = error.span.source or str(target)
    return (source, error.span.line, error.span.column, error.code, error.message)


def format_diagnostic(record: tuple[str, int, int, str, str]) -> str:
    return f"{record[0]}:{record[1]}:{record[2]}: error[{record[3]}]: {record[4]}\n"


def split_diagnostic(text: str) -> tuple[str, tuple[str, int, int, str, str] | None]:
    lines = text.splitlines(keepends=True)
    if not lines:
        return text, None
    last = lines[-1]
    body = last[:-1] if last.endswith("\n") else last
    match = DIAGNOSTIC.match(body)
    if match is None:
        return text, None
    return (
        "".join(lines[:-1]),
        (match.group(1), int(match.group(2)), int(match.group(3)), match.group(4), match.group(5)),
    )


def run_reference(target: Path, args: tuple[str, ...], cwd: Path) -> dict[str, object]:
    output = io.StringIO()
    try:
        program = load(target)
        check_reference(program)
        code = Interpreter(program, args, cwd, output).run()
        return {"kind": "ok", "code": code, "output": output.getvalue(), "fault": None}
    except RuntimeFault as error:
        return {"kind": "fault", "code": 1, "output": output.getvalue(),
                "fault": fault_record(error, target)}
    except XDiagnostic as error:
        return {"kind": "compile", "code": 2, "output": output.getvalue(),
                "fault": fault_record(error, target)}


CORE_OPS = r'''fn mark(label: str) bool {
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
fn sum3(a: i64, b: i64, c: i64) i64 {
    return a + b + c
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
    print(low / 1)
    print((1 + 2) * 3 - 4 / 2)
    print(not false)
    print(true and mark("left"))
    print(false and mark("never"))
    print(false or mark("right"))
    print(true or mark("never"))
    print(1 < 2)
    print(2 <= 2)
    print(3 > 2)
    print(3 >= 4)
    print(true == true)
    print(true != false)
    print(1 == 1)
    print(1 != 2)
    print(fib(10))
    print(sum3(1, 2, 3))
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
'''


AGGREGATE_OPS = r'''record Point(x: i64, y: i64)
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
fn choose(flag: bool) i64 {
    if flag { return 1 } else { return 2 }
}
fn make_point() Point {
    return Point(x: 7, y: 8)
}
fn make_shape() Shape {
    return Shape.Dot
}
fn get_items() [i64] {
    return [1, 2]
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
    print(xs != [9, 2, 3, 4])
    var empty: [i64] = []
    push(empty, 5)
    print(empty)
    var grid: [[i64]] = [[1, 2], [3]]
    grid[0][1] = 7
    print(grid)
    print(grid == [[1, 7], [3]])
    print(grid != [[1, 2], [3]])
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
    let line = Shape.Line(Point(x: 0, y: 0), Point(x: 3, y: 4))
    print(line)
    print(Shape.Many([1, 2]) == Shape.Many([1, 2]))
    print(Shape.Many([1, 2]) != Shape.Many([1, 3]))
    print(Shape.Dot != Shape.Line(Point(x: 0, y: 0), Point(x: 0, y: 0)))
    print(choose(true))
    print(choose(false))
    print(make_point())
    print(make_shape())
    print(get_items())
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
    let words: [str] = ["a", "b"]
    print(words)
    print(words == ["a", "b"])
    print(words != ["a", "c"])
    print("abc" == "abc")
    print("abc" != "abd")
    return 0
}
'''


STRINGS_IO_ARGS = r'''fn main() i64 {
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
    print(int_to_str(-9223372036854775807 - 1))
    print("ab" + "cd" + "额")
    let escaped = "a\nb\tc\\\"d"
    print(len(escaped))
    print(utf8_len(escaped))
    print(escaped)
    let nul = "x\0y"
    print(len(nul))
    print(utf8_len(nul))
    print(ord(char_at(nul, 1)))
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


FAULT_CASES = [
    ("overflow add", {"main.x": r'''fn main() i64 {
    let a = 9223372036854775807
    let b = 1
    return a + b
}
'''}, "X-ARITH-OVERFLOW", ""),
    ("overflow subtract", {"main.x": r'''fn main() i64 {
    let a = -9223372036854775807 - 1
    let b = 1
    return a - b
}
'''}, "X-ARITH-OVERFLOW", ""),
    ("overflow multiply", {"main.x": r'''fn main() i64 {
    let a = 4294967296
    let b = 4294967296
    return a * b
}
'''}, "X-ARITH-OVERFLOW", ""),
    ("overflow negate", {"main.x": r'''fn main() i64 {
    let a = -9223372036854775807 - 1
    return -a
}
'''}, "X-ARITH-OVERFLOW", ""),
    ("overflow divide", {"main.x": r'''fn main() i64 {
    let a = -9223372036854775807 - 1
    return a / -1
}
'''}, "X-ARITH-OVERFLOW", ""),
    ("divide by zero", {"main.x": r'''fn main() i64 {
    print("before")
    return 1 / 0
}
'''}, "X-ARITH-DIV-ZERO", "before\n"),
    ("modulo by zero", {"main.x": r'''fn main() i64 {
    return 1 % 0
}
'''}, "X-ARITH-DIV-ZERO", ""),
    ("precondition", {"main.x": r'''fn need_positive(x: i64) i64 requires x > 0 {
    return x
}
fn main() i64 {
    print("before")
    return need_positive(0)
}
'''}, "X-CONTRACT-REQUIRES", "before\n"),
    ("contract order", {"main.x": r'''fn mark(n: i64) bool {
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
'''}, "X-CONTRACT-REQUIRES", "before\n1\n0\n"),
    ("index bounds", {"main.x": r'''fn main() i64 {
    let xs = [1, 2]
    print("start")
    return xs[3]
}
'''}, "X-INDEX-BOUNDS", "start\n"),
    ("index assignment bounds order", {"main.x": r'''fn rhs() i64 {
    print("rhs")
    return 5
}
fn main() i64 {
    var xs = [1]
    print("start")
    xs[3] = rhs()
    return 0
}
'''}, "X-INDEX-BOUNDS", "start\n"),
    ("empty index", {"main.x": r'''fn main() i64 {
    let xs: [i64] = []
    return xs[0]
}
'''}, "X-INDEX-BOUNDS", ""),
    ("negative index", {"main.x": r'''fn main() i64 {
    let xs = [1, 2]
    print("start")
    return xs[-1]
}
'''}, "X-INDEX-BOUNDS", "start\n"),
    ("negative index assignment", {"main.x": r'''fn main() i64 {
    var xs = [1, 2]
    print("start")
    xs[-1] = 5
    print(xs)
    return 0
}
'''}, "X-INDEX-BOUNDS", "start\n"),
    ("char_at", {"main.x": r'''fn main() i64 {
    print(char_at("abc", 3))
    return 0
}
'''}, "X-VALUE-RANGE", ""),
    ("substring", {"main.x": r'''fn main() i64 {
    print(substring("abc", 2, 1))
    return 0
}
'''}, "X-VALUE-RANGE", ""),
    ("ord", {"main.x": r'''fn main() i64 {
    print(ord("ab"))
    return 0
}
'''}, "X-VALUE-RANGE", ""),
    ("chr", {"main.x": r'''fn main() i64 {
    print(chr(55296))
    return 0
}
'''}, "X-VALUE-RANGE", ""),
    ("arg index", {"main.x": r'''fn main() i64 {
    print(argc())
    print(arg(0))
    return 0
}
'''}, "X-VALUE-RANGE", "0\n"),
    ("imported fault", {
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
    }, "X-ARITH-OVERFLOW", "start\n"),
    ("imported contract", {
        "lib.x": r'''pub fn need_positive(x: i64) i64 requires x > 0 {
    return x
}
''',
        "main.x": r'''import lib
fn main() i64 {
    return need_positive(0)
}
''',
    }, "X-CONTRACT-REQUIRES", ""),
    ("missing file", {"main.x": r'''fn main() i64 {
    print(read_file("missing.txt"))
    return 0
}
'''}, "X-IO-READ", ""),
]


class XNativeTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        if os.name != "nt":
            raise unittest.SkipTest("native backend tests target Windows x86-64")
        clang = find_clang()
        if clang is None:
            raise unittest.SkipTest("clang was not found; install LLVM or set X_CLANG")
        cls.clang = clang
        cls.emit_program = load(ROOT / "compiler" / "emit.x")
        check_reference(cls.emit_program)
        cls.run_program = load(ROOT / "compiler" / "run.x")
        check_reference(cls.run_program)
        cls.runtime_temp = tempfile.TemporaryDirectory(prefix="x-native-runtime-")
        runtime_dir = Path(cls.runtime_temp.name)
        cls.runtime = {}
        for opt in ("0", "2"):
            runtime_object = runtime_dir / f"xrt-O{opt}.obj"
            completed = subprocess.run(
                [str(clang), "-std=c11", f"-O{opt}", "-c", str(ROOT / "runtime" / "xrt.c"),
                 "-o", str(runtime_object)],
                cwd=ROOT, capture_output=True, text=True, encoding="utf-8",
            )
            if completed.returncode != 0:
                raise AssertionError(completed.stdout + completed.stderr)
            cls.runtime[opt] = runtime_object

    @classmethod
    def tearDownClass(cls) -> None:
        cls.runtime_temp.cleanup()

    def run_emit(self, source: Path, ir_path: Path, core_path: Path | None = None) -> tuple[int, str]:
        output = io.StringIO()
        args = (str(source), str(ir_path)) if core_path is None else (str(source), str(ir_path), str(core_path))
        code = Interpreter(self.emit_program, args, ROOT, output).run()
        return code, output.getvalue()

    def run_x(self, target: Path, args: tuple[str, ...], cwd: Path) -> tuple[int, str]:
        output = io.StringIO()
        code = Interpreter(self.run_program, (str(target), *args), cwd, output).run()
        return code, output.getvalue()

    def compile_native(self, ir_path: Path, folder: Path, opt: str) -> Path:
        program_object = folder / f"program-O{opt}.obj"
        executable = folder / f"program-O{opt}.exe"
        compiled = subprocess.run(
            [str(self.clang), f"-O{opt}", "-c", str(ir_path), "-o", str(program_object)],
            cwd=ROOT, capture_output=True, text=True, encoding="utf-8",
        )
        self.assertEqual(compiled.returncode, 0, compiled.stderr)
        linked = subprocess.run(
            [str(self.clang), "-o", str(executable), str(program_object), str(self.runtime[opt])],
            cwd=ROOT, capture_output=True, text=True, encoding="utf-8",
        )
        self.assertEqual(linked.returncode, 0, linked.stderr)
        return executable

    def run_native(self, executable: Path, args: tuple[str, ...], cwd: Path) -> dict[str, object]:
        completed = subprocess.run(
            [str(executable), *args], cwd=cwd, capture_output=True, text=True,
            encoding="utf-8", errors="replace",
        )
        return {"returncode": completed.returncode, "stdout": completed.stdout, "stderr": completed.stderr}

    def run_case(self, files: dict[str, str], args: tuple[str, ...] = (),
                 entry: str = "main.x") -> dict[str, object]:
        with tempfile.TemporaryDirectory(prefix="x-native-case-") as temporary:
            root = Path(temporary)
            source_dir = root / "src"
            source_dir.mkdir()
            write_files(source_dir, files)
            target = source_dir / entry
            reference_cwd = root / "reference"
            x_cwd = root / "x"
            for folder in (reference_cwd, x_cwd):
                folder.mkdir()
            reference = run_reference(target, args, reference_cwd)
            x_code, x_text = self.run_x(target, args, x_cwd)
            ir_path = root / "program.ll"
            emit_code, emit_output = self.run_emit(target, ir_path)
            if reference["kind"] == "compile":
                expected = format_diagnostic(reference["fault"])
                self.assertEqual(reference["output"], "")
                self.assertEqual(emit_code, 2, emit_output)
                self.assertEqual(emit_output, expected)
                self.assertFalse(ir_path.exists())
                self.assertEqual(x_code, 2)
                self.assertEqual(x_text, expected)
                return {"reference": reference, "native": {}, "ir": None}
            self.assertEqual(emit_code, 0, emit_output)
            self.assertEqual(emit_output, "")
            self.assertTrue(ir_path.is_file())
            ir_text = ir_path.read_text(encoding="utf-8")
            natives = {}
            for opt in ("0", "2"):
                executable = self.compile_native(ir_path, root, opt)
                native_cwd = root / f"native-O{opt}"
                native_cwd.mkdir()
                natives[opt] = self.run_native(executable, args, native_cwd)
            if reference["kind"] == "ok":
                self.assertEqual(x_code, reference["code"])
                self.assertEqual(x_text, reference["output"])
                for opt in ("0", "2"):
                    native = natives[opt]
                    self.assertEqual(native["returncode"], reference["code"], native)
                    self.assertEqual(native["stdout"], reference["output"], native)
                    self.assertEqual(native["stderr"], "", native)
            else:
                self.assertEqual(reference["kind"], "fault")
                self.assertEqual(x_code, 1)
                x_prefix, x_diagnostic = split_diagnostic(x_text)
                self.assertEqual(x_prefix, reference["output"])
                self.assertIsNotNone(x_diagnostic, x_text)
                for opt in ("0", "2"):
                    native = natives[opt]
                    self.assertEqual(native["returncode"], 1, native)
                    self.assertEqual(native["stdout"], reference["output"], native)
                    stderr_prefix, native_diagnostic = split_diagnostic(native["stderr"])
                    self.assertEqual(stderr_prefix, "")
                    self.assertIsNotNone(native_diagnostic, native["stderr"])
                    self.assertEqual(native_diagnostic, x_diagnostic)
                    self.assertEqual(native_diagnostic[:4], reference["fault"][:4])
                    if native_diagnostic[4] != reference["fault"][4]:
                        self.assertEqual(native_diagnostic[3], "X-IO-READ")
                        self.assertTrue(reference["fault"][4].startswith("cannot read missing.txt: "))
                        self.assertEqual(native_diagnostic[4],
                                         "cannot read missing.txt: file not found")
            return {"reference": reference, "native": natives, "ir": ir_text}

    def test_examples_match_interpreter_on_debug_and_optimized(self) -> None:
        hello = (ROOT / "examples" / "hello.x").read_text(encoding="utf-8")
        expr = (ROOT / "examples" / "expr.x").read_text(encoding="utf-8")
        modules = ROOT / "examples" / "modules"
        cases = [
            ("hello", {"main.x": hello}, "sum = 12\n-2\n-1\n"),
            ("expr", {"main.x": expr}, "61\n"),
            (
                "modules",
                {
                    "main.x": (modules / "main.x").read_text(encoding="utf-8"),
                    "shapes.x": (modules / "shapes.x").read_text(encoding="utf-8"),
                    "greet.x": (modules / "greet.x").read_text(encoding="utf-8"),
                },
                "point 3,4\n30\n11\n",
            ),
        ]
        for name, files, expected_output in cases:
            with self.subTest(case=name):
                result = self.run_case(files)
                self.assertEqual(result["reference"]["kind"], "ok")
                for opt in ("0", "2"):
                    self.assertEqual((result["native"][opt]["returncode"], result["native"][opt]["stdout"]),
                                     (0, expected_output))

    def test_core_operations_and_control_flow(self) -> None:
        result = self.run_case({"main.x": CORE_OPS})
        self.assertEqual(result["reference"]["kind"], "ok")
        self.assertEqual(result["native"]["2"]["stdout"], result["native"]["0"]["stdout"])

    def test_aggregates_calls_and_equality(self) -> None:
        result = self.run_case({"main.x": AGGREGATE_OPS})
        self.assertEqual(result["reference"]["kind"], "ok")
        self.assertEqual(result["native"]["2"]["stdout"], result["native"]["0"]["stdout"])
        self.assertIn("dot\n", result["native"]["2"]["stdout"])

    def test_i64_arrays_preserve_semantics(self) -> None:
        source = r'''fn make_items() [i64] {
    return [1, 2, 3, 4, 5]
}
fn total(items: [i64]) i64 {
    var sum = 0
    var i = 0
    while i < len(items) {
        sum = sum + items[i]
        i = i + 1
    }
    return sum
}
record Box(items: [i64])
enum Bag { Of([i64]) }
fn main() i64 {
    var xs: [i64] = []
    var i = 0
    while i < 6 {
        push(xs, i * 10)
        i = i + 1
    }
    let alias = xs
    xs[1] = 99
    print(xs)
    print(alias == xs)
    print(alias == [0, 99, 20, 30, 40, 50])
    print(alias != [0, 1, 20, 30, 40, 50])
    print(len(xs))
    print(total(xs))
    let empty: [i64] = []
    push(empty, 7)
    print(empty)
    let grid: [[i64]] = [[1, 2], [3, 4, 5]]
    grid[1][2] = 7
    print(grid)
    print(grid == [[1, 2], [3, 4, 7]])
    let b = Box(items: xs)
    print(b)
    print(b.items[1])
    print(b == Box(items: [0, 99, 20, 30, 40, 50]))
    print(match Bag.Of(xs) { Bag.Of(items) => items[2] })
    let made = make_items()
    print(made)
    print(total(made))
    print(Bag.Of(made) == Bag.Of([1, 2, 3, 4, 5]))
    return 0
}
'''
        expected = (
            "[0, 99, 20, 30, 40, 50]\n"
            "true\n"
            "true\n"
            "true\n"
            "6\n"
            "239\n"
            "[7]\n"
            "[[1, 2], [3, 4, 7]]\n"
            "true\n"
            "Box { items: [0, 99, 20, 30, 40, 50] }\n"
            "99\n"
            "true\n"
            "20\n"
            "[1, 2, 3, 4, 5]\n"
            "15\n"
            "true\n"
        )
        result = self.run_case({"main.x": source})
        self.assertEqual(result["reference"]["kind"], "ok")
        self.assertEqual(result["reference"]["output"], expected)
        for opt in ("0", "2"):
            native = result["native"][opt]
            self.assertEqual((native["returncode"], native["stdout"], native["stderr"]),
                             (0, expected, ""), opt)

    def test_stack_allocated_i64_array_literals_preserve_semantics(self) -> None:
        source = r'''record Box(items: [i64])
enum Bag { Of([i64]) }

fn make_literal() [i64] {
    return [10, 20, 30]
}

fn set_at(items: [i64], index: i64, value: i64) void {
    items[index] = value
}

fn read_at(items: [i64], index: i64) i64 {
    return items[index]
}

fn raise_first(items: [i64]) void {
    items[0] = items[0] + 5
}

fn recursive_mix(n: i64) i64 {
    let local = [n, n + 1]
    if n == 0 {
        return local[0] + local[1]
    }
    let below = recursive_mix(n - 1)
    local[0] = local[0] + below
    return local[0] + local[1]
}

fn recursive_trail(n: i64, trail: [[i64]]) i64 {
    let local = [n * 10, n * 10 + 1]
    push(trail, local)
    if n == 0 {
        return local[1]
    }
    let deeper = recursive_trail(n - 1, trail)
    local[0] = local[0] + deeper
    return local[0] + local[1]
}

fn recursive_chain(n: i64) [i64] {
    let local = [n, n + 1]
    if n == 0 {
        return local
    }
    let below = recursive_chain(n - 1)
    local[0] = local[0] + below[0]
    return local
}

fn main() i64 {
    // Returned literals are fresh per call and remain usable after return.
    var made = make_literal()
    made[0] = 11
    push(made, 40)
    print(made)
    print(make_literal())
    let fresh = make_literal()
    let untouched = make_literal()
    fresh[1] = 99
    print(fresh)
    print(untouched)

    // Literals stored in records, enum payloads and nested arrays survive the loop.
    var box = Box(items: [0])
    var first_box = Box(items: [0])
    var bag = Bag.Of([0])
    var first_bag = Bag.Of([0])
    var grid: [[i64]] = [[0]]
    var first_grid: [[i64]] = [[0]]
    var i = 0
    while i < 3 {
        let local = [i * 10, i * 10 + 1]
        box = Box(items: local)
        bag = Bag.Of([i * 100, i * 100 + 1])
        grid = [[i, i + 1], [i + 2, i + 3]]
        if i == 0 {
            first_box = Box(items: local)
            first_bag = Bag.Of([i * 100, i * 100 + 1])
            first_grid = [[i, i + 1], [i + 2, i + 3]]
        }
        i = i + 1
    }
    print(box)
    print(box.items)
    box.items[0] = 77
    print(box.items)
    print(first_box.items)
    print(match bag { Bag.Of(items) => items })
    let bag_items = match bag { Bag.Of(items) => items }
    bag_items[1] = 88
    print(match bag { Bag.Of(items) => items })
    print(match first_bag { Bag.Of(items) => items })
    print(grid)
    grid[0][0] = 55
    print(grid)
    print(grid == [[55, 3], [4, 5]])
    print(first_grid)

    // Aliases created in a loop keep the iteration where they were assigned.
    var saved: [i64] = [0]
    var later: [i64] = [0]
    i = 0
    while i < 3 {
        let pos = [i, i + 1]
        if i == 1 {
            saved = pos
        }
        if i == 2 {
            later = pos
        }
        i = i + 1
    }
    saved[1] = 99
    print(saved)
    print(later)
    print(saved == later)

    var kept: [[i64]] = []
    i = 0
    while i < 3 {
        push(kept, [i * 2, i * 2 + 1])
        i = i + 1
    }
    print(kept)

    // push grows literals past four elements; aliases observe the mutation.
    var grown = [1, 2, 3]
    push(grown, 4)
    push(grown, 5)
    push(grown, 6)
    print(grown)
    print(len(grown))

    var long_grown = [10, 20, 30, 40, 50]
    push(long_grown, 60)
    push(long_grown, 70)
    print(long_grown)
    print(len(long_grown))

    var small = [1, 2, 3]
    let small_alias = small
    push(small, 4)
    push(small, 5)
    small[2] = 33
    print(small)
    print(small_alias)
    print(small == small_alias)

    var wide = [10, 20, 30, 40, 50]
    let wide_alias = wide
    push(wide, 60)
    push(wide, 70)
    wide[4] = 55
    print(wide)
    print(wide_alias)
    print(len(wide))
    print(wide == wide_alias)

    // Mutation through functions that only index and set arrays.
    var target = [1, 2, 3]
    let target_alias = target
    set_at(target, 1, 42)
    raise_first(target)
    print(target)
    print(target_alias)
    print(read_at(target_alias, 1))
    print(target == [6, 42, 3])

    // Each recursive call keeps its own literal storage.
    print(recursive_mix(0))
    print(recursive_mix(3))
    var trail: [[i64]] = []
    print(recursive_trail(3, trail))
    print(trail)
    print(recursive_chain(3))
    print(recursive_chain(1))

    // len, print and equality on stack-eligible literals.
    var counted = [1, 2, 3]
    print(counted)
    print(len(counted))
    print(counted == [1, 2, 3])
    print(counted != [1, 2, 4])
    let other_counted = [1, 2, 3]
    print(counted == other_counted)
    print([1, 2, 3])
    print(len([1, 2, 3]))
    print(len([7, 8, 9, 10, 11]))
    print([1, 2, 3] == [1, 2, 3])
    print([1, 2, 3] != [1, 2, 3])
    print([1, 2] == [1, 2, 3])
    print([1, 2, 3] == [1, 2, 4])
    let empty_one: [i64] = []
    let empty_two: [i64] = []
    print(empty_one == empty_two)
    print(empty_one == [1])

    // Conditional assignment keeps outer values from earlier iterations.
    var even: [i64] = [0]
    var odd: [i64] = [0]
    i = 0
    while i < 5 {
        let candidate = [i * 10, i * 10 + 1]
        if i % 2 == 0 {
            even = candidate
        } else {
            odd = [i * 100]
        }
        i = i + 1
    }
    print(even)
    print(odd)
    even[0] = 400
    print(even)
    print(odd)
    return 0
}
'''
        expected = (
            "[11, 20, 30, 40]\n"
            "[10, 20, 30]\n"
            "[10, 99, 30]\n"
            "[10, 20, 30]\n"
            "Box { items: [20, 21] }\n"
            "[20, 21]\n"
            "[77, 21]\n"
            "[0, 1]\n"
            "[200, 201]\n"
            "[200, 88]\n"
            "[0, 1]\n"
            "[[2, 3], [4, 5]]\n"
            "[[55, 3], [4, 5]]\n"
            "true\n"
            "[[0, 1], [2, 3]]\n"
            "[1, 99]\n"
            "[2, 3]\n"
            "false\n"
            "[[0, 1], [2, 3], [4, 5]]\n"
            "[1, 2, 3, 4, 5, 6]\n"
            "6\n"
            "[10, 20, 30, 40, 50, 60, 70]\n"
            "7\n"
            "[1, 2, 33, 4, 5]\n"
            "[1, 2, 33, 4, 5]\n"
            "true\n"
            "[10, 20, 30, 40, 55, 60, 70]\n"
            "[10, 20, 30, 40, 55, 60, 70]\n"
            "7\n"
            "true\n"
            "[6, 42, 3]\n"
            "[6, 42, 3]\n"
            "42\n"
            "true\n"
            "1\n"
            "16\n"
            "124\n"
            "[[93, 31], [42, 21], [11, 11], [0, 1]]\n"
            "[6, 4]\n"
            "[1, 2]\n"
            "[1, 2, 3]\n"
            "3\n"
            "true\n"
            "true\n"
            "true\n"
            "[1, 2, 3]\n"
            "3\n"
            "5\n"
            "true\n"
            "false\n"
            "false\n"
            "false\n"
            "true\n"
            "false\n"
            "[40, 41]\n"
            "[300]\n"
            "[400, 41]\n"
            "[300]\n"
        )
        result = self.run_case({"main.x": source})
        self.assertEqual(result["reference"]["kind"], "ok")
        self.assertEqual(result["reference"]["output"], expected)
        for opt in ("0", "2"):
            native = result["native"][opt]
            self.assertEqual((native["returncode"], native["stdout"], native["stderr"]),
                             (0, expected, ""), opt)

    def test_constant_i64_array_lengths_preserve_semantics(self) -> None:
        source = r'''fn len_of(xs: [i64]) i64 {
    return len(xs)
}

fn print_first_and_len(xs: [i64]) i64 {
    print(xs[0])
    return len(xs)
}

fn push_unrelated_then_call(xs: [i64]) i64 {
    var scratch = [100]
    push(scratch, 200)
    return print_first_and_len(xs)
}

fn grow(xs: [i64]) i64 {
    push(xs, 9)
    return len(xs)
}

fn countdown(xs: [i64], n: i64) i64 {
    if n == 0 {
        return len(xs) + xs[1]
    }
    return xs[0] + countdown(xs, n - 1)
}

fn branch_lengths(xs: [i64], n: i64) i64 {
    if n == 0 {
        return len(xs) + xs[0]
    }
    if n == 1 {
        return branch_lengths([8, 9], 0) + branch_lengths(xs, 0)
    }
    return len(xs)
}

fn alias_len(xs: [i64]) i64 {
    let y = xs
    return len(y) + xs[0]
}

fn mutate_base(xs: [i64]) i64 {
    return len(xs) + xs[0]
}

fn mutate_mid(xs: [i64]) i64 {
    xs[1] = xs[1] + 10
    return mutate_base(xs)
}

fn chain_base(xs: [i64]) i64 {
    print(len(xs))
    return xs[0]
}

fn chain_mid(xs: [i64]) i64 {
    return chain_base(xs)
}

fn make_pair() [i64] {
    return [1, 2]
}

fn take_len(xs: [i64]) i64 {
    return len(xs)
}

fn main() i64 {
    // 1. Literal arguments of two different lengths stay independent per call.
    print(len_of([1, 2]))
    print(len_of([1, 2, 3]))
    print(len_of([4, 5]))

    // 2. A fixed-literal caller and an unknown-parameter caller share one function.
    print(print_first_and_len([1, 2, 3]))
    print(push_unrelated_then_call([9]))

    // 3. push on a parameter array invalidates the literal's constant length.
    var grown = [1, 2]
    print(grow(grown))
    print(len(grown))
    print(grown)

    // 4. Recursive calls keep the constant length of the passed literal.
    print(countdown([5, 6, 7], 2))

    // 5. Recursive branches with different literal lengths keep their own lengths.
    print(branch_lengths([1, 2, 3], 1))

    // 7. A zero-length typed local keeps length 0 through a call.
    let empty_len: [i64] = []
    print(len_of(empty_len))

    // 8. Aliases and pushes between calls keep lengths dynamic.
    var alias_source = [1, 2, 3]
    print(alias_len(alias_source))
    push(alias_source, 4)
    print(alias_len(alias_source))

    // 9. Propagation through nested calls survives element mutation.
    let mutate_source = [1, 2, 3, 4]
    print(mutate_mid(mutate_source))
    print(mutate_source)

    // 10. Two stack literals of different lengths through one len function.
    let ten_a = [1, 2]
    let ten_b = [3, 4, 5]
    print(len_of(ten_a) + len_of(ten_b))
    print(len(ten_a))

    // 11. A fixed-length stack literal through a call chain with no push.
    print(chain_mid([10, 20, 30, 40]))

    // 12. A returned heap array stays dynamic across push and later calls.
    var made = make_pair()
    print(take_len(made))
    push(made, 3)
    print(take_len(made))
    return 0
}
'''
        expected = (
            "2\n"
            "3\n"
            "2\n"
            "1\n"
            "3\n"
            "9\n"
            "1\n"
            "3\n"
            "3\n"
            "[1, 2, 9]\n"
            "19\n"
            "14\n"
            "0\n"
            "4\n"
            "5\n"
            "5\n"
            "[1, 12, 3, 4]\n"
            "5\n"
            "2\n"
            "4\n"
            "10\n"
            "2\n"
            "3\n"
        )
        result = self.run_case({"main.x": source})
        self.assertEqual(result["reference"]["kind"], "ok")
        self.assertEqual(result["reference"]["output"], expected)
        for opt in ("0", "2"):
            native = result["native"][opt]
            self.assertEqual((native["returncode"], native["stdout"], native["stderr"]),
                             (0, expected, ""), opt)

        # 6. Static-length out-of-bounds must still fault like the reference.
        fault_source = r'''fn at(xs: [i64], index: i64) i64 {
    return xs[index]
}

fn main() i64 {
    return at([10, 20, 30], 3)
}
'''
        fault = self.run_case({"main.x": fault_source})
        self.assertEqual(fault["reference"]["kind"], "fault")
        self.assertEqual(fault["reference"]["fault"][3], "X-INDEX-BOUNDS")
        self.assertEqual(fault["reference"]["output"], "")
        expected_diagnostic = format_diagnostic(fault["reference"]["fault"])
        for opt in ("0", "2"):
            native = fault["native"][opt]
            self.assertEqual(native["returncode"], 1, opt)
            self.assertEqual(native["stdout"], "", opt)
            self.assertEqual(native["stderr"], expected_diagnostic, opt)

        empty_fault_source = r'''fn at(xs: [i64], index: i64) i64 {
    return xs[index]
}

fn main() i64 {
    let xs: [i64] = []
    return at(xs, 0)
}
'''
        empty_fault = self.run_case({"main.x": empty_fault_source})
        self.assertEqual(empty_fault["reference"]["kind"], "fault")
        self.assertEqual(empty_fault["reference"]["fault"][3], "X-INDEX-BOUNDS")
        self.assertEqual(empty_fault["reference"]["output"], "")
        empty_diagnostic = format_diagnostic(empty_fault["reference"]["fault"])
        for opt in ("0", "2"):
            native = empty_fault["native"][opt]
            self.assertEqual(native["returncode"], 1, opt)
            self.assertEqual(native["stdout"], "", opt)
            self.assertEqual(native["stderr"], empty_diagnostic, opt)

        negative_fault_source = r'''fn at(xs: [i64], index: i64) i64 {
    return xs[index]
}

fn main() i64 {
    return at([10, 20, 30], -1)
}
'''
        negative_fault = self.run_case({"main.x": negative_fault_source})
        self.assertEqual(negative_fault["reference"]["kind"], "fault")
        self.assertEqual(negative_fault["reference"]["fault"][3], "X-INDEX-BOUNDS")
        self.assertEqual(negative_fault["reference"]["output"], "")
        negative_diagnostic = format_diagnostic(negative_fault["reference"]["fault"])
        for opt in ("0", "2"):
            native = negative_fault["native"][opt]
            self.assertEqual(native["returncode"], 1, opt)
            self.assertEqual(native["stdout"], "", opt)
            self.assertEqual(native["stderr"], negative_diagnostic, opt)

    def test_counted_push_loop_lengths_preserve_semantics(self) -> None:
        source = r'''fn append_one(xs: [i64], v: i64) void {
    push(xs, v)
}

fn single_256() i64 {
    var data: [i64] = []
    var i = 0
    while i < 256 {
        push(data, (i * 37 + 11) % 251)
        i = i + 1
    }
    print(len(data))
    print(data[0])
    print(data[255])
    data[100] = 12345
    print(data[100])
    return len(data)
}

fn dual_1024() i64 {
    var a: [i64] = []
    var b: [i64] = []
    var i = 0
    while i < 1024 {
        push(a, (i * 13 + 7) % 17)
        push(b, (i * 29 + 3) % 19)
        i = i + 1
    }
    var total = 0
    var j = 0
    while j < len(a) {
        total = total + a[j] * b[j]
        j = j + 1
    }
    print(len(a))
    print(len(b))
    print(total)
    return total
}

fn two_pushes() i64 {
    var xs: [i64] = []
    var i = 0
    while i < 7 {
        push(xs, i)
        push(xs, 100 + i)
        i = i + 1
    }
    print(len(xs))
    print(xs[0])
    print(xs[13])
    return len(xs)
}

fn literal_plus_pushes() i64 {
    var xs: [i64] = [10, 20, 30]
    var i = 0
    while i < 5 {
        push(xs, i)
        i = i + 1
    }
    print(len(xs))
    print(xs[0])
    print(xs[2])
    print(xs[7])
    xs[3] = 77
    print(xs[3])
    return len(xs)
}

fn offset_step_lt() i64 {
    var xs: [i64] = []
    var i = 3
    while i < 20 {
        push(xs, i)
        i = i + 2
    }
    print(len(xs))
    print(xs[0])
    print(xs[8])
    return len(xs)
}

fn offset_step_le() i64 {
    var xs: [i64] = []
    var i = 2
    while i <= 20 {
        push(xs, i)
        i = i + 3
    }
    print(len(xs))
    print(xs[6])
    return len(xs)
}

fn offset_step_ne() i64 {
    var xs: [i64] = []
    var i = 0
    while i != 10 {
        push(xs, i)
        i = i + 2
    }
    print(len(xs))
    print(xs[4])
    return len(xs)
}

fn reversed_bound() i64 {
    var xs: [i64] = []
    var i = 1
    while 9 > i {
        push(xs, i)
        i = i + 4
    }
    print(len(xs))
    print(xs[1])
    return len(xs)
}

fn build_from_param(n: i64) i64 {
    var xs: [i64] = []
    var i = 0
    while i < n {
        push(xs, i)
        i = i + 1
    }
    print(len(xs))
    print(xs[0])
    return len(xs)
}

fn read_inside_loop() i64 {
    var xs: [i64] = []
    var i = 0
    while i < 5 {
        push(xs, i * 2)
        print(len(xs))
        i = i + 1
    }
    print(len(xs))
    print(xs[4])
    return 0
}

fn helper_push_loop() i64 {
    var xs: [i64] = []
    var i = 0
    while i < 5 {
        append_one(xs, i)
        i = i + 1
    }
    print(len(xs))
    print(xs[4])
    return len(xs)
}

fn early_return_loop() i64 {
    var xs: [i64] = []
    var i = 0
    while i < 10 {
        push(xs, i)
        if i == 3 {
            return len(xs)
        }
        i = i + 1
    }
    return len(xs)
}

fn alias_push_loop() i64 {
    var xs: [i64] = []
    let ys = xs
    var i = 0
    while i < 6 {
        push(ys, i)
        i = i + 1
    }
    push(xs, 99)
    print(len(xs))
    print(len(ys))
    print(xs[2])
    print(ys[6])
    return 0
}

fn unknown_bounds(xs: [i64]) i64 {
    var ys: [i64] = []
    var i = 0
    while i < len(xs) {
        push(ys, xs[i])
        i = i + 1
    }
    print(len(ys))
    return len(ys)
}

fn conditional_push_loop() i64 {
    var xs: [i64] = []
    var i = 0
    while i < 6 {
        if i % 2 == 0 {
            push(xs, i)
        }
        i = i + 1
    }
    print(len(xs))
    print(xs[2])
    return len(xs)
}

fn eq_bound() i64 {
    var xs: [i64] = []
    var i = 5
    while i == 5 {
        push(xs, i * 10)
        i = i + 1
    }
    print(len(xs))
    print(xs[0])
    return len(xs)
}

fn reversed_ge_bound() i64 {
    var xs: [i64] = []
    var i = 1
    while 9 >= i {
        push(xs, i)
        i = i + 4
    }
    print(len(xs))
    print(xs[2])
    return len(xs)
}

fn zero_trip_le() i64 {
    var xs: [i64] = []
    var i = 5
    while i <= 4 {
        push(xs, i)
        i = i + 1
    }
    print(len(xs))
    return len(xs)
}

fn post_loop_branch_use() i64 {
    var xs: [i64] = []
    var i = 0
    while i < 5 {
        push(xs, i + 100)
        i = i + 1
    }
    var out = 0
    if len(xs) == 5 {
        print(len(xs))
        print(xs[4])
        out = len(xs)
    } else {
        print(-1)
        out = -1
    }
    return out
}

fn main() i64 {
    print(single_256())
    print(dual_1024())
    print(two_pushes())
    print(literal_plus_pushes())
    print(offset_step_lt())
    print(offset_step_le())
    print(offset_step_ne())
    print(reversed_bound())
    print(build_from_param(4))
    print(build_from_param(7))
    print(read_inside_loop())
    print(helper_push_loop())
    print(early_return_loop())
    print(alias_push_loop())
    print(unknown_bounds([5, 6, 7, 8]))
    print(conditional_push_loop())
    print(eq_bound())
    print(reversed_ge_bound())
    print(zero_trip_le())
    print(post_loop_branch_use())
    return 0
}
'''
        expected = (
            "256\n"
            "11\n"
            "159\n"
            "12345\n"
            "256\n"
            "1024\n"
            "1024\n"
            "73813\n"
            "73813\n"
            "14\n"
            "0\n"
            "106\n"
            "14\n"
            "8\n"
            "10\n"
            "30\n"
            "4\n"
            "77\n"
            "8\n"
            "9\n"
            "3\n"
            "19\n"
            "9\n"
            "7\n"
            "20\n"
            "7\n"
            "5\n"
            "8\n"
            "5\n"
            "2\n"
            "5\n"
            "2\n"
            "4\n"
            "0\n"
            "4\n"
            "7\n"
            "0\n"
            "7\n"
            "1\n"
            "2\n"
            "3\n"
            "4\n"
            "5\n"
            "5\n"
            "8\n"
            "0\n"
            "5\n"
            "4\n"
            "5\n"
            "4\n"
            "7\n"
            "7\n"
            "2\n"
            "99\n"
            "0\n"
            "4\n"
            "4\n"
            "3\n"
            "4\n"
            "3\n"
            "1\n"
            "50\n"
            "1\n"
            "3\n"
            "9\n"
            "3\n"
            "0\n"
            "0\n"
            "5\n"
            "104\n"
            "5\n"
        )
        result = self.run_case({"main.x": source})
        self.assertEqual(result["reference"]["kind"], "ok")
        self.assertEqual(result["reference"]["output"], expected)
        for opt in ("0", "2"):
            native = result["native"][opt]
            self.assertEqual((native["returncode"], native["stdout"], native["stderr"]),
                             (0, expected, ""), opt)

        fault_cases = [
            ("positive", r'''fn main() i64 {
    var xs: [i64] = []
    var i = 0
    while i < 4 {
        push(xs, i)
        i = i + 1
    }
    print(len(xs))
    return xs[4]
}
''', "4\n"),
            ("zero length", r'''fn main() i64 {
    var xs: [i64] = []
    var i = 5
    while i < 5 {
        push(xs, i)
        i = i + 1
    }
    print(len(xs))
    return xs[0]
}
''', "0\n"),
            ("negative", r'''fn main() i64 {
    var xs: [i64] = []
    var i = 0
    while i < 3 {
        push(xs, i)
        i = i + 1
    }
    print(len(xs))
    return xs[-1]
}
''', "3\n"),
        ]
        for name, fault_source, expected_prefix in fault_cases:
            with self.subTest(fault=name):
                fault = self.run_case({"main.x": fault_source})
                self.assertEqual(fault["reference"]["kind"], "fault")
                self.assertEqual(fault["reference"]["fault"][3], "X-INDEX-BOUNDS")
                self.assertEqual(fault["reference"]["output"], expected_prefix)
                expected_diagnostic = format_diagnostic(fault["reference"]["fault"])
                for opt in ("0", "2"):
                    native = fault["native"][opt]
                    self.assertEqual(native["returncode"], 1, opt)
                    self.assertEqual(native["stdout"], expected_prefix, opt)
                    self.assertEqual(native["stderr"], expected_diagnostic, opt)

    def test_strings_files_and_arguments(self) -> None:
        result = self.run_case({"main.x": STRINGS_IO_ARGS}, args=("alpha", "beta"))
        self.assertEqual(result["reference"]["kind"], "ok")
        expected = (
            "8\n13\né\n额\néllo \ntrue\n65\n☃\n-42\n-9223372036854775808\n"
            "abcd额\n8\n8\na\nb\tc\\\"d\n3\n3\n0\n"
            "false\ntrue\nfalse\nhéllo 金额\n\n2\nalpha\nbeta\n"
        )
        for opt in ("0", "2"):
            self.assertEqual((result["native"][opt]["returncode"], result["native"][opt]["stdout"]),
                             (0, expected))

    def test_loop_aggregate_temporaries_do_not_grow_stack(self) -> None:
        source = r'''record Pair(a: i64, b: i64)
enum E { Wrap(i64) }
fn main() i64 {
    var total = 0
    var i = 0
    while i < 200000 {
        let xs: [i64] = [i, i + 1]
        let p = Pair(a: xs[0], b: xs[1])
        let e = E.Wrap(p.a)
        total = total + xs[1] + p.b + match e { E.Wrap(v) => v }
        i = i + 1
    }
    print(total)
    return 0
}
'''
        with tempfile.TemporaryDirectory(prefix="x-native-stack-") as temporary:
            root = Path(temporary)
            source_dir = root / "src"
            source_dir.mkdir()
            write_files(source_dir, {"main.x": source})
            ir_path = root / "program.ll"
            self.assertEqual(self.run_emit(source_dir / "main.x", ir_path), (0, ""))
            for opt in ("0", "2"):
                executable = self.compile_native(ir_path, root, opt)
                native = self.run_native(executable, (), root)
                self.assertEqual((native["returncode"], native["stdout"], native["stderr"]),
                                 (0, "60000100000\n", ""), opt)

    def test_exit_values(self) -> None:
        cases = [
            (r'''fn main() i64 { print("ok"); return 7 }
''', 7, "ok\n"),
            (r'''fn main() void { print("void") }
''', 0, "void\n"),
        ]
        for source, expected_code, expected_output in cases:
            with self.subTest(source=source):
                result = self.run_case({"main.x": source})
                for opt in ("0", "2"):
                    self.assertEqual((result["native"][opt]["returncode"], result["native"][opt]["stdout"]),
                                     (expected_code, expected_output))

    def test_runtime_faults_match_interpreter(self) -> None:
        for name, files, expected_code, expected_output in FAULT_CASES:
            with self.subTest(case=name):
                result = self.run_case(files)
                self.assertEqual(result["reference"]["kind"], "fault")
                self.assertEqual(result["reference"]["fault"][3], expected_code)
                for opt in ("0", "2"):
                    native = result["native"][opt]
                    self.assertEqual(native["returncode"], 1)
                    self.assertEqual(native["stdout"], expected_output)
                    self.assertIn(f"error[{expected_code}]: ", native["stderr"])
                if name == "missing file":
                    self.assertTrue(result["native"]["2"]["stderr"].endswith(
                        "error[X-IO-READ]: cannot read missing.txt: file not found\n"))

    def test_compile_errors_match_reference(self) -> None:
        cases = [
            ("parse error", {"main.x": "fn main() i64 { let x = }\n"}, "X-PARSE-EXPRESSION"),
            ("type error", {"main.x": 'fn main() i64 { return "s" }\n'}, "X-TYPE-MISMATCH"),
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
        for name, files, expected_code in cases:
            with self.subTest(case=name):
                result = self.run_case(files)
                self.assertEqual(result["reference"]["kind"], "compile")
                self.assertEqual(result["reference"]["fault"][3], expected_code)

    def test_ir_is_deterministic_and_pinned(self) -> None:
        manifest = json.loads((ROOT / "native" / "toolchain.json").read_text(encoding="utf-8"))
        source = (ROOT / "examples" / "hello.x").read_text(encoding="utf-8")
        with tempfile.TemporaryDirectory(prefix="x-native-ir-") as temporary:
            folder = Path(temporary)
            source_dir = folder / "src"
            source_dir.mkdir()
            write_files(source_dir, {"main.x": source})
            first = folder / "first.ll"
            second = folder / "second.ll"
            first_core = folder / "first.core"
            second_core = folder / "second.core"
            self.assertEqual(self.run_emit(source_dir / "main.x", first, first_core), (0, ""))
            self.assertEqual(self.run_emit(source_dir / "main.x", second, second_core), (0, ""))
            first_text = first.read_text(encoding="utf-8")
            self.assertEqual(first_text, second.read_text(encoding="utf-8"))
            self.assertEqual(first_core.read_text(encoding="utf-8"), second_core.read_text(encoding="utf-8"))
            self.assertIn(f'target triple = "{manifest["target_triple"]}"', first_text)
            self.assertIn("@x_fn_main", first_text)
            self.assertIn("@x_set_args", first_text)
            self.assertTrue(first_text.endswith("\n"))

            third = folder / "third.ll"
            third_core = folder / "third.core"
            self.assertEqual(self.run_emit(source_dir / "main.x", third, third_core), (0, ""))
            self.assertEqual(first_text, third.read_text(encoding="utf-8"))
            self.assertEqual(first_core.read_text(encoding="utf-8"), third_core.read_text(encoding="utf-8"))
            core_text = first_core.read_text(encoding="utf-8")
            self.assertTrue(core_text.startswith("(core 1 "))
            self.assertTrue(core_text.endswith(")"))

    def test_emit_usage_without_arguments(self) -> None:
        output = io.StringIO()
        code = Interpreter(self.emit_program, (), ROOT, output).run()
        self.assertEqual((code, output.getvalue()),
                         (2, "usage: emit.x FILE OUT.ll [OUT.core] [OUT.hdr]\n"))

    def test_build_tool_round_trip_ir_assembly_and_diagnostics(self) -> None:
        with tempfile.TemporaryDirectory(prefix="x-native-tool-") as temporary:
            folder = Path(temporary)
            executable = folder / "hello.exe"
            ir_path = folder / "hello.ll"
            asm_path = folder / "hello.s"
            core_path = folder / "hello.core"
            completed = subprocess.run(
                [sys.executable, "-B", "tools/build_native.py", "examples/hello.x", str(executable),
                 "--emit-llvm", str(ir_path), "--emit-core", str(core_path), "--emit-asm", str(asm_path)],
                cwd=ROOT, capture_output=True, text=True, encoding="utf-8",
            )
            self.assertEqual(completed.returncode, 0, completed.stderr)
            self.assertEqual(completed.stdout, "")
            run = subprocess.run(
                [str(executable)], cwd=folder, capture_output=True, text=True, encoding="utf-8",
            )
            self.assertEqual((run.returncode, run.stdout, run.stderr), (0, "sum = 12\n-2\n-1\n", ""))
            self.assertTrue(ir_path.is_file())
            self.assertIn("@x_fn_main", ir_path.read_text(encoding="utf-8"))
            core_text = core_path.read_text(encoding="utf-8")
            self.assertTrue(core_text.startswith("(core 1 "))
            self.assertTrue(core_text.endswith(")"))
            self.assertIn("(fn main", core_text)
            assembly = asm_path.read_text(encoding="utf-8")
            self.assertIn("main", assembly)
            self.assertGreater(len(assembly), 100)

            bad = folder / "bad.x"
            bad.write_text('fn main() i64 { return "s" }\n', encoding="utf-8", newline="")
            bad_exe = folder / "bad.exe"
            failed = subprocess.run(
                [sys.executable, "-B", "tools/build_native.py", str(bad), str(bad_exe)],
                cwd=ROOT, capture_output=True, text=True, encoding="utf-8",
            )
            self.assertEqual(failed.returncode, 2)
            self.assertIn("error[X-TYPE-MISMATCH]: return value: expected i64, found str", failed.stderr)
            self.assertFalse(bad_exe.exists())

    def test_benchmark_loop_runs_native_and_emits_assembly(self) -> None:
        source = (ROOT / "benchmarks" / "loop.x").read_text(encoding="utf-8")
        with tempfile.TemporaryDirectory(prefix="x-native-loop-") as temporary:
            folder = Path(temporary)
            source_dir = folder / "src"
            source_dir.mkdir()
            write_files(source_dir, {"main.x": source})
            ir_path = folder / "loop.ll"
            self.assertEqual(self.run_emit(source_dir / "main.x", ir_path), (0, ""))
            outputs = []
            for opt in ("0", "2"):
                executable = self.compile_native(ir_path, folder, opt)
                started = time.perf_counter()
                completed = subprocess.run(
                    [str(executable)], cwd=folder, capture_output=True, text=True, encoding="utf-8",
                )
                elapsed = time.perf_counter() - started
                self.assertEqual((completed.returncode, completed.stdout, completed.stderr),
                                 (0, "4999999950000000\n", ""))
                self.assertGreater(elapsed, 0.0)
                outputs.append((opt, elapsed))
            optimized_asm = folder / "loop-O2.s"
            assembled = subprocess.run(
                [str(self.clang), "-O2", "-S", "-o", str(optimized_asm), str(ir_path)],
                cwd=ROOT, capture_output=True, text=True, encoding="utf-8",
            )
            self.assertEqual(assembled.returncode, 0, assembled.stderr)
            assembly = optimized_asm.read_text(encoding="utf-8")
            self.assertIn("main", assembly)
            self.assertIn("x_fn_main", assembly)
            self.assertGreater(len(assembly.splitlines()), 20)


if __name__ == "__main__":
    unittest.main()
