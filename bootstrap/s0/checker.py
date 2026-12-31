from __future__ import annotations

from dataclasses import dataclass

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
    Program,
    Return,
    Stmt,
    StrLit,
    Unary,
    While,
)
from .diagnostics import Span, XDiagnostic


BUILTINS: dict[str, tuple[tuple[str, ...], str]] = {
    "len": (("str",), "i64"),
    "char_at": (("str", "i64"), "str"),
    "substring": (("str", "i64", "i64"), "str"),
    "ord": (("str",), "i64"),
    "chr": (("i64",), "str"),
    "utf8_len": (("str",), "i64"),
    "int_to_str": (("i64",), "str"),
    "read_file": (("str",), "str"),
    "write_file": (("str", "str"), "void"),
    "argc": ((), "i64"),
    "arg": (("i64",), "str"),
    "print": ((), "void"),
}


@dataclass(frozen=True, slots=True)
class VarInfo:
    ty: str
    mutable: bool


class TypeChecker:
    def __init__(self, program: Program) -> None:
        self.program = program
        self.functions: dict[str, Function] = {}
        self.scopes: list[dict[str, VarInfo]] = []
        self.return_type = "void"

    def _lookup(self, name: str) -> VarInfo | None:
        for scope in reversed(self.scopes):
            if name in scope:
                return scope[name]
        return None

    @staticmethod
    def _same(actual: str, expected: str, span: Span, context: str) -> None:
        if actual != expected:
            raise XDiagnostic(span, "X-TYPE-MISMATCH",
                              f"{context}: expected {expected}, found {actual}")

    def check(self) -> None:
        for fn in self.program.functions:
            if fn.name in self.functions or fn.name in BUILTINS:
                raise XDiagnostic(fn.span, "X-TYPE-DUPLICATE-FUNCTION",
                                  f"function {fn.name} is already declared")
            seen: set[str] = set()
            for param in fn.params:
                if param.name in seen:
                    raise XDiagnostic(param.span, "X-TYPE-DUPLICATE-PARAM",
                                      f"parameter {param.name} is declared twice")
                seen.add(param.name)
            self.functions[fn.name] = fn

        main = self.functions.get("main")
        missing_span = self.program.functions[0].span if self.program.functions else Span(0, 0, 1, 1)
        if main is None:
            raise XDiagnostic(missing_span, "X-TYPE-MISSING-MAIN", "program needs a main function")
        if main.params or main.return_type not in {"i64", "void"}:
            raise XDiagnostic(main.span, "X-TYPE-MAIN",
                              "main must take no parameters and return i64 or void")

        for fn in self.program.functions:
            self._function(fn)

    def _function(self, fn: Function) -> None:
        self.scopes = [{param.name: VarInfo(param.ty, False) for param in fn.params}]
        self.return_type = fn.return_type
        for condition in fn.requires:
            self._same(self._expr(condition), "bool", condition.span, "requires clause")
        self._block(fn.body, new_scope=True)
        if fn.return_type != "void" and not self._block_returns(fn.body):
            raise XDiagnostic(fn.body.span, "X-TYPE-MISSING-RETURN",
                              f"function {fn.name} may finish without returning {fn.return_type}")
        self.scopes = []

    def _block(self, block: Block, new_scope: bool) -> None:
        if new_scope:
            self.scopes.append({})
        for statement in block.statements:
            self._stmt(statement)
        if new_scope:
            self.scopes.pop()

    def _stmt_returns(self, statement: Stmt) -> bool:
        if isinstance(statement, Return):
            return True
        if isinstance(statement, If):
            return (statement.otherwise is not None
                    and self._block_returns(statement.then)
                    and self._block_returns(statement.otherwise))
        return False

    def _block_returns(self, block: Block) -> bool:
        for statement in block.statements:
            if self._stmt_returns(statement):
                return True
        return False

    def _stmt(self, statement: Stmt) -> None:
        if isinstance(statement, Binding):
            ty = self._expr(statement.expr)
            scope = self.scopes[-1]
            if statement.name in scope:
                raise XDiagnostic(statement.span, "X-TYPE-DUPLICATE-VAR",
                                  f"variable {statement.name} is already declared in this scope")
            scope[statement.name] = VarInfo(ty, statement.mutable)
            return
        if isinstance(statement, Assign):
            info = self._lookup(statement.name)
            if info is None:
                raise XDiagnostic(statement.span, "X-TYPE-UNKNOWN-NAME",
                                  f"unknown variable {statement.name}")
            if not info.mutable:
                raise XDiagnostic(statement.span, "X-TYPE-IMMUTABLE",
                                  f"{statement.name} was declared with let")
            self._same(self._expr(statement.expr), info.ty, statement.expr.span,
                       f"assignment to {statement.name}")
            return
        if isinstance(statement, Return):
            if statement.expr is None:
                self._same("void", self.return_type, statement.span, "return")
            else:
                actual = self._expr(statement.expr)
                self._same(actual, self.return_type, statement.expr.span, "return value")
            return
        if isinstance(statement, ExprStmt):
            self._expr(statement.expr)
            return
        if isinstance(statement, Block):
            self._block(statement, new_scope=True)
            return
        if isinstance(statement, If):
            self._same(self._expr(statement.cond), "bool", statement.cond.span, "if condition")
            self._block(statement.then, new_scope=True)
            if statement.otherwise is not None:
                self._block(statement.otherwise, new_scope=True)
            return
        if isinstance(statement, While):
            self._same(self._expr(statement.cond), "bool", statement.cond.span, "while condition")
            self._block(statement.body, new_scope=True)
            return
        raise XDiagnostic(statement.span, "X-TYPE-INTERNAL", "unknown statement node")

    def _expr(self, expression: Expr) -> str:
        if isinstance(expression, (IntLit, BoolLit, StrLit)):
            if isinstance(expression, IntLit):
                return "i64"
            return "bool" if isinstance(expression, BoolLit) else "str"
        if isinstance(expression, Name):
            info = self._lookup(expression.name)
            if info is None:
                raise XDiagnostic(expression.span, "X-TYPE-UNKNOWN-NAME",
                                  f"unknown variable {expression.name}")
            return info.ty
        if isinstance(expression, Unary):
            actual = self._expr(expression.operand)
            expected = "i64" if expression.op == "-" else "bool"
            self._same(actual, expected, expression.operand.span, f"operand of {expression.op}")
            return expected
        if isinstance(expression, Binary):
            left = self._expr(expression.left)
            right = self._expr(expression.right)
            op = expression.op
            if op == "+" and left == "str" and right == "str":
                return "str"
            if op in {"+", "-", "*", "/", "%", "<", "<=", ">", ">="}:
                self._same(left, "i64", expression.left.span, f"left operand of {op}")
                self._same(right, "i64", expression.right.span, f"right operand of {op}")
                return "bool" if op in {"<", "<=", ">", ">="} else "i64"
            if op in {"and", "or"}:
                self._same(left, "bool", expression.left.span, f"left operand of {op}")
                self._same(right, "bool", expression.right.span, f"right operand of {op}")
                return "bool"
            if op in {"==", "!="}:
                if left not in {"i64", "bool", "str"}:
                    raise XDiagnostic(expression.left.span, "X-TYPE-EQUALITY",
                                      f"{op} cannot compare {left}")
                self._same(right, left, expression.right.span, f"right operand of {op}")
                return "bool"
            raise XDiagnostic(expression.span, "X-TYPE-OPERATOR", f"unsupported operator {op}")
        if isinstance(expression, Call):
            args = [self._expr(arg) for arg in expression.args]
            if expression.name == "print":
                if len(args) != 1:
                    raise XDiagnostic(expression.span, "X-TYPE-CALL",
                                      "print takes exactly one argument")
                if args[0] == "void":
                    raise XDiagnostic(expression.span, "X-TYPE-CALL", "print cannot print void")
                return "void"
            if expression.name in BUILTINS:
                params, result = BUILTINS[expression.name]
                if len(args) != len(params):
                    raise XDiagnostic(expression.span, "X-TYPE-CALL",
                                      f"{expression.name} takes {len(params)} arguments, found {len(args)}")
                for index, (actual, expected) in enumerate(zip(args, params)):
                    self._same(actual, expected, expression.args[index].span,
                               f"argument {index + 1} of {expression.name}")
                return result
            fn = self.functions.get(expression.name)
            if fn is None:
                raise XDiagnostic(expression.span, "X-TYPE-UNKNOWN-FUNCTION",
                                  f"unknown function {expression.name}")
            if len(args) != len(fn.params):
                raise XDiagnostic(expression.span, "X-TYPE-CALL",
                                  f"{expression.name} takes {len(fn.params)} arguments, found {len(args)}")
            for index, (actual, param) in enumerate(zip(args, fn.params)):
                self._same(actual, param.ty, expression.args[index].span,
                           f"argument {index + 1} of {expression.name}")
            return fn.return_type
        raise XDiagnostic(expression.span, "X-TYPE-INTERNAL", "unknown expression node")


def check(program: Program) -> None:
    TypeChecker(program).check()
