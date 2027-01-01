from dataclasses import dataclass

from .diagnostics import Span, XDiagnostic


KEYWORDS = frozenset(
    {
        "fn",
        "let",
        "var",
        "return",
        "if",
        "else",
        "while",
        "requires",
        "record",
        "enum",
        "match",
        "import",
        "pub",
        "export",
        "extern",
        "true",
        "false",
        "and",
        "or",
        "not",
        "i64",
        "bool",
        "str",
        "void",
    }
)
TYPES = frozenset({"i64", "bool", "str", "void"})
ESCAPES = {"\\": "\\", '"': '"', "n": "\n", "t": "\t", "r": "\r", "0": "\0"}
SINGLE_PUNCTUATION = frozenset("+-*/%(){}:,;=<>.[]")


@dataclass(frozen=True, slots=True)
class Token:
    kind: str
    text: str
    span: Span


class Lexer:
    def __init__(self, source: str) -> None:
        self.source = source
        self.index = 0
        self.byte = 0
        self.line = 1
        self.column = 1

    def _span_from(self, start_byte: int, start_line: int, start_col: int) -> Span:
        return Span(start_byte, self.byte, start_line, start_col)

    def _advance(self) -> str:
        ch = self.source[self.index]
        self.index += 1
        self.byte += len(ch.encode("utf-8"))
        if ch == "\n":
            self.line += 1
            self.column = 1
        else:
            self.column += 1
        return ch

    def _error(self, start_byte: int, start_line: int, start_col: int, code: str, message: str) -> None:
        raise XDiagnostic(self._span_from(start_byte, start_line, start_col), code, message)

    def tokenize(self) -> list[Token]:
        tokens: list[Token] = []
        n = len(self.source)
        while self.index < n:
            ch = self.source[self.index]
            if ch in " \t\r\n":
                self._advance()
                continue
            if ch == "/" and self.index + 1 < n and self.source[self.index + 1] == "/":
                while self.index < n and self.source[self.index] != "\n":
                    self._advance()
                continue

            start, line, col = self.byte, self.line, self.column
            if ch.isascii() and (ch == "_" or ch.isalpha()):
                text = []
                while self.index < n:
                    current = self.source[self.index]
                    if not current.isascii() or not (current == "_" or current.isalnum()):
                        break
                    text.append(self._advance())
                word = "".join(text)
                tokens.append(Token(word if word in KEYWORDS else "IDENT", word,
                                    self._span_from(start, line, col)))
                continue
            if ch.isascii() and ch.isdigit():
                while self.index < n and self.source[self.index].isascii() and self.source[self.index].isdigit():
                    self._advance()
                tokens.append(Token("INT", self.source[self.index - (self.byte - start):self.index],
                                    self._span_from(start, line, col)))
                continue
            if ch == '"':
                self._advance()
                value: list[str] = []
                while True:
                    if self.index >= n:
                        self._error(start, line, col, "X-LEX-STRING", "unterminated string literal")
                    current = self._advance()
                    if current == '"':
                        break
                    if current in "\r\n":
                        self._error(start, line, col, "X-LEX-STRING", "newline in string literal")
                    if current == "\\":
                        slash_byte, slash_line, slash_col = self.byte - 1, self.line, self.column - 1
                        if self.index >= n:
                            self._error(slash_byte, slash_line, slash_col, "X-LEX-STRING",
                                        "unterminated escape")
                        escaped = self._advance()
                        if escaped not in ESCAPES:
                            self._error(slash_byte, slash_line, slash_col, "X-LEX-ESCAPE",
                                        f"unknown escape \\{escaped}")
                        value.append(ESCAPES[escaped])
                    else:
                        value.append(current)
                tokens.append(Token("STRING", "".join(value), self._span_from(start, line, col)))
                continue
            if self.source.startswith(("==", "!=", "<=", ">=", "=>"), self.index):
                self._advance()
                self._advance()
                tokens.append(Token(self.source[self.index - 2:self.index], self.source[self.index - 2:self.index],
                                    self._span_from(start, line, col)))
                continue
            if ch in SINGLE_PUNCTUATION:
                self._advance()
                tokens.append(Token(ch, ch, self._span_from(start, line, col)))
                continue
            self._advance()
            self._error(start, line, col, "X-LEX-CHAR", f"unexpected character {ch!r}")

        tokens.append(Token("EOF", "", Span(self.byte, self.byte, self.line, self.column)))
        return tokens


def tokenize(source: str) -> list[Token]:
    return Lexer(source).tokenize()
