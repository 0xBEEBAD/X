from __future__ import annotations

import io
import ctypes
import os
from dataclasses import dataclass
from pathlib import Path
from typing import TextIO

from .ast import (
    ArrayLit,
    Assign,
    Binary,
    BindPattern,
    Binding,
    Block,
    BoolLit,
    Call,
    Expr,
    ExprStmt,
    Function,
    If,
    Index,
    IndexAssign,
    IntLit,
    MatchExpr,
    Member,
    Name,
    Pattern,
    Program,
    RecordLit,
    Return,
    Stmt,
    StrLit,
    Unary,
    VariantPattern,
    While,
    WildcardPattern,
)
from .checker import BUILTINS
from .diagnostics import RuntimeFault, Span


I64_MIN = -(1 << 63)
I64_MAX = (1 << 63) - 1


@dataclass(slots=True)
class RecordValue:
    type_name: str
    fields: dict[str, object]


@dataclass(slots=True)
class EnumValue:
    enum_name: str
    variant: str
    values: tuple[object, ...]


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
        self.records = {record.name: record for record in program.records}
        self.enums = {enum.name: enum for enum in program.enums}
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
        if fn.external:
            return self._foreign_call(fn.name, [int(arg) for arg in args], call_span)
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

    def _foreign_call(self, name: str, args: list[int], span: Span) -> int:
        if len(args) > 8:
            raise RuntimeFault(span, "X-FOREIGN-CALL", "foreign function has too many arguments")
        library_path = os.environ.get("X_FOREIGN_LIB", "")
        if not library_path:
            raise RuntimeFault(span, "X-FOREIGN-CALL", "foreign library is not configured")
        try:
            library = ctypes.CDLL(library_path)
        except OSError as error:
            raise RuntimeFault(span, "X-FOREIGN-CALL", "cannot load foreign library") from error
        try:
            function = getattr(library, name)
        except AttributeError as error:
            raise RuntimeFault(span, "X-FOREIGN-CALL",
                               f"cannot find foreign helper {name}") from error
        prototype = ctypes.CFUNCTYPE(ctypes.c_int64, *([ctypes.c_int64] * len(args)))
        try:
            return int(prototype(function)(*args))
        except (TypeError, ValueError, OSError) as error:
            raise RuntimeFault(span, "X-FOREIGN-CALL",
                               f"cannot call foreign helper {name}") from error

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
        if isinstance(statement, IndexAssign):
            base_value = self._eval(statement.target.base, env)
            index_value = self._eval(statement.target.index, env)
            if not isinstance(base_value, list):
                raise RuntimeFault(statement.target.span, "X-RUNTIME-INDEX",
                                   "indexed assignment needs an array")
            index = int(index_value)
            if not 0 <= index < len(base_value):
                raise RuntimeFault(statement.target.span, "X-INDEX-BOUNDS",
                                   "array index is out of range")
            base_value[index] = self._eval(statement.expr, env)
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
        if isinstance(expression, ArrayLit):
            return [self._eval(element, env) for element in expression.elements]
        if isinstance(expression, Index):
            base_value = self._eval(expression.base, env)
            index = int(self._eval(expression.index, env))
            if not isinstance(base_value, list):
                raise RuntimeFault(expression.span, "X-RUNTIME-INDEX",
                                   "only arrays can be indexed")
            if not 0 <= index < len(base_value):
                raise RuntimeFault(expression.span, "X-INDEX-BOUNDS",
                                   "array index is out of range")
            return base_value[index]
        if isinstance(expression, Member):
            base_value: object | None = None
            enum_name: str | None = None
            if isinstance(expression.base, Name):
                try:
                    base_value = env.lookup(expression.base.name)
                except KeyError:
                    if expression.base.name in self.enums:
                        enum_name = expression.base.name
            else:
                base_value = self._eval(expression.base, env)
            if enum_name is not None:
                enum = self.enums[enum_name]
                if not any(variant.name == expression.name and not variant.payload
                           for variant in enum.variants):
                    raise RuntimeFault(expression.span, "X-RUNTIME-CONSTRUCTOR",
                                       f"unknown zero-argument variant {enum_name}.{expression.name}")
                return EnumValue(enum_name, expression.name, ())
            if not isinstance(base_value, RecordValue):
                raise RuntimeFault(expression.span, "X-RUNTIME-MEMBER",
                                   f"value has no field {expression.name}")
            try:
                return base_value.fields[expression.name]
            except KeyError as error:
                raise RuntimeFault(expression.span, "X-RUNTIME-MEMBER",
                                   f"{base_value.type_name} has no field {expression.name}") from error
        if isinstance(expression, RecordLit):
            record = self.records[expression.type_name]
            values = {init.name: self._eval(init.expr, env) for init in expression.fields}
            ordered = {field.name: values[field.name] for field in record.fields}
            return RecordValue(record.name, ordered)
        if isinstance(expression, MatchExpr):
            value = self._eval(expression.scrutinee, env)
            for arm in expression.arms:
                bindings: dict[str, object] = {}
                if self._match_pattern(arm.pattern, value, bindings):
                    arm_env = Env(env)
                    for name, bound in bindings.items():
                        arm_env.define(name, bound)
                    return self._eval(arm.body, arm_env)
            raise RuntimeFault(expression.span, "X-RUNTIME-MATCH", "no match arm matched")
        if isinstance(expression, Call):
            args = [self._eval(arg, env) for arg in expression.args]
            if isinstance(expression.callee, Member):
                enum_name: str | None = None
                base = expression.callee.base
                if isinstance(base, Name):
                    try:
                        env.lookup(base.name)
                    except KeyError:
                        if base.name in self.enums:
                            enum_name = base.name
                if enum_name is None:
                    raise RuntimeFault(expression.span, "X-RUNTIME-CALL",
                                       "only named functions and enum constructors can be called")
                enum = self.enums[enum_name]
                variant = next((item for item in enum.variants
                                if item.name == expression.callee.name), None)
                if variant is None or len(variant.payload) != len(args):
                    raise RuntimeFault(expression.span, "X-RUNTIME-CALL",
                                       f"bad constructor call {enum_name}.{expression.callee.name}")
                return EnumValue(enum_name, variant.name, tuple(args))
            if not isinstance(expression.callee, Name):
                raise RuntimeFault(expression.span, "X-RUNTIME-CALL",
                                   "only named functions and enum constructors can be called")
            name = expression.callee.name
            if name in BUILTINS:
                return self._builtin(name, args, expression.span)
            fn = self.functions.get(name)
            if fn is None:
                raise RuntimeFault(expression.span, "X-RUNTIME-FUNCTION",
                                   f"unknown function {name}")
            return self._call_user(fn, args, expression.span)
        raise RuntimeFault(expression.span, "X-RUNTIME-INTERNAL", "unknown expression node")

    def _match_pattern(self, pattern: Pattern, value: object,
                       bindings: dict[str, object]) -> bool:
        if isinstance(pattern, WildcardPattern):
            return True
        if isinstance(pattern, BindPattern):
            bindings[pattern.name] = value
            return True
        if isinstance(pattern, VariantPattern):
            if not isinstance(value, EnumValue):
                return False
            if value.enum_name != pattern.enum_name or value.variant != pattern.variant:
                return False
            if len(value.values) != len(pattern.args):
                return False
            for subpattern, subvalue in zip(pattern.args, value.values):
                if not self._match_pattern(subpattern, subvalue, bindings):
                    return False
            return True
        return False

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
            return len(args[0])
        if name == "push":
            array = args[0]
            if not isinstance(array, list):
                raise RuntimeFault(span, "X-RUNTIME-INDEX", "push expects an array")
            array.append(args[1])
            return None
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
        if name == "file_exists":
            try:
                return (self.cwd / str(args[0])).is_file()
            except OSError:
                return False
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
        if name == "foreign_i64":
            return self._foreign_call(str(args[0]), [int(item) for item in args[1]], span)
        raise RuntimeFault(span, "X-RUNTIME-INTERNAL", f"unknown builtin {name}")

    @staticmethod
    def _format(value: object, nested: bool = False) -> str:
        if isinstance(value, bool):
            return "true" if value else "false"
        if isinstance(value, RecordValue):
            fields = ", ".join(f"{name}: {Interpreter._format(item, True)}"
                               for name, item in value.fields.items())
            return f"{value.type_name} {{ {fields} }}"
        if isinstance(value, EnumValue):
            if not value.values:
                return f"{value.enum_name}.{value.variant}"
            items = ", ".join(Interpreter._format(item, True) for item in value.values)
            return f"{value.enum_name}.{value.variant}({items})"
        if isinstance(value, list):
            return "[" + ", ".join(Interpreter._format(item, True) for item in value) + "]"
        return str(value)
