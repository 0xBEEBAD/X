from __future__ import annotations

import io
from pathlib import Path
from typing import TextIO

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
from .checker import BUILTINS
from .diagnostics import RuntimeFault, Span


I64_MIN = -(1 << 63)
I64_MAX = (1 << 63) - 1


class _Return(Exception):
    def __init__(self, value: object | None) -> None:
        self.value = value


class Env:
    def __init__(self, parent: Env | None = None) -> None:
        self.parent = parent
        self.values: dict[str, object] = {}

    def define(self, name: str, value: object) -> None:
        self.values[name] = value

    def lookup(self, name: str) -> object:
        env: Env | None = self
        while env is not None:
            if name in env.values:
                return env.values[name]
            env = env.parent
        raise KeyError(name)

    def assign(self, name: str, value: object) -> None:
        env: Env | None = self
        while env is not None:
            if name in env.values:
                env.values[name] = value
                return
            env = env.parent
        raise KeyError(name)


class Interpreter:
    def __init__(self, program: Program, argv: tuple[str, ...] = (), cwd: Path | None = None,
                 stdout: TextIO | None = None) -> None:
        self.program = program
        self.functions = {fn.name: fn for fn in program.functions}
        self.argv = argv
        self.cwd = cwd or Path.cwd()
        self.stdout = stdout or io.StringIO()

    def run(self) -> int:
        main = self.functions["main"]
        try:
            result = self._call_user(main, [], main.span)
        except RecursionError as error:
            raise RuntimeFault(main.span, "X-RUNTIME-DEPTH", "call stack exhausted") from error
        return 0 if main.return_type == "void" else int(result)

    def _call_user(self, fn: Function, args: list[object], call_span: Span) -> object | None:
        if len(args) != len(fn.params):
            raise RuntimeFault(call_span, "X-RUNTIME-ARGS",
                               f"{fn.name} expected {len(fn.params)} arguments")
        env = Env()
        for param, value in zip(fn.params, args):
            env.define(param.name, value)
        for condition in fn.requires:
            if not self._eval(condition, env):
                raise RuntimeFault(condition.span, "X-CONTRACT-REQUIRES",
                                   f"precondition failed in {fn.name}")
        try:
            self._exec_block(fn.body, env, new_scope=False)
        except _Return as returned:
            return returned.value
        if fn.return_type != "void":
            raise RuntimeFault(fn.span, "X-RUNTIME-NO-RETURN",
                               f"{fn.name} finished without returning")
        return None

    def _exec_block(self, block: Block, parent: Env, new_scope: bool = True) -> None:
        env = Env(parent) if new_scope else parent
        for statement in block.statements:
            self._exec(statement, env)

    def _exec(self, statement: Stmt, env: Env) -> None:
        if isinstance(statement, Binding):
            env.define(statement.name, self._eval(statement.expr, env))
            return
        if isinstance(statement, Assign):
            env.assign(statement.name, self._eval(statement.expr, env))
            return
        if isinstance(statement, Return):
            raise _Return(None if statement.expr is None else self._eval(statement.expr, env))
        if isinstance(statement, ExprStmt):
            self._eval(statement.expr, env)
            return
        if isinstance(statement, Block):
            self._exec_block(statement, env)
            return
        if isinstance(statement, If):
            if self._eval(statement.cond, env):
                self._exec_block(statement.then, env)
            elif statement.otherwise is not None:
                self._exec_block(statement.otherwise, env)
            return
        if isinstance(statement, While):
            while self._eval(statement.cond, env):
                self._exec_block(statement.body, env)
            return
        raise RuntimeFault(statement.span, "X-RUNTIME-INTERNAL", "unknown statement node")

    @staticmethod
    def _check_i64(value: int, span: Span, code: str = "X-ARITH-OVERFLOW") -> int:
        if not I64_MIN <= value <= I64_MAX:
            raise RuntimeFault(span, code, "i64 arithmetic overflow")
        return value

    def _eval(self, expression: Expr, env: Env) -> object:
        if isinstance(expression, IntLit):
            return expression.value
        if isinstance(expression, BoolLit):
            return expression.value
        if isinstance(expression, StrLit):
            return expression.value
        if isinstance(expression, Name):
            try:
                return env.lookup(expression.name)
            except KeyError as error:
                raise RuntimeFault(expression.span, "X-RUNTIME-NAME",
                                   f"unknown variable {expression.name}") from error
        if isinstance(expression, Unary):
            value = self._eval(expression.operand, env)
            if expression.op == "not":
                return not value
            return self._check_i64(-int(value), expression.span)
        if isinstance(expression, Binary):
            return self._binary(expression, env)
        if isinstance(expression, Call):
            args = [self._eval(arg, env) for arg in expression.args]
            if expression.name in BUILTINS:
                return self._builtin(expression.name, args, expression.span)
            fn = self.functions.get(expression.name)
            if fn is None:
                raise RuntimeFault(expression.span, "X-RUNTIME-FUNCTION",
                                   f"unknown function {expression.name}")
            return self._call_user(fn, args, expression.span)
        raise RuntimeFault(expression.span, "X-RUNTIME-INTERNAL", "unknown expression node")

    def _binary(self, expression: Binary, env: Env) -> object:
        op = expression.op
        left = self._eval(expression.left, env)
        if op == "and":
            return self._eval(expression.right, env) if left else False
        if op == "or":
            return True if left else self._eval(expression.right, env)
        right = self._eval(expression.right, env)
        span = expression.span
        if op == "+":
            if isinstance(left, str):
                return left + str(right)
            return self._check_i64(int(left) + int(right), span)
        if op == "-":
            return self._check_i64(int(left) - int(right), span)
        if op == "*":
            return self._check_i64(int(left) * int(right), span)
        if op in {"/", "%"}:
            a, b = int(left), int(right)
            if b == 0:
                raise RuntimeFault(span, "X-ARITH-DIV-ZERO", "division by zero")
            quotient = abs(a) // abs(b)
            if (a < 0) != (b < 0):
                quotient = -quotient
            if op == "%":
                return a - quotient * b
            return self._check_i64(quotient, span)
        if op == "<":
            return int(left) < int(right)
        if op == "<=":
            return int(left) <= int(right)
        if op == ">":
            return int(left) > int(right)
        if op == ">=":
            return int(left) >= int(right)
        if op == "==":
            return left == right
        if op == "!=":
            return left != right
        raise RuntimeFault(span, "X-RUNTIME-OPERATOR", f"unsupported operator {op}")

    def _builtin(self, name: str, args: list[object], span: Span) -> object:
        if name == "print":
            self.stdout.write(self._format(args[0]) + "\n")
            return None
        if name == "len":
            return len(str(args[0]))
        if name == "char_at":
            text, index = str(args[0]), int(args[1])
            if not 0 <= index < len(text):
                raise RuntimeFault(span, "X-VALUE-RANGE", "char_at index is out of range")
            return text[index]
        if name == "substring":
            text, start, end = str(args[0]), int(args[1]), int(args[2])
            if not 0 <= start <= end <= len(text):
                raise RuntimeFault(span, "X-VALUE-RANGE", "substring bounds are out of range")
            return text[start:end]
        if name == "ord":
            text = str(args[0])
            if len(text) != 1:
                raise RuntimeFault(span, "X-VALUE-RANGE", "ord needs exactly one character")
            return ord(text)
        if name == "chr":
            index = int(args[0])
            if not 0 <= index <= 0x10FFFF or 0xD800 <= index <= 0xDFFF:
                raise RuntimeFault(span, "X-VALUE-RANGE", "chr argument is not a Unicode scalar")
            return chr(index)
        if name == "utf8_len":
            return len(str(args[0]).encode("utf-8"))
        if name == "int_to_str":
            return str(int(args[0]))
        if name == "read_file":
            try:
                with (self.cwd / str(args[0])).open("r", encoding="utf-8", newline="") as handle:
                    return handle.read()
            except (OSError, UnicodeError) as error:
                raise RuntimeFault(span, "X-IO-READ", f"cannot read {args[0]}: {error}") from error
        if name == "write_file":
            try:
                with (self.cwd / str(args[0])).open("w", encoding="utf-8", newline="") as handle:
                    handle.write(str(args[1]))
            except (OSError, UnicodeError) as error:
                raise RuntimeFault(span, "X-IO-WRITE", f"cannot write {args[0]}: {error}") from error
            return None
        if name == "argc":
            return len(self.argv)
        if name == "arg":
            index = int(args[0])
            if not 0 <= index < len(self.argv):
                raise RuntimeFault(span, "X-VALUE-RANGE", "argument index is out of range")
            return self.argv[index]
        raise RuntimeFault(span, "X-RUNTIME-INTERNAL", f"unknown builtin {name}")

    @staticmethod
    def _format(value: object) -> str:
        if isinstance(value, bool):
            return "true" if value else "false"
        return str(value)
