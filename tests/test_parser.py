from __future__ import annotations

import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from bootstrap.s0.diagnostics import XDiagnostic
from bootstrap.s0.lexer import tokenize
from bootstrap.s0.parser import parse
from tests.parser_reference import render_source


ROOT = Path(__file__).resolve().parents[1]
DIAGNOSTIC = re.compile(r"^.*:(\d+):(\d+): error\[([^\]]+)\]: (.*)$")


def run_parser(path: Path) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, "-X", "utf8", "-B", "-m", "bootstrap.s0", "compiler/parser.x", str(path)],
        cwd=ROOT, capture_output=True, text=True, encoding="utf-8",
    )


class XParserTests(unittest.TestCase):
    def test_parser_matches_reference_on_examples_and_compiler_sources(self) -> None:
        files = [
            "examples/hello.x",
            "examples/expr.x",
            "examples/modules/main.x",
            "examples/modules/shapes.x",
            "examples/modules/greet.x",
            "examples/c_abi/kernels.x",
            "examples/c_abi/uses_helper.x",
            "compiler/lexer.x",
            "compiler/syntax.x",
            "compiler/parser.x",
            "compiler/checker.x",
            "compiler/loader.x",
            "compiler/core.x",
            "compiler/lowering.x",
            "compiler/verify.x",
            "compiler/interpreter.x",
            "compiler/run.x",
            "compiler/llvm.x",
            "compiler/c_abi.x",
            "compiler/emit.x",
        ]
        for relative in files:
            path = ROOT / relative
            with self.subTest(path=relative):
                source = path.read_text(encoding="utf-8")
                completed = run_parser(path)
                self.assertEqual(completed.returncode, 0, completed.stderr)
                self.assertEqual(completed.stdout, render_source(source) + "\n")

    def test_parser_covers_all_grammar_forms(self) -> None:
        source = r'''import alpha
import beta

pub record Box(items: [i64], label: str,)

pub enum Tree {
    Leaf,
    Empty(),
    Node(Tree, [Tree]),
}

pub export fn exported(flag: bool) i64 {
    return 0
}

extern fn external(a: i64) i64

fn helper(a: i64, b: [str]) bool
    requires a >= 0
    requires not false
{
    let text = "line\n\t\r\\\"\0金额"
    var x: i64 = -7 / 3 + 2 * (4 % 3)
    let empty: [i64] = []
    let arr = [1, 2, 3,]
    let box = Box(items: arr, label: text,)
    var grid: [[i64]] = [[1, 2], [3, 4]]
    grid[0][1] = x
    x = x + 1
    var flag = true and false or not true
    var cmp = a >= 0 and a <= 10 and a < 20 or a != 2 and a == 1 or a > 3
    let items = [a, x]
    print(items[0])
    print(box.label)
    print(Box(items: items, label: "ok").label)
    print(Tree.Empty())
    if flag {
        print(flag)
    } else if a == 0 {
        while x > 0 {
            x = x - 1
        }
    } else {
        print(cmp)
    }
    let tree = Tree.Node(Tree.Leaf, [Tree.Leaf])
    return match tree {
        Tree.Leaf => true,
        Tree.Empty() => false,
        Tree.Node(Tree.Leaf, children) => helper(a, b),
        other => false,
        _ => true,
    }
}

record Late(value: i64,)

fn main() void {
    print(helper(1, ["a", "b"]))
    return
}
'''
        with tempfile.TemporaryDirectory() as temporary:
            target = Path(temporary) / "cover.x"
            target.write_text(source, encoding="utf-8", newline="")
            completed = run_parser(target)
        self.assertEqual(completed.returncode, 0, completed.stderr)
        expected = render_source(source)
        self.assertEqual(completed.stdout, expected + "\n")
        for fragment in [
            "(record true Box",
            "(record false Late",
            "(enum true Tree (variant Leaf) (variant Empty) (variant Node Tree [Tree]))",
            '(str "line\\n\\t\\r\\\\\\"\\0金额")',
            "(set-index (index (name grid) (int 0)) (int 1) (name x))",
            "(variant Tree Node (variant Tree Leaf) (bind children))",
            "(match (name tree) (arm (variant Tree Leaf) (bool true))",
        ]:
            self.assertIn(fragment, expected)
            self.assertIn("(fn true true false exported", expected)
            self.assertIn("(fn false false true external", expected)

    def test_parser_reports_the_same_errors_as_the_reference(self) -> None:
        cases = {
            "unterminated string": 'fn main() i64 { print("open',
            "newline in string": 'fn main() i64 { print("a\nb") }\n',
            "unterminated escape": 'fn main() i64 { print("abc\\',
            "unknown escape": 'fn main() i64 { print("\\q") }\n',
            "unexpected character": "fn main() i64 { @ }\n",
            "missing block close": "fn main() i64 { let x = 1\n",
            "missing expression": "fn main() i64 { let x = }\n",
            "bad assignment target": "fn main() i64 { 1 = 2\n return 0 }\n",
            "bad else": "fn main() i64 { if true { return 0 } else return 1 }\n",
            "bad top level": "let x = 1\n",
            "import after declaration": (
                "fn f() i64 { return 1 }\nimport x\nfn main() i64 { return 0 }\n"
            ),
            "integer out of range": "fn main() i64 { return 9223372036854775808 }\n",
            "empty match": "enum E { A } fn main() i64 { return match E.A { } }\n",
            "empty record": "record P()\nfn main() i64 { return 0 }\n",
            "empty enum": "enum E { }\nfn main() i64 { return 0 }\n",
            "variant payload trailing comma": "enum E { A(i64,) }\nfn main() i64 { return 0 }\n",
            "bad pattern": "enum E { A } fn main() i64 { return match E.A { 1 => 0 } }\n",
            "bad type": "fn main() -> i64 { return 0 }\n",
            "missing function brace": "fn main() i64 return 0\n",
            "missing call separator": (
                "fn f(x: i64) i64 { return x } fn main() i64 { return f(1 2) }\n"
            ),
            "missing import name": "import\nfn main() i64 { return 0 }\n",
            "export without fn": "export record P(x: i64)\nfn main() i64 { return 0 }\n",
            "extern without fn": "extern enum E { A }\nfn main() i64 { return 0 }\n",
            "extern with requires": "extern fn f(a: i64) i64 requires a >= 0\nfn main() i64 { return 0 }\n",
            "extern with body": "extern fn f() i64 { return 1 }\nfn main() i64 { return 0 }\n",
        }
        with tempfile.TemporaryDirectory() as temporary:
            folder = Path(temporary)
            for name, source in cases.items():
                with self.subTest(case=name):
                    target = folder / (name.replace(" ", "_") + ".x")
                    target.write_text(source, encoding="utf-8", newline="")
                    completed = run_parser(target)
                    self.assertEqual(completed.returncode, 1, completed.stderr)
                    match = DIAGNOSTIC.match(completed.stdout.strip())
                    self.assertIsNotNone(match, completed.stdout)
                    assert match is not None
                    actual = (match.group(3), int(match.group(1)), int(match.group(2)), match.group(4))
                    with self.assertRaises(XDiagnostic) as caught:
                        parse(tokenize(source))
                    expected = (
                        caught.exception.code,
                        caught.exception.span.line,
                        caught.exception.span.column,
                        caught.exception.message,
                    )
                    self.assertEqual(actual, expected)


if __name__ == "__main__":
    unittest.main()
