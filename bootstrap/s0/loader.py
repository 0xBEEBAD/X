from __future__ import annotations

from dataclasses import dataclass, fields, is_dataclass, replace
from pathlib import Path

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
    If,
    Index,
    IndexAssign,
    IntLit,
    MatchExpr,
    Member,
    Name,
    Param,
    Pattern,
    Program,
    RecordLit,
    Return,
    Stmt,
    StrLit,
    Unary,
    VariantPattern,
    While,
)
from .checker import BUILTINS, PRIMITIVES
from .diagnostics import Span, XDiagnostic
from .lexer import tokenize
from .parser import parse


def _stamp_spans(value: object, source: str) -> object:
    if isinstance(value, Span):
        return replace(value, source=source)
    if is_dataclass(value) and not isinstance(value, type):
        for field in fields(value):
            setattr(value, field.name, _stamp_spans(getattr(value, field.name), source))
        return value
    if isinstance(value, list):
        return [_stamp_spans(item, source) for item in value]
    return value


@dataclass(eq=False, slots=True)
class LoadedModule:
    name: str
    ast: Program
    root: bool
    imports: dict[str, LoadedModule]
    import_spans: dict[str, Span]


@dataclass(frozen=True, slots=True)
class Exports:
    functions: dict[str, str]
    types: dict[str, str]


class Loader:
    def __init__(self, entry: Path) -> None:
        self.entry = entry
        self.modules: dict[Path, LoadedModule] = {}
        self.names: dict[str, Path] = {}
        self.active: set[Path] = set()
        self.exports: dict[LoadedModule, Exports] = {}
        self.enum_names: set[str] = set()

    @staticmethod
    def _canonical(module: LoadedModule, name: str) -> str:
        return name if module.root else f"{module.name}.{name}"

    def load(self) -> Program:
        self._load(self.entry, self.entry.stem, True, None)
        for module in self.modules.values():
            for enum in module.ast.enums:
                self.enum_names.add(self._canonical(module, enum.name))
        for module in self.modules.values():
            self.exports[module] = self._exports(module)
        for module in self.modules.values():
            self._link(module)
        program = Program()
        for module in self.modules.values():
            program.records.extend(module.ast.records)
            program.enums.extend(module.ast.enums)
            program.functions.extend(module.ast.functions)
        return program

    def _load(self, path: Path, name: str, root: bool, import_span: Span | None) -> LoadedModule:
        key = path.resolve()
        if key in self.active:
            span = import_span or Span(0, 0, 1, 1, str(path))
            raise XDiagnostic(span, "X-MODULE-CYCLE", f"import cycle through module {name}")
        if key in self.modules:
            module = self.modules[key]
            if module.name != name:
                span = import_span or Span(0, 0, 1, 1, str(path))
                raise XDiagnostic(span, "X-MODULE-NAME",
                                  f"{path} is already loaded as {module.name}, not {name}")
            return module
        if name in self.names and self.names[name] != key:
            span = import_span or Span(0, 0, 1, 1, str(path))
            raise XDiagnostic(span, "X-MODULE-NAME",
                              f"module name {name} is used by two different files")
        try:
            with path.open("r", encoding="utf-8", newline="") as handle:
                source = handle.read()
        except (OSError, UnicodeError) as error:
            span = Span(0, 0, 1, 1, str(path)) if root or import_span is None else import_span
            raise XDiagnostic(span, "X-MODULE-NOT-FOUND", f"cannot load module {name}: {error}") from error
        try:
            ast = parse(tokenize(source))
        except XDiagnostic as error:
            error.span = replace(error.span, source=str(path))
            raise
        _stamp_spans(ast, str(path))
        module = LoadedModule(name, ast, root, {}, {})
        self.modules[key] = module
        self.names[name] = key
        self.active.add(key)
        try:
            for declaration in ast.imports:
                if declaration.name in module.imports:
                    raise XDiagnostic(declaration.span, "X-MODULE-DUPLICATE-IMPORT",
                                      f"module {declaration.name} is imported twice")
                child_path = path.parent / f"{declaration.name}.x"
                if not child_path.is_file():
                    raise XDiagnostic(declaration.span, "X-MODULE-NOT-FOUND",
                                      f"cannot find module {declaration.name}: {child_path}")
                child = self._load(child_path, declaration.name, False, declaration.span)
                module.imports[declaration.name] = child
                module.import_spans[declaration.name] = declaration.span
        finally:
            self.active.remove(key)
        return module

    def _exports(self, module: LoadedModule) -> Exports:
        functions: dict[str, str] = {}
        types: dict[str, str] = {}
        for fn in module.ast.functions:
            if (fn.exported or fn.external) and not module.root:
                raise XDiagnostic(fn.span, "X-MODULE-C-ABI",
                                  "C ABI declarations must be in the entry module")
            if fn.public:
                if fn.name in functions:
                    raise XDiagnostic(fn.span, "X-MODULE-DUPLICATE-EXPORT",
                                      f"{fn.name} is exported twice by {module.name}")
                functions[fn.name] = self._canonical(module, fn.name)
        for record in module.ast.records:
            if record.public:
                if record.name in types:
                    raise XDiagnostic(record.span, "X-MODULE-DUPLICATE-EXPORT",
                                      f"{record.name} is exported twice by {module.name}")
                types[record.name] = self._canonical(module, record.name)
        for enum in module.ast.enums:
            if enum.public:
                if enum.name in types:
                    raise XDiagnostic(enum.span, "X-MODULE-DUPLICATE-EXPORT",
                                      f"{enum.name} is exported twice by {module.name}")
                types[enum.name] = self._canonical(module, enum.name)
        return Exports(functions, types)

    def _link(self, module: LoadedModule) -> None:
        functions = {fn.name: self._canonical(module, fn.name) for fn in module.ast.functions}
        types = {item.name: self._canonical(module, item.name)
                 for item in [*module.ast.records, *module.ast.enums]}
        for alias, child in module.imports.items():
            span = module.import_spans[alias]
            for name, canonical in self.exports[child].functions.items():
                if name in functions or name in BUILTINS:
                    raise XDiagnostic(span, "X-MODULE-CONFLICT",
                                      f"imported function {name} collides with an existing function")
                functions[name] = canonical
            for name, canonical in self.exports[child].types.items():
                if name in types or name in PRIMITIVES:
                    raise XDiagnostic(span, "X-MODULE-CONFLICT",
                                      f"imported type {name} collides with an existing type")
                types[name] = canonical
        self._check_value_names(module.ast, set(types))
        for fn in module.ast.functions:
            fn.name = functions[fn.name]
            for param in fn.params:
                param.ty = self._resolve_type(param.ty, types)
            fn.return_type = self._resolve_type(fn.return_type, types)
            fn.requires = [self._expr(item, functions, types) for item in fn.requires]
            self._block(fn.body, functions, types)
        for record in module.ast.records:
            record.name = self._canonical(module, record.name)
            for field in record.fields:
                field.ty = self._resolve_type(field.ty, types)
        for enum in module.ast.enums:
            enum.name = self._canonical(module, enum.name)
            for variant in enum.variants:
                variant.payload = [self._resolve_type(item, types) for item in variant.payload]

    def _check_value_names(self, value: object, type_names: set[str]) -> None:
        if isinstance(value, (Param, Binding, BindPattern)) and value.name in type_names:
            raise XDiagnostic(value.span, "X-MODULE-VALUE-NAME",
                              f"value name {value.name} collides with a type; rename it")
        if is_dataclass(value) and not isinstance(value, type):
            for field in fields(value):
                self._check_value_names(getattr(value, field.name), type_names)
        elif isinstance(value, list):
            for item in value:
                self._check_value_names(item, type_names)

    def _resolve_type(self, ty: str, types: dict[str, str]) -> str:
        if len(ty) >= 2 and ty[0] == "[" and ty[-1] == "]":
            return f"[{self._resolve_type(ty[1:-1], types)}]"
        return types.get(ty, ty)

    def _block(self, block: Block, functions: dict[str, str], types: dict[str, str]) -> None:
        for statement in block.statements:
            self._stmt(statement, functions, types)

    def _stmt(self, statement: Stmt, functions: dict[str, str], types: dict[str, str]) -> None:
        if isinstance(statement, Binding):
            if statement.annotation is not None:
                statement.annotation = self._resolve_type(statement.annotation, types)
            statement.expr = self._expr(statement.expr, functions, types)
        elif isinstance(statement, Assign):
            statement.expr = self._expr(statement.expr, functions, types)
        elif isinstance(statement, IndexAssign):
            statement.target = self._index(statement.target, functions, types)
            statement.expr = self._expr(statement.expr, functions, types)
        elif isinstance(statement, Return):
            if statement.expr is not None:
                statement.expr = self._expr(statement.expr, functions, types)
        elif isinstance(statement, ExprStmt):
            statement.expr = self._expr(statement.expr, functions, types)
        elif isinstance(statement, Block):
            self._block(statement, functions, types)
        elif isinstance(statement, If):
            statement.cond = self._expr(statement.cond, functions, types)
            self._block(statement.then, functions, types)
            if statement.otherwise is not None:
                self._block(statement.otherwise, functions, types)
        elif isinstance(statement, While):
            statement.cond = self._expr(statement.cond, functions, types)
            self._block(statement.body, functions, types)

    def _index(self, expression: Index, functions: dict[str, str], types: dict[str, str]) -> Index:
        expression.base = self._expr(expression.base, functions, types)
        expression.index = self._expr(expression.index, functions, types)
        return expression

    def _pattern(self, pattern: Pattern, functions: dict[str, str], types: dict[str, str]) -> Pattern:
        if isinstance(pattern, VariantPattern):
            pattern.enum_name = types.get(pattern.enum_name, pattern.enum_name)
            pattern.args = [self._pattern(item, functions, types) for item in pattern.args]
        return pattern

    def _expr(self, expression: Expr, functions: dict[str, str], types: dict[str, str]) -> Expr:
        if isinstance(expression, (IntLit, BoolLit, StrLit, Name)):
            return expression
        if isinstance(expression, Unary):
            expression.operand = self._expr(expression.operand, functions, types)
            return expression
        if isinstance(expression, Binary):
            expression.left = self._expr(expression.left, functions, types)
            expression.right = self._expr(expression.right, functions, types)
            return expression
        if isinstance(expression, ArrayLit):
            expression.elements = [self._expr(item, functions, types) for item in expression.elements]
            return expression
        if isinstance(expression, Index):
            return self._index(expression, functions, types)
        if isinstance(expression, Member):
            if (isinstance(expression.base, Name) and expression.base.name in types
                    and types[expression.base.name] in self.enum_names):
                expression.base.name = types[expression.base.name]
            else:
                expression.base = self._expr(expression.base, functions, types)
            return expression
        if isinstance(expression, RecordLit):
            expression.type_name = types.get(expression.type_name, expression.type_name)
            for field in expression.fields:
                field.expr = self._expr(field.expr, functions, types)
            return expression
        if isinstance(expression, MatchExpr):
            expression.scrutinee = self._expr(expression.scrutinee, functions, types)
            for arm in expression.arms:
                arm.pattern = self._pattern(arm.pattern, functions, types)
                arm.body = self._expr(arm.body, functions, types)
            return expression
        if isinstance(expression, Call):
            if isinstance(expression.callee, Name):
                expression.callee.name = functions.get(expression.callee.name, expression.callee.name)
            else:
                expression.callee = self._expr(expression.callee, functions, types)
            expression.args = [self._expr(item, functions, types) for item in expression.args]
            return expression
        return expression


def load(entry: Path) -> Program:
    return Loader(entry).load()
