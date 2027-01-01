from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_CLANG = Path(r"C:\Program Files\LLVM\bin\clang.exe")


def find_clang() -> Path:
    configured = os.environ.get("X_CLANG")
    if configured:
        candidate = Path(configured)
        if candidate.is_file():
            return candidate
    on_path = shutil.which("clang")
    if on_path:
        return Path(on_path)
    if DEFAULT_CLANG.is_file():
        return DEFAULT_CLANG
    raise FileNotFoundError("clang was not found; install LLVM or set X_CLANG")


def run(command: list[str], cwd: Path = ROOT) -> subprocess.CompletedProcess[str]:
    return subprocess.run(command, cwd=cwd, capture_output=True, text=True, encoding="utf-8",
                          errors="replace")


def build(source: Path, output: Path, opt: str = "2", ir_copy: Path | None = None,
          asm_copy: Path | None = None, clang: Path | None = None,
          core_copy: Path | None = None, header_copy: Path | None = None,
          link_objects: list[Path] | None = None, shared: bool = False,
          import_lib: Path | None = None) -> int:
    source = source.resolve()
    output = output.resolve()
    compiler = clang or find_clang()
    with tempfile.TemporaryDirectory(prefix="x-native-") as temporary:
        folder = Path(temporary)
        ir_path = folder / "program.ll"
        core_path = folder / "program.core"
        header_path = folder / "program.h"
        emit_command = [sys.executable, "-X", "utf8", "-B", "-m", "bootstrap.s0",
                        "compiler/emit.x", str(source), str(ir_path)]
        if core_copy is not None or header_copy is not None:
            emit_command.append(str(core_path) if core_copy is not None else "")
        if header_copy is not None:
            emit_command.append(str(header_path))
        emitted = run(emit_command)
        if emitted.returncode != 0:
            sys.stderr.write(emitted.stdout)
            sys.stderr.write(emitted.stderr)
            return emitted.returncode
        if not ir_path.is_file():
            sys.stderr.write("emit.x did not write LLVM IR\n")
            return 1
        if ir_copy is not None:
            ir_copy.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ir_path, ir_copy)
        if core_copy is not None:
            core_copy.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(core_path, core_copy)
        if header_copy is not None:
            if not header_path.is_file():
                sys.stderr.write("emit.x did not write the C header\n")
                return 1
            header_copy.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(header_path, header_copy)
        runtime_object = folder / "xrt.obj"
        built_runtime = run([str(compiler), "-std=c11", f"-O{opt}", "-c",
                             str(ROOT / "runtime" / "xrt.c"), "-o", str(runtime_object)])
        if built_runtime.returncode != 0:
            sys.stderr.write(built_runtime.stdout)
            sys.stderr.write(built_runtime.stderr)
            return 1
        program_object = folder / "program.obj"
        built_program = run([str(compiler), f"-O{opt}", "-c", str(ir_path), "-o", str(program_object)])
        if built_program.returncode != 0:
            sys.stderr.write(built_program.stdout)
            sys.stderr.write(built_program.stderr)
            return 1
        if asm_copy is not None:
            asm_copy.parent.mkdir(parents=True, exist_ok=True)
            assembled = run([str(compiler), f"-O{opt}", "-S", "-o", str(asm_copy), str(ir_path)])
            if assembled.returncode != 0:
                sys.stderr.write(assembled.stdout)
                sys.stderr.write(assembled.stderr)
                return 1
        output.parent.mkdir(parents=True, exist_ok=True)
        link_inputs = [str(program_object), str(runtime_object)]
        for extra in link_objects or []:
            link_inputs.append(str(extra))
        if shared:
            library = import_lib if import_lib is not None else output.with_suffix(".lib")
            library.parent.mkdir(parents=True, exist_ok=True)
            link_command = [str(compiler), "-shared", "-o", str(output), *link_inputs,
                            "-Wl,/Brepro", "-Wl,/implib:" + str(library)]
        else:
            link_command = [str(compiler), "-o", str(output), *link_inputs]
        linked = run(link_command)
        if linked.returncode != 0:
            sys.stderr.write(linked.stdout)
            sys.stderr.write(linked.stderr)
            return 1
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Compile an X0 program to a native Windows x86-64 executable through Core and LLVM IR.")
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--opt", choices=["0", "2"], default="2", help="LLVM optimization level")
    parser.add_argument("--emit-llvm", type=Path, help="also save the textual LLVM IR")
    parser.add_argument("--emit-core", type=Path, help="also save the verified Core S-expression")
    parser.add_argument("--emit-asm", type=Path, help="also save generated x86-64 assembly")
    parser.add_argument("--emit-header", type=Path, help="also save the generated C header")
    parser.add_argument("--link-object", type=Path, action="append", default=[],
                        help="link an additional object file (may be repeated)")
    parser.add_argument("--shared", action="store_true", help="build a DLL with dllexport symbols")
    parser.add_argument("--import-lib", type=Path, help="import library path for a shared build")
    arguments = parser.parse_args(argv)
    try:
        clang = find_clang()
    except FileNotFoundError as error:
        print(error, file=sys.stderr)
        return 2
    return build(arguments.source, arguments.output, arguments.opt, arguments.emit_llvm,
                 arguments.emit_asm, clang, arguments.emit_core, arguments.emit_header,
                 arguments.link_object, arguments.shared, arguments.import_lib)


if __name__ == "__main__":
    raise SystemExit(main())
