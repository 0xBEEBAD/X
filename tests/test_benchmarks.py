from __future__ import annotations

import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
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


SMALL_CASES = [
    ("hello", (), "42\n"),
    ("int_accum", ("1000",), "500500\n"),
    ("byte_scan", ("1000",), "40000\n"),
    ("parser_tokens", ("1000",), "1298767\n"),
    ("dot_i64", ("100",), "7381300\n"),
]


class XBenchmarkTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        if os.name != "nt":
            raise unittest.SkipTest("native benchmark tests target Windows x86-64")
        clang = find_clang()
        if clang is None:
            raise unittest.SkipTest("clang was not found; install LLVM or set X_CLANG")
        cls.clang = clang

    def test_benchmark_outputs_match_seed_and_c(self) -> None:
        with tempfile.TemporaryDirectory(prefix="x-bench-outputs-") as temporary:
            directory = Path(temporary)
            for name, args, expected in SMALL_CASES:
                with self.subTest(benchmark=name):
                    c_exe = directory / f"{name}.exe"
                    compiled = subprocess.run(
                        [str(self.clang), "-O2", f"benchmarks/perf/{name}.c", "-o", str(c_exe)],
                        cwd=ROOT, capture_output=True, text=True, encoding="utf-8",
                    )
                    self.assertEqual(compiled.returncode, 0, compiled.stderr)
                    c_run = subprocess.run(
                        [str(c_exe), *args], cwd=ROOT, capture_output=True, text=True,
                        encoding="utf-8", errors="replace", timeout=60,
                    )
                    self.assertEqual((c_run.returncode, c_run.stdout, c_run.stderr), (0, expected, ""))
                    seed_run = subprocess.run(
                        [sys.executable, "-X", "utf8", "-B", "-m", "bootstrap.s0",
                         f"benchmarks/perf/{name}.x", *args],
                        cwd=ROOT, capture_output=True, text=True, encoding="utf-8",
                        errors="replace", timeout=120,
                    )
                    self.assertEqual((seed_run.returncode, seed_run.stdout, seed_run.stderr),
                                     (0, expected, ""))

    def test_harness_records_schema_samples_and_assembly(self) -> None:
        with tempfile.TemporaryDirectory(prefix="x-bench-harness-") as temporary:
            root = Path(temporary)
            work = root / "work"
            report_path = root / "report.json"
            asm_dir = root / "asm"
            completed = subprocess.run(
                [sys.executable, "-X", "utf8", "-B", "tools/perf_report.py",
                 "--only", "hello", "--pairs", "2", "--warmup", "1", "--compile-repeats", "2",
                 "--work", str(work), "--report", str(report_path), "--asm-dir", str(asm_dir)],
                cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace",
                timeout=180,
            )
            self.assertEqual(completed.returncode, 0, completed.stdout + completed.stderr)
            self.assertEqual(completed.stderr, "")
            report = json.loads(report_path.read_text(encoding="utf-8"))
            self.assertEqual(report["schema"], 1)
            self.assertEqual(report["tool"], "tools/perf_report.py")
            self.assertTrue(report["passed"])
            self.assertEqual(report["settings"]["pairs"], 2)
            self.assertEqual(report["settings"]["optimization"], "-O2")
            self.assertFalse(report["settings"]["native_compiler_used"])
            self.assertIn("runtime_compile", report)
            self.assertGreater(report["runtime_compile"]["elapsed_seconds"], 0)

            hello = report["workloads"]["hello"]
            self.assertEqual(hello["args"], [])
            self.assertEqual(hello["expected_stdout"], "42\n")
            self.assertEqual(len(hello["x"]["samples"]), 2)
            self.assertEqual(len(hello["c"]["samples"]), 2)
            self.assertGreater(hello["x"]["median_seconds"], 0)
            self.assertGreater(hello["c"]["median_seconds"], 0)
            self.assertGreater(hello["x"]["peak_working_set_bytes"], 0)
            self.assertGreater(hello["c"]["peak_working_set_bytes"], 0)
            ratio = hello["x_over_c"]
            self.assertGreater(ratio["median_ratio"], 0)
            self.assertEqual(ratio["ci95"]["resamples"], 5000)
            self.assertLessEqual(ratio["ci95"]["low"], ratio["median_ratio"])
            self.assertGreaterEqual(ratio["ci95"]["high"], ratio["median_ratio"])
            cold = report["startup"]["cold"]
            self.assertGreater(cold["x"]["elapsed_seconds"], 0)
            self.assertGreater(cold["c"]["elapsed_seconds"], 0)
            self.assertGreater(cold["x"]["peak_working_set_bytes"], 0)
            self.assertEqual(report["startup"]["warm_median"]["x"], hello["x"]["median_seconds"])

            compile_entry = report["compile"]["hello"]
            self.assertEqual(len(compile_entry["x_cold"]["samples"]), 2)
            self.assertEqual(len(compile_entry["c"]["samples"]), 2)
            self.assertIsNone(compile_entry["x_warm"])
            self.assertGreater(compile_entry["x_cold"]["emit_median_seconds"], 0)
            self.assertGreater(compile_entry["x_cold"]["ir_compile_median_seconds"], 0)
            self.assertGreater(compile_entry["x_cold"]["link_median_seconds"], 0)
            self.assertGreater(compile_entry["c"]["compile_median_seconds"], 0)
            self.assertGreater(compile_entry["x_cold"]["peak_working_set_bytes"], 0)

            artifacts = report["artifacts"]["hello"]
            for key in ("x_exe", "c_exe", "x_ir", "x_asm", "c_asm"):
                record = artifacts[key]
                path = Path(record["path"])
                if not path.is_absolute():
                    path = ROOT / path
                self.assertTrue(path.is_file(), key)
                self.assertEqual(path.stat().st_size, record["bytes"], key)
                self.assertEqual(hashlib.sha256(path.read_bytes()).hexdigest(), record["sha256"], key)
            self.assertIn("main", (asm_dir / "hello-x.s").read_text(encoding="utf-8"))
            self.assertIn("main", (asm_dir / "hello-c.s").read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
