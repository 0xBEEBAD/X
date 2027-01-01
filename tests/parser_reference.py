from __future__ import annotations

from bootstrap.s0.ast import (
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
    Function,
    If,
    ImportDecl,
    Index,
    IndexAssign,
    IntLit,
    MatchExpr,
    Member,
    Name,
    Pattern,
    Program,
    RecordDecl,
    RecordLit,
    Return,
    Stmt,
    StrLit,
    Unary,
    VariantPattern,
    While,
    WildcardPattern,
)
from bootstrap.s0.lexer import tokenize
from bootstrap.s0.parser import parse


_STRING_ESCAPES = {
    "\\": "\\\\",
    '"': '\\"',
    "\n": "\\n",
    "\t": "\\t",
    "\r": "\\r",
    "\0": "\\0",
}


def render_source(source: str) -> str:
    return render_program(parse(tokenize(source)))


def render_program(program: Program) -> str:
    declarations = [
        *(_render_import(declaration) for declaration in program.imports),
        *(_render_record(declaration) for declaration in program.records),
        *(_render_enum(declaration) for declaration in program.enums),
        *(_render_function(declaration) for declaration in program.functions),
    ]
    return _form("program", *declarations)


def _form(tag: str, *items: str) -> str:
    return "(" + " ".join((tag, *items)) + ")"


def _bool(value: bool) -> str:
    return "true" if value else "false"


def _escape(value: str) -> str:
    return "".join(_STRING_ESCAPES.get(char, char) for char in value)


def _render_import(declaration: ImportDecl) -> str:
    return _form("import", declaration.name)


def _render_record(declaration: RecordDecl) -> str:
    fields = [_form("field", field.name, field.ty) for field in declaration.fields]
    return _form("record", _bool(declaration.public), declaration.name, *fields)


def _render_enum(declaration: EnumDecl) -> str:
    variants = [
        _form("variant", variant.name, *variant.payload)
        for variant in declaration.variants
    ]
    return _form("enum", _bool(declaration.public), declaration.name, *variants)


def _render_function(function: Function) -> str:
    params = [_form("param", param.name, param.ty) for param in function.params]
    requires = [_render_expr(expr) for expr in function.requires]
    return _form(
        "fn",
        _bool(function.public),
        _bool(function.exported),
        _bool(function.external),
        function.name,
        _form("params", *params),
        _form("result", function.return_type),
        _form("requires", *requires),
        _form("body", _render_block(function.body)),
    )


def _render_block(block: Block) -> str:
    return _form("block", *(_render_stmt(statement) for statement in block.statements))


def _render_stmt(statement: Stmt) -> str:
    if isinstance(statement, Binding):
        tag = "var" if statement.mutable else "let"
        annotation = statement.annotation if statement.annotation is not None else "-"
        return _form(tag, statement.name, annotation, _render_expr(statement.expr))
    if isinstance(statement, Assign):
        return _form("=", statement.name, _render_expr(statement.expr))
    if isinstance(statement, IndexAssign):
        return _form(
            "set-index",
            _render_expr(statement.target.base),
            _render_expr(statement.target.index),
            _render_expr(statement.expr),
        )
    if isinstance(statement, Return):
        if statement.expr is None:
            return _form("return")
        return _form("return", _render_expr(statement.expr))
    if isinstance(statement, ExprStmt):
        return _form("expr", _render_expr(statement.expr))
    if isinstance(statement, Block):
        return _render_block(statement)
    if isinstance(statement, If):
        if statement.otherwise is None:
            return _form("if", _render_expr(statement.cond), _render_block(statement.then))
        return _form(
            "if",
            _render_expr(statement.cond),
            _render_block(statement.then),
            _render_block(statement.otherwise),
        )
    if isinstance(statement, While):
        return _form("while", _render_expr(statement.cond), _render_block(statement.body))
    raise TypeError(f"unsupported statement: {type(statement).__name__}")


def _render_expr(expr: Expr) -> str:
    if isinstance(expr, IntLit):
        return _form("int", str(expr.value))
    if isinstance(expr, BoolLit):
        return _form("bool", _bool(expr.value))
    if isinstance(expr, StrLit):
        return _form("str", f'"{_escape(expr.value)}"')
    if isinstance(expr, Name):
        return _form("name", expr.name)
    if isinstance(expr, Unary):
        return _form("unary", expr.op, _render_expr(expr.operand))
    if isinstance(expr, Binary):
        return _form("binary", expr.op, _render_expr(expr.left), _render_expr(expr.right))
    if isinstance(expr, Call):
        return _form("call", _render_expr(expr.callee), *(_render_expr(arg) for arg in expr.args))
    if isinstance(expr, Member):
        return _form("member", _render_expr(expr.base), expr.name)
    if isinstance(expr, Index):
        return _form("index", _render_expr(expr.base), _render_expr(expr.index))
    if isinstance(expr, RecordLit):
        fields = [_form("field", field.name, _render_expr(field.expr)) for field in expr.fields]
        return _form("record-lit", expr.type_name, *fields)
    if isinstance(expr, ArrayLit):
        return _form("array", *(_render_expr(element) for element in expr.elements))
    if isinstance(expr, MatchExpr):
        arms = [
            _form("arm", _render_pattern(arm.pattern), _render_expr(arm.body))
            for arm in expr.arms
        ]
        return _form("match", _render_expr(expr.scrutinee), *arms)
    raise TypeError(f"unsupported expression: {type(expr).__name__}")


def _render_pattern(pattern: Pattern) -> str:
    if isinstance(pattern, WildcardPattern):
        return "_"
    if isinstance(pattern, BindPattern):
        return _form("bind", pattern.name)
    if isinstance(pattern, VariantPattern):
        return _form(
            "variant",
            pattern.enum_name,
            pattern.variant,
            *(_render_pattern(arg) for arg in pattern.args),
        )
    raise TypeError(f"unsupported pattern: {type(pattern).__name__}")
