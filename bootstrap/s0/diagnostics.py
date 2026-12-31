from dataclasses import dataclass


@dataclass(frozen=True, slots=True)
class Span:
    start: int
    end: int
    line: int
    column: int
    source: str | None = None


class XDiagnostic(Exception):
    def __init__(self, span: Span, code: str, message: str) -> None:
        super().__init__(message)
        self.span = span
        self.code = code
        self.message = message


class RuntimeFault(XDiagnostic):
    pass
