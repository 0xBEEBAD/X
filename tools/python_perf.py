"""Measure the partial M4 Python runtime against an independent CPython 3.12 oracle.

The harness builds ``python/run.x`` through the native X backend, runs original
Python scripts through the native X executable and the CPython oracle, checks
outputs before timing, interleaves warm runs, and records raw samples, peak
working sets and bootstrap confidence intervals in a JSON report. It measures
process startup, a loop-only workload and a per-iteration user-call workload;
the difference between the last two is an approximate Python call overhead.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import platform
import subprocess
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from perf_report import (  # noqa: E402
    BOOTSTRAP_PAIRS,
    BOOTSTRAP_SEED,
    BenchError,
    compiler_version,
    configure_affinity,
    cpu_name,
    find_clang,
    max_peak,
    ratio_bootstrap,
    require_output,
    run_logged,
    summarize_seconds,
)

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_ORACLE = ROOT / ".recon" / "python312" / "python.exe"
DEFAULT_WORK = ROOT / ".audit" / "python-perf"
DEFAULT_REPORT = ROOT / "benchmarks" / "results" / "python-report.json"
ITERATIONS = 100000

WORKLOADS = [
    {
        "name": "startup",
        "script": "benchmarks/python/startup.py",
        "expected_stdout": "",
        "description": "start an interpreter, parse and execute a minimal script",
    },
    {
        "name": "loop",
        "script": "benchmarks/python/loop.py",
        "expected_stdout": "15000149995\n",
        "description": "for/range loop with arithmetic inside one user function",
    },
    {
        "name": "calls",
        "script": "benchmarks/python/calls.py",
        "expected_stdout": "15000149995\n",
        "description": "same arithmetic with one user-defined function call per iteration",
    },
]


def sha256_file(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def relative_or_absolute(path: Path) -> str:
    resolved = path.resolve()
    try:
        return resolved.relative_to(ROOT).as_posix()
    except ValueError:
        return str(resolved)


def file_record(path: Path) -> dict[str, object]:
    return {
        "path": relative_or_absolute(path),
        "bytes": path.stat().st_size,
        "sha256": sha256_file(path),
    }


def oracle_version(oracle: Path) -> str:
    result = run_logged([str(oracle), "--version"], ROOT)
    lines = str(result["stdout"]).strip().splitlines()
    if result["returncode"] != 0 or not lines:
        raise BenchError(f"cannot read CPython version from {oracle}")
    return lines[0].strip()


def build_native_runtime(work: Path) -> dict[str, object]:
    exe = work / "py.exe"
    if exe.exists():
        exe.unlink()
    command = [sys.executable, "-X", "utf8", "-B", "tools/build_native.py", "python/run.x", str(exe)]
    started = time.perf_counter()
    completed = subprocess.run(
        command, cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace"
    )
    elapsed = time.perf_counter() - started
    log_path = work / "build.log"
    log_path.write_text(
        f"$ {' '.join(command)}\n\n--- stdout ---\n{completed.stdout}\n--- stderr ---\n{completed.stderr}\n",
        encoding="utf-8",
        newline="\n",
    )
    if completed.returncode != 0 or not exe.is_file():
        raise BenchError(
            f"building python/run.x failed with {completed.returncode}; see {log_path}: "
            f"stdout={completed.stdout[-1000:]!r} stderr={completed.stderr[-1000:]!r}"
        )
    return {
        "command": command,
        "elapsed_seconds": elapsed,
        "returncode": completed.returncode,
        "log": relative_or_absolute(log_path),
        "exe": file_record(exe),
    }


def paired_measurement(name: str, native_exe: Path, oracle: Path, script: Path,
                       expected_stdout: str, pairs: int, warmups: int) -> dict[str, object]:
    oracle_command = [str(oracle), str(script)]
    x_command = [str(native_exe), str(script)]
    oracle_check = run_logged(oracle_command, ROOT, expected_stdout=expected_stdout)
    require_output(oracle_check, f"{name} oracle", expected_stdout=expected_stdout)
    for warmup in range(warmups):
        for side, command in (("x", x_command), ("c", oracle_command)):
            result = run_logged(command, ROOT, expected_stdout=expected_stdout)
            require_output(result, f"{name} warmup {warmup + 1} {side}", expected_stdout=expected_stdout)

    rounds: list[dict[str, object]] = []
    x_samples: list[float] = []
    c_samples: list[float] = []
    x_peaks: list[int | None] = []
    c_peaks: list[int | None] = []
    for index in range(pairs):
        order = ("x", "c") if index % 2 == 0 else ("c", "x")
        record: dict[str, object] = {"pair": index + 1, "order": list(order)}
        for side in order:
            command = x_command if side == "x" else oracle_command
            result = run_logged(command, ROOT, expected_stdout=expected_stdout)
            require_output(result, f"{name} pair {index + 1} {side}", expected_stdout=expected_stdout)
            record[f"{side}_seconds"] = result["elapsed_seconds"]
            record[f"{side}_peak_working_set_bytes"] = result["peak_working_set_bytes"]
            if side == "x":
                x_samples.append(float(result["elapsed_seconds"]))
                x_peaks.append(result["peak_working_set_bytes"])  # type: ignore[arg-type]
            else:
                c_samples.append(float(result["elapsed_seconds"]))
                c_peaks.append(result["peak_working_set_bytes"])  # type: ignore[arg-type]
        rounds.append(record)

    x_summary = summarize_seconds(x_samples)
    c_summary = summarize_seconds(c_samples)
    x_summary["peak_working_set_bytes"] = max_peak(x_peaks)
    c_summary["peak_working_set_bytes"] = max_peak(c_peaks)
    x_median = float(x_summary["median_seconds"])
    c_median = float(c_summary["median_seconds"])
    return {
        "x": x_summary,
        "c": c_summary,
        "x_over_c": {
            "median_ratio": x_median / c_median,
            "ci95": ratio_bootstrap(x_samples, c_samples),
        },
        "rounds": rounds,
        "oracle_check": {
            "returncode": oracle_check["returncode"],
            "stdout": oracle_check["stdout"],
            "stderr": oracle_check["stderr"],
        },
    }


def print_summary(report: dict[str, object], report_path: Path) -> None:
    build = report["build"]
    exe = build["exe"]
    print(f"report: {report_path} ({float(report['elapsed_seconds']):.3f}s)")
    print(f"native py.exe: {exe['bytes']} bytes, sha256 {str(exe['sha256'])[:16]}, build {float(build['elapsed_seconds']):.2f}s")
    print("runtime medians (s, ratio X/CPython, 95% CI, peak working set MB):")
    for name, entry in report["workloads"].items():
        x = entry["x"]
        c = entry["c"]
        ratio = entry["x_over_c"]
        print(
            f"  {name}: X {x['median_seconds']:.4f}s, CPython {c['median_seconds']:.4f}s, "
            f"ratio {ratio['median_ratio']:.3f} [{ratio['ci95']['low']:.3f}, {ratio['ci95']['high']:.3f}], "
            f"peak X {(x['peak_working_set_bytes'] or 0) / 1e6:.1f}MB / "
            f"CPython {(c['peak_working_set_bytes'] or 0) / 1e6:.1f}MB"
        )
    derived = report["derived"]
    delta = derived["calls_over_loop_seconds"]
    print(
        f"approximate per-call overhead over {ITERATIONS} calls: "
        f"X {delta['x_seconds'] / ITERATIONS * 1e6:.2f}us, "
        f"CPython {delta['c_seconds'] / ITERATIONS * 1e6:.2f}us"
    )


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--work", type=Path, default=DEFAULT_WORK)
    parser.add_argument("--report", type=Path, default=DEFAULT_REPORT)
    parser.add_argument("--oracle", type=Path, default=DEFAULT_ORACLE)
    parser.add_argument("--pairs", type=int, default=7, help="interleaved pairs for loop and calls")
    parser.add_argument("--startup-pairs", type=int, default=15, help="interleaved pairs for startup")
    parser.add_argument("--warmups", type=int, default=1)
    args = parser.parse_args(argv)

    if args.pairs < 1 or args.startup_pairs < 1 or args.warmups < 0:
        raise BenchError("pair counts must be positive and warmups nonnegative")
    oracle = args.oracle if args.oracle.is_absolute() else (ROOT / args.oracle)
    if not oracle.is_file():
        raise BenchError(f"CPython oracle not found: {oracle}; pass --oracle")
    work = args.work if args.work.is_absolute() else (ROOT / args.work)
    report_path = args.report if args.report.is_absolute() else (ROOT / args.report)
    work.mkdir(parents=True, exist_ok=True)
    report_path.parent.mkdir(parents=True, exist_ok=True)

    started_clock = time.perf_counter()
    started_utc = datetime.now(timezone.utc).isoformat()
    affinity = configure_affinity()
    build = build_native_runtime(work)
    clang = find_clang()
    clang_info: dict[str, object] | None = None
    if clang is not None:
        clang_info = {"path": str(clang), "version": compiler_version(clang)}

    workloads: dict[str, object] = {}
    for workload in WORKLOADS:
        name = str(workload["name"])
        script = ROOT / str(workload["script"])
        if not script.is_file():
            raise BenchError(f"workload script missing: {script}")
        pairs = args.startup_pairs if name == "startup" else args.pairs
        measured = paired_measurement(
            name, work / "py.exe", oracle, script, str(workload["expected_stdout"]),
            pairs, args.warmups,
        )
        measured.update(
            {
                "description": workload["description"],
                "script": file_record(script),
                "expected_stdout": workload["expected_stdout"],
                "pairs": pairs,
            }
        )
        workloads[name] = measured

    startup = workloads["startup"]
    start_x = float(startup["x"]["median_seconds"])
    start_c = float(startup["c"]["median_seconds"])
    for name in ("loop", "calls"):
        entry = workloads[name]
        x_median = float(entry["x"]["median_seconds"])
        c_median = float(entry["c"]["median_seconds"])
        net_x = max(0.0, x_median - start_x)
        net_c = max(0.0, c_median - start_c)
        entry["net_of_startup"] = {
            "x_seconds": net_x,
            "c_seconds": net_c,
            "x_over_c": net_x / net_c if net_c > 0 else None,
        }
    loop = workloads["loop"]
    calls = workloads["calls"]
    delta_x = max(0.0, float(calls["x"]["median_seconds"]) - float(loop["x"]["median_seconds"]))
    delta_c = max(0.0, float(calls["c"]["median_seconds"]) - float(loop["c"]["median_seconds"]))
    report = {
        "schema": 1,
        "harness": "tools/python_perf.py",
        "started_utc": started_utc,
        "elapsed_seconds": time.perf_counter() - started_clock,
        "passed": True,
        "host": {
            "os": platform.platform(),
            "machine": platform.machine(),
            "cpu": cpu_name(),
            "logical_cpus": os.cpu_count(),
            "affinity": affinity,
        },
        "versions": {
            "python_host": platform.python_version(),
            "cpython_oracle": {
                "path": relative_or_absolute(oracle),
                "version": oracle_version(oracle),
                "exe": file_record(oracle),
            },
            "x_toolchain": {
                "native_exe": build["exe"],
                "sources": [file_record(ROOT / "python" / "run.x"), file_record(ROOT / "python" / "bigint.x")],
                "clang": clang_info,
            },
        },
        "build": build,
        "settings": {
            "pairs": args.pairs,
            "startup_pairs": args.startup_pairs,
            "warmups": args.warmups,
            "bootstrap_resamples": BOOTSTRAP_PAIRS,
            "bootstrap_seed": BOOTSTRAP_SEED,
            "iterations": ITERATIONS,
            "order": "ABBA alternating: even pairs run X then CPython, odd pairs CPython then X",
            "timing": "wall time of one fresh process including interpreter startup; peak working set via GetProcessMemoryInfo",
        },
        "workloads": workloads,
        "derived": {
            "calls_over_loop_seconds": {
                "x_seconds": delta_x,
                "c_seconds": delta_c,
                "x_seconds_per_call": delta_x / ITERATIONS,
                "c_seconds_per_call": delta_c / ITERATIONS,
                "note": "difference of medians between calls.py and loop.py; both execute the same arithmetic for 100,000 iterations, so this approximates one user-defined call per iteration",
            },
            "interpreted_python_overhead": "loop and calls deliberately interpret a Python subset on the X runtime; this does not measure native wheels, NumPy, PyTorch or compiled Python specialization",
        },
    }
    report["elapsed_seconds"] = time.perf_counter() - started_clock
    report_path.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
    print_summary(report, report_path)
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except BenchError as error:
        print(f"python_perf: {error}", file=sys.stderr)
        raise SystemExit(1)
