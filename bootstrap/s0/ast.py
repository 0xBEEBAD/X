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
    callee: Expr
    args: list[Expr]
    span: Span


@dataclass(slots=True)
class Member(Expr):
    base: Expr
    name: str
    span: Span


@dataclass(slots=True)
class FieldInit:
    name: str
    expr: Expr
    span: Span


@dataclass(slots=True)
class RecordLit(Expr):
    type_name: str
    fields: list[FieldInit]
    span: Span


@dataclass(slots=True)
class ArrayLit(Expr):
    elements: list[Expr]
    span: Span


@dataclass(slots=True)
class Index(Expr):
    base: Expr
    index: Expr
    span: Span


class Pattern:
    span: Span


@dataclass(slots=True)
class WildcardPattern(Pattern):
    span: Span


@dataclass(slots=True)
class BindPattern(Pattern):
    name: str
    span: Span


@dataclass(slots=True)
class VariantPattern(Pattern):
    enum_name: str
    variant: str
    args: list[Pattern]
    span: Span


@dataclass(slots=True)
class MatchArm:
    pattern: Pattern
    body: Expr
    span: Span


@dataclass(slots=True)
class MatchExpr(Expr):
    scrutinee: Expr
    arms: list[MatchArm]
    span: Span


@dataclass(slots=True)
class Binding(Stmt):
    name: str
    annotation: str | None
    expr: Expr
    mutable: bool
    span: Span


@dataclass(slots=True)
class Assign(Stmt):
    name: str
    expr: Expr
    span: Span


@dataclass(slots=True)
class IndexAssign(Stmt):
    target: Index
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
    public: bool = False
    exported: bool = False
    external: bool = False


@dataclass(slots=True)
class FieldDecl:
    name: str
    ty: str
    span: Span


@dataclass(slots=True)
class RecordDecl:
    name: str
    fields: list[FieldDecl]
    span: Span
    public: bool = False


@dataclass(slots=True)
class VariantDecl:
    name: str
    payload: list[str]
    span: Span


@dataclass(slots=True)
class EnumDecl:
    name: str
    variants: list[VariantDecl]
    span: Span
    public: bool = False


@dataclass(slots=True)
class ImportDecl:
    name: str
    span: Span


@dataclass(slots=True)
class Program:
    imports: list[ImportDecl] = field(default_factory=list)
    records: list[RecordDecl] = field(default_factory=list)
    enums: list[EnumDecl] = field(default_factory=list)
    functions: list[Function] = field(default_factory=list)
