from __future__ import annotations

import io
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from bootstrap.s0.checker import check
from bootstrap.s0.diagnostics import RuntimeFault, XDiagnostic
from bootstrap.s0.lexer import tokenize
from bootstrap.s0.parser import parse
from bootstrap.s0.runtime import Interpreter


ROOT = Path(__file__).resolve().parents[1]
SOURCE_NAMES = {"IDENT": "ident", "INT": "int", "STRING": "str"}


def run_source(source: str, argv: tuple[str, ...] = (), cwd: Path | None = None) -> tuple[int, str]:
    program = parse(tokenize(source))
    check(program)
    output = io.StringIO()
    exit_code = Interpreter(program, argv, cwd or ROOT, output).run()
    return exit_code, output.getvalue()


def run_program_file(path: Path, argv: tuple[str, ...] = ()) -> tuple[int, str]:
    with path.open("r", encoding="utf-8", newline="") as handle:
        source = handle.read()
    return run_source(source, argv)


def reference_tokens(source: str) -> list[str]:
    return [
        f"{SOURCE_NAMES.get(token.kind, token.kind)}\t{token.span.start}\t{token.span.end}"
        for token in tokenize(source) if token.kind != "EOF"
    ]


class InterpreterTests(unittest.TestCase):
    def test_checked_arithmetic_and_truncation(self) -> None:
        code, output = run_source(
            "fn main() i64 {"
            " print(-7 / 3); print(-7 % 3); print(7 / -3); print(7 % -3);"
            " print(2 + 3 * 4); return 0 }"
        )
        self.assertEqual(code, 0)
        self.assertEqual(output, "-2\n-1\n-2\n1\n14\n")

    def test_overflow_and_zero_division_are_faults(self) -> None:
        with self.assertRaises(RuntimeFault) as caught:
            run_source("fn main() i64 { let x = 9223372036854775807; return x + 1 }")
        self.assertEqual(caught.exception.code, "X-ARITH-OVERFLOW")
        with self.assertRaises(RuntimeFault) as caught:
            run_source("fn main() i64 { return 1 / 0 }")
        self.assertEqual(caught.exception.code, "X-ARITH-DIV-ZERO")
        code, output = run_source(
            "fn main() i64 { let m = 0 - 9223372036854775807 - 1; print(m % -1); return 0 }"
        )
        self.assertEqual((code, output), (0, "0\n"))
        with self.assertRaises(RuntimeFault) as caught:
            run_source("fn main() i64 { let m = 0 - 9223372036854775807 - 1; return m / -1 }")
        self.assertEqual(caught.exception.code, "X-ARITH-OVERFLOW")

    def test_functions_recursion_and_short_circuit(self) -> None:
        code, output = run_source(
            "fn fib(n: i64) i64 { if n < 2 { return n } return fib(n - 1) + fib(n - 2) }"
            "fn main() i64 {"
            " let a = false and (1 / 0 == 0);"
            " let b = true or (1 / 0 == 0);"
            " print(fib(10)); print(a); print(b); return 0 }"
        )
        self.assertEqual(code, 0)
        self.assertEqual(output, "55\nfalse\ntrue\n")

    def test_let_is_immutable_but_var_can_be_assigned(self) -> None:
        with self.assertRaises(XDiagnostic) as caught:
            run_source("fn main() i64 { let x = 1; x = 2; return x }")
        self.assertEqual(caught.exception.code, "X-TYPE-IMMUTABLE")
        code, output = run_source(
            "fn main() i64 { var x = 1; if true { var x = 5; print(x) } x = x + 1; print(x); return 0 }"
        )
        self.assertEqual((code, output), (0, "5\n2\n"))

    def test_contracts_are_checked_at_call_time(self) -> None:
        code, output = run_source(
            "fn half(n: i64) i64 requires n > 0 { return n / 2 }"
            "fn main() i64 { print(half(8)); return 0 }"
        )
        self.assertEqual((code, output), (0, "4\n"))
        with self.assertRaises(RuntimeFault) as caught:
            run_source(
                "fn half(n: i64) i64 requires n > 0 { return n / 2 }"
                "fn main() i64 { return half(0) }"
            )
        self.assertEqual(caught.exception.code, "X-CONTRACT-REQUIRES")
        self.assertIn("half", caught.exception.message)

    def test_type_errors_include_immutability_and_missing_return(self) -> None:
        cases = {
            "fn main() i64 { return true }": "X-TYPE-MISMATCH",
            "fn main() i64 { if true { return 1 } }": "X-TYPE-MISSING-RETURN",
            "fn main() i64 { let x = nope; return 0 }": "X-TYPE-UNKNOWN-NAME",
            "fn main() i64 { print(missing()); return 0 }": "X-TYPE-UNKNOWN-FUNCTION",
        }
        for source, code in cases.items():
            with self.subTest(code=code), self.assertRaises(XDiagnostic) as caught:
                run_source(source)
            self.assertEqual(caught.exception.code, code)

    def test_string_helpers_and_unicode_byte_spans(self) -> None:
        source = (
            'fn main() i64 { let s = "金额"; print(len(s)); print(ord("金"));'
            ' print(substring(s, 1, 2)); print(utf8_len(s)); return 0 }'
        )
        self.assertEqual(run_source(source), (0, "2\n37329\n额\n6\n"))
        token = next(token for token in tokenize(source) if token.kind == "STRING" and token.text == "金额")
        start = len(source[:source.index('"金额"')].encode("utf-8"))
        self.assertEqual((token.span.start, token.span.end - token.span.start), (start, 8))

    def test_builtins_read_arguments_and_files(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            folder = Path(temporary)
            code, output = run_source(
                'fn main() i64 { write_file("out.txt", "ok\\n"); print(read_file("out.txt"));'
                ' print(argc()); print(arg(0)); return 0 }',
                ("hello",), folder,
            )
            self.assertEqual(code, 0)
            self.assertEqual(output, "ok\n\n1\nhello\n")
            with self.assertRaises(RuntimeFault) as caught:
                run_source('fn main() i64 { let s = read_file("missing.txt"); return 0 }', cwd=folder)
            self.assertEqual(caught.exception.code, "X-IO-READ")

    def test_cli_runs_the_example(self) -> None:
        completed = subprocess.run(
            [sys.executable, "-B", "-m", "bootstrap.s0", "examples/hello.x"],
            cwd=ROOT, capture_output=True, text=True, encoding="utf-8",
        )
        self.assertEqual(completed.returncode, 0, completed.stderr)
        self.assertEqual(completed.stdout, "sum = 12\n-2\n-1\n")


class RecordAndEnumTests(unittest.TestCase):
    def test_records_fields_nesting_and_structural_equality(self) -> None:
        source = (
            "record Point(x: i64, y: i64)"
            "record Segment(start: Point, end: Point)"
            "fn length_squared(s: Segment) i64 {"
            " let dx = s.end.x - s.start.x;"
            " let dy = s.end.y - s.start.y;"
            " return dx * dx + dy * dy }"
            "fn main() i64 {"
            " let a = Point(x: 1, y: 2);"
            " let b = Point(y: 5, x: 4);"
            " let s = Segment(start: a, end: b);"
            " print(length_squared(s));"
            " print(b);"
            " print(a == Point(x: 1, y: 2));"
            " print(a != b);"
            " return 0 }"
        )
        code, output = run_source(source)
        self.assertEqual(code, 0)
        self.assertEqual(output, "18\nPoint { x: 4, y: 5 }\ntrue\ntrue\n")

    def test_recursive_enum_and_exhaustive_match(self) -> None:
        source = (
            "enum Expr { Int(i64), Add(Expr, Expr), Mul(Expr, Expr) }"
            "fn eval(e: Expr) i64 {"
            " return match e {"
            "  Expr.Int(n) => n,"
            "  Expr.Add(a, b) => eval(a) + eval(b),"
            "  Expr.Mul(a, b) => eval(a) * eval(b)"
            " } }"
            "fn main() i64 {"
            " let e = Expr.Add(Expr.Int(19), Expr.Mul(Expr.Int(6), Expr.Int(7)));"
            " print(eval(e));"
            " print(e == Expr.Add(Expr.Int(19), Expr.Mul(Expr.Int(6), Expr.Int(7))));"
            " return 0 }"
        )
        code, output = run_source(source)
        self.assertEqual(code, 0)
        self.assertEqual(output, "61\ntrue\n")

    def test_wildcard_and_whole_value_bindings(self) -> None:
        source = (
            "enum Color { Red, Green, Blue(i64) }"
            "fn name(c: Color) str { return match c { Color.Red => \"red\", Color.Green => \"green\", _ => \"other\" } }"
            "fn keep(c: Color) Color { return match c { other => other } }"
            "fn main() i64 {"
            " print(name(Color.Red)); print(name(Color.Blue(7)));"
            " print(keep(Color.Green)); return 0 }"
        )
        code, output = run_source(source)
        self.assertEqual(code, 0)
        self.assertEqual(output, "red\nother\nColor.Green\n")

    def test_exhaustiveness_and_pattern_errors(self) -> None:
        prefix = "enum E { A, B(i64), C(i64, i64) }"
        cases = {
            "fn f(e: E) i64 { return match e { E.A => 0, E.B(x) => x } }":
                "X-TYPE-NONEXHAUSTIVE",
            "fn f(e: E) i64 { return match e { E.A => 0, E.B(x) => x, E.B(y) => y, E.C(x, y) => x + y } }":
                "X-TYPE-UNREACHABLE",
            "enum F { X } fn f(e: E) i64 { return match e { F.X => 0 } }":
                "X-TYPE-PATTERN",
            "enum Nested { Wrap(E) } fn f(n: Nested) i64 { return match n { Nested.Wrap(E.A) => 0, _ => 1 } }":
                "X-TYPE-PATTERN",
            "fn f(e: E) i64 { return match e { E.A => 0, E.B(x) => x, E.C(x, x) => x } }":
                "X-TYPE-DUPLICATE-BINDING",
            "fn f(n: i64) i64 { return match n { _ => 0 } }":
                "X-TYPE-MATCH",
        }
        for body, code in cases.items():
            source = prefix + body + " fn main() i64 { return 0 }"
            with self.subTest(code=code), self.assertRaises(XDiagnostic) as caught:
                program = parse(tokenize(source))
                check(program)
            self.assertEqual(caught.exception.code, code)

    def test_constructor_and_record_literal_errors(self) -> None:
        prefix = "record P(x: i64, y: str) enum E { A(i64), B }"
        cases = {
            "fn f() i64 { let p = P(x: 1); return 0 }": "X-TYPE-RECORD-FIELDS",
            "fn f() i64 { let p = P(x: 1, y: \"a\", z: 2); return 0 }": "X-TYPE-FIELD",
            "fn f() i64 { let p = P(x: 1, x: 2, y: \"a\"); return 0 }": "X-TYPE-FIELD",
            "fn f() i64 { let p = P(x: true, y: \"a\"); return 0 }": "X-TYPE-MISMATCH",
            "fn f() i64 { let p = P(x: 1, y: \"a\"); return p.z }": "X-TYPE-FIELD",
            "fn f() i64 { let e = E.A; return 0 }": "X-TYPE-CONSTRUCTOR",
            "fn f() i64 { let e = E.A(true); return 0 }": "X-TYPE-MISMATCH",
            "fn f() i64 { let e = E.A(1, 2); return 0 }": "X-TYPE-CALL",
            "fn f() i64 { let e = E.Missing(1); return 0 }": "X-TYPE-UNKNOWN-VARIANT",
        }
        for body, code in cases.items():
            with self.subTest(code=code), self.assertRaises(XDiagnostic) as caught:
                check(parse(tokenize(prefix + body + " fn main() i64 { return 0 }")))
            self.assertEqual(caught.exception.code, code)

    def test_declaration_errors(self) -> None:
        cases = {
            "record A(x: i64) record A(y: i64) fn main() i64 { return 0 }": "X-TYPE-DUPLICATE-TYPE",
            "record A(x: Missing) fn main() i64 { return 0 }": "X-TYPE-UNKNOWN-TYPE",
            "record A(x: i64, x: str) fn main() i64 { return 0 }": "X-TYPE-DUPLICATE-FIELD",
            "enum E { A, A(i64) } fn main() i64 { return 0 }": "X-TYPE-DUPLICATE-VARIANT",
            "enum E { A(void) } fn main() i64 { return 0 }": "X-TYPE-UNKNOWN-TYPE",
        }
        for source, code in cases.items():
            with self.subTest(code=code), self.assertRaises(XDiagnostic) as caught:
                check(parse(tokenize(source)))
            self.assertEqual(caught.exception.code, code)


class ArrayTests(unittest.TestCase):
    def test_array_literals_indexing_mutation_push_and_aliasing(self) -> None:
        source = (
            "record Bag(items: [i64], label: str)"
            "fn total(xs: [i64]) i64 {"
            " var sum = 0; var i = 0;"
            " while i < len(xs) { sum = sum + xs[i]; i = i + 1 }"
            " return sum }"
            "fn main() i64 {"
            " let xs: [i64] = [1, 2, 3];"
            " xs[1] = 9; push(xs, 7);"
            " print(xs); print(total(xs));"
            " let rows: [[i64]] = [[], [1, 2]];"
            " rows[0] = [8]; rows[1][0] = 5; print(rows);"
            " let bag = Bag(items: [4, 5], label: \"x\");"
            " let alias = bag.items; push(alias, 6);"
            " print(bag.items); print(bag.items == [4, 5, 6]);"
            " return 0 }"
        )
        code, output = run_source(source)
        self.assertEqual(code, 0)
        self.assertEqual(output, "[1, 9, 3, 7]\n20\n[[8], [5, 2]]\n[4, 5, 6]\ntrue\n")

    def test_empty_arrays_get_types_from_context(self) -> None:
        source = (
            "record Bag(items: [i64])"
            "enum Box { Wrap([i64]) }"
            "enum Flag { On, Off }"
            "fn make(xs: [i64]) [i64] { push(xs, 3); return xs }"
            "fn choose(flag: Flag) [i64] {"
            " return match flag { Flag.On => [1], Flag.Off => [] } }"
            "fn main() i64 {"
            " let a: [i64] = [];"
            " let b = make([]); print(a); print(b);"
            " let bag = Bag(items: []); print(len(bag.items));"
            " let box = Box.Wrap([]); print(box);"
            " print(choose(Flag.Off));"
            " print(match Flag.On { Flag.On => [2], Flag.Off => [] });"
            " return 0 }"
        )
        code, output = run_source(source)
        self.assertEqual(code, 0)
        self.assertEqual(output, "[]\n[3]\n0\nBox.Wrap([])\n[]\n[2]\n")

    def test_array_bounds_faults(self) -> None:
        sources = {
            "fn main() i64 { let xs = [1]; return xs[1] }": "X-INDEX-BOUNDS",
            "fn main() i64 { let xs = [1]; return xs[-1] }": "X-INDEX-BOUNDS",
            "fn main() i64 { let xs = [1]; xs[1] = 2; return 0 }": "X-INDEX-BOUNDS",
            "fn main() i64 { let xs = [1]; xs[-1] = 2; return 0 }": "X-INDEX-BOUNDS",
        }
        for source, code in sources.items():
            with self.subTest(code=code), self.assertRaises(RuntimeFault) as caught:
                run_source(source)
            self.assertEqual(caught.exception.code, code)

    def test_array_type_errors(self) -> None:
        cases = {
            "fn main() i64 { let xs = []; return 0 }": "X-TYPE-EMPTY-ARRAY",
            "fn main() i64 { let xs = [1, \"a\"]; return 0 }": "X-TYPE-MISMATCH",
            "fn main() i64 { let xs = [1]; return xs[true] }": "X-TYPE-MISMATCH",
            "fn main() i64 { let x = 1; return x[0] }": "X-TYPE-INDEX",
            "fn main() i64 { let x = 1; x[0] = 2; return x }": "X-TYPE-INDEX",
            "fn main() i64 { let x = 1; push(x, 2); return x }": "X-TYPE-CALL",
            "fn main() i64 { let xs = [1]; push(xs, \"a\"); return 0 }": "X-TYPE-MISMATCH",
            "fn main() i64 { print(len(1)); return 0 }": "X-TYPE-CALL",
            "fn main() i64 { let xs: [Missing] = []; return 0 }": "X-TYPE-UNKNOWN-TYPE",
            "fn main() i64 { let xs: [i64] = [\"a\"]; return 0 }": "X-TYPE-MISMATCH",
            "record R(xs: [void]) fn main() i64 { return 0 }": "X-TYPE-UNKNOWN-TYPE",
        }
        for source, code in cases.items():
            with self.subTest(code=code), self.assertRaises(XDiagnostic) as caught:
                check(parse(tokenize(source)))
            self.assertEqual(caught.exception.code, code)


class XLexerTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.lexer_path = ROOT / "compiler" / "lexer.x"
        with cls.lexer_path.open("r", encoding="utf-8", newline="") as handle:
            cls.lexer_source = handle.read()
        cls.tokens = tokenize(cls.lexer_source)
        cls.program = parse(cls.tokens)
        check(cls.program)

    def run_lexer(self, target: Path) -> tuple[int, str]:
        output = io.StringIO()
        code = Interpreter(self.program, (str(target),), ROOT, output).run()
        return code, output.getvalue()

    def check_matches_reference(self, source: str) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            target = Path(temporary) / "input.x"
            with target.open("w", encoding="utf-8", newline="") as handle:
                handle.write(source)
            code, output = self.run_lexer(target)
        self.assertEqual(code, 0, output)
        self.assertEqual(output.splitlines(), reference_tokens(source))

    def test_x_lexer_matches_reference_on_its_own_source(self) -> None:
        output = io.StringIO()
        code = Interpreter(self.program, (str(self.lexer_path),), ROOT, output).run()
        self.assertEqual(code, 0)
        self.assertEqual(output.getvalue().splitlines(), reference_tokens(self.lexer_source))

    def test_keywords_numbers_strings_operators_and_comments(self) -> None:
        self.check_matches_reference(
            '// lead\nfn f(n: i64) str requires n >= 0 {'
            ' let x = "a\\t\\"\\\\金额"; print(x + "é");'
            ' if x == "é" and not true { while false { return } }'
            ' return x + "z" }\n'
        )

    def test_x_lexer_recognizes_records_enums_match_and_arrow(self) -> None:
        self.check_matches_reference(
            "record Point(x: i64, y: i64) enum Expr { Int(i64), Add(Expr, Expr) }"
            "fn f(e: Expr) i64 { return match e { Expr.Int(n) => n, Expr.Add(a, b) => a + b } }"
        )

    def test_x_lexer_recognizes_arrays_and_annotations(self) -> None:
        self.check_matches_reference(
            "fn sum(xs: [i64]) i64 { let ys: [[i64]] = [[1], []];"
            " ys[0][0] = 2; push(xs, len(ys)); return xs[0] + ys[0][0] }"
        )

    def test_lexical_errors_return_one(self) -> None:
        cases = {
            'fn main() i64 { print("open) }': "X-LEX-STRING",
            'fn main() i64 { print("bad\\q") }': "X-LEX-ESCAPE",
            "fn main() i64 { @ }": "X-LEX-CHAR",
        }
        for source, code in cases.items():
            with self.subTest(code=code), tempfile.TemporaryDirectory() as temporary:
                target = Path(temporary) / "bad.x"
                with target.open("w", encoding="utf-8", newline="") as handle:
                    handle.write(source)
                exit_code, output = self.run_lexer(target)
                self.assertEqual(exit_code, 1)
                self.assertIn(f"error[{code}]", output)

    def test_cli_can_run_the_x_lexer(self) -> None:
        completed = subprocess.run(
            [sys.executable, "-B", "-m", "bootstrap.s0", "compiler/lexer.x", "examples/hello.x"],
            cwd=ROOT, capture_output=True, text=True, encoding="utf-8",
        )
        self.assertEqual(completed.returncode, 0, completed.stderr)
        source = (ROOT / "examples" / "hello.x").read_text(encoding="utf-8")
        self.assertEqual(completed.stdout.splitlines(), reference_tokens(source))


if __name__ == "__main__":
    unittest.main()
