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
from tests.parser_reference import render_program


ROOT = Path(__file__).resolve().parents[1]
DIAGNOSTIC = re.compile(r"^(.*):(\d+):(\d+): error\[([^\]]+)\]: (.*)$", re.S)


def write_files(folder: Path, files: dict[str, str]) -> None:
    for name, source in files.items():
        (folder / name).write_text(source, encoding="utf-8", newline="")


class XLoaderTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.program = load(ROOT / "compiler" / "loader.x")
        check_reference(cls.program)

    def run_x_loader(self, entry: Path) -> tuple[int, str]:
        output = io.StringIO()
        code = Interpreter(self.program, (str(entry),), ROOT, output).run()
        return code, output.getvalue()

    def assert_tree_matches_reference(self, entry: Path) -> None:
        expected = render_program(load(entry)) + "\n"
        code, output = self.run_x_loader(entry)
        self.assertEqual(code, 0, output)
        self.assertEqual(output, expected)

    def assert_error_matches_reference(self, entry: Path) -> None:
        try:
            load(entry)
            self.fail("expected the reference loader to fail")
        except XDiagnostic as diagnostic:
            expected = (
                diagnostic.code,
                diagnostic.span.line,
                diagnostic.span.column,
                diagnostic.message,
                diagnostic.span.source,
            )
        code, output = self.run_x_loader(entry)
        self.assertEqual(code, 1, output)
        match = DIAGNOSTIC.match(output.strip())
        self.assertIsNotNone(match, output)
        assert match is not None
        actual = (
            match.group(4),
            int(match.group(2)),
            int(match.group(3)),
            match.group(5),
            match.group(1),
        )
        self.assertEqual(actual, expected)

    def test_loader_matches_reference_on_examples_and_compiler_sources(self) -> None:
        for relative in [
            "examples/modules/main.x",
            "compiler/loader.x",
            "compiler/checker.x",
        ]:
            with self.subTest(path=relative):
                self.assert_tree_matches_reference(ROOT / relative)

    def test_loader_qualifies_exports_and_loads_shared_modules_once(self) -> None:
        files = {
            "main.x": '''
import data
import text

record Box(entries: [Entry], label: str)

enum Status {
    Ready(Entry),
    Empty,
}

fn main() i64 {
    let entry = Entry(value: 4)
    let built = make(6)
    let box = Box(entries: [entry, built], label: tag(built))
    let status = Status.Ready(entry)
    print(box.label)
    print(match status {
        Status.Ready(item) => item.value,
        Status.Empty => 0,
    })
    return 0
}
''',
            "data.x": '''
pub record Entry(value: i64)

record Secret(value: i64)

pub fn make(value: i64) Entry {
    return Entry(value: value + helper())
}

fn helper() i64 {
    return 1
}

pub enum Tag {
    A,
    B,
}
''',
            "text.x": '''
import data

pub fn tag(entry: Entry) str {
    return "entry " + int_to_str(entry.value)
}
''',
        }
        with tempfile.TemporaryDirectory() as temporary:
            folder = Path(temporary)
            write_files(folder, files)
            self.assert_tree_matches_reference(folder / "main.x")

    def test_loader_rewrites_members_of_private_duplicate_type_names(self) -> None:
        files = {
            "main.x": "import lib\nfn main() i64 { return pick() }\n",
            "lib.x": (
                "enum P { A }\n"
                "record P(x: i64)\n"
                "pub fn pick() i64 {\n"
                "    let e = P.A\n"
                "    let r = P(x: 1)\n"
                "    return match e { P.A => r.x }\n"
                "}\n"
            ),
        }
        with tempfile.TemporaryDirectory() as temporary:
            folder = Path(temporary)
            write_files(folder, files)
            self.assert_tree_matches_reference(folder / "main.x")

    def test_loader_reports_the_same_module_errors_as_the_reference(self) -> None:
        cases = {
            "missing import": {
                "main.x": "import nope\nfn main() i64 { return 0 }\n",
            },
            "duplicate import": {
                "main.x": "import a\nimport a\nfn main() i64 { return 0 }\n",
                "a.x": "pub fn a() i64 { return 1 }\n",
            },
            "import cycle": {
                "main.x": "import a\nfn main() i64 { return 0 }\n",
                "a.x": "import b\npub fn a() i64 { return 1 }\n",
                "b.x": "import a\npub fn b() i64 { return 1 }\n",
            },
            "self import cycle": {
                "main.x": "import main\nfn main() i64 { return 0 }\n",
            },
            "imported function collides with local": {
                "main.x": "import lib\nfn shout() i64 { return 1 }\nfn main() i64 { return shout() }\n",
                "lib.x": "pub fn shout() i64 { return 2 }\n",
            },
            "two imported functions collide": {
                "main.x": "import a\nimport b\nfn main() i64 { return 0 }\n",
                "a.x": "pub fn value() i64 { return 1 }\n",
                "b.x": "pub fn value() i64 { return 2 }\n",
            },
            "imported function collides with builtin": {
                "main.x": "import lib\nfn main() i64 { return 0 }\n",
                "lib.x": "pub fn file_exists() i64 { return 1 }\n",
            },
            "imported type collides with local": {
                "main.x": "import lib\nrecord Point(x: i64)\nfn main() i64 { return 0 }\n",
                "lib.x": "pub record Point(x: i64)\n",
            },
            "two imported types collide": {
                "main.x": "import a\nimport b\nfn main() i64 { return 0 }\n",
                "a.x": "pub record Point(x: i64)\n",
                "b.x": "pub record Point(x: i64)\n",
            },
            "duplicate exported function": {
                "main.x": "import lib\nfn main() i64 { return 0 }\n",
                "lib.x": "pub fn value() i64 { return 1 }\npub fn value() i64 { return 2 }\n",
            },
            "duplicate exported type": {
                "main.x": "import lib\nfn main() i64 { return 0 }\n",
                "lib.x": "pub record Point(x: i64)\npub enum Point { A }\n",
            },
            "export in imported module": {
                "main.x": "import lib\nfn main() i64 { return 0 }\n",
                "lib.x": "pub export fn helper() i64 { return 1 }\n",
            },
            "extern in imported module": {
                "main.x": "import lib\nfn main() i64 { return 0 }\n",
                "lib.x": "pub extern fn helper() i64\n",
            },
            "value name parameter": {
                "main.x": "import lib\nfn f(Point: i64) i64 { return Point }\nfn main() i64 { return f(1) }\n",
                "lib.x": "pub record Point(x: i64)\n",
            },
            "value name binding": {
                "main.x": "import lib\nfn main() i64 { let Point = 1\n return Point }\n",
                "lib.x": "pub record Point(x: i64)\n",
            },
            "value name pattern": {
                "main.x": (
                    "import lib\nfn main() i64 { let p = Point(x: 1)\n"
                    " return match p { Point => 0 } }\n"
                ),
                "lib.x": "pub record Point(x: i64)\n",
            },
            "imported parse error": {
                "main.x": "import lib\nfn main() i64 { return 0 }\n",
                "lib.x": "pub fn broken() i64 { let x = }\n",
            },
            "imported lex error": {
                "main.x": "import lib\nfn main() i64 { return 0 }\n",
                "lib.x": "pub fn broken() i64 { print(\"open) }\n",
            },
            "nested imported parse error": {
                "main.x": "import a\nfn main() i64 { return 0 }\n",
                "a.x": "import b\npub fn a() i64 { return 1 }\n",
                "b.x": "import c\npub fn b() i64 { return 1 }\n",
                "c.x": "pub fn c() i64 { let x = }\n",
            },
            "root parse error": {
                "main.x": "fn main() i64 { let x = }\n",
            },
            "root lex error": {
                "main.x": "fn main() i64 { print(\"open) }\n",
            },
        }
        for name, files in cases.items():
            with self.subTest(case=name), tempfile.TemporaryDirectory() as temporary:
                folder = Path(temporary)
                write_files(folder, files)
                self.assert_error_matches_reference(folder / "main.x")

    def test_loader_reports_a_missing_entry_file(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            entry = Path(temporary) / "absent.x"
            try:
                load(entry)
                self.fail("expected the reference loader to fail")
            except XDiagnostic as diagnostic:
                self.assertEqual(
                    (diagnostic.code, diagnostic.span.line, diagnostic.span.column, diagnostic.span.source),
                    ("X-MODULE-NOT-FOUND", 1, 1, str(entry)),
                )
            code, output = self.run_x_loader(entry)
            self.assertEqual(code, 1)
            self.assertEqual(
                output,
                f"{entry}:1:1: error[X-MODULE-NOT-FOUND]: cannot load module absent: file not found\n",
            )

    def test_loader_cli_prints_the_tree_and_reports_errors(self) -> None:
        expected = render_program(load(ROOT / "examples" / "modules" / "main.x")) + "\n"
        completed = subprocess.run(
            [sys.executable, "-X", "utf8", "-B", "-m", "bootstrap.s0", "compiler/loader.x",
             "examples/modules/main.x"],
            cwd=ROOT, capture_output=True, text=True, encoding="utf-8",
        )
        self.assertEqual(completed.returncode, 0, completed.stderr)
        self.assertEqual(completed.stdout, expected)
        with tempfile.TemporaryDirectory() as temporary:
            folder = Path(temporary)
            entry = folder / "main.x"
            entry.write_text("import absent\nfn main() i64 { return 0 }\n", encoding="utf-8", newline="")
            completed = subprocess.run(
                [sys.executable, "-X", "utf8", "-B", "-m", "bootstrap.s0", "compiler/loader.x", str(entry)],
                cwd=ROOT, capture_output=True, text=True, encoding="utf-8",
            )
            self.assertEqual(completed.returncode, 1, completed.stderr)
            self.assertEqual(
                completed.stdout,
                f"{entry}:1:1: error[X-MODULE-NOT-FOUND]: cannot find module absent: {folder / 'absent.x'}\n",
            )


if __name__ == "__main__":
    unittest.main()
