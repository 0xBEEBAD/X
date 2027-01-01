from __future__ import annotations

import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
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


def sha256_file(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


class XSelfhostTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        if os.name != "nt":
            raise unittest.SkipTest("self-host tests target Windows x86-64")
        if find_clang() is None:
            raise unittest.SkipTest("clang was not found; install LLVM or set X_CLANG")
        cls.temp = tempfile.TemporaryDirectory(prefix="x-selfhost-test-")
        cls.work = Path(cls.temp.name) / "run"
        started = time.perf_counter()
        completed = subprocess.run(
            [sys.executable, "-X", "utf8", "-B", "tools/selfhost.py", "--work", str(cls.work)],
            cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=600,
        )
        cls.elapsed = time.perf_counter() - started
        cls.summary = completed.stdout
        cls.stderr = completed.stderr
        cls.returncode = completed.returncode
        if completed.returncode != 0:
            raise AssertionError(
                f"selfhost.py exited {completed.returncode} after {cls.elapsed:.1f}s\n"
                f"stdout:\n{completed.stdout}\nstderr:\n{completed.stderr}"
            )
        cls.report = json.loads((cls.work / "report.json").read_text(encoding="utf-8"))

    @classmethod
    def tearDownClass(cls) -> None:
        cls.temp.cleanup()

    def test_summary_manifest_and_source_hashes(self) -> None:
        self.assertEqual(self.stderr, "")
        self.assertIn("selfhost passed", self.summary)
        self.assertIn(f"report: {self.work / 'report.json'}", self.summary)
        report = self.report
        self.assertEqual(report["schema"], 1)
        self.assertTrue(report["passed"])
        self.assertTrue(all(report["checks"].values()))
        self.assertEqual(report["platform"], "windows-amd64")
        toolchain = json.loads((ROOT / "native" / "toolchain.json").read_text(encoding="utf-8"))
        self.assertEqual(report["target_triple"], toolchain["target_triple"])
        manifest = json.loads((ROOT / "native" / "compiler-sources.json").read_text(encoding="utf-8"))
        self.assertEqual(report["target_triple"], manifest["target_triple"])
        self.assertEqual(sorted(report["sources"]), sorted(manifest["sources"]))
        self.assertEqual(sorted(report["seed_sources"]), sorted(manifest["seed_sources"]))
        compiler_files = sorted("compiler/" + path.name for path in (ROOT / "compiler").glob("*.x"))
        self.assertEqual(sorted(manifest["sources"]), compiler_files)
        seed_files = sorted("bootstrap/s0/" + path.name for path in (ROOT / "bootstrap" / "s0").glob("*.py"))
        self.assertEqual(sorted(manifest["seed_sources"]), seed_files)
        self.assertEqual(report["manifest"]["sha256"], sha256_file(ROOT / "native" / "compiler-sources.json"))
        self.assertEqual(report["toolchain"]["sha256"], sha256_file(ROOT / "native" / "toolchain.json"))
        self.assertEqual(report["runtime"]["sha256"], sha256_file(ROOT / "runtime" / "xrt.c"))
        for relative, record in report["sources"].items():
            self.assertEqual((ROOT / relative).read_bytes(), (self.work / "s1-src" / relative).read_bytes(), relative)
            self.assertEqual(record["sha256"], sha256_file(ROOT / relative))
            self.assertNotIn("bootstrap", relative)
        for relative, record in report["seed_sources"].items():
            self.assertEqual(record["sha256"], sha256_file(ROOT / relative), relative)
        self.assertEqual(report["clang"]["path"], str(find_clang()))
        self.assertTrue(report["clang"]["version"].startswith("clang version"))

    def test_s1_s2_s3_chain_and_reproducible_compilers(self) -> None:
        report = self.report
        stages = report["stages"]
        self.assertEqual(stages["s1"]["built_by"], "bootstrap.s0")
        self.assertEqual(stages["s2"]["built_by"], "s1-build/compiler.exe")
        self.assertEqual(stages["s3"]["built_by"], "s2-build/compiler.exe")
        for name in ("s1", "s2", "s3"):
            stage = stages[name]
            self.assertEqual(stage["source_dir"], f"{name}-src")
            self.assertGreater(stage["emit_seconds"], 0.0)
            self.assertGreater(stage["build"]["elapsed_seconds"], 0.0)
            self.assertTrue((self.work / stage["ir"]["path"]).is_file())
            self.assertTrue((self.work / stage["core"]["path"]).is_file())
            exe = self.work / stage["build"]["exe"]["path"]
            self.assertTrue(exe.is_file())
            self.assertEqual(sha256_file(exe), stage["build"]["exe"]["sha256"])
            self.assertGreater(stage["build"]["exe"]["bytes"], 100000)
            self.assertFalse((self.work / stage["source_dir"] / "bootstrap").exists())
        compiler_exes = [self.work / stages[name]["build"]["exe"]["path"] for name in ("s1", "s2", "s3")]
        self.assertEqual(sha256_file(compiler_exes[0]), sha256_file(compiler_exes[1]))
        self.assertEqual(sha256_file(compiler_exes[1]), sha256_file(compiler_exes[2]))
        self.assertTrue(report["h1"]["compiler_exes_equal"])
        self.assertEqual(report["h1"]["compiler_exe_sha256"]["s1"], sha256_file(compiler_exes[0]))
        self.assertEqual(report["h1"]["compiler_exe_sha256"]["s2"], sha256_file(compiler_exes[1]))
        self.assertEqual(report["h1"]["compiler_exe_sha256"]["s3"], sha256_file(compiler_exes[2]))

    def test_h1_core_and_ir_match_across_five_fresh_runs(self) -> None:
        report = self.report
        h1 = report["h1"]
        self.assertTrue(h1["ir_equal"])
        self.assertTrue(h1["core_equal"])
        runs = h1["runs"]
        run_names = ["s0", "s1", "s2_build", "s2", "s3"]
        self.assertEqual(sorted(runs), sorted(run_names))
        source_dirs = []
        for name in run_names:
            run = runs[name]
            source = self.work / run["source"]
            self.assertTrue(source.is_file())
            source_dirs.append(source.parents[1].relative_to(self.work).as_posix())
            ir_path = self.work / run["ir"]["path"]
            core_path = self.work / run["core"]["path"]
            self.assertEqual(sha256_file(ir_path), run["ir"]["sha256"])
            self.assertEqual(sha256_file(core_path), run["core"]["sha256"])
            self.assertEqual(report["h1"]["ir_sha256"][name], run["ir"]["sha256"])
            self.assertEqual(report["h1"]["core_sha256"][name], run["core"]["sha256"])
            self.assertGreater(run["ir"]["bytes"], 2000000)
            self.assertGreater(run["core"]["bytes"], 900000)
            self.assertGreater(run["emit_seconds"], 0.0)
        self.assertEqual(source_dirs, ["s1-src", "s2-src", "s3-src", "h1-s2-src", "h1-s3-src"])
        self.assertEqual(len(set(source_dirs)), 5)
        self.assertEqual(runs["s2_build"]["producer"], "s2-build/compiler.exe")
        self.assertEqual(runs["s2"]["producer"], "s2-build/compiler.exe")
        self.assertEqual(runs["s3"]["producer"], "s3-build/compiler.exe")
        base_ir = (self.work / runs["s0"]["ir"]["path"]).read_bytes()
        base_core = (self.work / runs["s0"]["core"]["path"]).read_bytes()
        self.assertTrue(base_ir.startswith(b"; X Core LLVM IR\n"))
        self.assertIn(b'target triple = "x86_64-pc-windows-msvc19.51.36257"', base_ir)
        self.assertTrue(base_core.startswith(b"(core 1 "))
        self.assertTrue(base_core.endswith(b")"))
        for name in ("s1", "s2_build", "s2", "s3"):
            self.assertEqual((self.work / runs[name]["ir"]["path"]).read_bytes(), base_ir, name)
            self.assertEqual((self.work / runs[name]["core"]["path"]).read_bytes(), base_core, name)

    def test_native_interpreter_built_by_s1(self) -> None:
        interpreter = self.report["interpreter"]
        self.assertTrue(interpreter["passed"])
        self.assertEqual(interpreter["built_by"], "s1-build/compiler.exe")
        self.assertEqual(interpreter["source"], "xrun-src/compiler/run.x")
        exe = self.work / interpreter["build"]["exe"]["path"]
        self.assertTrue(exe.is_file())
        self.assertEqual(sha256_file(exe), interpreter["build"]["exe"]["sha256"])
        self.assertTrue((self.work / interpreter["ir"]["path"]).is_file())
        self.assertEqual(sha256_file(self.work / interpreter["ir"]["path"]), interpreter["ir"]["sha256"])
        cases = interpreter["cases"]
        self.assertEqual(sorted(cases), ["argv", "expr", "hello", "modules", "overflow", "parse-error"])
        expected = {
            "hello": (0, "sum = 12\n-2\n-1\n"),
            "expr": (0, "61\n"),
            "modules": (0, "point 3,4\n30\n11\n"),
            "argv": (0, "2\nalpha\nbeta\n"),
        }
        for name, (code, stdout) in expected.items():
            case = cases[name]
            self.assertTrue(case["passed"], name)
            self.assertTrue(case["matches_seed"], name)
            self.assertEqual(case["xrun"]["returncode"], code, name)
            self.assertEqual(case["xrun"]["stdout"], stdout, name)
            self.assertEqual(case["xrun"]["stderr"], "", name)
            self.assertEqual(case["seed_run"], case["xrun"], name)
        parse = cases["parse-error"]
        self.assertEqual(parse["xrun"]["returncode"], 2)
        self.assertIn("error[X-PARSE-EXPRESSION]", parse["xrun"]["stdout"])
        self.assertEqual(parse["xrun"]["stderr"], "")
        self.assertEqual(parse["seed_run"], parse["xrun"])
        overflow = cases["overflow"]
        self.assertEqual(overflow["xrun"]["returncode"], 1)
        self.assertIn("error[X-ARITH-OVERFLOW]", overflow["xrun"]["stdout"])
        self.assertEqual(overflow["xrun"]["stderr"], "")
        self.assertEqual(overflow["seed_run"], overflow["xrun"])

    def test_positive_cases_under_s2_and_s3(self) -> None:
        positive = self.report["cases"]["positive"]
        self.assertEqual(sorted(positive), ["expr", "hello", "modules"])
        for name, case in positive.items():
            self.assertTrue(case["passed"], name)
            self.assertTrue(case["seed_matches"], name)
            self.assertTrue(case["s2_s3_equal"], name)
            self.assertEqual(case["run"], case["expected"], name)
            self.assertEqual(case["run"]["returncode"], 0, name)
            self.assertEqual(case["run"]["stderr"], "", name)
            for side in ("seed", "s2", "s3"):
                self.assertGreater(case[side]["elapsed_seconds"], 0.0)
            seed_ir = case["seed"]["ir"]["sha256"]
            self.assertEqual(case["s2"]["ir"]["sha256"], seed_ir, name)
            self.assertEqual(case["s3"]["ir"]["sha256"], seed_ir, name)
            seed_core = case["seed"]["core"]["sha256"]
            self.assertEqual(case["s2"]["core"]["sha256"], seed_core, name)
            self.assertEqual(case["s3"]["core"]["sha256"], seed_core, name)
            self.assertEqual(sha256_file(self.work / case["s2"]["ir"]["path"]), seed_ir)
            self.assertEqual(sha256_file(self.work / case["s3"]["ir"]["path"]), seed_ir)
            self.assertEqual(sha256_file(self.work / case["s2"]["core"]["path"]), seed_core)
            self.assertEqual(sha256_file(self.work / case["s3"]["core"]["path"]), seed_core)
            self.assertEqual(sha256_file(self.work / case["build"]["exe"]["path"]),
                             case["build"]["exe"]["sha256"])

    def test_negative_cases_under_s2_and_s3(self) -> None:
        negative = self.report["cases"]["negative"]
        expected_codes = {
            "parse-error": "X-PARSE-EXPRESSION",
            "type-error": "X-TYPE-MISMATCH",
            "imported-type-error": "X-TYPE-MISMATCH",
            "missing-import": "X-MODULE-NOT-FOUND",
            "value-name-collision": "X-MODULE-VALUE-NAME",
            "index-assignment-type": "X-TYPE-MISMATCH",
        }
        self.assertEqual(sorted(negative), sorted(expected_codes))
        for name, case in negative.items():
            self.assertTrue(case["passed"], name)
            self.assertTrue(case["diagnostics_equal"], name)
            self.assertTrue(case["outputs_absent"], name)
            code = expected_codes[name]
            self.assertEqual(case["expected_code"], code)
            marker = f"error[{code}]"
            for side in ("seed", "s2", "s3"):
                self.assertEqual(case[side]["returncode"], 2, (name, side))
                self.assertEqual(case[side]["stderr"], "", (name, side))
                self.assertIn(marker, case[side]["stdout"], (name, side))
            self.assertEqual(case["seed"]["stdout"], case["s2"]["stdout"], name)
            self.assertEqual(case["seed"]["stdout"], case["s3"]["stdout"], name)
            s2_dir = self.work / "cases" / "s2" / name
            s3_dir = self.work / "cases" / "s3" / name
            for folder in (s2_dir, s3_dir):
                self.assertFalse((folder / "out.ll").exists(), name)
                self.assertFalse((folder / "out.core").exists(), name)
            self.assertFalse((s2_dir / "seed.ll").exists(), name)
            self.assertFalse((s2_dir / "seed.core").exists(), name)

    def test_abi_cases_under_s2_and_s3(self) -> None:
        abi = self.report["abi"]
        self.assertEqual(sorted(abi), ["export-dll", "extern-helper", "invalid-cabi"])
        self.assertTrue(self.report["checks"]["abi_cases"])
        self.assertEqual(self.report["h1"]["abi_tests"], "passed under S2 and S3")

        export = abi["export-dll"]
        self.assertTrue(export["passed"])
        self.assertTrue(export["artifacts_equal"])
        for key in ("ir", "core", "header"):
            seed_hash = export["seed"][key]["sha256"]
            self.assertEqual(export["s2"][key]["sha256"], seed_hash, key)
            self.assertEqual(export["s3"][key]["sha256"], seed_hash, key)
            self.assertTrue((self.work / export["s2"][key]["path"]).is_file(), key)
            self.assertTrue((self.work / export["s3"][key]["path"]).is_file(), key)
        for side in ("s2", "s3"):
            result = export["sides"][side]
            self.assertTrue(result["run_matches"], side)
            self.assertTrue(result["error_matches"], side)
            self.assertEqual(result["run"], result["expected"], side)
            self.assertEqual(result["error"]["returncode"], 1, side)
            self.assertEqual(result["error"]["stdout"], "before\n", side)
            self.assertIn("error[X-CONTRACT-REQUIRES]: precondition failed in x_nonnegative",
                          result["error"]["stderr"], side)
            self.assertGreater(result["build"]["dll"]["bytes"], 0)
            self.assertGreater(result["build"]["import_library"]["bytes"], 0)
            self.assertTrue((self.work / result["build"]["dll"]["path"]).is_file())
            self.assertTrue((self.work / result["build"]["import_library"]["path"]).is_file())
            self.assertTrue((self.work / result["caller"]["path"]).is_file())

        extern = abi["extern-helper"]
        self.assertTrue(extern["passed"])
        self.assertTrue(extern["artifacts_equal"])
        for key in ("ir", "core", "header"):
            seed_hash = extern["seed"][key]["sha256"]
            self.assertEqual(extern["s2"][key]["sha256"], seed_hash, key)
            self.assertEqual(extern["s3"][key]["sha256"], seed_hash, key)
        for side in ("s2", "s3"):
            result = extern["sides"][side]
            self.assertTrue(result["matches"], side)
            self.assertEqual(result["run"], result["expected"], side)
            self.assertEqual(result["run"]["stdout"], "42\n42\n123\n", side)
            self.assertTrue((self.work / result["build"]["exe"]["path"]).is_file())
        self.assertTrue((self.work / extern["helper"]["object"]["path"]).is_file())

        invalid = abi["invalid-cabi"]
        self.assertTrue(invalid["passed"])
        self.assertTrue(invalid["diagnostics_equal"])
        self.assertTrue(invalid["outputs_absent"])
        self.assertEqual(invalid["expected_code"], "X-TYPE-CABI")
        self.assertEqual(invalid["seed"]["stdout"], invalid["s2"]["stdout"])
        self.assertEqual(invalid["seed"]["stdout"], invalid["s3"]["stdout"])
        for side in ("seed", "s2", "s3"):
            self.assertEqual(invalid[side]["returncode"], 2, side)
            self.assertEqual(invalid[side]["stderr"], "", side)
            self.assertIn("error[X-TYPE-CABI]", invalid[side]["stdout"], side)
        for side in ("s2", "s3"):
            folder = self.work / "abi" / side / "invalid-cabi"
            self.assertFalse((folder / "out.ll").exists(), side)
            self.assertFalse((folder / "out.core").exists(), side)
            self.assertFalse((folder / "bad.h").exists(), side)


if __name__ == "__main__":
    unittest.main()
