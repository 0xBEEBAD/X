from __future__ import annotations

import sys
from pathlib import Path

from .checker import check
from .diagnostics import RuntimeFault, XDiagnostic
from .lexer import tokenize
from .parser import parse
from .runtime import Interpreter


def main(argv: list[str] | None = None) -> int:
    args = sys.argv[1:] if argv is None else argv
    if not args:
        print("usage: python -m bootstrap.s0 FILE [ARGS...]", file=sys.stderr)
        return 2
    source_path = Path(args[0])
    try:
        with source_path.open("r", encoding="utf-8", newline="") as handle:
            source = handle.read()
    except (OSError, UnicodeError) as error:
        print(f"{args[0]}: error[IO]: cannot read source: {error}", file=sys.stderr)
        return 2
    try:
        program = parse(tokenize(source))
        check(program)
        return Interpreter(program, tuple(args[1:]), Path.cwd(), sys.stdout).run()
    except RuntimeFault as fault:
        print(f"{args[0]}:{fault.span.line}:{fault.span.column}: error[{fault.code}]: {fault.message}",
              file=sys.stderr)
        return 1
    except XDiagnostic as diagnostic:
        print(f"{args[0]}:{diagnostic.span.line}:{diagnostic.span.column}: "
              f"error[{diagnostic.code}]: {diagnostic.message}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
