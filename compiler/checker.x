import loader
import syntax

pub record CheckIssue(code: str, message: str, line: i64, column: i64, source: str)

pub enum CheckResult {
    Checked(ProgramNode),
    Failed(CheckIssue)
}

record CheckState(program: ProgramNode, error_code: [str], error_message: [str], error_line: [i64], error_column: [i64], error_source: [str])

record VarBinding(name: str, ty: str, mutable: bool)

enum EnvLink {
    NoEnv,
    Linked(Env)
}

record Env(bindings: [VarBinding], parent: EnvLink)

enum VarLookup {
    NoVar,
    FoundVar(VarBinding)
}

enum RecordLookup {
    NoRecord,
    FoundRecord(RecordDeclNode)
}

enum EnumLookup {
    NoEnum,
    FoundEnum(EnumDeclNode)
}

enum VariantLookup {
    NoVariant,
    FoundVariant(VariantDeclNode)
}

enum FunctionLookup {
    NoFunction,
    FoundFunction(FunctionNode)
}

enum FieldLookup {
    NoField,
    FoundField(FieldDeclNode)
}

record BuiltinSig(name: str, params: [str], result: str)

enum BuiltinLookup {
    NoBuiltin,
    FoundBuiltin(BuiltinSig)
}

fn zero_span() SourceSpan {
    return SourceSpan(start: 0, end: 0, line: 0, column: 0, source: "")
}

fn fail(state: CheckState, code: str, message: str, span: SourceSpan) void {
    if state.error_code[0] == "" {
        state.error_code[0] = code
        state.error_message[0] = message
        state.error_line[0] = span.line
        state.error_column[0] = span.column
        state.error_source[0] = span.source
    }
}

fn has_error(state: CheckState) bool {
    return state.error_code[0] != ""
}

fn same(state: CheckState, actual: str, expected: str, span: SourceSpan, context: str) void {
    if actual != expected {
        fail(state, "X-TYPE-MISMATCH", context + ": expected " + expected + ", found " + actual, span)
    }
}

fn contains(items: [str], value: str) bool {
    var i = 0
    while i < len(items) {
        if items[i] == value {
            return true
        }
        i = i + 1
    }
    return false
}

fn is_array_type(ty: str) bool {
    return len(ty) >= 2 and char_at(ty, 0) == "[" and char_at(ty, len(ty) - 1) == "]"
}

fn array_inner(ty: str) str {
    return substring(ty, 1, len(ty) - 1)
}

fn lookup_record(program: ProgramNode, name: str) RecordLookup {
    var i = 0
    while i < len(program.records) {
        let item = program.records[i]
        if item.name == name {
            return RecordLookup.FoundRecord(item)
        }
        i = i + 1
    }
    return RecordLookup.NoRecord
}

fn lookup_enum(program: ProgramNode, name: str) EnumLookup {
    var i = 0
    while i < len(program.enums) {
        let item = program.enums[i]
        if item.name == name {
            return EnumLookup.FoundEnum(item)
        }
        i = i + 1
    }
    return EnumLookup.NoEnum
}

fn lookup_variant(decl: EnumDeclNode, name: str) VariantLookup {
    var i = 0
    while i < len(decl.variants) {
        let item = decl.variants[i]
        if item.name == name {
            return VariantLookup.FoundVariant(item)
        }
        i = i + 1
    }
    return VariantLookup.NoVariant
}

fn lookup_field(decl: RecordDeclNode, name: str) FieldLookup {
    var i = 0
    while i < len(decl.fields) {
        let item = decl.fields[i]
        if item.name == name {
            return FieldLookup.FoundField(item)
        }
        i = i + 1
    }
    return FieldLookup.NoField
}

fn lookup_function(program: ProgramNode, name: str) FunctionLookup {
    var i = 0
    while i < len(program.functions) {
        let item = program.functions[i]
        if item.name == name {
            return FunctionLookup.FoundFunction(item)
        }
        i = i + 1
    }
    return FunctionLookup.NoFunction
}

fn empty_record_decl() RecordDeclNode {
    return RecordDeclNode(name: "", fields: [], span: zero_span(), public: false)
}

fn empty_enum_decl() EnumDeclNode {
    return EnumDeclNode(name: "", variants: [], span: zero_span(), public: false)
}

fn empty_function_node() FunctionNode {
    return FunctionNode(name: "", params: [], return_type: "void", conditions: [], body: BlockNode(statements: [], span: zero_span()), span: zero_span(), public: false, exported: false, external: false)
}

fn empty_variant_decl() VariantDeclNode {
    return VariantDeclNode(name: "", payload: [], span: zero_span())
}

fn record_decl_of(state: CheckState, name: str) RecordDeclNode {
    return match lookup_record(state.program, name) {
        RecordLookup.FoundRecord(decl) => decl,
        RecordLookup.NoRecord => empty_record_decl()
    }
}

fn enum_decl_of(state: CheckState, name: str) EnumDeclNode {
    return match lookup_enum(state.program, name) {
        EnumLookup.FoundEnum(decl) => decl,
        EnumLookup.NoEnum => empty_enum_decl()
    }
}

fn has_record(state: CheckState, name: str) bool {
    return record_decl_of(state, name).name != ""
}

fn has_enum(state: CheckState, name: str) bool {
    return enum_decl_of(state, name).name != ""
}

fn variant_of(state: CheckState, enum_name: str, variant_name: str, span: SourceSpan) VariantDeclNode {
    let decl = enum_decl_of(state, enum_name)
    return match lookup_variant(decl, variant_name) {
        VariantLookup.FoundVariant(variant) => variant,
        VariantLookup.NoVariant => missing_variant(state, enum_name, variant_name, span)
    }
}

fn missing_variant(state: CheckState, enum_name: str, variant_name: str, span: SourceSpan) VariantDeclNode {
    fail(state, "X-TYPE-UNKNOWN-VARIANT", enum_name + " has no variant " + variant_name, span)
    return empty_variant_decl()
}

fn function_of(state: CheckState, name: str, span: SourceSpan) FunctionNode {
    return match lookup_function(state.program, name) {
        FunctionLookup.FoundFunction(func) => func,
        FunctionLookup.NoFunction => missing_function(state, name, span)
    }
}

fn missing_function(state: CheckState, name: str, span: SourceSpan) FunctionNode {
    fail(state, "X-TYPE-UNKNOWN-FUNCTION", "unknown function " + name, span)
    return empty_function_node()
}

fn data_type(state: CheckState, ty: str) bool {
    if ty == "i64" or ty == "bool" or ty == "str" {
        return true
    }
    if is_array_type(ty) {
        return data_type(state, array_inner(ty))
    }
    return has_record(state, ty) or has_enum(state, ty)
}

fn known_type(state: CheckState, ty: str) bool {
    return ty == "void" or data_type(state, ty)
}

fn builtin_names() [str] {
    return ["len", "char_at", "substring", "ord", "chr", "utf8_len", "int_to_str",
            "file_exists", "read_file", "write_file", "argc", "arg", "print", "push", "foreign_i64"]
}

fn builtin_sigs() [BuiltinSig] {
    return [
        BuiltinSig(name: "char_at", params: ["str", "i64"], result: "str"),
        BuiltinSig(name: "substring", params: ["str", "i64", "i64"], result: "str"),
        BuiltinSig(name: "ord", params: ["str"], result: "i64"),
        BuiltinSig(name: "chr", params: ["i64"], result: "str"),
        BuiltinSig(name: "utf8_len", params: ["str"], result: "i64"),
        BuiltinSig(name: "int_to_str", params: ["i64"], result: "str"),
        BuiltinSig(name: "file_exists", params: ["str"], result: "bool"),
        BuiltinSig(name: "read_file", params: ["str"], result: "str"),
        BuiltinSig(name: "write_file", params: ["str", "str"], result: "void"),
        BuiltinSig(name: "argc", params: [], result: "i64"),
        BuiltinSig(name: "arg", params: ["i64"], result: "str"),
        BuiltinSig(name: "foreign_i64", params: ["str", "[i64]"], result: "i64")
    ]
}

fn has_dot(text: str) bool {
    var i = 0
    while i < len(text) {
        if char_at(text, i) == "." {
            return true
        }
        i = i + 1
    }
    return false
}

fn c_export_value_type(state: CheckState, ty: str) bool {
    if ty == "i64" or ty == "bool" {
        return true
    }
    if has_dot(ty) or not has_record(state, ty) {
        return false
    }
    let decl = record_decl_of(state, ty)
    var has_int = false
    var i = 0
    while i < len(decl.fields) {
        let field_ty = decl.fields[i].ty
        if field_ty == "i64" {
            has_int = true
        } else if field_ty != "bool" {
            return false
        }
        i = i + 1
    }
    return has_int
}

fn check_c_abi(state: CheckState) void {
    let program = state.program
    var i = 0
    while i < len(program.functions) {
        let func = program.functions[i]
        if func.exported and func.external {
            fail(state, "X-TYPE-CABI", "function " + func.name + " cannot be both exported and external", func.span)
            return
        }
        if (func.exported or func.external) and func.name == "main" {
            fail(state, "X-TYPE-CABI", "main cannot be a C ABI function", func.span)
            return
        }
        if func.external {
            var j = 0
            while j < len(func.params) {
                let param = func.params[j]
                if param.ty != "i64" {
                    fail(state, "X-TYPE-CABI", "C extern parameter " + param.name + " must be i64, found " + param.ty,
                         param.span)
                    return
                }
                j = j + 1
            }
            if func.return_type != "i64" {
                fail(state, "X-TYPE-CABI", "C extern return type must be i64, found " + func.return_type, func.span)
                return
            }
        } else if func.exported {
            var j = 0
            while j < len(func.params) {
                let param = func.params[j]
                if not c_export_value_type(state, param.ty) {
                    fail(state, "X-TYPE-CABI",
                         "C export parameter " + param.name + " has unsupported type " + param.ty, param.span)
                    return
                }
                j = j + 1
            }
            if func.return_type != "void" and not c_export_value_type(state, func.return_type) {
                fail(state, "X-TYPE-CABI", "C export return type " + func.return_type + " is not supported", func.span)
                return
            }
        }
        i = i + 1
    }
}

fn lookup_builtin(name: str) BuiltinLookup {
    let signatures = builtin_sigs()
    var i = 0
    while i < len(signatures) {
        let signature = signatures[i]
        if signature.name == name {
            return BuiltinLookup.FoundBuiltin(signature)
        }
        i = i + 1
    }
    return BuiltinLookup.NoBuiltin
}

fn make_param_env(params: [ParamNode]) Env {
    let bindings: [VarBinding] = []
    var i = 0
    while i < len(params) {
        let param = params[i]
        push(bindings, VarBinding(name: param.name, ty: param.ty, mutable: false))
        i = i + 1
    }
    return Env(bindings: bindings, parent: EnvLink.NoEnv)
}

fn child_env(parent: Env) Env {
    return Env(bindings: [], parent: EnvLink.Linked(parent))
}

fn add_binding(env: Env, name: str, ty: str, mutable: bool) void {
    push(env.bindings, VarBinding(name: name, ty: ty, mutable: mutable))
}

fn current_has_binding(env: Env, name: str) bool {
    var i = 0
    while i < len(env.bindings) {
        if env.bindings[i].name == name {
            return true
        }
        i = i + 1
    }
    return false
}

fn bindings_contain(bindings: [VarBinding], name: str) bool {
    var i = 0
    while i < len(bindings) {
        if bindings[i].name == name {
            return true
        }
        i = i + 1
    }
    return false
}

fn lookup_var(env: Env, name: str) VarLookup {
    var i = len(env.bindings) - 1
    while i >= 0 {
        let binding = env.bindings[i]
        if binding.name == name {
            return VarLookup.FoundVar(binding)
        }
        i = i - 1
    }
    return match env.parent {
        EnvLink.NoEnv => VarLookup.NoVar,
        EnvLink.Linked(parent) => lookup_var(parent, name)
    }
}

fn compare_strings(left: str, right: str) i64 {
    let left_len = len(left)
    let right_len = len(right)
    var limit = left_len
    if right_len < limit {
        limit = right_len
    }
    var i = 0
    while i < limit {
        let a = ord(char_at(left, i))
        let b = ord(char_at(right, i))
        if a < b {
            return -1
        } else if a > b {
            return 1
        }
        i = i + 1
    }
    if left_len < right_len {
        return -1
    } else if left_len > right_len {
        return 1
    }
    return 0
}

fn sort_strings(items: [str]) void {
    var i = 0
    while i < len(items) {
        var j = i + 1
        while j < len(items) {
            if compare_strings(items[j], items[i]) < 0 {
                let swap = items[i]
                items[i] = items[j]
                items[j] = swap
            }
            j = j + 1
        }
        i = i + 1
    }
}

fn join_strings(items: [str], separator: str) str {
    var out = ""
    var i = 0
    while i < len(items) {
        if i > 0 {
            out = out + separator
        }
        out = out + items[i]
        i = i + 1
    }
    return out
}

fn bind_pattern(state: CheckState, bindings: [VarBinding], name: str, ty: str, span: SourceSpan) str {
    if bindings_contain(bindings, name) {
        fail(state, "X-TYPE-DUPLICATE-BINDING", "pattern binds " + name + " more than once", span)
        return "*"
    }
    push(bindings, VarBinding(name: name, ty: ty, mutable: false))
    return "*"
}

fn invalid_subpattern(state: CheckState, span: SourceSpan) str {
    fail(state, "X-TYPE-PATTERN", "variant fields must be bound to a name or _", span)
    return ""
}

fn check_subpattern(state: CheckState, bindings: [VarBinding], arg: PatternNode, ty: str) str {
    return match arg.kind {
        PatternKind.Wildcard => "*",
        PatternKind.Bind(name) => bind_pattern(state, bindings, name, ty, arg.span),
        PatternKind.Variant(enum_name, variant_name, nested) => invalid_subpattern(state, arg.span)
    }
}

fn check_variant_pattern(state: CheckState, span: SourceSpan, enum_name: str, variant_name: str,
                         args: [PatternNode], expected: str, bindings: [VarBinding], top_level: bool) str {
    if not has_enum(state, expected) {
        fail(state, "X-TYPE-MATCH", expected + " is not an enum", span)
        return ""
    }
    if enum_name != expected {
        fail(state, "X-TYPE-PATTERN", "pattern is for " + enum_name + ", value has type " + expected, span)
        return ""
    }
    if not top_level {
        fail(state, "X-TYPE-PATTERN", "nested variant patterns are not supported yet; bind the field first", span)
        return ""
    }
    let variant = variant_of(state, enum_name, variant_name, span)
    if has_error(state) {
        return ""
    }
    if len(args) != len(variant.payload) {
        fail(state, "X-TYPE-PATTERN",
             enum_name + "." + variant.name + " has " + int_to_str(len(variant.payload))
             + " fields, pattern has " + int_to_str(len(args)), span)
        return ""
    }
    var i = 0
    while i < len(args) {
        check_subpattern(state, bindings, args[i], variant.payload[i])
        if has_error(state) {
            return ""
        }
        i = i + 1
    }
    return variant.name
}

fn check_pattern(state: CheckState, pattern: PatternNode, expected: str,
                 bindings: [VarBinding], top_level: bool) str {
    return match pattern.kind {
        PatternKind.Wildcard => "*",
        PatternKind.Bind(name) => bind_pattern(state, bindings, name, expected, pattern.span),
        PatternKind.Variant(enum_name, variant_name, args) =>
            check_variant_pattern(state, pattern.span, enum_name, variant_name, args, expected, bindings, top_level)
    }
}

fn enum_constructor_base(state: CheckState, env: Env, base: ExprNode) str {
    return match base.kind {
        ExprKind.Name(name) => constructor_base_name(state, env, name),
        _ => ""
    }
}

fn constructor_base_name(state: CheckState, env: Env, name: str) str {
    return match lookup_var(env, name) {
        VarLookup.FoundVar(binding) => "",
        VarLookup.NoVar => match lookup_enum(state.program, name) {
            EnumLookup.FoundEnum(decl) => decl.name,
            EnumLookup.NoEnum => ""
        }
    }
}

fn zero_variant_member(state: CheckState, enum_name: str, variant_name: str, span: SourceSpan) str {
    let variant = variant_of(state, enum_name, variant_name, span)
    if has_error(state) {
        return ""
    }
    if len(variant.payload) > 0 {
        fail(state, "X-TYPE-CONSTRUCTOR",
             enum_name + "." + variant.name + " requires " + int_to_str(len(variant.payload)) + " arguments", span)
        return ""
    }
    return enum_name
}

fn expr_member(state: CheckState, env: Env, base: ExprNode, name: str, span: SourceSpan) str {
    let enum_name = enum_constructor_base(state, env, base)
    if enum_name != "" {
        return zero_variant_member(state, enum_name, name, span)
    }
    let base_ty = expr_type(state, env, base, "")
    if has_error(state) {
        return ""
    }
    if not has_record(state, base_ty) {
        fail(state, "X-TYPE-MEMBER", base_ty + " has no fields", span)
        return ""
    }
    let decl = record_decl_of(state, base_ty)
    return match lookup_field(decl, name) {
        FieldLookup.FoundField(field) => field.ty,
        FieldLookup.NoField => missing_field(state, decl.name, name, span)
    }
}

fn missing_field(state: CheckState, record_name: str, name: str, span: SourceSpan) str {
    fail(state, "X-TYPE-FIELD", "record " + record_name + " has no field " + name, span)
    return ""
}

fn expr_record_lit(state: CheckState, env: Env, type_name: str, fields: [FieldInitNode], span: SourceSpan) str {
    if not has_record(state, type_name) {
        fail(state, "X-TYPE-UNKNOWN-TYPE", "unknown record type " + type_name, span)
        return ""
    }
    let decl = record_decl_of(state, type_name)
    let seen: [str] = []
    var i = 0
    while i < len(fields) {
        let init = fields[i]
        if contains(seen, init.name) {
            fail(state, "X-TYPE-FIELD", "field " + init.name + " is initialized twice", init.span)
            return ""
        }
        push(seen, init.name)
        let field_lookup = lookup_field(decl, init.name)
        let field_ty = match field_lookup {
            FieldLookup.FoundField(field) => field.ty,
            FieldLookup.NoField => ""
        }
        if field_ty == "" {
            fail(state, "X-TYPE-FIELD", "record " + decl.name + " has no field " + init.name, init.span)
            return ""
        }
        let actual = expr_type(state, env, init.expr, field_ty)
        if has_error(state) {
            return ""
        }
        same(state, actual, field_ty, init.expr.span, "field " + init.name)
        if has_error(state) {
            return ""
        }
        i = i + 1
    }
    let missing: [str] = []
    i = 0
    while i < len(decl.fields) {
        let field = decl.fields[i]
        if not contains(seen, field.name) {
            push(missing, field.name)
        }
        i = i + 1
    }
    if len(missing) > 0 {
        fail(state, "X-TYPE-RECORD-FIELDS",
             decl.name + " is missing fields: " + join_strings(missing, ", "), span)
        return ""
    }
    return decl.name
}

fn expr_unary(state: CheckState, env: Env, op: str, operand: ExprNode, span: SourceSpan) str {
    let actual = expr_type(state, env, operand, "")
    if has_error(state) {
        return ""
    }
    var expected = "bool"
    if op == "-" {
        expected = "i64"
    }
    same(state, actual, expected, operand.span, "operand of " + op)
    if has_error(state) {
        return ""
    }
    return expected
}

fn expr_binary(state: CheckState, env: Env, op: str, left: ExprNode, right: ExprNode, span: SourceSpan) str {
    let left_ty = expr_type(state, env, left, "")
    if has_error(state) {
        return ""
    }
    let right_ty = expr_type(state, env, right, "")
    if has_error(state) {
        return ""
    }
    if op == "+" and left_ty == "str" and right_ty == "str" {
        return "str"
    }
    if op == "+" or op == "-" or op == "*" or op == "/" or op == "%"
        or op == "<" or op == "<=" or op == ">" or op == ">=" {
        same(state, left_ty, "i64", left.span, "left operand of " + op)
        if has_error(state) {
            return ""
        }
        same(state, right_ty, "i64", right.span, "right operand of " + op)
        if has_error(state) {
            return ""
        }
        if op == "<" or op == "<=" or op == ">" or op == ">=" {
            return "bool"
        }
        return "i64"
    }
    if op == "and" or op == "or" {
        same(state, left_ty, "bool", left.span, "left operand of " + op)
        if has_error(state) {
            return ""
        }
        same(state, right_ty, "bool", right.span, "right operand of " + op)
        if has_error(state) {
            return ""
        }
        return "bool"
    }
    if op == "==" or op == "!=" {
        if left_ty == "void" {
            fail(state, "X-TYPE-EQUALITY", op + " cannot compare void", left.span)
            return ""
        }
        same(state, right_ty, left_ty, right.span, "right operand of " + op)
        if has_error(state) {
            return ""
        }
        return "bool"
    }
    fail(state, "X-TYPE-OPERATOR", "unsupported operator " + op, span)
    return ""
}

fn expr_array(state: CheckState, env: Env, elements: [ExprNode], expected: str, span: SourceSpan) str {
    if len(elements) == 0 {
        if expected != "" and is_array_type(expected) {
            return expected
        }
        fail(state, "X-TYPE-EMPTY-ARRAY", "empty array needs a type annotation", span)
        return ""
    }
    var element_expected = ""
    if expected != "" and is_array_type(expected) {
        element_expected = array_inner(expected)
    }
    var element_type = ""
    var i = 0
    while i < len(elements) {
        let element = elements[i]
        let actual = expr_type(state, env, element, element_expected)
        if has_error(state) {
            return ""
        }
        if element_type == "" {
            element_type = actual
        } else {
            same(state, actual, element_type, element.span, "array element")
            if has_error(state) {
                return ""
            }
        }
        i = i + 1
    }
    return "[" + element_type + "]"
}

fn expr_index(state: CheckState, env: Env, base: ExprNode, index: ExprNode, span: SourceSpan) str {
    let base_ty = expr_type(state, env, base, "")
    if has_error(state) {
        return ""
    }
    if not is_array_type(base_ty) {
        fail(state, "X-TYPE-INDEX", "only arrays can be indexed", span)
        return ""
    }
    let index_ty = expr_type(state, env, index, "")
    if has_error(state) {
        return ""
    }
    same(state, index_ty, "i64", index.span, "array index")
    if has_error(state) {
        return ""
    }
    return array_inner(base_ty)
}

fn invalid_callee(state: CheckState, span: SourceSpan) str {
    fail(state, "X-TYPE-CALL", "only named functions and enum constructors can be called", span)
    return ""
}

fn call_member(state: CheckState, env: Env, base: ExprNode, member_name: str, args: [ExprNode],
               call_span: SourceSpan, callee_span: SourceSpan) str {
    let enum_name = enum_constructor_base(state, env, base)
    if enum_name == "" {
        return invalid_callee(state, call_span)
    }
    let variant = variant_of(state, enum_name, member_name, callee_span)
    if has_error(state) {
        return ""
    }
    if len(args) != len(variant.payload) {
        fail(state, "X-TYPE-CALL",
             enum_name + "." + variant.name + " takes " + int_to_str(len(variant.payload))
             + " arguments, found " + int_to_str(len(args)), call_span)
        return ""
    }
    var i = 0
    while i < len(args) {
        let arg = args[i]
        let expected = variant.payload[i]
        let actual = expr_type(state, env, arg, expected)
        if has_error(state) {
            return ""
        }
        same(state, actual, expected, arg.span,
             "argument " + int_to_str(i + 1) + " of " + enum_name + "." + variant.name)
        if has_error(state) {
            return ""
        }
        i = i + 1
    }
    return enum_name
}

fn call_with_signature(state: CheckState, env: Env, name: str, args: [ExprNode],
                       span: SourceSpan, params: [str], result: str) str {
    if len(args) != len(params) {
        fail(state, "X-TYPE-CALL",
             name + " takes " + int_to_str(len(params)) + " arguments, found " + int_to_str(len(args)), span)
        return ""
    }
    var i = 0
    while i < len(args) {
        let arg = args[i]
        let expected = params[i]
        let actual = expr_type(state, env, arg, expected)
        if has_error(state) {
            return ""
        }
        same(state, actual, expected, arg.span, "argument " + int_to_str(i + 1) + " of " + name)
        if has_error(state) {
            return ""
        }
        i = i + 1
    }
    return result
}

fn call_user_function(state: CheckState, env: Env, name: str, args: [ExprNode], span: SourceSpan) str {
    let func = function_of(state, name, span)
    if has_error(state) {
        return ""
    }
    if len(args) != len(func.params) {
        fail(state, "X-TYPE-CALL",
             name + " takes " + int_to_str(len(func.params)) + " arguments, found " + int_to_str(len(args)), span)
        return ""
    }
    var i = 0
    while i < len(args) {
        let arg = args[i]
        let param = func.params[i]
        let actual = expr_type(state, env, arg, param.ty)
        if has_error(state) {
            return ""
        }
        same(state, actual, param.ty, arg.span, "argument " + int_to_str(i + 1) + " of " + name)
        if has_error(state) {
            return ""
        }
        i = i + 1
    }
    return func.return_type
}

fn call_print(state: CheckState, env: Env, args: [ExprNode], span: SourceSpan) str {
    if len(args) != 1 {
        fail(state, "X-TYPE-CALL", "print takes exactly one argument", span)
        return ""
    }
    let arg_ty = expr_type(state, env, args[0], "")
    if has_error(state) {
        return ""
    }
    if arg_ty == "void" {
        fail(state, "X-TYPE-CALL", "print cannot print void", span)
        return ""
    }
    return "void"
}

fn call_len(state: CheckState, env: Env, args: [ExprNode], span: SourceSpan) str {
    if len(args) != 1 {
        fail(state, "X-TYPE-CALL", "len takes exactly one argument", span)
        return ""
    }
    let value_ty = expr_type(state, env, args[0], "")
    if has_error(state) {
        return ""
    }
    if value_ty != "str" and not is_array_type(value_ty) {
        fail(state, "X-TYPE-CALL", "len expects a str or an array", args[0].span)
        return ""
    }
    return "i64"
}

fn call_push(state: CheckState, env: Env, args: [ExprNode], span: SourceSpan) str {
    if len(args) != 2 {
        fail(state, "X-TYPE-CALL", "push takes exactly two arguments", span)
        return ""
    }
    let array_ty = expr_type(state, env, args[0], "")
    if has_error(state) {
        return ""
    }
    if not is_array_type(array_ty) {
        fail(state, "X-TYPE-CALL", "push expects an array", args[0].span)
        return ""
    }
    let element_ty = array_inner(array_ty)
    let actual = expr_type(state, env, args[1], element_ty)
    if has_error(state) {
        return ""
    }
    same(state, actual, element_ty, args[1].span, "value passed to push")
    if has_error(state) {
        return ""
    }
    return "void"
}

fn call_named(state: CheckState, env: Env, name: str, args: [ExprNode], span: SourceSpan) str {
    if name == "print" {
        return call_print(state, env, args, span)
    }
    if name == "len" {
        return call_len(state, env, args, span)
    }
    if name == "push" {
        return call_push(state, env, args, span)
    }
    return match lookup_builtin(name) {
        BuiltinLookup.FoundBuiltin(signature) =>
            call_with_signature(state, env, name, args, span, signature.params, signature.result),
        BuiltinLookup.NoBuiltin => call_user_function(state, env, name, args, span)
    }
}

fn expr_call(state: CheckState, env: Env, callee: ExprNode, args: [ExprNode], span: SourceSpan) str {
    let callee_span = callee.span
    return match callee.kind {
        ExprKind.Member(base, name) => call_member(state, env, base, name, args, span, callee_span),
        ExprKind.Name(name) => call_named(state, env, name, args, span),
        _ => invalid_callee(state, span)
    }
}

fn expr_type(state: CheckState, env: Env, expr: ExprNode, expected: str) str {
    return match expr.kind {
        ExprKind.IntLit(value) => "i64",
        ExprKind.BoolLit(value) => "bool",
        ExprKind.StrLit(value) => "str",
        ExprKind.Name(name) => name_type(state, env, name, expr.span),
        ExprKind.Unary(op, operand) => expr_unary(state, env, op, operand, expr.span),
        ExprKind.Binary(op, left, right) => expr_binary(state, env, op, left, right, expr.span),
        ExprKind.Call(callee, args) => expr_call(state, env, callee, args, expr.span),
        ExprKind.Member(base, name) => expr_member(state, env, base, name, expr.span),
        ExprKind.Index(base, index) => expr_index(state, env, base, index, expr.span),
        ExprKind.RecordLit(type_name, fields) => expr_record_lit(state, env, type_name, fields, expr.span),
        ExprKind.ArrayLit(elements) => expr_array(state, env, elements, expected, expr.span),
        ExprKind.Match(scrutinee, arms) => match_type(state, env, scrutinee, arms, expected, expr.span)
    }
}

fn name_type(state: CheckState, env: Env, name: str, span: SourceSpan) str {
    return match lookup_var(env, name) {
        VarLookup.FoundVar(binding) => binding.ty,
        VarLookup.NoVar => missing_variable(state, name, span)
    }
}

fn missing_variable(state: CheckState, name: str, span: SourceSpan) str {
    fail(state, "X-TYPE-UNKNOWN-NAME", "unknown variable " + name, span)
    return ""
}

fn match_type(state: CheckState, env: Env, scrutinee: ExprNode, arms: [MatchArmNode],
              expected: str, span: SourceSpan) str {
    let scrutinee_ty = expr_type(state, env, scrutinee, "")
    if has_error(state) {
        return ""
    }
    if not has_enum(state, scrutinee_ty) {
        fail(state, "X-TYPE-MATCH", "match requires an enum value", scrutinee.span)
        return ""
    }
    let decl = enum_decl_of(state, scrutinee_ty)
    let seen_variants: [str] = []
    var wildcard_seen = false
    var result_type = expected
    var i = 0
    while i < len(arms) {
        let arm = arms[i]
        let bindings: [VarBinding] = []
        let coverage = check_pattern(state, arm.pattern, scrutinee_ty, bindings, true)
        if has_error(state) {
            return ""
        }
        if coverage == "*" {
            wildcard_seen = true
        } else {
            if contains(seen_variants, coverage) {
                fail(state, "X-TYPE-UNREACHABLE",
                     "variant " + scrutinee_ty + "." + coverage + " is already covered", arm.pattern.span)
                return ""
            }
            push(seen_variants, coverage)
        }
        let arm_env = Env(bindings: bindings, parent: EnvLink.Linked(env))
        let arm_type = expr_type(state, arm_env, arm.body, result_type)
        if has_error(state) {
            return ""
        }
        if result_type == "" {
            result_type = arm_type
        } else {
            same(state, arm_type, result_type, arm.body.span, "match arm")
            if has_error(state) {
                return ""
            }
        }
        i = i + 1
    }
    if not wildcard_seen {
        let missing: [str] = []
        var j = 0
        while j < len(decl.variants) {
            let variant = decl.variants[j]
            if not contains(seen_variants, variant.name) {
                push(missing, variant.name)
            }
            j = j + 1
        }
        if len(missing) > 0 {
            sort_strings(missing)
            fail(state, "X-TYPE-NONEXHAUSTIVE",
                 "match does not cover: " + join_strings(missing, ", "), span)
            return ""
        }
    }
    return result_type
}

fn noop() void {
}

fn block_returns(block: BlockNode) bool {
    var i = 0
    while i < len(block.statements) {
        if stmt_returns(block.statements[i]) {
            return true
        }
        i = i + 1
    }
    return false
}

fn if_returns(then_block: BlockNode, otherwise: OptionalBlock) bool {
    return match otherwise {
        OptionalBlock.NoBlock => false,
        OptionalBlock.SomeBlock(else_block) => block_returns(then_block) and block_returns(else_block)
    }
}

fn stmt_returns(stmt: StmtNode) bool {
    return match stmt.kind {
        StmtKind.Return(value) => true,
        StmtKind.If(cond, then_block, otherwise) => if_returns(then_block, otherwise),
        _ => false
    }
}

fn check_binding(state: CheckState, env: Env, name: str, annotation: OptionalType,
                 mutable: bool, expr: ExprNode, span: SourceSpan) void {
    let annotation_ty = match annotation {
        OptionalType.NoType => "",
        OptionalType.SomeType(ty) => ty
    }
    if annotation_ty != "" and not data_type(state, annotation_ty) {
        fail(state, "X-TYPE-UNKNOWN-TYPE", name + " has invalid type " + annotation_ty, span)
        return
    }
    let actual = expr_type(state, env, expr, annotation_ty)
    if has_error(state) {
        return
    }
    if annotation_ty != "" {
        same(state, actual, annotation_ty, expr.span, "initial value of " + name)
        if has_error(state) {
            return
        }
    }
    if current_has_binding(env, name) {
        fail(state, "X-TYPE-DUPLICATE-VAR", "variable " + name + " is already declared in this scope", span)
        return
    }
    add_binding(env, name, actual, mutable)
}

fn check_assign(state: CheckState, env: Env, name: str, expr: ExprNode, span: SourceSpan) void {
    let lookup = lookup_var(env, name)
    if lookup == VarLookup.NoVar {
        fail(state, "X-TYPE-UNKNOWN-NAME", "unknown variable " + name, span)
        return
    }
    let binding = match lookup {
        VarLookup.FoundVar(found) => found,
        VarLookup.NoVar => VarBinding(name: "", ty: "", mutable: false)
    }
    if not binding.mutable {
        fail(state, "X-TYPE-IMMUTABLE", name + " was declared with let", span)
        return
    }
    let actual = expr_type(state, env, expr, binding.ty)
    if has_error(state) {
        return
    }
    same(state, actual, binding.ty, expr.span, "assignment to " + name)
}

fn check_index_assign(state: CheckState, env: Env, base: ExprNode, index: ExprNode,
                      rhs: ExprNode, span: SourceSpan) void {
    let base_ty = expr_type(state, env, base, "")
    if has_error(state) {
        return
    }
    if not is_array_type(base_ty) {
        fail(state, "X-TYPE-INDEX", "only arrays can be indexed", base.span)
        return
    }
    let index_ty = expr_type(state, env, index, "")
    if has_error(state) {
        return
    }
    same(state, index_ty, "i64", index.span, "array index")
    if has_error(state) {
        return
    }
    let element_ty = array_inner(base_ty)
    let actual = expr_type(state, env, rhs, element_ty)
    if has_error(state) {
        return
    }
    same(state, actual, element_ty, rhs.span, "array element assignment")
}

fn check_return(state: CheckState, env: Env, value: OptionalExpr, return_type: str, span: SourceSpan) void {
    match value {
        OptionalExpr.NoExpr => same(state, "void", return_type, span, "return"),
        OptionalExpr.SomeExpr(expr) => check_return_value(state, env, expr, return_type)
    }
}

fn check_return_value(state: CheckState, env: Env, expr: ExprNode, return_type: str) void {
    let actual = expr_type(state, env, expr, return_type)
    if has_error(state) {
        return
    }
    same(state, actual, return_type, expr.span, "return value")
}

fn check_if(state: CheckState, env: Env, cond: ExprNode, then_block: BlockNode,
            otherwise: OptionalBlock, return_type: str) void {
    let cond_ty = expr_type(state, env, cond, "")
    if has_error(state) {
        return
    }
    same(state, cond_ty, "bool", cond.span, "if condition")
    if has_error(state) {
        return
    }
    check_block(state, env, then_block, return_type)
    if has_error(state) {
        return
    }
    match otherwise {
        OptionalBlock.NoBlock => noop(),
        OptionalBlock.SomeBlock(else_block) => check_block(state, env, else_block, return_type)
    }
}

fn check_while(state: CheckState, env: Env, cond: ExprNode, body: BlockNode, return_type: str) void {
    let cond_ty = expr_type(state, env, cond, "")
    if has_error(state) {
        return
    }
    same(state, cond_ty, "bool", cond.span, "while condition")
    if has_error(state) {
        return
    }
    check_block(state, env, body, return_type)
}

fn check_stmt(state: CheckState, env: Env, stmt: StmtNode, return_type: str) void {
    match stmt.kind {
        StmtKind.Binding(name, annotation, mutable, expr) =>
            check_binding(state, env, name, annotation, mutable, expr, stmt.span),
        StmtKind.Assign(name, expr) => check_assign(state, env, name, expr, stmt.span),
        StmtKind.IndexAssign(base, index, rhs) => check_index_assign(state, env, base, index, rhs, stmt.span),
        StmtKind.Return(value) => check_return(state, env, value, return_type, stmt.span),
        StmtKind.ExprStmt(expr) => check_expr_stmt(state, env, expr),
        StmtKind.Block(body) => check_block(state, env, body, return_type),
        StmtKind.If(cond, then_block, otherwise) => check_if(state, env, cond, then_block, otherwise, return_type),
        StmtKind.While(cond, body) => check_while(state, env, cond, body, return_type)
    }
}

fn check_expr_stmt(state: CheckState, env: Env, expr: ExprNode) void {
    expr_type(state, env, expr, "")
}

fn check_block(state: CheckState, env: Env, block: BlockNode, return_type: str) void {
    let inner = child_env(env)
    var i = 0
    while i < len(block.statements) {
        check_stmt(state, inner, block.statements[i], return_type)
        if has_error(state) {
            return
        }
        i = i + 1
    }
}

fn check_function(state: CheckState, func: FunctionNode) void {
    if func.external {
        return
    }
    let env = make_param_env(func.params)
    var i = 0
    while i < len(func.conditions) {
        let condition = func.conditions[i]
        let actual = expr_type(state, env, condition, "")
        if has_error(state) {
            return
        }
        same(state, actual, "bool", condition.span, "requires clause")
        if has_error(state) {
            return
        }
        i = i + 1
    }
    check_block(state, env, func.body, func.return_type)
    if has_error(state) {
        return
    }
    if func.return_type != "void" and not block_returns(func.body) {
        fail(state, "X-TYPE-MISSING-RETURN",
             "function " + func.name + " may finish without returning " + func.return_type, func.body.span)
    }
}

fn check_program(state: CheckState) void {
    let program = state.program
    if len(program.imports) > 0 {
        let first = program.imports[0]
        fail(state, "X-MODULE-UNRESOLVED", "imports must be resolved before type checking", first.span)
        return
    }
    let type_names: [str] = ["i64", "bool", "str", "void"]
    var i = 0
    while i < len(program.records) {
        let decl = program.records[i]
        if contains(type_names, decl.name) {
            fail(state, "X-TYPE-DUPLICATE-TYPE", "type " + decl.name + " is already declared", decl.span)
            return
        }
        push(type_names, decl.name)
        i = i + 1
    }
    i = 0
    while i < len(program.enums) {
        let decl = program.enums[i]
        if contains(type_names, decl.name) {
            fail(state, "X-TYPE-DUPLICATE-TYPE", "type " + decl.name + " is already declared", decl.span)
            return
        }
        push(type_names, decl.name)
        i = i + 1
    }
    i = 0
    while i < len(program.records) {
        let decl = program.records[i]
        let field_names: [str] = []
        var j = 0
        while j < len(decl.fields) {
            let field = decl.fields[j]
            if contains(field_names, field.name) {
                fail(state, "X-TYPE-DUPLICATE-FIELD",
                     "record " + decl.name + " has duplicate field " + field.name, field.span)
                return
            }
            push(field_names, field.name)
            if not data_type(state, field.ty) {
                fail(state, "X-TYPE-UNKNOWN-TYPE", "field " + field.name + " has invalid type " + field.ty,
                     field.span)
                return
            }
            j = j + 1
        }
        i = i + 1
    }
    i = 0
    while i < len(program.enums) {
        let decl = program.enums[i]
        let variant_names: [str] = []
        var j = 0
        while j < len(decl.variants) {
            let variant = decl.variants[j]
            if contains(variant_names, variant.name) {
                fail(state, "X-TYPE-DUPLICATE-VARIANT",
                     "enum " + decl.name + " has duplicate variant " + variant.name, variant.span)
                return
            }
            push(variant_names, variant.name)
            var k = 0
            while k < len(variant.payload) {
                let ty = variant.payload[k]
                if not data_type(state, ty) {
                    fail(state, "X-TYPE-UNKNOWN-TYPE",
                         "variant " + decl.name + "." + variant.name + " has invalid payload type " + ty,
                         variant.span)
                    return
                }
                k = k + 1
            }
            j = j + 1
        }
        i = i + 1
    }
    let seen_functions: [str] = []
    let reserved = builtin_names()
    i = 0
    while i < len(program.functions) {
        let func = program.functions[i]
        if contains(seen_functions, func.name) or contains(reserved, func.name) {
            fail(state, "X-TYPE-DUPLICATE-FUNCTION", "function " + func.name + " is already declared", func.span)
            return
        }
        push(seen_functions, func.name)
        let param_names: [str] = []
        var j = 0
        while j < len(func.params) {
            let param = func.params[j]
            if contains(param_names, param.name) {
                fail(state, "X-TYPE-DUPLICATE-PARAM", "parameter " + param.name + " is declared twice", param.span)
                return
            }
            push(param_names, param.name)
            if not data_type(state, param.ty) {
                fail(state, "X-TYPE-UNKNOWN-TYPE", "parameter " + param.name + " has invalid type " + param.ty,
                     param.span)
                return
            }
            j = j + 1
        }
        if not known_type(state, func.return_type) {
            fail(state, "X-TYPE-UNKNOWN-TYPE",
                 "function " + func.name + " has unknown result type " + func.return_type, func.span)
            return
        }
        i = i + 1
    }
    if len(program.functions) == 0 {
        fail(state, "X-TYPE-MISSING-MAIN", "program needs a main function",
             SourceSpan(start: 0, end: 0, line: 1, column: 1, source: ""))
        return
    }
    let main_lookup = lookup_function(program, "main")
    if main_lookup == FunctionLookup.NoFunction {
        fail(state, "X-TYPE-MISSING-MAIN", "program needs a main function", program.functions[0].span)
        return
    }
    let main_fn = match main_lookup {
        FunctionLookup.FoundFunction(found) => found,
        FunctionLookup.NoFunction => empty_function_node()
    }
    if len(main_fn.params) > 0 or (main_fn.return_type != "i64" and main_fn.return_type != "void") {
        fail(state, "X-TYPE-MAIN", "main must take no parameters and return i64 or void", main_fn.span)
        return
    }
    check_c_abi(state)
    if has_error(state) {
        return
    }
    i = 0
    while i < len(program.functions) {
        check_function(state, program.functions[i])
        if has_error(state) {
            return
        }
        i = i + 1
    }
}

pub fn check(program: ProgramNode) CheckResult {
    let state = CheckState(program: program, error_code: [""], error_message: [""],
                           error_line: [0], error_column: [0], error_source: [""])
    check_program(state)
    if state.error_code[0] != "" {
        return CheckResult.Failed(CheckIssue(code: state.error_code[0], message: state.error_message[0],
                                             line: state.error_line[0], column: state.error_column[0],
                                             source: state.error_source[0]))
    }
    return CheckResult.Checked(program)
}

fn print_check_issue(path: str, issue: CheckIssue) i64 {
    var source = issue.source
    if source == "" {
        source = path
    }
    print(source + ":" + int_to_str(issue.line) + ":" + int_to_str(issue.column)
          + ": error[" + issue.code + "]: " + issue.message)
    return 1
}

fn print_load_issue(path: str, issue: LoadIssue) i64 {
    var source = issue.source
    if source == "" {
        source = path
    }
    print(source + ":" + int_to_str(issue.line) + ":" + int_to_str(issue.column)
          + ": error[" + issue.code + "]: " + issue.message)
    return 1
}

fn print_ok(program: ProgramNode) i64 {
    print("ok")
    return 0
}

fn run_check(path: str, program: ProgramNode) i64 {
    return match check(program) {
        CheckResult.Checked(checked) => print_ok(checked),
        CheckResult.Failed(issue) => print_check_issue(path, issue)
    }
}

fn check_file(path: str) i64 {
    return match load(path) {
        LoadResult.Loaded(program) => run_check(path, program),
        LoadResult.Failed(issue) => print_load_issue(path, issue)
    }
}

fn main() i64 {
    if argc() < 1 {
        print("usage: checker.x FILE")
        return 2
    }
    return check_file(arg(0))
}
