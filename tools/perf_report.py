"""Measure the native X backend against equivalent C programs.

The harness builds each X benchmark through the Python S0 seed and, when a
native compiler is supplied, through that compiler as well. It compiles the C
reference with the same clang and optimization level, checks outputs before
timing, interleaves warm runs, and records raw samples, peak working sets and
compiler instructions next to a JSON report.
"""

from __future__ import annotations

import argparse
import ctypes
import hashlib
import json
import os
import platform
import random
import shutil
import statistics
import subprocess
import sys
import tempfile
import time
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_CLANG = Path(r"C:\Program Files\LLVM\bin\clang.exe")
BOOTSTRAP_PAIRS = 5000
BOOTSTRAP_SEED = 20270101

WORKLOADS = [
    {
        "name": "hello",
        "args": [],
        "expected_stdout": "42\n",
        "description": "process startup and printing 19 + 23",
    },
    {
        "name": "int_accum",
        "args": ["200000000"],
        "expected_stdout": "20000000100000000\n",
        "description": "checked i64 accumulation over a runtime argc/argv input",
    },
    {
        "name": "byte_scan",
        "args": ["200000"],
        "expected_stdout": "8000000\n",
        "description": "checked indexed scan over a 256-entry byte table",
    },
    {
        "name": "parser_tokens",
        "args": ["100000"],
        "expected_stdout": "129965767\n",
        "description": "recursive-descent expression parser over a mutated 23-token array",
    },
    {
        "name": "dot_i64",
        "args": ["30000"],
        "expected_stdout": "2214390000\n",
        "description": "checked contiguous i64 dot product over 1024-entry arrays",
    },
]


class BenchError(Exception):
    pass


def sha256_file(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def find_clang() -> Path:
    configured = os.environ.get("X_CLANG")
    candidates = [Path(configured)] if configured else []
    on_path = shutil.which("clang")
    if on_path:
        candidates.append(Path(on_path))
    candidates.append(DEFAULT_CLANG)
    for candidate in candidates:
        if candidate.is_file():
            return candidate
    raise BenchError("clang was not found; install LLVM or set X_CLANG")


class MemoryCounters(ctypes.Structure):
    _fields_ = [
        ("cb", ctypes.c_ulong),
        ("PageFaultCount", ctypes.c_ulong),
        ("PeakWorkingSetSize", ctypes.c_size_t),
        ("WorkingSetSize", ctypes.c_size_t),
        ("QuotaPeakPagedPoolUsage", ctypes.c_size_t),
        ("QuotaPagedPoolUsage", ctypes.c_size_t),
        ("QuotaPeakNonPagedPoolUsage", ctypes.c_size_t),
        ("QuotaNonPagedPoolUsage", ctypes.c_size_t),
        ("PagefileUsage", ctypes.c_size_t),
        ("PeakPagefileUsage", ctypes.c_size_t),
    ]


if os.name == "nt":
    _psapi = ctypes.WinDLL("psapi")
    _psapi.GetProcessMemoryInfo.argtypes = [
        ctypes.c_void_p,
        ctypes.POINTER(MemoryCounters),
        ctypes.c_ulong,
    ]
    _psapi.GetProcessMemoryInfo.restype = ctypes.c_int
else:
    _psapi = None


def peak_working_set(process: subprocess.Popen[str]) -> int | None:
    if _psapi is None:
        return None
    handle = getattr(process, "_handle", None)
    if handle is None:
        return None
    counters = MemoryCounters()
    counters.cb = ctypes.sizeof(MemoryCounters)
    ok = _psapi.GetProcessMemoryInfo(ctypes.c_void_p(int(handle)), ctypes.byref(counters), counters.cb)
    if not ok:
        return None
    return int(counters.PeakWorkingSetSize)


def run_logged(command: list[str], cwd: Path, expected_stdout: str | None = None) -> dict[str, object]:
    started = time.perf_counter()
    try:
        process = subprocess.Popen(
            command,
            cwd=cwd,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
    except OSError as error:
        raise BenchError(f"cannot start {' '.join(command)}: {error}") from error
    stdout, stderr = process.communicate()
    elapsed = time.perf_counter() - started
    peak = peak_working_set(process)
    return {
        "command": command,
        "cwd": str(cwd),
        "elapsed_seconds": elapsed,
        "returncode": process.returncode,
        "stdout": stdout,
        "stderr": stderr,
        "peak_working_set_bytes": peak,
        "expected_stdout": expected_stdout,
    }


def require_output(result: dict[str, object], label: str, expected_stdout: str = "") -> None:
    if result["returncode"] != 0:
        raise BenchError(
            f"{label} exited {result['returncode']}: stdout={result['stdout']!r} stderr={result['stderr']!r}"
        )
    if result["stdout"] != expected_stdout:
        raise BenchError(f"{label} stdout {result['stdout']!r} != expected {expected_stdout!r}")
    if result["stderr"] != "":
        raise BenchError(f"{label} wrote stderr {result['stderr']!r}")


def median(values: list[float]) -> float:
    return statistics.median(values)


def ratio_bootstrap(x: list[float], y: list[float], seed: int = BOOTSTRAP_SEED,
                    resamples: int = BOOTSTRAP_PAIRS) -> dict[str, float]:
    rng = random.Random(seed)
    ratios: list[float] = []
    for _ in range(resamples):
        sample_x = [x[rng.randrange(len(x))] for _ in x]
        sample_y = [y[rng.randrange(len(y))] for _ in y]
        base = median(sample_y)
        if base == 0:
            continue
        ratios.append(median(sample_x) / base)
    ratios.sort()

    def percentile(values: list[float], fraction: float) -> float:
        position = fraction * (len(values) - 1)
        lower = int(position)
        upper = min(lower + 1, len(values) - 1)
        weight = position - lower
        return values[lower] * (1 - weight) + values[upper] * weight

    return {
        "low": percentile(ratios, 0.025),
        "high": percentile(ratios, 0.975),
        "resamples": len(ratios),
    }


def summarize_seconds(samples: list[float]) -> dict[str, object]:
    return {
        "samples": [round(value, 6) for value in samples],
        "median_seconds": median(samples),
        "min_seconds": min(samples),
        "max_seconds": max(samples),
    }


def max_peak(samples: list[int | None]) -> int | None:
    values = [value for value in samples if value is not None]
    return max(values) if values else None


def relative_or_absolute(path: Path) -> str:
    resolved = path.resolve()
    try:
        return resolved.relative_to(ROOT).as_posix()
    except ValueError:
        return str(resolved)


def compiler_version(clang: Path) -> str:
    result = run_logged([str(clang), "--version"], ROOT)
    lines = str(result["stdout"]).splitlines()
    if result["returncode"] != 0 or not lines:
        raise BenchError("cannot read clang version")
    return lines[0]


def cpu_name() -> str:
    if os.name == "nt":
        try:
            import winreg

            key = winreg.OpenKey(
                winreg.HKEY_LOCAL_MACHINE, r"HARDWARE\DESCRIPTION\System\CentralProcessor\0"
            )
            value, _ = winreg.QueryValueEx(key, "ProcessorNameString")
            winreg.CloseKey(key)
            return str(value).strip()
        except OSError:
            pass
    return platform.processor() or platform.machine()


def configure_affinity() -> dict[str, object]:
    info: dict[str, object] = {"mask": None, "requested": None, "note": "not configured"}
    try:
        import psutil  # type: ignore
    except ImportError:
        info["note"] = "psutil is not installed; process affinity was left unchanged"
        return info
    try:
        process = psutil.Process()
        info["requested"] = [0]
        process.cpu_affinity([0])
        info["mask"] = process.cpu_affinity()
        info["note"] = "harness and children pinned to one logical CPU with psutil"
    except Exception as error:  # noqa: BLE001 - affinity is best-effort
        info["note"] = f"affinity unchanged: {error}"
    return info


def clang_command(clang: Path, toolchain: dict[str, object], source: Path, output: Path) -> list[str]:
    return [str(clang), "-O2", str(source), "-o", str(output)]


def compile_phase(command: list[str], cwd: Path, label: str) -> dict[str, object]:
    result = run_logged(command, cwd)
    require_output(result, label)
    return result


def measure_workload(name: str, executable: Path, args: list[str], expected_stdout: str) -> dict[str, object]:
    result = run_logged([str(executable), *args], ROOT, expected_stdout=expected_stdout)
    require_output(result, f"{name} {executable.name}", expected_stdout=expected_stdout)
    return result


def build_and_measure(work: Path, report_path: Path, asm_dir: Path, clang: Path,
                      toolchain: dict[str, object], native_compiler: Path | None,
                      pairs: int, warmup: int, compile_repeats: int,
                      selected: list[str]) -> dict[str, object]:
    started_clock = time.perf_counter()
    started_utc = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
    affinity = configure_affinity()
    work.mkdir(parents=True, exist_ok=True)
    asm_dir.mkdir(parents=True, exist_ok=True)
    runtime_source = ROOT / str(toolchain["runtime"]["source"])
    runtime_obj = work / "runtime" / "xrt.obj"
    runtime_obj.parent.mkdir(parents=True, exist_ok=True)

    runtime_compile = compile_phase(
        [str(clang), *[str(flag) for flag in toolchain["runtime"]["compile_flags"]], "-O2",
         relative_or_absolute(runtime_source), "-o", relative_or_absolute(runtime_obj)],
        ROOT,
        "runtime compile",
    )

    compile_report: dict[str, object] = {}
    runtime_report: dict[str, object] = {}
    artifacts: dict[str, object] = {}

    for workload in WORKLOADS:
        name = str(workload["name"])
        if selected and name not in selected:
            continue
        args = [str(item) for item in workload["args"]]
        expected_stdout = str(workload["expected_stdout"])
        source_x = ROOT / "benchmarks" / "perf" / f"{name}.x"
        source_c = ROOT / "benchmarks" / "perf" / f"{name}.c"
        source_x_rel = source_x.relative_to(ROOT).as_posix()
        source_c_rel = source_c.relative_to(ROOT).as_posix()

        build_root = work / "build" / name
        x_cold_dir = build_root / "x-cold"
        x_warm_dir = build_root / "x-warm"
        c_dir = build_root / "c"
        for directory in (x_cold_dir, x_warm_dir, c_dir):
            directory.mkdir(parents=True, exist_ok=True)

        x_exe = x_cold_dir / f"{name}.exe"
        x_ll = x_cold_dir / f"{name}.ll"
        x_obj = x_cold_dir / f"{name}.obj"
        x_warm_exe = x_warm_dir / f"{name}.exe"
        x_warm_ll = x_warm_dir / f"{name}.ll"
        x_warm_obj = x_warm_dir / f"{name}.obj"
        c_exe = c_dir / f"{name}.exe"
        x_asm = asm_dir / f"{name}-x.s"
        c_asm = asm_dir / f"{name}-c.s"

        phases: dict[str, list[dict[str, object]]] = {
            "x_cold": [],
            "x_warm": [],
            "c": [],
        }
        round_reports: list[dict[str, object]] = []
        for round_index in range(compile_repeats):
            record: dict[str, object] = {"round": round_index}
            order = ["x_cold", "c"] if round_index % 2 == 0 else ["c", "x_cold"]
            if native_compiler is not None:
                order.append("x_warm")
            for kind in order:
                if kind == "x_cold":
                    emit = compile_phase(
                        [sys.executable, "-X", "utf8", "-B", "-m", "bootstrap.s0",
                         "compiler/emit.x", source_x_rel, str(x_ll)],
                        ROOT,
                        f"{name} S0 emit",
                    )
                    ir_compile = compile_phase(
                        [str(clang), "-O2", "-c", str(x_ll), "-o", str(x_obj)],
                        ROOT,
                        f"{name} IR compile",
                    )
                    link = compile_phase(
                        [str(clang), "-O2", "-o", str(x_exe), str(x_obj), str(runtime_obj)],
                        ROOT,
                        f"{name} link",
                    )
                    phase = {
                        "emit": emit,
                        "ir_compile": ir_compile,
                        "link": link,
                        "total_seconds": emit["elapsed_seconds"] + ir_compile["elapsed_seconds"] + link["elapsed_seconds"],
                        "peak_working_set_bytes": max_peak([
                            emit["peak_working_set_bytes"], ir_compile["peak_working_set_bytes"],
                            link["peak_working_set_bytes"],
                        ]),
                    }
                    phases["x_cold"].append(phase)
                    record["x_cold_seconds"] = phase["total_seconds"]
                    record["x_cold_emit_seconds"] = emit["elapsed_seconds"]
                elif kind == "x_warm":
                    assert native_compiler is not None
                    emit = compile_phase(
                        [str(native_compiler), source_x_rel, str(x_warm_ll)],
                        ROOT,
                        f"{name} native emit",
                    )
                    ir_compile = compile_phase(
                        [str(clang), "-O2", "-c", str(x_warm_ll), "-o", str(x_warm_obj)],
                        ROOT,
                        f"{name} warm IR compile",
                    )
                    link = compile_phase(
                        [str(clang), "-O2", "-o", str(x_warm_exe), str(x_warm_obj), str(runtime_obj)],
                        ROOT,
                        f"{name} warm link",
                    )
                    phase = {
                        "emit": emit,
                        "ir_compile": ir_compile,
                        "link": link,
                        "total_seconds": emit["elapsed_seconds"] + ir_compile["elapsed_seconds"] + link["elapsed_seconds"],
                        "peak_working_set_bytes": max_peak([
                            emit["peak_working_set_bytes"], ir_compile["peak_working_set_bytes"],
                            link["peak_working_set_bytes"],
                        ]),
                    }
                    phases["x_warm"].append(phase)
                    record["x_warm_seconds"] = phase["total_seconds"]
                    record["x_warm_emit_seconds"] = emit["elapsed_seconds"]
                else:
                    compiled = compile_phase(
                        clang_command(clang, toolchain, Path(source_c_rel), c_exe),
                        ROOT,
                        f"{name} C compile",
                    )
                    phase = {
                        "compile": compiled,
                        "total_seconds": compiled["elapsed_seconds"],
                        "peak_working_set_bytes": compiled["peak_working_set_bytes"],
                    }
                    phases["c"].append(phase)
                    record["c_seconds"] = phase["total_seconds"]
            round_reports.append(record)

        if native_compiler is not None:
            # Both emitters must produce the same IR for the same source path.
            if sha256_file(x_ll) != sha256_file(x_warm_ll):
                raise BenchError(f"{name}: S0 and native compiler IR differ")
        compile_phase(
            [str(clang), "-O2", "-S", str(x_ll), "-o", str(x_asm)],
            ROOT,
            f"{name} X assembly",
        )
        compile_phase(
            [str(clang), "-O2", "-S", source_c_rel, "-o", str(c_asm)],
            ROOT,
            f"{name} C assembly",
        )

        def compile_summary(kind: str) -> dict[str, object]:
            records = phases[kind]
            totals = [float(item["total_seconds"]) for item in records]
            entry: dict[str, object] = {
                "samples": [round(value, 6) for value in totals],
                "median_seconds": median(totals),
                "min_seconds": min(totals),
                "max_seconds": max(totals),
                "peak_working_set_bytes": max_peak([item["peak_working_set_bytes"] for item in records]),
            }
            for phase_name in ("emit", "ir_compile", "link", "compile"):
                values = [item[phase_name] for item in records if phase_name in item]
                if values:
                    entry[f"{phase_name}_median_seconds"] = median(
                        [float(item["elapsed_seconds"]) for item in values]
                    )
            return entry

        x_compile = compile_summary("x_cold")
        x_warm_compile = compile_summary("x_warm") if native_compiler is not None else None
        c_compile = compile_summary("c")
        compile_entry: dict[str, object] = {
            "x_cold": x_compile,
            "x_warm": x_warm_compile,
            "c": c_compile,
            "x_cold_over_c": {
                "median_ratio": x_compile["median_seconds"] / c_compile["median_seconds"],
                "ci95": ratio_bootstrap(
                    [float(item["total_seconds"]) for item in phases["x_cold"]],
                    [float(item["total_seconds"]) for item in phases["c"]],
                ),
            },
            "rounds": round_reports,
        }
        if x_warm_compile is not None:
            compile_entry["x_warm_over_c"] = {
                "median_ratio": x_warm_compile["median_seconds"] / c_compile["median_seconds"],
                "ci95": ratio_bootstrap(
                    [float(item["total_seconds"]) for item in phases["x_warm"]],
                    [float(item["total_seconds"]) for item in phases["c"]],
                ),
            }
        compile_report[name] = compile_entry

        # Cold startup is the first invocation of the built executable in this
        # harness, before any warmup or timed run. File cache is not purged.
        cold_x: dict[str, object] | None = None
        cold_c: dict[str, object] | None = None
        if name == "hello":
            cold_x = measure_workload(name, x_exe, args, expected_stdout)
            cold_c = measure_workload(name, c_exe, args, expected_stdout)

        for _ in range(warmup):
            measure_workload(name, x_exe, args, expected_stdout)
            measure_workload(name, c_exe, args, expected_stdout)
            if native_compiler is not None:
                measure_workload(name, x_warm_exe, args, expected_stdout)

        x_samples: list[float] = []
        c_samples: list[float] = []
        x_peaks: list[int | None] = []
        c_peaks: list[int | None] = []
        for pair_index in range(pairs):
            order = ["x", "c"] if pair_index % 2 == 0 else ["c", "x"]
            for kind in order:
                executable = x_exe if kind == "x" else c_exe
                result = measure_workload(name, executable, args, expected_stdout)
                if kind == "x":
                    x_samples.append(float(result["elapsed_seconds"]))
                    x_peaks.append(result["peak_working_set_bytes"])
                else:
                    c_samples.append(float(result["elapsed_seconds"]))
                    c_peaks.append(result["peak_working_set_bytes"])

        x_summary = summarize_seconds(x_samples)
        c_summary = summarize_seconds(c_samples)
        x_summary["peak_working_set_bytes"] = max_peak(x_peaks)
        c_summary["peak_working_set_bytes"] = max_peak(c_peaks)
        runtime_report[name] = {
            "description": workload["description"],
            "args": args,
            "expected_stdout": expected_stdout,
            "pairs": pairs,
            "warmup": warmup,
            "x": x_summary,
            "c": c_summary,
            "x_over_c": {
                "median_ratio": x_summary["median_seconds"] / c_summary["median_seconds"],
                "ci95": ratio_bootstrap(x_samples, c_samples),
            },
            "cold_startup": {"x": cold_x, "c": cold_c} if name == "hello" else None,
        }
        artifacts[name] = {
            "x_exe": {"path": relative_or_absolute(x_exe), "bytes": x_exe.stat().st_size, "sha256": sha256_file(x_exe)},
            "c_exe": {"path": relative_or_absolute(c_exe), "bytes": c_exe.stat().st_size, "sha256": sha256_file(c_exe)},
            "x_ir": {"path": relative_or_absolute(x_ll), "bytes": x_ll.stat().st_size, "sha256": sha256_file(x_ll)},
            "x_asm": {"path": relative_or_absolute(x_asm), "bytes": x_asm.stat().st_size, "sha256": sha256_file(x_asm)},
            "c_asm": {"path": relative_or_absolute(c_asm), "bytes": c_asm.stat().st_size, "sha256": sha256_file(c_asm)},
        }

    if "hello" in runtime_report:
        startup_x = float(runtime_report["hello"]["x"]["median_seconds"])
        startup_c = float(runtime_report["hello"]["c"]["median_seconds"])
        for name, entry in runtime_report.items():
            if name == "hello":
                continue
            x_median = float(entry["x"]["median_seconds"])
            c_median = float(entry["c"]["median_seconds"])
            net_x = x_median - startup_x
            net_c = c_median - startup_c
            entry["net_of_startup"] = {
                "note": "approximate: workload median minus hello median; startup is reported separately",
                "x_seconds": net_x,
                "c_seconds": net_c,
                "x_over_c": net_x / net_c if net_c > 0 else None,
            }

    elapsed = time.perf_counter() - started_clock
    report: dict[str, object] = {
        "schema": 1,
        "tool": "tools/perf_report.py",
        "started_utc": started_utc,
        "elapsed_seconds": round(elapsed, 3),
        "platform": {
            "system": platform.system(),
            "release": platform.release(),
            "version": platform.version(),
            "machine": platform.machine(),
            "processor": platform.processor(),
            "cpu_name": cpu_name(),
            "logical_cpus": os.cpu_count(),
        },
        "affinity": affinity,
        "versions": {
            "clang": compiler_version(clang),
            "python": platform.python_version(),
            "native_compiler": (
                {"path": relative_or_absolute(native_compiler), "sha256": sha256_file(native_compiler)}
                if native_compiler is not None else None
            ),
        },
        "toolchain": toolchain,
        "settings": {
            "optimization": "-O2",
            "pairs": pairs,
            "warmup": warmup,
            "compile_repeats": compile_repeats,
            "bootstrap_resamples": BOOTSTRAP_PAIRS,
            "bootstrap_seed": BOOTSTRAP_SEED,
            "native_compiler_used": native_compiler is not None,
            "selected": selected,
        },
        "runtime_compile": {
            "command": runtime_compile["command"],
            "elapsed_seconds": runtime_compile["elapsed_seconds"],
            "peak_working_set_bytes": runtime_compile["peak_working_set_bytes"],
        },
        "compile": compile_report,
        "startup": {
            "cold": (
                {"x": runtime_report["hello"]["cold_startup"]["x"],
                 "c": runtime_report["hello"]["cold_startup"]["c"]}
                if "hello" in runtime_report else None
            ),
            "warm_median": (
                {"x": runtime_report["hello"]["x"]["median_seconds"],
                 "c": runtime_report["hello"]["c"]["median_seconds"]}
                if "hello" in runtime_report else None
            ),
            "note": "cold is the first process invocation after the build in this harness; OS file cache was not purged",
        },
        "workloads": runtime_report,
        "artifacts": artifacts,
        "work_dir": relative_or_absolute(work),
        "passed": True,
    }
    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    return report


def print_summary(report: dict[str, object], report_path: Path) -> None:
    print(f"report: {report_path} ({report['elapsed_seconds']}s)")
    print("compile medians (s, peak working set MB):")
    for name, entry in report["compile"].items():
        cold = entry["x_cold"]
        c = entry["c"]
        warm = entry["x_warm"]
        line = f"  {name}: X cold {cold['median_seconds']:.4f}s ({cold['peak_working_set_bytes'] / 1e6:.1f}MB), C {c['median_seconds']:.4f}s ({c['peak_working_set_bytes'] / 1e6:.1f}MB)"
        if warm is not None:
            line += f", X warm {warm['median_seconds']:.4f}s ({warm['peak_working_set_bytes'] / 1e6:.1f}MB)"
        print(line)
    print("runtime medians (s, ratio X/C, 95% CI, peak working set MB):")
    for name, entry in report["workloads"].items():
        x = entry["x"]
        c = entry["c"]
        ratio = entry["x_over_c"]
        print(
            f"  {name}: X {x['median_seconds']:.5f}s, C {c['median_seconds']:.5f}s, "
            f"ratio {ratio['median_ratio']:.3f} [{ratio['ci95']['low']:.3f}, {ratio['ci95']['high']:.3f}], "
            f"peak X {x['peak_working_set_bytes'] / 1e6 if x['peak_working_set_bytes'] else 0:.1f}MB / "
            f"C {c['peak_working_set_bytes'] / 1e6 if c['peak_working_set_bytes'] else 0:.1f}MB"
        )


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--work", type=Path, default=None,
                        help="directory for builds and raw artifacts (default: temporary directory)")
    parser.add_argument("--report", type=Path, default=ROOT / "benchmarks" / "results" / "perf-report.json",
                        help="path of the JSON report")
    parser.add_argument("--asm-dir", type=Path, default=ROOT / "benchmarks" / "results" / "asm",
                        help="directory for generated X and C assembly")
    parser.add_argument("--native-compiler", type=Path, default=None,
                        help="native emit.x compiler executable for warm compile measurements")
    parser.add_argument("--pairs", type=int, default=30, help="interleaved timed pairs per workload")
    parser.add_argument("--warmup", type=int, default=2, help="warmup pairs before timing")
    parser.add_argument("--compile-repeats", type=int, default=5,
                        help="interleaved compile measurement rounds per workload")
    parser.add_argument("--only", default="", help="comma-separated workload names")
    args = parser.parse_args(argv)
    if args.pairs < 1 or args.warmup < 0 or args.compile_repeats < 1:
        parser.error("pairs and compile-repeats must be positive; warmup must be non-negative")
    toolchain = json.loads((ROOT / "native" / "toolchain.json").read_text(encoding="utf-8"))
    clang = find_clang()
    native_compiler = args.native_compiler.resolve() if args.native_compiler else None
    if native_compiler is not None and not native_compiler.is_file():
        parser.error(f"native compiler not found: {native_compiler}")
    selected = [item.strip() for item in args.only.split(",") if item.strip()]
    unknown = [item for item in selected if item not in {str(w["name"]) for w in WORKLOADS}]
    if unknown:
        parser.error(f"unknown workload(s): {', '.join(unknown)}")
    temporary = None
    work = args.work
    if work is None:
        temporary = tempfile.TemporaryDirectory(prefix="x-perf-report-")
        work = Path(temporary.name)
    try:
        report = build_and_measure(
            work.resolve(), args.report.resolve(), args.asm_dir.resolve(), clang, toolchain,
            native_compiler, args.pairs, args.warmup, args.compile_repeats, selected,
        )
        print_summary(report, args.report.resolve())
        return 0
    except BenchError as error:
        print(f"perf report failed: {error}", file=sys.stderr)
        return 1
    finally:
        if temporary is not None:
            temporary.cleanup()


if __name__ == "__main__":
    raise SystemExit(main())
