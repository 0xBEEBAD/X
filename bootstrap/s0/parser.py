from __future__ import annotations

from .ast import (
    Assign,
    Binary,
    Binding,
    Block,
    BoolLit,
    Call,
    Expr,
    ExprStmt,
    Function,
    If,
    IntLit,
    Name,
    Param,
    Program,
    Return,
    Stmt,
    StrLit,
    Unary,
    While,
)
from .diagnostics import Span, XDiagnostic
from .lexer import TYPES, Token


I64_MIN = -(1 << 63)
I64_MAX = (1 << 63) - 1
PRECEDENCE = {
    "or": 1,
    "and": 2,
    "==": 3,
    "!=": 3,
    "<": 3,
    "<=": 3,
    ">": 3,
    ">=": 3,
    "+": 4,
    "-": 4,
    "*": 5,
    "/": 5,
    "%": 5,
}


class Parser:
    def __init__(self, tokens: list[Token]) -> None:
        self.tokens = tokens
        self.index = 0

    @property
    def current(self) -> Token:
        return self.tokens[self.index]

    def _advance(self) -> Token:
        token = self.current
        if token.kind != "EOF":
            self.index += 1
        return token

    def _check(self, kind: str) -> bool:
        return self.current.kind == kind

    def _match(self, kind: str) -> bool:
        if self._check(kind):
            self._advance()
            return True
        return False

    def _expect(self, kind: str) -> Token:
        if not self._check(kind):
            raise XDiagnostic(self.current.span, "X-PARSE-EXPECTED",
                              f"expected {kind}, found {self.current.kind}")
        return self._advance()

    @staticmethod
    def _join(first: Token, last: Span) -> Span:
        return Span(first.span.start, last.end, first.span.line, first.span.column)

    def parse(self) -> Program:
        functions: list[Function] = []
        while not self._check("EOF"):
            if not self._check("fn"):
                raise XDiagnostic(self.current.span, "X-PARSE-TOP",
                                  "only function declarations are allowed at top level")
            functions.append(self._function())
        return Program(functions)

    def _type(self) -> tuple[str, Token]:
        token = self._advance()
        if token.kind not in TYPES:
            raise XDiagnostic(token.span, "X-PARSE-TYPE", f"expected a type, found {token.kind}")
        return token.kind, token

    def _function(self) -> Function:
        start = self._expect("fn")
        name = self._expect("IDENT")
        self._expect("(")
        params: list[Param] = []
        if not self._check(")"):
            while True:
                param_name = self._expect("IDENT")
                self._expect(":")
                ty, type_token = self._type()
                params.append(Param(param_name.text, ty,
                                    Span(param_name.span.start, type_token.span.end,
                                         param_name.span.line, param_name.span.column)))
                if not self._match(","):
                    break
        self._expect(")")
        return_type, _ = self._type()
        requires: list[Expr] = []
        while self._match("requires"):
            requires.append(self._expression())
        body = self._block()
        return Function(name.text, params, return_type, requires, body,
                        Span(start.span.start, body.span.end, start.span.line, start.span.column))

    def _block(self) -> Block:
        start = self._expect("{")
        statements: list[Stmt] = []
        while not self._check("}"):
            if self._check("EOF"):
                raise XDiagnostic(self.current.span, "X-PARSE-BLOCK", "expected '}' before end of file")
            if self._match(";"):
                continue
            statements.append(self._statement())
            self._match(";")
        end = self._expect("}")
        return Block(statements, Span(start.span.start, end.span.end,
                                      start.span.line, start.span.column))

    def _statement(self) -> Stmt:
        if self._check("let") or self._check("var"):
            start = self._advance()
            name = self._expect("IDENT")
            self._expect("=")
            expr = self._expression()
            return Binding(name.text, expr, start.kind == "var",
                           Span(start.span.start, expr.span.end, start.span.line, start.span.column))
        if self._check("return"):
            start = self._advance()
            if self.current.kind in {"}", ";", "EOF"}:
                return Return(None, start.span)
            expr = self._expression()
            return Return(expr, Span(start.span.start, expr.span.end,
                                     start.span.line, start.span.column))
        if self._check("if"):
            return self._if()
        if self._check("while"):
            start = self._advance()
            cond = self._expression()
            body = self._block()
            return While(cond, body, Span(start.span.start, body.span.end,
                                          start.span.line, start.span.column))
        if self.current.kind == "IDENT" and self.tokens[self.index + 1].kind == "=":
            name = self._advance()
            self._advance()
            expr = self._expression()
            return Assign(name.text, expr,
                          Span(name.span.start, expr.span.end, name.span.line, name.span.column))
        expr = self._expression()
        return ExprStmt(expr, expr.span)

    def _if(self) -> If:
        start = self._expect("if")
        cond = self._expression()
        then = self._block()
        otherwise: Block | None = None
        if self._match("else"):
            if self._check("if"):
                nested = self._if()
                otherwise = Block([nested], nested.span)
            elif self._check("{"):
                otherwise = self._block()
            else:
                raise XDiagnostic(self.current.span, "X-PARSE-ELSE",
                                  "expected '{' or 'if' after else")
        end = otherwise.span.end if otherwise is not None else then.span.end
        return If(cond, then, otherwise,
                  Span(start.span.start, end, start.span.line, start.span.column))

    def _expression(self, min_precedence: int = 1) -> Expr:
        left = self._unary()
        while self.current.kind in PRECEDENCE:
            precedence = PRECEDENCE[self.current.kind]
            if precedence < min_precedence:
                break
            op = self._advance()
            right = self._expression(precedence + 1)
            left = Binary(op.kind, left, right,
                          Span(left.span.start, right.span.end, left.span.line, left.span.column))
        return left

    def _unary(self) -> Expr:
        if self.current.kind in {"-", "not"}:
            op = self._advance()
            operand = self._unary()
            return Unary(op.kind, operand,
                         Span(op.span.start, operand.span.end, op.span.line, op.span.column))
        return self._primary()

    def _primary(self) -> Expr:
        token = self.current
        if token.kind == "INT":
            self._advance()
            value = int(token.text)
            if not I64_MIN <= value <= I64_MAX:
                raise XDiagnostic(token.span, "X-INT-RANGE", "integer literal is outside i64")
            return IntLit(value, token.span)
        if token.kind == "true" or token.kind == "false":
            self._advance()
            return BoolLit(token.kind == "true", token.span)
        if token.kind == "STRING":
            self._advance()
            return StrLit(token.text, token.span)
        if token.kind == "IDENT":
            self._advance()
            if self._check("("):
                self._advance()
                args: list[Expr] = []
                if not self._check(")"):
                    while True:
                        args.append(self._expression())
                        if not self._match(","):
                            break
                end = self._expect(")")
                return Call(token.text, args,
                            Span(token.span.start, end.span.end, token.span.line, token.span.column))
            return Name(token.text, token.span)
        if token.kind == "(":
            self._advance()
            expression = self._expression()
            self._expect(")")
            return expression
        raise XDiagnostic(token.span, "X-PARSE-EXPRESSION",
                          f"expected an expression, found {token.kind}")


def parse(tokens: list[Token]) -> Program:
    return Parser(tokens).parse()
