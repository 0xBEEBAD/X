from __future__ import annotations

from dataclasses import dataclass, field

from .diagnostics import Span


class Expr:
    span: Span


class Stmt:
    span: Span


@dataclass(slots=True)
class IntLit(Expr):
    value: int
    span: Span


@dataclass(slots=True)
class BoolLit(Expr):
    value: bool
    span: Span


@dataclass(slots=True)
class StrLit(Expr):
    value: str
    span: Span


@dataclass(slots=True)
class Name(Expr):
    name: str
    span: Span


@dataclass(slots=True)
class Unary(Expr):
    op: str
    operand: Expr
    span: Span


@dataclass(slots=True)
class Binary(Expr):
    op: str
    left: Expr
    right: Expr
    span: Span


@dataclass(slots=True)
class Call(Expr):
    name: str
    args: list[Expr]
    span: Span


@dataclass(slots=True)
class Binding(Stmt):
    name: str
    expr: Expr
    mutable: bool
    span: Span


@dataclass(slots=True)
class Assign(Stmt):
    name: str
    expr: Expr
    span: Span


@dataclass(slots=True)
class Return(Stmt):
    expr: Expr | None
    span: Span


@dataclass(slots=True)
class ExprStmt(Stmt):
    expr: Expr
    span: Span


@dataclass(slots=True)
class Block(Stmt):
    statements: list[Stmt]
    span: Span


@dataclass(slots=True)
class If(Stmt):
    cond: Expr
    then: Block
    otherwise: Block | None
    span: Span


@dataclass(slots=True)
class While(Stmt):
    cond: Expr
    body: Block
    span: Span


@dataclass(slots=True)
class Param:
    name: str
    ty: str
    span: Span


@dataclass(slots=True)
class Function:
    name: str
    params: list[Param]
    return_type: str
    requires: list[Expr]
    body: Block
    span: Span


@dataclass(slots=True)
class Program:
    functions: list[Function] = field(default_factory=list)
