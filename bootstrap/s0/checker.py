from __future__ import annotations

from dataclasses import dataclass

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
    VariantDecl,
    VariantPattern,
    While,
    WildcardPattern,
)
from .diagnostics import Span, XDiagnostic


PRIMITIVES = frozenset({"i64", "bool", "str", "void"})
BUILTINS: dict[str, tuple[tuple[str, ...], str]] = {
    "len": (("str",), "i64"),
    "char_at": (("str", "i64"), "str"),
    "substring": (("str", "i64", "i64"), "str"),
    "ord": (("str",), "i64"),
    "chr": (("i64",), "str"),
    "utf8_len": (("str",), "i64"),
    "int_to_str": (("i64",), "str"),
    "file_exists": (("str",), "bool"),
    "read_file": (("str",), "str"),
    "write_file": (("str", "str"), "void"),
    "argc": ((), "i64"),
    "arg": (("i64",), "str"),
    "print": ((), "void"),
    "push": ((), "void"),
    "foreign_i64": (("str", "[i64]"), "i64"),
}


@dataclass(frozen=True, slots=True)
class VarInfo:
    ty: str
    mutable: bool


class TypeChecker:
    def __init__(self, program: Program) -> None:
        self.program = program
        self.functions: dict[str, Function] = {}
        self.records = {record.name: record for record in program.records}
        self.enums = {enum.name: enum for enum in program.enums}
        self.scopes: list[dict[str, VarInfo]] = []
        self.return_type = "void"

    def _lookup(self, name: str) -> VarInfo | None:
        for scope in reversed(self.scopes):
            if name in scope:
                return scope[name]
        return None

    def _known_type(self, name: str) -> bool:
        return name == "void" or self._data_type(name)

    def _data_type(self, name: str) -> bool:
        if name in PRIMITIVES:
            return name != "void"
        if name in self.records or name in self.enums:
            return True
        if len(name) >= 2 and name[0] == "[" and name[-1] == "]":
            return self._data_type(name[1:-1])
        return False

    @staticmethod
    def _is_array_type(name: str) -> bool:
        return len(name) >= 2 and name[0] == "[" and name[-1] == "]"

    @staticmethod
    def _same(actual: str, expected: str, span: Span, context: str) -> None:
        if actual != expected:
            raise XDiagnostic(span, "X-TYPE-MISMATCH",
                              f"{context}: expected {expected}, found {actual}")

    def _variant(self, enum_name: str, variant_name: str, span: Span) -> VariantDecl:
        enum = self.enums[enum_name]
        for variant in enum.variants:
            if variant.name == variant_name:
                return variant
        raise XDiagnostic(span, "X-TYPE-UNKNOWN-VARIANT",
                          f"{enum_name} has no variant {variant_name}")

    def _is_enum_constructor_base(self, base: Expr) -> str | None:
        if isinstance(base, Name) and self._lookup(base.name) is None and base.name in self.enums:
            return base.name
        return None

    def check(self) -> None:
        if self.program.imports:
            raise XDiagnostic(self.program.imports[0].span, "X-MODULE-UNRESOLVED",
                              "imports must be resolved before type checking")
        seen_type_names: set[str] = set(PRIMITIVES)
        for record in self.program.records:
            if record.name in seen_type_names:
                raise XDiagnostic(record.span, "X-TYPE-DUPLICATE-TYPE",
                                  f"type {record.name} is already declared")
            seen_type_names.add(record.name)
        for enum in self.program.enums:
            if enum.name in seen_type_names:
                raise XDiagnostic(enum.span, "X-TYPE-DUPLICATE-TYPE",
                                  f"type {enum.name} is already declared")
            seen_type_names.add(enum.name)

        for record in self.program.records:
            fields: set[str] = set()
            for field in record.fields:
                if field.name in fields:
                    raise XDiagnostic(field.span, "X-TYPE-DUPLICATE-FIELD",
                                      f"record {record.name} has duplicate field {field.name}")
                fields.add(field.name)
                if not self._data_type(field.ty):
                    raise XDiagnostic(field.span, "X-TYPE-UNKNOWN-TYPE",
                                      f"field {field.name} has invalid type {field.ty}")
        for enum in self.program.enums:
            variants: set[str] = set()
            for variant in enum.variants:
                if variant.name in variants:
                    raise XDiagnostic(variant.span, "X-TYPE-DUPLICATE-VARIANT",
                                      f"enum {enum.name} has duplicate variant {variant.name}")
                variants.add(variant.name)
                for ty in variant.payload:
                    if not self._data_type(ty):
                        raise XDiagnostic(variant.span, "X-TYPE-UNKNOWN-TYPE",
                                          f"variant {enum.name}.{variant.name} has invalid payload type {ty}")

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
                if not self._data_type(param.ty):
                    raise XDiagnostic(param.span, "X-TYPE-UNKNOWN-TYPE",
                                      f"parameter {param.name} has invalid type {param.ty}")
            if not self._known_type(fn.return_type):
                raise XDiagnostic(fn.span, "X-TYPE-UNKNOWN-TYPE",
                                  f"function {fn.name} has unknown result type {fn.return_type}")
            self.functions[fn.name] = fn

        main = self.functions.get("main")
        missing_span = self.program.functions[0].span if self.program.functions else Span(0, 0, 1, 1)
        if main is None:
            raise XDiagnostic(missing_span, "X-TYPE-MISSING-MAIN", "program needs a main function")
        if main.params or main.return_type not in {"i64", "void"}:
            raise XDiagnostic(main.span, "X-TYPE-MAIN",
                              "main must take no parameters and return i64 or void")

        self._check_c_abi()
        for fn in self.program.functions:
            self._function(fn)

    def _c_export_value_type(self, ty: str) -> bool:
        if ty in {"i64", "bool"}:
            return True
        record = self.records.get(ty)
        if record is None or "." in ty:
            return False
        return (all(field.ty in {"i64", "bool"} for field in record.fields)
                and any(field.ty == "i64" for field in record.fields))

    def _check_c_abi(self) -> None:
        for fn in self.program.functions:
            if fn.exported and fn.external:
                raise XDiagnostic(fn.span, "X-TYPE-CABI",
                                  f"function {fn.name} cannot be both exported and external")
            if (fn.exported or fn.external) and fn.name == "main":
                raise XDiagnostic(fn.span, "X-TYPE-CABI", "main cannot be a C ABI function")
            if fn.external:
                for param in fn.params:
                    if param.ty != "i64":
                        raise XDiagnostic(param.span, "X-TYPE-CABI",
                                          f"C extern parameter {param.name} must be i64, found {param.ty}")
                if fn.return_type != "i64":
                    raise XDiagnostic(fn.span, "X-TYPE-CABI",
                                      f"C extern return type must be i64, found {fn.return_type}")
            elif fn.exported:
                for param in fn.params:
                    if not self._c_export_value_type(param.ty):
                        raise XDiagnostic(param.span, "X-TYPE-CABI",
                                          f"C export parameter {param.name} has unsupported type {param.ty}")
                if fn.return_type != "void" and not self._c_export_value_type(fn.return_type):
                    raise XDiagnostic(fn.span, "X-TYPE-CABI",
                                      f"C export return type {fn.return_type} is not supported")

    def _function(self, fn: Function) -> None:
        if fn.external:
            return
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
            if statement.annotation is not None:
                if not self._data_type(statement.annotation):
                    raise XDiagnostic(statement.span, "X-TYPE-UNKNOWN-TYPE",
                                      f"{statement.name} has invalid type {statement.annotation}")
            ty = self._expr(statement.expr, statement.annotation)
            if statement.annotation is not None:
                self._same(ty, statement.annotation, statement.expr.span,
                           f"initial value of {statement.name}")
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
            self._same(self._expr(statement.expr, info.ty), info.ty, statement.expr.span,
                       f"assignment to {statement.name}")
            return
        if isinstance(statement, IndexAssign):
            base_ty = self._expr(statement.target.base)
            if not self._is_array_type(base_ty):
                raise XDiagnostic(statement.target.span, "X-TYPE-INDEX",
                                  "only arrays can be indexed")
            self._same(self._expr(statement.target.index), "i64",
                       statement.target.index.span, "array index")
            element_ty = base_ty[1:-1]
            self._same(self._expr(statement.expr, element_ty), element_ty,
                       statement.expr.span, "array element assignment")
            return
        if isinstance(statement, Return):
            if statement.expr is None:
                self._same("void", self.return_type, statement.span, "return")
            else:
                actual = self._expr(statement.expr, self.return_type)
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

    def _expr(self, expression: Expr, expected: str | None = None) -> str:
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
                if left == "void":
                    raise XDiagnostic(expression.left.span, "X-TYPE-EQUALITY",
                                      f"{op} cannot compare void")
                self._same(right, left, expression.right.span, f"right operand of {op}")
                return "bool"
            raise XDiagnostic(expression.span, "X-TYPE-OPERATOR", f"unsupported operator {op}")
        if isinstance(expression, ArrayLit):
            if not expression.elements:
                if expected is not None and self._is_array_type(expected):
                    return expected
                raise XDiagnostic(expression.span, "X-TYPE-EMPTY-ARRAY",
                                  "empty array needs a type annotation")
            element_expected = expected[1:-1] if expected is not None and self._is_array_type(expected) else None
            element_type: str | None = None
            for element in expression.elements:
                actual = self._expr(element, element_expected)
                if element_type is None:
                    element_type = actual
                else:
                    self._same(actual, element_type, element.span, "array element")
            assert element_type is not None
            return f"[{element_type}]"
        if isinstance(expression, Index):
            base_ty = self._expr(expression.base)
            if not self._is_array_type(base_ty):
                raise XDiagnostic(expression.span, "X-TYPE-INDEX",
                                  "only arrays can be indexed")
            self._same(self._expr(expression.index), "i64", expression.index.span, "array index")
            return base_ty[1:-1]
        if isinstance(expression, Member):
            if isinstance(expression.base, Name) and self._is_enum_constructor_base(expression.base) is not None:
                enum_name = self._is_enum_constructor_base(expression.base)
                assert enum_name is not None
                variant = self._variant(enum_name, expression.name, expression.span)
                if variant.payload:
                    raise XDiagnostic(expression.span, "X-TYPE-CONSTRUCTOR",
                                      f"{enum_name}.{variant.name} requires {len(variant.payload)} arguments")
                return enum_name
            base_ty = self._expr(expression.base)
            record = self.records.get(base_ty)
            if record is None:
                raise XDiagnostic(expression.span, "X-TYPE-MEMBER",
                                  f"{base_ty} has no fields")
            for field in record.fields:
                if field.name == expression.name:
                    return field.ty
            raise XDiagnostic(expression.span, "X-TYPE-FIELD",
                              f"record {record.name} has no field {expression.name}")
        if isinstance(expression, RecordLit):
            record = self.records.get(expression.type_name)
            if record is None:
                raise XDiagnostic(expression.span, "X-TYPE-UNKNOWN-TYPE",
                                  f"unknown record type {expression.type_name}")
            field_types = {field.name: field.ty for field in record.fields}
            seen: set[str] = set()
            for init in expression.fields:
                if init.name in seen:
                    raise XDiagnostic(init.span, "X-TYPE-FIELD",
                                      f"field {init.name} is initialized twice")
                seen.add(init.name)
                if init.name not in field_types:
                    raise XDiagnostic(init.span, "X-TYPE-FIELD",
                                      f"record {record.name} has no field {init.name}")
                self._same(self._expr(init.expr, field_types[init.name]), field_types[init.name],
                           init.expr.span,
                           f"field {init.name}")
            missing = [name for name in field_types if name not in seen]
            if missing:
                raise XDiagnostic(expression.span, "X-TYPE-RECORD-FIELDS",
                                  f"{record.name} is missing fields: {', '.join(missing)}")
            return record.name
        if isinstance(expression, MatchExpr):
            return self._match(expression, expected)
        if isinstance(expression, Call):
            callee = expression.callee
            arg_exprs = expression.args
            if isinstance(callee, Member):
                enum_name = self._is_enum_constructor_base(callee.base)
                if enum_name is not None:
                    variant = self._variant(enum_name, callee.name, callee.span)
                    if len(arg_exprs) != len(variant.payload):
                        raise XDiagnostic(expression.span, "X-TYPE-CALL",
                                          f"{enum_name}.{variant.name} takes {len(variant.payload)} arguments, found {len(arg_exprs)}")
                    for index, (arg_expr, param_ty) in enumerate(zip(arg_exprs, variant.payload)):
                        actual = self._expr(arg_expr, param_ty)
                        self._same(actual, param_ty, arg_expr.span,
                                   f"argument {index + 1} of {enum_name}.{variant.name}")
                    return enum_name
                raise XDiagnostic(expression.span, "X-TYPE-CALL",
                                  "only named functions and enum constructors can be called")
            if not isinstance(callee, Name):
                raise XDiagnostic(expression.span, "X-TYPE-CALL",
                                  "only named functions and enum constructors can be called")
            name = callee.name
            if name == "print":
                if len(arg_exprs) != 1:
                    raise XDiagnostic(expression.span, "X-TYPE-CALL",
                                      "print takes exactly one argument")
                if self._expr(arg_exprs[0]) == "void":
                    raise XDiagnostic(expression.span, "X-TYPE-CALL", "print cannot print void")
                return "void"
            if name == "len":
                if len(arg_exprs) != 1:
                    raise XDiagnostic(expression.span, "X-TYPE-CALL",
                                      "len takes exactly one argument")
                value_ty = self._expr(arg_exprs[0])
                if value_ty != "str" and not self._is_array_type(value_ty):
                    raise XDiagnostic(arg_exprs[0].span, "X-TYPE-CALL",
                                      "len expects a str or an array")
                return "i64"
            if name == "push":
                if len(arg_exprs) != 2:
                    raise XDiagnostic(expression.span, "X-TYPE-CALL",
                                      "push takes exactly two arguments")
                array_ty = self._expr(arg_exprs[0])
                if not self._is_array_type(array_ty):
                    raise XDiagnostic(arg_exprs[0].span, "X-TYPE-CALL",
                                      "push expects an array")
                element_ty = array_ty[1:-1]
                self._same(self._expr(arg_exprs[1], element_ty), element_ty,
                           arg_exprs[1].span, "value passed to push")
                return "void"
            if name in BUILTINS:
                params, result = BUILTINS[name]
                if len(arg_exprs) != len(params):
                    raise XDiagnostic(expression.span, "X-TYPE-CALL",
                                      f"{name} takes {len(params)} arguments, found {len(arg_exprs)}")
                for index, (arg_expr, param_ty) in enumerate(zip(arg_exprs, params)):
                    actual = self._expr(arg_expr, param_ty)
                    self._same(actual, param_ty, arg_expr.span,
                               f"argument {index + 1} of {name}")
                return result
            fn = self.functions.get(name)
            if fn is None:
                raise XDiagnostic(expression.span, "X-TYPE-UNKNOWN-FUNCTION",
                                  f"unknown function {name}")
            if len(arg_exprs) != len(fn.params):
                raise XDiagnostic(expression.span, "X-TYPE-CALL",
                                  f"{name} takes {len(fn.params)} arguments, found {len(arg_exprs)}")
            for index, (arg_expr, param) in enumerate(zip(arg_exprs, fn.params)):
                actual = self._expr(arg_expr, param.ty)
                self._same(actual, param.ty, arg_expr.span,
                           f"argument {index + 1} of {name}")
            return fn.return_type
        raise XDiagnostic(expression.span, "X-TYPE-INTERNAL", "unknown expression node")

    def _match(self, expression: MatchExpr, expected: str | None = None) -> str:
        scrutinee = self._expr(expression.scrutinee)
        enum = self.enums.get(scrutinee)
        if enum is None:
            raise XDiagnostic(expression.scrutinee.span, "X-TYPE-MATCH",
                              "match requires an enum value")
        all_variants = {variant.name for variant in enum.variants}
        seen_variants: set[str] = set()
        wildcard_seen = False
        result_type: str | None = expected
        for arm in expression.arms:
            bindings: dict[str, str] = {}
            coverage = self._pattern(arm.pattern, scrutinee, bindings, top_level=True)
            if coverage == "*":
                wildcard_seen = True
            else:
                if coverage in seen_variants:
                    raise XDiagnostic(arm.pattern.span, "X-TYPE-UNREACHABLE",
                                      f"variant {scrutinee}.{coverage} is already covered")
                seen_variants.add(coverage)
            scope = {name: VarInfo(ty, False) for name, ty in bindings.items()}
            self.scopes.append(scope)
            arm_type = self._expr(arm.body, result_type)
            self.scopes.pop()
            if result_type is None:
                result_type = arm_type
            else:
                self._same(arm_type, result_type, arm.body.span, "match arm")
        if not wildcard_seen and seen_variants != all_variants:
            missing = sorted(all_variants - seen_variants)
            raise XDiagnostic(expression.span, "X-TYPE-NONEXHAUSTIVE",
                              f"match does not cover: {', '.join(missing)}")
        assert result_type is not None
        return result_type

    def _pattern(self, pattern: Pattern, expected: str, bindings: dict[str, str],
                 top_level: bool) -> str:
        if isinstance(pattern, WildcardPattern):
            return "*"
        if isinstance(pattern, BindPattern):
            if pattern.name in bindings:
                raise XDiagnostic(pattern.span, "X-TYPE-DUPLICATE-BINDING",
                                  f"pattern binds {pattern.name} more than once")
            bindings[pattern.name] = expected
            return "*"
        if isinstance(pattern, VariantPattern):
            if expected not in self.enums:
                raise XDiagnostic(pattern.span, "X-TYPE-MATCH",
                                  f"{expected} is not an enum")
            if pattern.enum_name != expected:
                raise XDiagnostic(pattern.span, "X-TYPE-PATTERN",
                                  f"pattern is for {pattern.enum_name}, value has type {expected}")
            if not top_level:
                raise XDiagnostic(pattern.span, "X-TYPE-PATTERN",
                                  "nested variant patterns are not supported yet; bind the field first")
            variant = self._variant(pattern.enum_name, pattern.variant, pattern.span)
            if len(pattern.args) != len(variant.payload):
                raise XDiagnostic(pattern.span, "X-TYPE-PATTERN",
                                  f"{pattern.enum_name}.{variant.name} has {len(variant.payload)} fields, pattern has {len(pattern.args)}")
            for subpattern, ty in zip(pattern.args, variant.payload):
                if isinstance(subpattern, WildcardPattern):
                    continue
                if isinstance(subpattern, BindPattern):
                    if subpattern.name in bindings:
                        raise XDiagnostic(subpattern.span, "X-TYPE-DUPLICATE-BINDING",
                                          f"pattern binds {subpattern.name} more than once")
                    bindings[subpattern.name] = ty
                    continue
                raise XDiagnostic(subpattern.span, "X-TYPE-PATTERN",
                                  "variant fields must be bound to a name or _")
            return variant.name
        raise XDiagnostic(pattern.span, "X-TYPE-INTERNAL", "unknown pattern node")


def check(program: Program) -> None:
    TypeChecker(program).check()
