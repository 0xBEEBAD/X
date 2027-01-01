from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from datetime import datetime, timezone
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
MANIFEST_PATH = ROOT / "native" / "compiler-sources.json"
DEFAULT_CLANG = Path(r"C:\Program Files\LLVM\bin\clang.exe")


class SelfhostError(Exception):
    pass


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def file_record(path: Path) -> dict[str, object]:
    data = path.read_bytes()
    return {"bytes": len(data), "sha256": sha256_bytes(data)}


def relative_record(path: Path, work: Path) -> dict[str, object]:
    record = file_record(path)
    return {"path": path.relative_to(work).as_posix(), **record}


def read_json(path: Path) -> dict[str, object]:
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise SelfhostError(f"cannot read JSON from {path}: {error}") from error
    if not isinstance(value, dict):
        raise SelfhostError(f"expected a JSON object in {path}")
    return value


def load_manifests() -> tuple[dict[str, object], dict[str, object]]:
    manifest = read_json(MANIFEST_PATH)
    if manifest.get("schema") != 1:
        raise SelfhostError("native/compiler-sources.json has an unsupported schema")
    sources = manifest.get("sources")
    seed_sources = manifest.get("seed_sources")
    if not isinstance(sources, list) or not sources or not all(isinstance(item, str) for item in sources):
        raise SelfhostError("compiler-source manifest needs a non-empty string list of sources")
    if len(set(sources)) != len(sources):
        raise SelfhostError("compiler-source manifest lists a source twice")
    if not isinstance(seed_sources, list) or not seed_sources or not all(
            isinstance(item, str) for item in seed_sources):
        raise SelfhostError("compiler-source manifest needs a non-empty string list of seed_sources")
    if manifest.get("entry") not in sources:
        raise SelfhostError("compiler-source manifest entry is not in sources")
    for key in ("runtime", "toolchain", "target_triple", "optimization"):
        if not isinstance(manifest.get(key), str) or not manifest[key]:
            raise SelfhostError(f"compiler-source manifest is missing {key}")
    link_flags = manifest.get("link_flags")
    if not isinstance(link_flags, list) or not all(isinstance(item, str) for item in link_flags):
        raise SelfhostError("compiler-source manifest link_flags must be a list of strings")
    if manifest["optimization"] not in ("-O0", "-O2"):
        raise SelfhostError("compiler-source manifest optimization must be -O0 or -O2")

    for relative in [*sources, *seed_sources, manifest["runtime"], manifest["toolchain"]]:
        if not (ROOT / relative).is_file():
            raise SelfhostError(f"manifest file not found: {relative}")
        if not (ROOT / relative).resolve().is_relative_to(ROOT.resolve()):
            raise SelfhostError(f"manifest file escapes the repository: {relative}")

    toolchain = read_json(ROOT / manifest["toolchain"])
    if toolchain.get("schema") != 1:
        raise SelfhostError("native/toolchain.json has an unsupported schema")
    if toolchain.get("target_triple") != manifest["target_triple"]:
        raise SelfhostError("compiler-source and toolchain manifests disagree on target_triple")
    runtime_config = toolchain.get("runtime")
    llvm_config = toolchain.get("llvm")
    if not isinstance(runtime_config, dict) or not isinstance(llvm_config, dict):
        raise SelfhostError("toolchain manifest is missing runtime or llvm settings")
    compile_flags = runtime_config.get("compile_flags")
    if not isinstance(compile_flags, list) or not all(isinstance(item, str) for item in compile_flags):
        raise SelfhostError("toolchain runtime compile_flags must be a list of strings")
    if not isinstance(llvm_config.get("clang"), str):
        raise SelfhostError("toolchain manifest is missing llvm.clang")
    return manifest, toolchain


def find_clang(toolchain: dict[str, object]) -> Path:
    configured = os.environ.get("X_CLANG")
    if configured:
        candidate = Path(configured)
        if candidate.is_file():
            return candidate
        raise SelfhostError(f"X_CLANG does not name a file: {configured}")
    pinned = Path(str(toolchain["llvm"]["clang"]))  # type: ignore[index]
    if pinned.is_file():
        return pinned
    on_path = shutil.which("clang")
    if on_path:
        return Path(on_path)
    if DEFAULT_CLANG.is_file():
        return DEFAULT_CLANG
    raise SelfhostError("clang was not found; install LLVM or set X_CLANG")


def run_command(command: list[object], cwd: Path, env: dict[str, str] | None = None) -> subprocess.CompletedProcess[str]:
    rendered = [str(part) for part in command]
    try:
        return subprocess.run(rendered, cwd=cwd, env=env, capture_output=True, text=True,
                              encoding="utf-8", errors="replace", timeout=600)
    except subprocess.TimeoutExpired as error:
        raise SelfhostError(f"command timed out after 600s: {' '.join(rendered)}") from error
    except OSError as error:
        raise SelfhostError(f"cannot run {rendered[0]}: {error}") from error


def require_success(label: str, completed: subprocess.CompletedProcess[str]) -> None:
    if completed.returncode != 0:
        raise SelfhostError(
            f"{label} exited {completed.returncode}\nstdout:\n{completed.stdout[-2000:]}\n"
            f"stderr:\n{completed.stderr[-2000:]}"
        )


def seed_environment() -> dict[str, str]:
    env = os.environ.copy()
    existing = env.get("PYTHONPATH")
    env["PYTHONPATH"] = str(ROOT) if not existing else str(ROOT) + os.pathsep + existing
    return env


def start_emit(executable: Path, cwd: Path, entry: str, ir_name: str,
               core_name: str | None = None, header_name: str | None = None) -> dict[str, object]:
    command = [str(executable), entry, ir_name]
    if core_name is not None or header_name is not None:
        command.append(core_name if core_name is not None else "")
    if header_name is not None:
        command.append(header_name)
    try:
        process = subprocess.Popen(command, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                   text=True, encoding="utf-8", errors="replace")
    except OSError as error:
        raise SelfhostError(f"cannot start {command[0]}: {error}") from error
    return {
        "command": command,
        "cwd": cwd,
        "ir_name": ir_name,
        "core_name": core_name,
        "header_name": header_name,
        "process": process,
        "started": time.perf_counter(),
    }


def collect_emit(job: dict[str, object]) -> dict[str, object]:
    process: subprocess.Popen[str] = job["process"]  # type: ignore[assignment]
    try:
        stdout, stderr = process.communicate(timeout=600)
    except subprocess.TimeoutExpired as error:
        process.kill()
        stdout, stderr = process.communicate()
        raise SelfhostError(f"emit timed out: {' '.join(job['command'])}") from error  # type: ignore[arg-type]
    elapsed = time.perf_counter() - float(job["started"])
    cwd: Path = job["cwd"]  # type: ignore[assignment]
    core_name = job["core_name"]
    header_name = job["header_name"]
    return {
        "command": job["command"],
        "returncode": process.returncode,
        "stdout": stdout,
        "stderr": stderr,
        "elapsed_seconds": round(elapsed, 3),
        "cwd": cwd,
        "ir_name": job["ir_name"],
        "ir_path": cwd / str(job["ir_name"]),
        "core_path": cwd / str(core_name) if core_name is not None else None,
        "header_path": cwd / str(header_name) if header_name is not None else None,
    }


def emit_native(executable: Path, cwd: Path, entry: str, ir_name: str,
                core_name: str | None = None, header_name: str | None = None) -> dict[str, object]:
    return collect_emit(start_emit(executable, cwd, entry, ir_name, core_name, header_name))


def run_seed_emit(cwd: Path, program_path: Path, entry: str, ir_name: str,
                  core_name: str | None = None, header_name: str | None = None) -> dict[str, object]:
    command = [sys.executable, "-X", "utf8", "-B", "-m", "bootstrap.s0",
               str(program_path), entry, ir_name]
    if core_name is not None or header_name is not None:
        command.append(core_name if core_name is not None else "")
    if header_name is not None:
        command.append(header_name)
    started = time.perf_counter()
    completed = run_command(command, cwd=cwd, env=seed_environment())
    elapsed = time.perf_counter() - started
    return {
        "command": command,
        "returncode": completed.returncode,
        "stdout": completed.stdout,
        "stderr": completed.stderr,
        "elapsed_seconds": round(elapsed, 3),
        "cwd": cwd,
        "ir_name": ir_name,
        "ir_path": cwd / ir_name,
        "core_path": cwd / core_name if core_name is not None else None,
        "header_path": cwd / header_name if header_name is not None else None,
    }


def validate_emit(label: str, result: dict[str, object]) -> None:
    if result["returncode"] != 0 or result["stdout"] != "" or result["stderr"] != "":
        raise SelfhostError(
            f"{label} failed: exit {result['returncode']}\nstdout:\n{result['stdout'][-2000:]}\n"
            f"stderr:\n{result['stderr'][-2000:]}"
        )
    ir_path: Path = result["ir_path"]  # type: ignore[assignment]
    if not ir_path.is_file():
        raise SelfhostError(f"{label} did not write {ir_path}")
    core_path = result["core_path"]
    if core_path is not None and not Path(core_path).is_file():
        raise SelfhostError(f"{label} did not write {core_path}")
    header_path = result["header_path"]
    if header_path is not None and not Path(header_path).is_file():
        raise SelfhostError(f"{label} did not write {header_path}")


def copy_source_tree(destination: Path, manifest: dict[str, object],
                     source_hashes: dict[str, dict[str, object]],
                     runtime_hash: str) -> None:
    destination.mkdir(parents=True, exist_ok=False)
    for relative in manifest["sources"]:  # type: ignore[union-attr]
        target = destination / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(ROOT / relative, target)
        if file_record(target)["sha256"] != source_hashes[relative]["sha256"]:
            raise SelfhostError(f"compiler source changed while copying: {relative}")
    runtime_relative = manifest["runtime"]
    target = destination / runtime_relative
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(ROOT / runtime_relative, target)
    if file_record(target)["sha256"] != runtime_hash:
        raise SelfhostError(f"runtime source changed while copying: {runtime_relative}")


def build_executable(work: Path, ir_path: Path, build_dir: Path, exe_name: str,
                     clang: Path, manifest: dict[str, object], toolchain: dict[str, object],
                     runtime_hash: str, extra_objects: list[Path] | None = None) -> dict[str, object]:
    build_dir.mkdir(parents=True, exist_ok=False)
    shutil.copyfile(ir_path, build_dir / "program.ll")
    shutil.copyfile(ROOT / manifest["runtime"], build_dir / "xrt.c")
    if file_record(build_dir / "xrt.c")["sha256"] != runtime_hash:
        raise SelfhostError("runtime source changed while copying into a build directory")
    opt = manifest["optimization"]
    runtime_flags = toolchain["runtime"]["compile_flags"]
    started = time.perf_counter()
    runtime_result = run_command([str(clang), *runtime_flags, opt, "xrt.c", "-o", "xrt.obj"], build_dir)
    require_success("runtime compilation", runtime_result)
    program_result = run_command([str(clang), opt, "-c", "program.ll", "-o", "program.obj"], build_dir)
    require_success("IR compilation", program_result)
    link_flags = [f"-Wl,{flag}" for flag in manifest["link_flags"]]
    link_inputs = ["program.obj", "xrt.obj", *(str(item.resolve()) for item in (extra_objects or []))]
    link_result = run_command([str(clang), *link_flags, "-o", exe_name, *link_inputs], build_dir)
    require_success("linking", link_result)
    elapsed = time.perf_counter() - started
    exe_path = build_dir / exe_name
    if not exe_path.is_file():
        raise SelfhostError(f"linker did not write {exe_path}")
    return {
        "build_dir": build_dir.relative_to(work).as_posix(),
        "elapsed_seconds": round(elapsed, 3),
        "exe": relative_record(exe_path, work),
        "program_obj_sha256": file_record(build_dir / "program.obj")["sha256"],
        "runtime_obj_sha256": file_record(build_dir / "xrt.obj")["sha256"],
    }


def build_shared_library(work: Path, ir_path: Path, build_dir: Path, dll_name: str,
                         import_name: str, clang: Path, manifest: dict[str, object],
                         toolchain: dict[str, object], runtime_hash: str) -> dict[str, object]:
    build_dir.mkdir(parents=True, exist_ok=False)
    shutil.copyfile(ir_path, build_dir / "program.ll")
    shutil.copyfile(ROOT / manifest["runtime"], build_dir / "xrt.c")
    if file_record(build_dir / "xrt.c")["sha256"] != runtime_hash:
        raise SelfhostError("runtime source changed while copying into a shared build directory")
    opt = manifest["optimization"]
    runtime_flags = toolchain["runtime"]["compile_flags"]
    started = time.perf_counter()
    runtime_result = run_command([str(clang), *runtime_flags, opt, "xrt.c", "-o", "xrt.obj"], build_dir)
    require_success("shared runtime compilation", runtime_result)
    program_result = run_command([str(clang), opt, "-c", "program.ll", "-o", "program.obj"], build_dir)
    require_success("shared IR compilation", program_result)
    link_flags = [f"-Wl,{flag}" for flag in manifest["link_flags"]]
    link_result = run_command([str(clang), "-shared", *link_flags, "-o", dll_name,
                               "program.obj", "xrt.obj", f"-Wl,/implib:{import_name}"], build_dir)
    require_success("shared linking", link_result)
    elapsed = time.perf_counter() - started
    dll_path = build_dir / dll_name
    import_path = build_dir / import_name
    if not dll_path.is_file():
        raise SelfhostError(f"linker did not write {dll_path}")
    if not import_path.is_file():
        raise SelfhostError(f"linker did not write {import_path}")
    return {
        "build_dir": build_dir.relative_to(work).as_posix(),
        "elapsed_seconds": round(elapsed, 3),
        "dll": relative_record(dll_path, work),
        "import_library": relative_record(import_path, work),
        "program_obj_sha256": file_record(build_dir / "program.obj")["sha256"],
        "runtime_obj_sha256": file_record(build_dir / "xrt.obj")["sha256"],
    }


def write_case_files(directory: Path, files: dict[str, str]) -> None:
    directory.mkdir(parents=True, exist_ok=False)
    for name, text in files.items():
        target = directory / name
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(text, encoding="utf-8", newline="")


def run_positive_cases(work: Path, s2_exe: Path, s3_exe: Path, clang: Path,
                       manifest: dict[str, object], toolchain: dict[str, object],
                       runtime_hash: str) -> dict[str, object]:
    definitions = [
        ("hello", {"main.x": (ROOT / "examples" / "hello.x").read_text(encoding="utf-8")},
         "main.x", "sum = 12\n-2\n-1\n"),
        ("expr", {"main.x": (ROOT / "examples" / "expr.x").read_text(encoding="utf-8")},
         "main.x", "61\n"),
        ("modules", {
            "main.x": (ROOT / "examples" / "modules" / "main.x").read_text(encoding="utf-8"),
            "shapes.x": (ROOT / "examples" / "modules" / "shapes.x").read_text(encoding="utf-8"),
            "greet.x": (ROOT / "examples" / "modules" / "greet.x").read_text(encoding="utf-8"),
        }, "main.x", "point 3,4\n30\n11\n"),
    ]
    results: dict[str, object] = {}
    for name, files, entry, expected_stdout in definitions:
        s2_dir = work / "cases" / "s2" / name
        s3_dir = work / "cases" / "s3" / name
        write_case_files(s2_dir, files)
        write_case_files(s3_dir, files)
        seed = run_seed_emit(s2_dir, ROOT / "compiler" / "emit.x", entry, "seed.ll", "seed.core")
        validate_emit(f"positive case {name}: seed", seed)
        s2 = emit_native(s2_exe, s2_dir, entry, "out.ll", "out.core")
        validate_emit(f"positive case {name}: S2", s2)
        s3 = emit_native(s3_exe, s3_dir, entry, "out.ll", "out.core")
        validate_emit(f"positive case {name}: S3", s3)
        seed_ir = relative_record(s2_dir / "seed.ll", work)
        seed_core = relative_record(s2_dir / "seed.core", work)
        s2_ir = relative_record(s2_dir / "out.ll", work)
        s2_core = relative_record(s2_dir / "out.core", work)
        s3_ir = relative_record(s3_dir / "out.ll", work)
        s3_core = relative_record(s3_dir / "out.core", work)
        seed_matches = (
            seed_ir["sha256"] == s2_ir["sha256"] == s3_ir["sha256"]
            and seed_core["sha256"] == s2_core["sha256"] == s3_core["sha256"]
        )
        s2_s3_equal = s2_ir["sha256"] == s3_ir["sha256"] and s2_core["sha256"] == s3_core["sha256"]
        build = build_executable(work, s3_dir / "out.ll", work / "cases-build" / name, "case.exe",
                                 clang, manifest, toolchain, runtime_hash)
        run_dir = work / "cases-run" / name
        run_dir.mkdir(parents=True, exist_ok=False)
        completed = run_command([work / "cases-build" / name / "case.exe"], run_dir)
        actual = {"returncode": completed.returncode, "stdout": completed.stdout, "stderr": completed.stderr}
        expected = {"returncode": 0, "stdout": expected_stdout, "stderr": ""}
        passed = seed_matches and s2_s3_equal and actual == expected
        results[name] = {
            "files": sorted(files),
            "entry": entry,
            "expected": expected,
            "seed": {"elapsed_seconds": seed["elapsed_seconds"], "ir": seed_ir, "core": seed_core},
            "s2": {"elapsed_seconds": s2["elapsed_seconds"], "ir": s2_ir, "core": s2_core},
            "s3": {"elapsed_seconds": s3["elapsed_seconds"], "ir": s3_ir, "core": s3_core},
            "seed_matches": seed_matches,
            "s2_s3_equal": s2_s3_equal,
            "build": build,
            "run": actual,
            "passed": passed,
        }
    return results


def run_negative_cases(work: Path, s2_exe: Path, s3_exe: Path) -> dict[str, object]:
    definitions = [
        ("parse-error", {"main.x": "fn main() i64 { let x = }\n"}, "X-PARSE-EXPRESSION"),
        ("type-error", {"main.x": 'fn main() i64 { return "s" }\n'}, "X-TYPE-MISMATCH"),
        ("imported-type-error", {
            "lib.x": 'pub fn value() i64 { return "s" }\n',
            "main.x": "import lib\nfn main() i64 { return value() }\n",
        }, "X-TYPE-MISMATCH"),
        ("missing-import", {"main.x": "import absent\nfn main() i64 { return 0 }\n"},
         "X-MODULE-NOT-FOUND"),
        ("value-name-collision", {
            "lib.x": "pub record Point(x: i64)\n",
            "main.x": "import lib\nfn main() i64 { let Point = 1\n return Point }\n",
        }, "X-MODULE-VALUE-NAME"),
        ("index-assignment-type", {
            "main.x": 'fn main() i64 { var xs = [1]\n xs[0] = "s"\n return 0 }\n',
        }, "X-TYPE-MISMATCH"),
    ]
    results: dict[str, object] = {}
    for name, files, code in definitions:
        s2_dir = work / "cases" / "s2" / name
        s3_dir = work / "cases" / "s3" / name
        write_case_files(s2_dir, files)
        write_case_files(s3_dir, files)
        seed = run_seed_emit(s2_dir, ROOT / "compiler" / "emit.x", "main.x", "seed.ll", "seed.core")
        s2 = emit_native(s2_exe, s2_dir, "main.x", "out.ll", "out.core")
        s3 = emit_native(s3_exe, s3_dir, "main.x", "out.ll", "out.core")
        seed_absent = not (s2_dir / "seed.ll").exists() and not (s2_dir / "seed.core").exists()
        s2_absent = not (s2_dir / "out.ll").exists() and not (s2_dir / "out.core").exists()
        s3_absent = not (s3_dir / "out.ll").exists() and not (s3_dir / "out.core").exists()
        marker = f"error[{code}]"
        diagnostics_equal = (
            seed["stdout"] == s2["stdout"] == s3["stdout"]
            and seed["stderr"] == s2["stderr"] == s3["stderr"] == ""
        )
        seed_ok = seed["returncode"] == 2 and marker in seed["stdout"] and seed_absent
        s2_ok = s2["returncode"] == 2 and marker in s2["stdout"] and s2_absent
        s3_ok = s3["returncode"] == 2 and marker in s3["stdout"] and s3_absent
        results[name] = {
            "files": sorted(files),
            "expected_code": code,
            "seed": {"returncode": seed["returncode"], "stdout": seed["stdout"],
                     "stderr": seed["stderr"], "elapsed_seconds": seed["elapsed_seconds"]},
            "s2": {"returncode": s2["returncode"], "stdout": s2["stdout"],
                   "stderr": s2["stderr"], "elapsed_seconds": s2["elapsed_seconds"]},
            "s3": {"returncode": s3["returncode"], "stdout": s3["stdout"],
                   "stderr": s3["stderr"], "elapsed_seconds": s3["elapsed_seconds"]},
            "diagnostics_equal": diagnostics_equal,
            "outputs_absent": seed_absent and s2_absent and s3_absent,
            "passed": seed_ok and s2_ok and s3_ok and diagnostics_equal,
        }
    return results


def run_abi_cases(work: Path, s2_exe: Path, s3_exe: Path, clang: Path,
                  manifest: dict[str, object], toolchain: dict[str, object],
                  runtime_hash: str) -> dict[str, object]:
    results: dict[str, object] = {}

    def emit_three(name: str, files: dict[str, str], entry: str,
                   header_name: str | None) -> tuple[dict[str, Path], dict[str, dict[str, object]]]:
        directories = {
            "seed": work / "abi" / "seed" / name,
            "s2": work / "abi" / "s2" / name,
            "s3": work / "abi" / "s3" / name,
        }
        for directory in directories.values():
            write_case_files(directory, files)
        emits = {
            "seed": run_seed_emit(directories["seed"], ROOT / "compiler" / "emit.x",
                                  entry, "out.ll", "out.core", header_name),
            "s2": emit_native(s2_exe, directories["s2"], entry, "out.ll", "out.core", header_name),
            "s3": emit_native(s3_exe, directories["s3"], entry, "out.ll", "out.core", header_name),
        }
        records: dict[str, dict[str, object]] = {}
        for side, directory in directories.items():
            emit_result = emits[side]
            validate_emit(f"ABI case {name}: {side}", emit_result)
            record = {
                "elapsed_seconds": emit_result["elapsed_seconds"],
                "ir": relative_record(directory / "out.ll", work),
                "core": relative_record(directory / "out.core", work),
            }
            if header_name is not None:
                record["header"] = relative_record(directory / header_name, work)
            records[side] = record
        return directories, records

    def artifacts_equal(records: dict[str, dict[str, object]]) -> bool:
        for key in ("ir", "core", "header"):
            if all(key in records[side] for side in ("seed", "s2", "s3")):
                hashes = {records[side][key]["sha256"] for side in ("seed", "s2", "s3")}  # type: ignore[index]
                if len(hashes) != 1:
                    return False
        return True

    # Positive export ABI: S2 and S3 emit the DLL, generated header and C caller.
    name = "export-dll"
    export_files = {
        "main.x": (ROOT / "examples" / "c_abi" / "kernels.x").read_text(encoding="utf-8"),
        "c_caller.c": (ROOT / "examples" / "c_abi" / "c_caller.c").read_text(encoding="utf-8"),
    }
    export_dirs, export_records = emit_three(name, export_files, "main.x", "kernels.h")
    export_equal = artifacts_equal(export_records)
    export_sides: dict[str, object] = {}
    for side in ("s2", "s3"):
        directory = export_dirs[side]
        build_dir = work / "abi-build" / name / side
        build = build_shared_library(work, directory / "out.ll", build_dir, "kernels.dll",
                                     "kernels.lib", clang, manifest, toolchain, runtime_hash)
        caller_exe = build_dir / "c_caller.exe"
        compiled = run_command(
            [str(clang), "-O2", "-I", str(directory), str(directory / "c_caller.c"),
             str(build_dir / "kernels.lib"), "-o", str(caller_exe)],
            build_dir,
        )
        require_success(f"ABI caller compilation ({name}, {side})", compiled)
        run_dir = work / "abi-run" / name / side / "ok"
        run_dir.mkdir(parents=True, exist_ok=False)
        completed = run_command([caller_exe], run_dir)
        actual = {"returncode": completed.returncode, "stdout": completed.stdout,
                  "stderr": completed.stderr}
        expected = {"returncode": 0, "stdout": "ping\nc calls passed\n", "stderr": ""}
        error_dir = work / "abi-run" / name / side / "error"
        error_dir.mkdir(parents=True, exist_ok=False)
        failed = run_command([caller_exe, "error"], error_dir)
        error_actual = {"returncode": failed.returncode, "stdout": failed.stdout,
                        "stderr": failed.stderr}
        error_ok = (
            failed.returncode == 1
            and failed.stdout == "before\n"
            and re.fullmatch(
                r"main\.x:\d+:\d+: error\[X-CONTRACT-REQUIRES\]: "
                r"precondition failed in x_nonnegative\n",
                failed.stderr,
            ) is not None
        )
        export_sides[side] = {
            "build": build,
            "caller": relative_record(caller_exe, work),
            "run": actual,
            "expected": expected,
            "run_matches": actual == expected,
            "error": error_actual,
            "error_matches": error_ok,
        }
    export_passed = (
        export_equal
        and all(side["run_matches"] and side["error_matches"] for side in export_sides.values())  # type: ignore[index]
    )
    results[name] = {
        "files": sorted(export_files),
        "entry": "main.x",
        "seed": export_records["seed"],
        "s2": export_records["s2"],
        "s3": export_records["s3"],
        "artifacts_equal": export_equal,
        "sides": export_sides,
        "passed": export_passed,
    }

    # Positive extern ABI: S2 and S3 link the prebuilt C helper object directly.
    name = "extern-helper"
    extern_files = {
        "main.x": (ROOT / "examples" / "c_abi" / "uses_helper.x").read_text(encoding="utf-8"),
    }
    extern_dirs, extern_records = emit_three(name, extern_files, "main.x", "uses.h")
    extern_equal = artifacts_equal(extern_records)
    helper_dir = work / "abi-build" / name / "helper"
    helper_dir.mkdir(parents=True, exist_ok=False)
    helper_source = helper_dir / "c_helper.c"
    shutil.copyfile(ROOT / "examples" / "c_abi" / "c_helper.c", helper_source)
    helper_object = helper_dir / "c_helper.obj"
    compiled_helper = run_command([str(clang), "-O2", "-c", str(helper_source),
                                   "-o", str(helper_object)], helper_dir)
    require_success("ABI helper compilation", compiled_helper)
    extern_sides: dict[str, object] = {}
    for side in ("s2", "s3"):
        build_dir = work / "abi-build" / name / side
        build = build_executable(work, extern_dirs[side] / "out.ll", build_dir,
                                 "uses_helper.exe", clang, manifest, toolchain, runtime_hash,
                                 [helper_object])
        run_dir = work / "abi-run" / name / side
        run_dir.mkdir(parents=True, exist_ok=False)
        completed = run_command([build_dir / "uses_helper.exe"], run_dir)
        actual = {"returncode": completed.returncode, "stdout": completed.stdout,
                  "stderr": completed.stderr}
        expected = {"returncode": 0, "stdout": "42\n42\n123\n", "stderr": ""}
        extern_sides[side] = {
            "build": build,
            "run": actual,
            "expected": expected,
            "matches": actual == expected,
        }
    extern_passed = extern_equal and all(side["matches"] for side in extern_sides.values())  # type: ignore[index]
    results[name] = {
        "files": sorted(extern_files),
        "entry": "main.x",
        "seed": extern_records["seed"],
        "s2": extern_records["s2"],
        "s3": extern_records["s3"],
        "artifacts_equal": extern_equal,
        "helper": {
            "source": relative_record(helper_source, work),
            "object": relative_record(helper_object, work),
        },
        "sides": extern_sides,
        "passed": extern_passed,
    }

    # Negative ABI: invalid export type must report the same diagnostic and write nothing.
    name = "invalid-cabi"
    invalid_files = {
        "main.x": 'export fn f(x: str) i64 { return 0 }\nfn main() i64 { return 0 }\n',
    }
    invalid_records = {}
    invalid_absent = True
    for side, executable in (("s2", s2_exe), ("s3", s3_exe)):
        directory = work / "abi" / side / name
        write_case_files(directory, invalid_files)
        emit_result = emit_native(executable, directory, "main.x", "out.ll", "out.core", "bad.h")
        invalid_records[side] = {
            "returncode": emit_result["returncode"],
            "stdout": emit_result["stdout"],
            "stderr": emit_result["stderr"],
            "elapsed_seconds": emit_result["elapsed_seconds"],
        }
        invalid_absent = invalid_absent and not any(
            (directory / name).exists() for name in ("out.ll", "out.core", "bad.h")
        )
    seed_dir = work / "abi" / "seed" / name
    write_case_files(seed_dir, invalid_files)
    seed_result = run_seed_emit(seed_dir, ROOT / "compiler" / "emit.x", "main.x",
                                "out.ll", "out.core", "bad.h")
    invalid_records["seed"] = {
        "returncode": seed_result["returncode"],
        "stdout": seed_result["stdout"],
        "stderr": seed_result["stderr"],
        "elapsed_seconds": seed_result["elapsed_seconds"],
    }
    invalid_absent = invalid_absent and not any(
        (seed_dir / name).exists() for name in ("out.ll", "out.core", "bad.h")
    )
    invalid_stdout = {side: invalid_records[side]["stdout"] for side in ("seed", "s2", "s3")}
    invalid_stderr = {side: invalid_records[side]["stderr"] for side in ("seed", "s2", "s3")}
    diagnostics_equal = len(set(invalid_stdout.values())) == 1 and len(set(invalid_stderr.values())) == 1
    marker_ok = all(
        invalid_records[side]["returncode"] == 2
        and "error[X-TYPE-CABI]" in invalid_records[side]["stdout"]
        and invalid_records[side]["stderr"] == ""
        for side in ("seed", "s2", "s3")
    )
    results[name] = {
        "files": sorted(invalid_files),
        "expected_code": "X-TYPE-CABI",
        "seed": invalid_records["seed"],
        "s2": invalid_records["s2"],
        "s3": invalid_records["s3"],
        "diagnostics_equal": diagnostics_equal,
        "outputs_absent": invalid_absent,
        "passed": diagnostics_equal and marker_ok and invalid_absent,
    }
    return results


def run_interpreter_cases(work: Path, xrun_path: Path) -> dict[str, object]:
    xrun_run = work / "xrun-run"
    examples = xrun_run / "examples"
    modules = examples / "modules"
    modules.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(ROOT / "examples" / "hello.x", examples / "hello.x")
    shutil.copyfile(ROOT / "examples" / "expr.x", examples / "expr.x")
    for name in ("main.x", "shapes.x", "greet.x"):
        shutil.copyfile(ROOT / "examples" / "modules" / name, modules / name)
    errors = xrun_run / "errors"
    errors.mkdir(parents=True, exist_ok=True)
    (errors / "parse.x").write_text("fn main() i64 { let x = }\n", encoding="utf-8", newline="")
    (errors / "overflow.x").write_text(
        "fn main() i64 {\n    let high = 9223372036854775807\n    print(high + 1)\n    return 0\n}\n",
        encoding="utf-8", newline="",
    )
    (errors / "args.x").write_text(
        'fn main() i64 {\n    print(argc())\n    print(arg(0))\n    print(arg(1))\n    return 0\n}\n',
        encoding="utf-8", newline="",
    )
    definitions = [
        ("hello", ["examples/hello.x"], 0, "sum = 12\n-2\n-1\n", None),
        ("expr", ["examples/expr.x"], 0, "61\n", None),
        ("modules", ["examples/modules/main.x"], 0, "point 3,4\n30\n11\n", None),
        ("argv", ["errors/args.x", "alpha", "beta"], 0, "2\nalpha\nbeta\n", None),
        ("parse-error", ["errors/parse.x"], 2, None, "error[X-PARSE-EXPRESSION]"),
        ("overflow", ["errors/overflow.x"], 1, None, "error[X-ARITH-OVERFLOW]"),
    ]
    results: dict[str, object] = {}
    for name, arguments, expected_exit, expected_stdout, marker in definitions:
        completed = run_command([xrun_path, *arguments], xrun_run)
        actual = {"returncode": completed.returncode, "stdout": completed.stdout, "stderr": completed.stderr}
        seed_command = [sys.executable, "-X", "utf8", "-B", "-m", "bootstrap.s0",
                        str(ROOT / "compiler" / "run.x"), *arguments]
        seed_result = run_command(seed_command, xrun_run, env=seed_environment())
        seed = {"returncode": seed_result.returncode, "stdout": seed_result.stdout,
                "stderr": seed_result.stderr}
        matches_seed = actual == seed
        if expected_stdout is not None:
            expected_ok = actual["returncode"] == expected_exit and actual["stdout"] == expected_stdout
        else:
            expected_ok = (
                actual["returncode"] == expected_exit and marker is not None
                and marker in actual["stdout"]
            )
        passed = matches_seed and expected_ok and actual["stderr"] == ""
        results[name] = {
            "args": arguments,
            "expected_exit": expected_exit,
            "expected_stdout": expected_stdout,
            "expected_marker": marker,
            "xrun": actual,
            "seed_run": seed,
            "matches_seed": matches_seed,
            "passed": passed,
        }
    return results


def run_selfhost(work: Path) -> dict[str, object]:
    started_clock = time.perf_counter()
    started_utc = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
    manifest, toolchain = load_manifests()
    clang = find_clang(toolchain)
    clang_version = run_command([clang, "--version"], ROOT)
    version_line = clang_version.stdout.splitlines()[0] if clang_version.stdout else "unknown"
    source_hashes = {relative: file_record(ROOT / relative) for relative in manifest["sources"]}
    seed_hashes = {relative: file_record(ROOT / relative) for relative in manifest["seed_sources"]}
    runtime_info = {"path": manifest["runtime"], **file_record(ROOT / manifest["runtime"])}
    runtime_hash = str(runtime_info["sha256"])

    # Cold stage: S0 runs the emitter on a fresh copy of the compiler sources.
    s1_src = work / "s1-src"
    copy_source_tree(s1_src, manifest, source_hashes, runtime_hash)
    cold_emit = run_seed_emit(
        s1_src, s1_src / "compiler" / "emit.x", "compiler/emit.x", "s1.ll", "s1.core",
    )
    validate_emit("cold S0 emission of compiler/emit.x", cold_emit)
    s1_ir = relative_record(s1_src / "s1.ll", work)
    s1_core = relative_record(s1_src / "s1.core", work)
    s1_build = build_executable(work, s1_src / "s1.ll", work / "s1-build", "compiler.exe",
                                clang, manifest, toolchain, runtime_hash)
    s1_exe = work / "s1-build" / "compiler.exe"

    # S1 compiles itself for S2, and compiles the production interpreter run.x,
    # from separate fresh source copies. These two native emissions are independent.
    s2_src = work / "s2-src"
    copy_source_tree(s2_src, manifest, source_hashes, runtime_hash)
    xrun_src = work / "xrun-src"
    copy_source_tree(xrun_src, manifest, source_hashes, runtime_hash)
    compiler_job = start_emit(s1_exe, s2_src, "compiler/emit.x", "s2.ll", "s2.core")
    xrun_job = start_emit(s1_exe, xrun_src, "compiler/run.x", "run.ll")
    s2_emit = collect_emit(compiler_job)
    xrun_emit = collect_emit(xrun_job)
    validate_emit("S1 emission of compiler/emit.x", s2_emit)
    validate_emit("S1 emission of compiler/run.x", xrun_emit)
    s2_ir = relative_record(s2_src / "s2.ll", work)
    s2_core = relative_record(s2_src / "s2.core", work)
    s2_build = build_executable(work, s2_src / "s2.ll", work / "s2-build", "compiler.exe",
                                clang, manifest, toolchain, runtime_hash)
    s2_exe = work / "s2-build" / "compiler.exe"

    # S2 compiles itself for S3. S2 also runs again from a clean directory (H1 comparison A);
    # the two independent native emissions run concurrently.
    s3_src = work / "s3-src"
    copy_source_tree(s3_src, manifest, source_hashes, runtime_hash)
    s2_h1_src = work / "h1-s2-src"
    copy_source_tree(s2_h1_src, manifest, source_hashes, runtime_hash)
    s3_job = start_emit(s2_exe, s3_src, "compiler/emit.x", "s3.ll", "s3.core")
    s2_h1_job = start_emit(s2_exe, s2_h1_src, "compiler/emit.x", "s2.ll", "s2.core")
    s3_emit = collect_emit(s3_job)
    s2_h1_emit = collect_emit(s2_h1_job)
    validate_emit("S2 emission of compiler/emit.x", s3_emit)
    validate_emit("S2 clean rerun of compiler/emit.x", s2_h1_emit)
    s3_ir = relative_record(s3_src / "s3.ll", work)
    s3_core = relative_record(s3_src / "s3.core", work)
    s2_h1_ir = relative_record(s2_h1_src / "s2.ll", work)
    s2_h1_core = relative_record(s2_h1_src / "s2.core", work)
    s3_build = build_executable(work, s3_src / "s3.ll", work / "s3-build", "compiler.exe",
                                clang, manifest, toolchain, runtime_hash)
    s3_exe = work / "s3-build" / "compiler.exe"

    # S3 runs from another clean directory (H1 comparison B), separate from S2's clean rerun.
    s3_h1_src = work / "h1-s3-src"
    copy_source_tree(s3_h1_src, manifest, source_hashes, runtime_hash)
    s3_h1_emit = emit_native(s3_exe, s3_h1_src, "compiler/emit.x", "s3.ll", "s3.core")
    validate_emit("S3 clean rerun of compiler/emit.x", s3_h1_emit)
    s3_h1_ir = relative_record(s3_h1_src / "s3.ll", work)
    s3_h1_core = relative_record(s3_h1_src / "s3.core", work)

    h1_runs = {
        "s0": {
            "producer": "python -m bootstrap.s0",
            "source": "s1-src/compiler/emit.x",
            "ir": s1_ir,
            "core": s1_core,
            "emit_seconds": cold_emit["elapsed_seconds"],
        },
        "s1": {
            "producer": "s1-build/compiler.exe",
            "source": "s2-src/compiler/emit.x",
            "ir": s2_ir,
            "core": s2_core,
            "emit_seconds": s2_emit["elapsed_seconds"],
        },
        "s2_build": {
            "producer": "s2-build/compiler.exe",
            "source": "s3-src/compiler/emit.x",
            "ir": s3_ir,
            "core": s3_core,
            "emit_seconds": s3_emit["elapsed_seconds"],
        },
        "s2": {
            "producer": "s2-build/compiler.exe",
            "source": "h1-s2-src/compiler/emit.x",
            "ir": s2_h1_ir,
            "core": s2_h1_core,
            "emit_seconds": s2_h1_emit["elapsed_seconds"],
        },
        "s3": {
            "producer": "s3-build/compiler.exe",
            "source": "h1-s3-src/compiler/emit.x",
            "ir": s3_h1_ir,
            "core": s3_h1_core,
            "emit_seconds": s3_h1_emit["elapsed_seconds"],
        },
    }
    ir_hashes = {name: run["ir"]["sha256"] for name, run in h1_runs.items()}
    core_hashes = {name: run["core"]["sha256"] for name, run in h1_runs.items()}
    exe_hashes = {"s1": s1_build["exe"]["sha256"], "s2": s2_build["exe"]["sha256"],
                  "s3": s3_build["exe"]["sha256"]}
    ir_equal = len(set(ir_hashes.values())) == 1
    core_equal = len(set(core_hashes.values())) == 1
    exes_equal = len(set(exe_hashes.values())) == 1

    # Native production interpreter built by S1.
    xrun_build = build_executable(work, xrun_src / "run.ll", work / "xrun-build", "xrun.exe",
                                  clang, manifest, toolchain, runtime_hash)
    xrun_path = work / "xrun-build" / "xrun.exe"
    xrun_run = run_interpreter_cases(work, xrun_path)
    interpreter_passed = all(case["passed"] for case in xrun_run.values())

    positive = run_positive_cases(work, s2_exe, s3_exe, clang, manifest, toolchain, runtime_hash)
    negative = run_negative_cases(work, s2_exe, s3_exe)
    abi = run_abi_cases(work, s2_exe, s3_exe, clang, manifest, toolchain, runtime_hash)
    positive_passed = all(case["passed"] for case in positive.values())
    negative_passed = all(case["passed"] for case in negative.values())
    abi_passed = all(case["passed"] for case in abi.values())

    checks = {
        "stages_built": True,
        "h1_ir_equal": ir_equal,
        "h1_core_equal": core_equal,
        "compiler_exes_equal": exes_equal,
        "native_interpreter": interpreter_passed,
        "positive_cases": positive_passed,
        "negative_cases": negative_passed,
        "abi_cases": abi_passed,
    }
    checks["all"] = all(checks.values())
    elapsed = time.perf_counter() - started_clock
    return {
        "schema": 1,
        "started_utc": started_utc,
        "elapsed_seconds": round(elapsed, 3),
        "work": str(work.resolve()),
        "platform": toolchain.get("platform"),
        "target_triple": manifest["target_triple"],
        "clang": {"path": str(clang), "version": version_line},
        "manifest": {"path": "native/compiler-sources.json", **file_record(MANIFEST_PATH)},
        "toolchain": {"path": manifest["toolchain"], **file_record(ROOT / manifest["toolchain"])},
        "sources": source_hashes,
        "seed_sources": seed_hashes,
        "runtime": runtime_info,
        "stages": {
            "s1": {
                "built_by": "bootstrap.s0",
                "source_dir": "s1-src",
                "emit_seconds": cold_emit["elapsed_seconds"],
                "ir": s1_ir,
                "core": s1_core,
                "build": s1_build,
            },
            "s2": {
                "built_by": "s1-build/compiler.exe",
                "source_dir": "s2-src",
                "emit_seconds": s2_emit["elapsed_seconds"],
                "ir": s2_ir,
                "core": s2_core,
                "build": s2_build,
            },
            "s3": {
                "built_by": "s2-build/compiler.exe",
                "source_dir": "s3-src",
                "emit_seconds": s3_emit["elapsed_seconds"],
                "ir": s3_ir,
                "core": s3_core,
                "build": s3_build,
            },
        },
        "h1": {
            "description": "Five independent runs compile compiler/emit.x from fresh source copies: S0 cold, S1, S2 supplying S3's input, S2 rerun in clean directory A, and S3 rerun in clean directory B. IR and Core dumps must match byte for byte, and the three native compiler builds must be byte-identical.",
            "runs": h1_runs,
            "ir_sha256": ir_hashes,
            "core_sha256": core_hashes,
            "ir_equal": ir_equal,
            "core_equal": core_equal,
            "compiler_exe_sha256": exe_hashes,
            "compiler_exes_equal": exes_equal,
            "abi_tests": "passed under S2 and S3" if abi_passed else "failed",
        },
        "interpreter": {
            "built_by": "s1-build/compiler.exe",
            "source": "xrun-src/compiler/run.x",
            "emit_seconds": xrun_emit["elapsed_seconds"],
            "ir": relative_record(xrun_src / "run.ll", work),
            "build": xrun_build,
            "cases": xrun_run,
            "passed": interpreter_passed,
        },
        "cases": {"positive": positive, "negative": negative},
        "abi": abi,
        "checks": checks,
        "passed": checks["all"],
    }


def print_summary(report: dict[str, object], report_path: Path | None) -> None:
    print("selfhost passed" if report["passed"] else "selfhost FAILED")
    print(f"sources: {len(report['sources'])} compiler files, {len(report['seed_sources'])} seed files")
    for name in ("s1", "s2", "s3"):
        stage = report["stages"][name]
        print(f"{name}: emit {stage['emit_seconds']}s, build {stage['build']['elapsed_seconds']}s, "
              f"compiler {stage['build']['exe']['sha256'][:16]}...")
    h1 = report["h1"]
    print(f"H1: IR equal={h1['ir_equal']} ({h1['ir_sha256']['s0']}), Core equal={h1['core_equal']} "
          f"({h1['core_sha256']['s0']})")
    print(f"compiler executables equal={h1['compiler_exes_equal']} "
          f"({h1['compiler_exe_sha256']['s1']})")
    interpreter_cases = report["interpreter"]["cases"]
    print(f"native interpreter: {sum(1 for case in interpreter_cases.values() if case['passed'])}/"
          f"{len(interpreter_cases)} cases, exe {report['interpreter']['build']['exe']['sha256'][:16]}...")
    positive = report["cases"]["positive"]
    negative = report["cases"]["negative"]
    print(f"cases: {sum(1 for case in positive.values() if case['passed'])}/{len(positive)} positive, "
          f"{sum(1 for case in negative.values() if case['passed'])}/{len(negative)} negative")
    abi = report["abi"]
    print(f"abi cases: {sum(1 for case in abi.values() if case['passed'])}/{len(abi)} "
          f"({', '.join(sorted(abi))})")
    if report_path is not None:
        print(f"report: {report_path}")


def prepare_work_directory(work: Path, clean: bool) -> None:
    if work.exists():
        if not work.is_dir():
            raise SelfhostError(f"work path is not a directory: {work}")
        if any(work.iterdir()):
            if clean:
                if work == ROOT or work in ROOT.parents or work == Path(work.anchor):
                    raise SelfhostError(f"refusing to clean {work}")
                shutil.rmtree(work)
            else:
                raise SelfhostError(f"work directory is not empty: {work} (pass --clean to replace it)")
    work.mkdir(parents=True, exist_ok=True)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Build the X compiler with itself through the native backend and run H1 checks.")
    parser.add_argument("--work", type=Path,
                        help="directory for fresh sources, builds and report.json (default: temporary)")
    parser.add_argument("--clean", action="store_true",
                        help="replace an existing non-empty work directory before running")
    arguments = parser.parse_args(argv)
    temporary: tempfile.TemporaryDirectory[str] | None = None
    if arguments.work is None:
        temporary = tempfile.TemporaryDirectory(prefix="x-selfhost-")
        work = Path(temporary.name)
    else:
        work = arguments.work.resolve()
        try:
            prepare_work_directory(work, arguments.clean)
        except SelfhostError as error:
            print(f"selfhost error: {error}", file=sys.stderr)
            return 1
    try:
        try:
            report = run_selfhost(work)
        except SelfhostError as error:
            print(f"selfhost error: {error}", file=sys.stderr)
            return 1
        report_path = work / "report.json"
        report_path.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8", newline="")
        if temporary is not None:
            temporary.cleanup()
            print_summary(report, None)
        else:
            print_summary(report, report_path)
        return 0 if report["passed"] else 1
    finally:
        if temporary is not None:
            temporary.cleanup()


if __name__ == "__main__":
    raise SystemExit(main())
