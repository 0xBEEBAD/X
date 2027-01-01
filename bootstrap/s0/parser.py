from __future__ import annotations

from .ast import (
    ArrayLit,
    Assign,
    Binary,
    BindPattern,
    Binding,
    Block,
    BoolLit,
    Call,
    EnumDecl,
    Expr,
    ExprStmt,
    FieldDecl,
    FieldInit,
    Function,
    If,
    ImportDecl,
    Index,
    IndexAssign,
    IntLit,
    MatchArm,
    MatchExpr,
    Member,
    Name,
    Param,
    Pattern,
    Program,
    RecordDecl,
    RecordLit,
    Return,
    Stmt,
    StrLit,
    Unary,
    VariantDecl,
    VariantPattern,
    While,
    WildcardPattern,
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

    def parse(self) -> Program:
        program = Program()
        seen_declaration = False
        while not self._check("EOF"):
            if self._check("import"):
                if seen_declaration:
                    raise XDiagnostic(self.current.span, "X-PARSE-IMPORT",
                                      "imports must appear before declarations")
                start = self._advance()
                name = self._expect("IDENT")
                program.imports.append(ImportDecl(name.text,
                                                  Span(start.span.start, name.span.end,
                                                       start.span.line, start.span.column)))
                continue
            seen_declaration = True
            public = self._match("pub")
            exported = self._match("export")
            external = self._match("extern")
            if exported:
                public = True
            if exported or external:
                if not self._check("fn"):
                    raise XDiagnostic(self.current.span, "X-PARSE-TOP",
                                      "expected fn after export or extern")
                program.functions.append(self._function(public, exported, external))
                continue
            if self._check("fn"):
                program.functions.append(self._function(public))
            elif self._check("record"):
                program.records.append(self._record(public))
            elif self._check("enum"):
                program.enums.append(self._enum(public))
            else:
                raise XDiagnostic(self.current.span, "X-PARSE-TOP",
                                  "expected an import, fn, record or enum declaration")
        return program

    def _type(self) -> tuple[str, Span]:
        if self._check("["):
            start = self._advance()
            inner, _ = self._type()
            end = self._expect("]")
            return f"[{inner}]", Span(start.span.start, end.span.end,
                                      start.span.line, start.span.column)
        token = self._advance()
        if token.kind not in TYPES and token.kind != "IDENT":
            raise XDiagnostic(token.span, "X-PARSE-TYPE", f"expected a type, found {token.kind}")
        return token.text, token.span

    def _record(self, public: bool = False) -> RecordDecl:
        start = self._expect("record")
        name = self._expect("IDENT")
        self._expect("(")
        fields: list[FieldDecl] = []
        if self._check(")"):
            raise XDiagnostic(self.current.span, "X-PARSE-RECORD", "record needs at least one field")
        while True:
            field_name = self._expect("IDENT")
            self._expect(":")
            ty, type_span = self._type()
            fields.append(FieldDecl(field_name.text, ty,
                                    Span(field_name.span.start, type_span.end,
                                         field_name.span.line, field_name.span.column)))
            if not self._match(","):
                break
            if self._check(")"):
                break
        end = self._expect(")")
        return RecordDecl(name.text, fields,
                          Span(start.span.start, end.span.end, start.span.line, start.span.column),
                          public)

    def _enum(self, public: bool = False) -> EnumDecl:
        start = self._expect("enum")
        name = self._expect("IDENT")
        self._expect("{")
        variants: list[VariantDecl] = []
        if self._check("}"):
            raise XDiagnostic(self.current.span, "X-PARSE-ENUM", "enum needs at least one variant")
        while True:
            variant_name = self._expect("IDENT")
            payload: list[str] = []
            end = variant_name.span
            if self._match("("):
                if not self._check(")"):
                    while True:
                        ty, type_span = self._type()
                        payload.append(ty)
                        end = type_span
                        if not self._match(","):
                            break
                closing = self._expect(")")
                end = closing.span
            variants.append(VariantDecl(variant_name.text, payload,
                                        Span(variant_name.span.start, end.end,
                                             variant_name.span.line, variant_name.span.column)))
            if not self._match(","):
                break
            if self._check("}"):
                break
        closing = self._expect("}")
        return EnumDecl(name.text, variants,
                        Span(start.span.start, closing.span.end, start.span.line, start.span.column),
                        public)

    def _function(self, public: bool = False, exported: bool = False,
                  external: bool = False) -> Function:
        start = self._expect("fn")
        name = self._expect("IDENT")
        self._expect("(")
        params: list[Param] = []
        if not self._check(")"):
            while True:
                param_name = self._expect("IDENT")
                self._expect(":")
                ty, type_span = self._type()
                params.append(Param(param_name.text, ty,
                                    Span(param_name.span.start, type_span.end,
                                         param_name.span.line, param_name.span.column)))
                if not self._match(","):
                    break
        self._expect(")")
        return_type, return_span = self._type()
        if external:
            if self._check("requires"):
                raise XDiagnostic(self.current.span, "X-PARSE-EXTERN",
                                  "extern fn cannot have requires clauses")
            return Function(name.text, params, return_type, [],
                            Block([], Span(0, 0, 0, 0)),
                            Span(start.span.start, return_span.end,
                                 start.span.line, start.span.column),
                            public, exported, external)
        requires: list[Expr] = []
        while self._match("requires"):
            requires.append(self._expression())
        body = self._block()
        return Function(name.text, params, return_type, requires, body,
                        Span(start.span.start, body.span.end, start.span.line, start.span.column),
                        public, exported, False)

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
            annotation: str | None = None
            if self._match(":"):
                annotation, _ = self._type()
            self._expect("=")
            expr = self._expression()
            return Binding(name.text, annotation, expr, start.kind == "var",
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
        expr = self._expression()
        if self._match("="):
            rhs = self._expression()
            span = Span(expr.span.start, rhs.span.end, expr.span.line, expr.span.column)
            if isinstance(expr, Name):
                return Assign(expr.name, rhs, span)
            if isinstance(expr, Index):
                return IndexAssign(expr, rhs, span)
            raise XDiagnostic(expr.span, "X-PARSE-ASSIGN",
                              "assignment target must be a name or array index")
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

    def _postfix(self, expression: Expr) -> Expr:
        while True:
            if self._match("."):
                name = self._expect("IDENT")
                expression = Member(expression, name.text,
                                    Span(expression.span.start, name.span.end,
                                         expression.span.line, expression.span.column))
            elif self._match("("):
                args: list[Expr] = []
                if not self._check(")"):
                    while True:
                        args.append(self._expression())
                        if not self._match(","):
                            break
                end = self._expect(")")
                expression = Call(expression, args,
                                  Span(expression.span.start, end.span.end,
                                       expression.span.line, expression.span.column))
            elif self._match("["):
                index = self._expression()
                end = self._expect("]")
                expression = Index(expression, index,
                                   Span(expression.span.start, end.span.end,
                                        expression.span.line, expression.span.column))
            else:
                return expression

    def _record_literal(self, name: Token) -> RecordLit:
        self._expect("(")
        fields: list[FieldInit] = []
        while True:
            field_name = self._expect("IDENT")
            self._expect(":")
            expr = self._expression()
            fields.append(FieldInit(field_name.text, expr,
                                    Span(field_name.span.start, expr.span.end,
                                         field_name.span.line, field_name.span.column)))
            if not self._match(","):
                break
            if self._check(")"):
                break
        end = self._expect(")")
        return RecordLit(name.text, fields,
                         Span(name.span.start, end.span.end, name.span.line, name.span.column))

    def _pattern(self) -> Pattern:
        token = self.current
        if token.kind != "IDENT":
            raise XDiagnostic(token.span, "X-PARSE-PATTERN", "expected a pattern")
        self._advance()
        if token.text == "_":
            return WildcardPattern(token.span)
        if not self._match("."):
            return BindPattern(token.text, token.span)
        variant = self._expect("IDENT")
        args: list[Pattern] = []
        end = variant.span
        if self._match("("):
            if not self._check(")"):
                while True:
                    args.append(self._pattern())
                    if not self._match(","):
                        break
            closing = self._expect(")")
            end = closing.span
        return VariantPattern(token.text, variant.text, args,
                              Span(token.span.start, end.end, token.span.line, token.span.column))

    def _match_expression(self) -> MatchExpr:
        start = self._expect("match")
        scrutinee = self._expression()
        self._expect("{")
        arms: list[MatchArm] = []
        if self._check("}"):
            raise XDiagnostic(self.current.span, "X-PARSE-MATCH", "match needs at least one arm")
        while True:
            pattern = self._pattern()
            self._expect("=>")
            body = self._expression()
            arms.append(MatchArm(pattern, body,
                                 Span(pattern.span.start, body.span.end,
                                      pattern.span.line, pattern.span.column)))
            if not self._match(","):
                break
            if self._check("}"):
                break
        end = self._expect("}")
        return MatchExpr(scrutinee, arms,
                         Span(start.span.start, end.span.end, start.span.line, start.span.column))

    def _primary(self) -> Expr:
        token = self.current
        if token.kind == "INT":
            self._advance()
            value = int(token.text)
            if not I64_MIN <= value <= I64_MAX:
                raise XDiagnostic(token.span, "X-INT-RANGE", "integer literal is outside i64")
            return IntLit(value, token.span)
        if token.kind in {"true", "false"}:
            self._advance()
            return BoolLit(token.kind == "true", token.span)
        if token.kind == "STRING":
            self._advance()
            return StrLit(token.text, token.span)
        if token.kind == "[":
            self._advance()
            elements: list[Expr] = []
            if not self._check("]"):
                while True:
                    elements.append(self._expression())
                    if not self._match(","):
                        break
                    if self._check("]"):
                        break
            end = self._expect("]")
            return self._postfix(ArrayLit(elements,
                                          Span(token.span.start, end.span.end,
                                               token.span.line, token.span.column)))
        if token.kind == "match":
            return self._postfix(self._match_expression())
        if token.kind == "IDENT":
            self._advance()
            if (self._check("(") and self.tokens[self.index + 1].kind == "IDENT"
                    and self.tokens[self.index + 2].kind == ":"):
                return self._postfix(self._record_literal(token))
            return self._postfix(Name(token.text, token.span))
        if token.kind == "(":
            self._advance()
            expression = self._expression()
            self._expect(")")
            return self._postfix(expression)
        raise XDiagnostic(token.span, "X-PARSE-EXPRESSION",
                          f"expected an expression, found {token.kind}")


def parse(tokens: list[Token]) -> Program:
    return Parser(tokens).parse()
