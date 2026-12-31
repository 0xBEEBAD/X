from __future__ import annotations

import sys
from pathlib import Path

from .checker import check
from .diagnostics import RuntimeFault, XDiagnostic
from .loader import load
from .runtime import Interpreter


def main(argv: list[str] | None = None) -> int:
    args = sys.argv[1:] if argv is None else argv
    if not args:
        print("usage: python -m bootstrap.s0 FILE [ARGS...]", file=sys.stderr)
        return 2
    source_path = Path(args[0])
    try:
        program = load(source_path)
        check(program)
        return Interpreter(program, tuple(args[1:]), Path.cwd(), sys.stdout).run()
    except RuntimeFault as fault:
        source = fault.span.source or args[0]
        print(f"{source}:{fault.span.line}:{fault.span.column}: error[{fault.code}]: {fault.message}",
              file=sys.stderr)
        return 1
    except XDiagnostic as diagnostic:
        source = diagnostic.span.source or args[0]
        print(f"{source}:{diagnostic.span.line}:{diagnostic.span.column}: "
              f"error[{diagnostic.code}]: {diagnostic.message}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
