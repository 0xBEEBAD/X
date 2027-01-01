import syntax
import core

record LowerBinding(name: str, ty: str, slot: i64)

enum LowerEnvLink {
    NoLowerEnv,
    LowerEnvLinked(LowerEnv)
}

record LowerEnv(bindings: [LowerBinding], parent: LowerEnvLink)

enum LowerLookup {
    NoBinding,
    FoundBinding(LowerBinding)
}

record LowerState(
    program: ProgramNode,
    blocks: [CoreBlock],
    current: [i64],
    next_slot: [i64],
    slot_types: [CoreType],
    return_type: str
)

fn origin_of(span: SourceSpan) CoreOrigin {
    return CoreOrigin(start: span.start, end: span.end, line: span.line, column: span.column, source: span.source)
}

fn is_array_text(ty: str) bool {
    return len(ty) >= 2 and char_at(ty, 0) == "[" and char_at(ty, len(ty) - 1) == "]"
}

fn array_inner_text(ty: str) str {
    return substring(ty, 1, len(ty) - 1)
}

fn empty_strings() [str] {
    return []
}

fn empty_patterns() [PatternNode] {
    return []
}

fn find_record(program: ProgramNode, name: str) i64 {
    var i = 0
    while i < len(program.records) {
        if program.records[i].name == name {
            return i
        }
        i = i + 1
    }
    return -1
}

fn find_enum(program: ProgramNode, name: str) i64 {
    var i = 0
    while i < len(program.enums) {
        if program.enums[i].name == name {
            return i
        }
        i = i + 1
    }
    return -1
}

fn find_function(program: ProgramNode, name: str) i64 {
    var i = 0
    while i < len(program.functions) {
        if program.functions[i].name == name {
            return i
        }
        i = i + 1
    }
    return -1
}

fn record_field_index(decl: RecordDeclNode, name: str) i64 {
    var i = 0
    while i < len(decl.fields) {
        if decl.fields[i].name == name {
            return i
        }
        i = i + 1
    }
    return -1
}

fn field_type_of(decl: RecordDeclNode, name: str) str {
    let index = record_field_index(decl, name)
    if index >= 0 {
        return decl.fields[index].ty
    }
    return ""
}

fn variant_payload(enum_decl: EnumDeclNode, name: str) [str] {
    var i = 0
    while i < len(enum_decl.variants) {
        if enum_decl.variants[i].name == name {
            return enum_decl.variants[i].payload
        }
        i = i + 1
    }
    return empty_strings()
}

fn core_type_of(program: ProgramNode, ty: str) CoreType {
    if ty == "i64" {
        return CoreType.IntType
    }
    if ty == "bool" {
        return CoreType.BoolType
    }
    if ty == "str" {
        return CoreType.StrType
    }
    if ty == "void" {
        return CoreType.VoidType
    }
    if is_array_text(ty) {
        return CoreType.ArrayType(core_type_of(program, array_inner_text(ty)))
    }
    if find_record(program, ty) >= 0 {
        return CoreType.RecordType(ty)
    }
    if find_enum(program, ty) >= 0 {
        return CoreType.EnumType(ty)
    }
    return CoreType.VoidType
}

fn start_env() LowerEnv {
    return LowerEnv(bindings: [], parent: LowerEnvLink.NoLowerEnv)
}

fn env_child(env: LowerEnv) LowerEnv {
    return LowerEnv(bindings: [], parent: LowerEnvLink.LowerEnvLinked(env))
}

fn lookup_binding(env: LowerEnv, name: str) LowerLookup {
    var i = len(env.bindings) - 1
    while i >= 0 {
        if env.bindings[i].name == name {
            return LowerLookup.FoundBinding(env.bindings[i])
        }
        i = i - 1
    }
    return match env.parent {
        LowerEnvLink.NoLowerEnv => LowerLookup.NoBinding,
        LowerEnvLink.LowerEnvLinked(parent) => lookup_binding(parent, name)
    }
}

fn binding_slot(env: LowerEnv, name: str) i64 {
    return match lookup_binding(env, name) {
        LowerLookup.FoundBinding(binding) => binding.slot,
        LowerLookup.NoBinding => -1
    }
}

fn binding_type(env: LowerEnv, name: str) str {
    return match lookup_binding(env, name) {
        LowerLookup.FoundBinding(binding) => binding.ty,
        LowerLookup.NoBinding => ""
    }
}

fn is_bound(env: LowerEnv, name: str) bool {
    return match lookup_binding(env, name) {
        LowerLookup.FoundBinding(binding) => true,
        LowerLookup.NoBinding => false
    }
}

fn new_lower_state(program: ProgramNode, return_type: str) LowerState {
    return LowerState(program: program, blocks: [], current: [-1], next_slot: [0],
                      slot_types: [], return_type: return_type)
}

fn new_slot(state: LowerState, ty: CoreType) i64 {
    let slot = state.next_slot[0]
    state.next_slot[0] = slot + 1
    push(state.slot_types, ty)
    return slot
}

fn current_block(state: LowerState) CoreBlock {
    return state.blocks[state.current[0]]
}

fn block_is_open(state: LowerState) bool {
    return match current_block(state).terminator {
        CoreTerminator.Open => true,
        _ => false
    }
}

fn reserve_block(state: LowerState, origin: CoreOrigin) i64 {
    let label = len(state.blocks)
    push(state.blocks, CoreBlock(label: label, instructions: [], terminator: CoreTerminator.Open, origin: origin))
    return label
}

fn start_block(state: LowerState, label: i64) void {
    state.current[0] = label
}

fn ensure_open(state: LowerState, origin: CoreOrigin) void {
    if not block_is_open(state) {
        let label = reserve_block(state, origin)
        start_block(state, label)
    }
}

fn terminate_block(state: LowerState, term: CoreTerminator) void {
    let index = state.current[0]
    let block = state.blocks[index]
    state.blocks[index] = CoreBlock(label: block.label, instructions: block.instructions,
                                    terminator: term, origin: block.origin)
}

fn emit_instr(state: LowerState, dest: i64, op: CoreOp, origin: CoreOrigin) void {
    let block = current_block(state)
    push(block.instructions, CoreInstr(dest: dest, op: op, origin: origin))
}

fn optional_type_text(annotation: OptionalType) str {
    return match annotation {
        OptionalType.NoType => "",
        OptionalType.SomeType(ty) => ty
    }
}

fn param_types(params: [ParamNode]) [str] {
    let types: [str] = []
    var i = 0
    while i < len(params) {
        push(types, params[i].ty)
        i = i + 1
    }
    return types
}

fn core_types_of(program: ProgramNode, types: [str]) [CoreType] {
    let result: [CoreType] = []
    var i = 0
    while i < len(types) {
        push(result, core_type_of(program, types[i]))
        i = i + 1
    }
    return result
}

fn pattern_bind_name(pattern: PatternNode) str {
    return match pattern.kind {
        PatternKind.Bind(name) => name,
        _ => ""
    }
}

fn pattern_variant_name(pattern: PatternNode) str {
    return match pattern.kind {
        PatternKind.Variant(enum_name, variant_name, args) => variant_name,
        _ => ""
    }
}

fn pattern_args(pattern: PatternNode) [PatternNode] {
    return match pattern.kind {
        PatternKind.Variant(enum_name, variant_name, args) => args,
        _ => empty_patterns()
    }
}

fn is_builtin_name(name: str) bool {
    return name == "print" or name == "len" or name == "push" or name == "char_at"
        or name == "substring" or name == "ord" or name == "chr" or name == "utf8_len"
        or name == "int_to_str" or name == "file_exists" or name == "read_file"
        or name == "write_file" or name == "argc" or name == "arg" or name == "foreign_i64"
}

fn enum_name_if_free(state: LowerState, env: LowerEnv, name: str) str {
    if not is_bound(env, name) and find_enum(state.program, name) >= 0 {
        return name
    }
    return ""
}

fn enum_base_name(state: LowerState, env: LowerEnv, base: ExprNode) str {
    return match base.kind {
        ExprKind.Name(name) => enum_name_if_free(state, env, name),
        _ => ""
    }
}

fn infer_expr_type(state: LowerState, env: LowerEnv, expected: str, expr: ExprNode) str {
    return match expr.kind {
        ExprKind.IntLit(number) => "i64",
        ExprKind.BoolLit(flag) => "bool",
        ExprKind.StrLit(text) => "str",
        ExprKind.Name(name) => binding_type(env, name),
        ExprKind.Unary(op, operand) => infer_unary_type(op),
        ExprKind.Binary(op, left, right) => infer_binary_type(state, env, op, left),
        ExprKind.Call(callee, args) => infer_call_type(state, env, callee),
        ExprKind.Member(base, name) => infer_member_type(state, env, base, name),
        ExprKind.Index(base, index) => infer_index_type(state, env, base),
        ExprKind.RecordLit(type_name, fields) => type_name,
        ExprKind.ArrayLit(elements) => infer_array_type(state, env, expected, elements),
        ExprKind.Match(scrutinee, arms) => infer_match_type(state, env, expected, scrutinee, arms)
    }
}

fn infer_unary_type(op: str) str {
    if op == "-" {
        return "i64"
    }
    return "bool"
}

fn infer_binary_type(state: LowerState, env: LowerEnv, op: str, left: ExprNode) str {
    if op == "and" or op == "or" or op == "==" or op == "!=" {
        return "bool"
    }
    let left_ty = infer_expr_type(state, env, "", left)
    if op == "+" and left_ty == "str" {
        return "str"
    }
    if op == "<" or op == "<=" or op == ">" or op == ">=" {
        return "bool"
    }
    return "i64"
}

fn infer_index_type(state: LowerState, env: LowerEnv, base: ExprNode) str {
    let base_ty = infer_expr_type(state, env, "", base)
    if is_array_text(base_ty) {
        return array_inner_text(base_ty)
    }
    return ""
}

fn infer_member_type(state: LowerState, env: LowerEnv, base: ExprNode, name: str) str {
    let enum_name = enum_base_name(state, env, base)
    if enum_name != "" {
        return enum_name
    }
    let base_ty = infer_expr_type(state, env, "", base)
    let record_index = find_record(state.program, base_ty)
    if record_index >= 0 {
        return field_type_of(state.program.records[record_index], name)
    }
    return ""
}

fn infer_array_type(state: LowerState, env: LowerEnv, expected: str, elements: [ExprNode]) str {
    if len(elements) == 0 {
        if is_array_text(expected) {
            return expected
        }
        return ""
    }
    var element_expected = ""
    if is_array_text(expected) {
        element_expected = array_inner_text(expected)
    }
    let first = infer_expr_type(state, env, element_expected, elements[0])
    return "[" + first + "]"
}

fn infer_builtin_type(name: str) str {
    if name == "print" or name == "push" or name == "write_file" {
        return "void"
    }
    if name == "len" or name == "ord" or name == "utf8_len" or name == "argc" or name == "foreign_i64" {
        return "i64"
    }
    if name == "char_at" or name == "substring" or name == "chr" or name == "int_to_str"
        or name == "read_file" or name == "arg" {
        return "str"
    }
    if name == "file_exists" {
        return "bool"
    }
    return ""
}

fn infer_named_call_type(state: LowerState, name: str) str {
    if is_builtin_name(name) {
        return infer_builtin_type(name)
    }
    let function_index = find_function(state.program, name)
    if function_index >= 0 {
        return state.program.functions[function_index].return_type
    }
    return ""
}

fn infer_call_type(state: LowerState, env: LowerEnv, callee: ExprNode) str {
    return match callee.kind {
        ExprKind.Name(name) => infer_named_call_type(state, name),
        ExprKind.Member(base, variant_name) => enum_base_name(state, env, base),
        _ => ""
    }
}

fn infer_arm_env(state: LowerState, env: LowerEnv, pattern: PatternNode, scrutinee_ty: str) LowerEnv {
    let child = env_child(env)
    let bind_name = pattern_bind_name(pattern)
    if bind_name != "" {
        push(child.bindings, LowerBinding(name: bind_name, ty: scrutinee_ty, slot: -1))
        return child
    }
    let variant_name = pattern_variant_name(pattern)
    if variant_name != "" {
        let enum_index = find_enum(state.program, scrutinee_ty)
        var payload = empty_strings()
        if enum_index >= 0 {
            payload = variant_payload(state.program.enums[enum_index], variant_name)
        }
        let args = pattern_args(pattern)
        var i = 0
        while i < len(args) {
            let arg_name = pattern_bind_name(args[i])
            if arg_name != "" {
                var arg_ty = ""
                if i < len(payload) {
                    arg_ty = payload[i]
                }
                push(child.bindings, LowerBinding(name: arg_name, ty: arg_ty, slot: -1))
            }
            i = i + 1
        }
    }
    return child
}

fn infer_match_type(state: LowerState, env: LowerEnv, expected: str,
                    scrutinee: ExprNode, arms: [MatchArmNode]) str {
    let scrutinee_ty = infer_expr_type(state, env, "", scrutinee)
    var result_type = expected
    var i = 0
    while i < len(arms) {
        let arm = arms[i]
        let arm_env = infer_arm_env(state, env, arm.pattern, scrutinee_ty)
        let arm_type = infer_expr_type(state, arm_env, result_type, arm.body)
        if result_type == "" {
            result_type = arm_type
        }
        i = i + 1
    }
    return result_type
}

fn lower_unknown_call(state: LowerState, origin: CoreOrigin) i64 {
    let slot = new_slot(state, CoreType.IntType)
    emit_instr(state, slot, CoreOp.ConstInt(0), origin)
    return slot
}

fn lower_int(state: LowerState, value: i64, origin: CoreOrigin) i64 {
    let slot = new_slot(state, CoreType.IntType)
    emit_instr(state, slot, CoreOp.ConstInt(value), origin)
    return slot
}

fn lower_bool(state: LowerState, value: bool, origin: CoreOrigin) i64 {
    let slot = new_slot(state, CoreType.BoolType)
    emit_instr(state, slot, CoreOp.ConstBool(value), origin)
    return slot
}

fn lower_str(state: LowerState, text: str, origin: CoreOrigin) i64 {
    let slot = new_slot(state, CoreType.StrType)
    emit_instr(state, slot, CoreOp.ConstStr(text), origin)
    return slot
}

fn lower_expr(state: LowerState, env: LowerEnv, expected: str, expr: ExprNode) i64 {
    let origin = origin_of(expr.span)
    return match expr.kind {
        ExprKind.IntLit(value) => lower_int(state, value, origin),
        ExprKind.BoolLit(value) => lower_bool(state, value, origin),
        ExprKind.StrLit(text) => lower_str(state, text, origin),
        ExprKind.Name(name) => binding_slot(env, name),
        ExprKind.Unary(op, operand) => lower_unary(state, env, op, operand, origin),
        ExprKind.Binary(op, left, right) => lower_binary(state, env, op, left, right, origin),
        ExprKind.Call(callee, args) => lower_call(state, env, callee, args, origin),
        ExprKind.Member(base, name) => lower_member(state, env, base, name, origin),
        ExprKind.Index(base, index) => lower_index(state, env, base, index, origin),
        ExprKind.RecordLit(type_name, fields) => lower_record_lit(state, env, type_name, fields, origin),
        ExprKind.ArrayLit(elements) => lower_array_lit(state, env, expected, elements, origin),
        ExprKind.Match(scrutinee, arms) => lower_match(state, env, expected, scrutinee, arms, origin)
    }
}

fn lower_unary(state: LowerState, env: LowerEnv, op: str, operand: ExprNode, origin: CoreOrigin) i64 {
    let operand_slot = lower_expr(state, env, "", operand)
    if op == "not" {
        let slot = new_slot(state, CoreType.BoolType)
        emit_instr(state, slot, CoreOp.NotBool(operand_slot), origin)
        return slot
    }
    let slot = new_slot(state, CoreType.IntType)
    emit_instr(state, slot, CoreOp.NegInt(operand_slot), origin)
    return slot
}

fn lower_binary(state: LowerState, env: LowerEnv, op: str, left: ExprNode, right: ExprNode,
                origin: CoreOrigin) i64 {
    if op == "and" or op == "or" {
        return lower_short_circuit(state, env, op, left, right, origin)
    }
    if op == "==" or op == "!=" {
        let left_slot = lower_expr(state, env, "", left)
        let right_slot = lower_expr(state, env, "", right)
        let slot = new_slot(state, CoreType.BoolType)
        if op == "==" {
            emit_instr(state, slot, CoreOp.Eq(left_slot, right_slot), origin)
        } else {
            emit_instr(state, slot, CoreOp.Ne(left_slot, right_slot), origin)
        }
        return slot
    }
    let left_ty = infer_expr_type(state, env, "", left)
    let left_slot = lower_expr(state, env, "", left)
    let right_slot = lower_expr(state, env, "", right)
    if op == "+" and left_ty == "str" {
        let slot = new_slot(state, CoreType.StrType)
        emit_instr(state, slot, CoreOp.AddStr(left_slot, right_slot), origin)
        return slot
    }
    if op == "+" or op == "-" or op == "*" or op == "/" or op == "%" {
        let slot = new_slot(state, CoreType.IntType)
        if op == "+" {
            emit_instr(state, slot, CoreOp.AddInt(left_slot, right_slot), origin)
        } else if op == "-" {
            emit_instr(state, slot, CoreOp.SubInt(left_slot, right_slot), origin)
        } else if op == "*" {
            emit_instr(state, slot, CoreOp.MulInt(left_slot, right_slot), origin)
        } else if op == "/" {
            emit_instr(state, slot, CoreOp.DivInt(left_slot, right_slot), origin)
        } else {
            emit_instr(state, slot, CoreOp.ModInt(left_slot, right_slot), origin)
        }
        return slot
    }
    if op == "<" or op == "<=" or op == ">" or op == ">=" {
        let slot = new_slot(state, CoreType.BoolType)
        if op == "<" {
            emit_instr(state, slot, CoreOp.LtInt(left_slot, right_slot), origin)
        } else if op == "<=" {
            emit_instr(state, slot, CoreOp.LeInt(left_slot, right_slot), origin)
        } else if op == ">" {
            emit_instr(state, slot, CoreOp.GtInt(left_slot, right_slot), origin)
        } else {
            emit_instr(state, slot, CoreOp.GeInt(left_slot, right_slot), origin)
        }
        return slot
    }
    return lower_unknown_call(state, origin)
}

fn lower_short_circuit(state: LowerState, env: LowerEnv, op: str, left: ExprNode, right: ExprNode,
                       origin: CoreOrigin) i64 {
    let result_slot = new_slot(state, CoreType.BoolType)
    let left_slot = lower_expr(state, env, "", left)
    let right_label = reserve_block(state, origin)
    let short_label = reserve_block(state, origin)
    let merge_label = reserve_block(state, origin)
    if op == "and" {
        terminate_block(state, CoreTerminator.Branch(left_slot, right_label, short_label))
    } else {
        terminate_block(state, CoreTerminator.Branch(left_slot, short_label, right_label))
    }
    var short_value = true
    if op == "and" {
        short_value = false
    }
    start_block(state, short_label)
    emit_instr(state, result_slot, CoreOp.ConstBool(short_value), origin)
    terminate_block(state, CoreTerminator.Jump(merge_label))
    start_block(state, right_label)
    let right_slot = lower_expr(state, env, "bool", right)
    emit_instr(state, result_slot, CoreOp.Copy(right_slot), origin)
    terminate_block(state, CoreTerminator.Jump(merge_label))
    start_block(state, merge_label)
    return result_slot
}

fn lower_index(state: LowerState, env: LowerEnv, base: ExprNode, index: ExprNode,
               origin: CoreOrigin) i64 {
    let base_slot = lower_expr(state, env, "", base)
    let base_ty = infer_expr_type(state, env, "", base)
    var element_ty = ""
    if is_array_text(base_ty) {
        element_ty = array_inner_text(base_ty)
    }
    let index_slot = lower_expr(state, env, "i64", index)
    let slot = new_slot(state, core_type_of(state.program, element_ty))
    emit_instr(state, slot, CoreOp.ArrayIndex(base_slot, index_slot), origin)
    return slot
}

fn lower_member(state: LowerState, env: LowerEnv, base: ExprNode, name: str,
                origin: CoreOrigin) i64 {
    let enum_name = enum_base_name(state, env, base)
    if enum_name != "" {
        let slot = new_slot(state, CoreType.EnumType(enum_name))
        emit_instr(state, slot, CoreOp.EnumNew(enum_name, name, []), origin)
        return slot
    }
    let base_slot = lower_expr(state, env, "", base)
    let base_ty = infer_expr_type(state, env, "", base)
    let record_index = find_record(state.program, base_ty)
    var field_ty = ""
    if record_index >= 0 {
        field_ty = field_type_of(state.program.records[record_index], name)
    }
    let slot = new_slot(state, core_type_of(state.program, field_ty))
    emit_instr(state, slot, CoreOp.FieldGet(base_slot, name), origin)
    return slot
}

fn lower_array_lit(state: LowerState, env: LowerEnv, expected: str, elements: [ExprNode],
                   origin: CoreOrigin) i64 {
    var element_ty = ""
    if len(elements) == 0 {
        if is_array_text(expected) {
            element_ty = array_inner_text(expected)
        }
        let core_element = core_type_of(state.program, element_ty)
        let slot = new_slot(state, CoreType.ArrayType(core_element))
        emit_instr(state, slot, CoreOp.ArrayNew(core_element, []), origin)
        return slot
    }
    if is_array_text(expected) {
        element_ty = array_inner_text(expected)
    } else {
        element_ty = infer_expr_type(state, env, "", elements[0])
    }
    let slots: [i64] = []
    var i = 0
    while i < len(elements) {
        push(slots, lower_expr(state, env, element_ty, elements[i]))
        i = i + 1
    }
    let core_element = core_type_of(state.program, element_ty)
    let slot = new_slot(state, CoreType.ArrayType(core_element))
    emit_instr(state, slot, CoreOp.ArrayNew(core_element, slots), origin)
    return slot
}

fn lower_record_lit(state: LowerState, env: LowerEnv, type_name: str, fields: [FieldInitNode],
                    origin: CoreOrigin) i64 {
    let record_index = find_record(state.program, type_name)
    if record_index < 0 {
        return lower_unknown_call(state, origin)
    }
    let decl = state.program.records[record_index]
    let count = len(decl.fields)
    let field_slots: [i64] = []
    var fill = 0
    while fill < count {
        push(field_slots, -1)
        fill = fill + 1
    }
    var i = 0
    while i < len(fields) {
        let field = fields[i]
        let index = record_field_index(decl, field.name)
        if index >= 0 {
            let slot = lower_expr(state, env, decl.fields[index].ty, field.expr)
            field_slots[index] = slot
        }
        i = i + 1
    }
    let ordered: [CoreFieldValue] = []
    i = 0
    while i < count {
        push(ordered, CoreFieldValue(name: decl.fields[i].name, value: field_slots[i]))
        i = i + 1
    }
    let slot = new_slot(state, CoreType.RecordType(type_name))
    emit_instr(state, slot, CoreOp.RecordNew(type_name, ordered), origin)
    return slot
}

fn lower_call(state: LowerState, env: LowerEnv, callee: ExprNode, args: [ExprNode],
              origin: CoreOrigin) i64 {
    return match callee.kind {
        ExprKind.Name(name) => lower_named_call(state, env, name, args, origin),
        ExprKind.Member(base, variant_name) => lower_constructor_call(state, env, base, variant_name, args, origin),
        _ => lower_unknown_call(state, origin)
    }
}

fn lower_call_args(state: LowerState, env: LowerEnv, args: [ExprNode], expected: [str]) [i64] {
    let slots: [i64] = []
    var i = 0
    while i < len(args) {
        var expected_ty = ""
        if i < len(expected) {
            expected_ty = expected[i]
        }
        push(slots, lower_expr(state, env, expected_ty, args[i]))
        i = i + 1
    }
    return slots
}

fn lower_named_call(state: LowerState, env: LowerEnv, name: str, args: [ExprNode],
                    origin: CoreOrigin) i64 {
    if is_builtin_name(name) {
        return lower_builtin(state, env, name, args, origin)
    }
    let function_index = find_function(state.program, name)
    if function_index < 0 {
        return lower_unknown_call(state, origin)
    }
    let func = state.program.functions[function_index]
    let arg_slots = lower_call_args(state, env, args, param_types(func.params))
    let slot = new_slot(state, core_type_of(state.program, func.return_type))
    emit_instr(state, slot, CoreOp.CallUser(name, arg_slots), origin)
    return slot
}

fn lower_constructor_call(state: LowerState, env: LowerEnv, base: ExprNode, variant_name: str,
                          args: [ExprNode], origin: CoreOrigin) i64 {
    let enum_name = enum_base_name(state, env, base)
    if enum_name == "" {
        return lower_unknown_call(state, origin)
    }
    let enum_index = find_enum(state.program, enum_name)
    if enum_index < 0 {
        return lower_unknown_call(state, origin)
    }
    let payload = variant_payload(state.program.enums[enum_index], variant_name)
    let arg_slots = lower_call_args(state, env, args, payload)
    let slot = new_slot(state, CoreType.EnumType(enum_name))
    emit_instr(state, slot, CoreOp.EnumNew(enum_name, variant_name, arg_slots), origin)
    return slot
}

fn lower_builtin(state: LowerState, env: LowerEnv, name: str, args: [ExprNode],
                 origin: CoreOrigin) i64 {
    if name == "print" {
        return lower_print_call(state, env, args, origin)
    } else if name == "len" {
        return lower_len_call(state, env, args, origin)
    } else if name == "push" {
        return lower_push_call(state, env, args, origin)
    } else if name == "char_at" {
        return lower_char_at_call(state, env, args, origin)
    } else if name == "substring" {
        return lower_substring_call(state, env, args, origin)
    } else if name == "ord" {
        return lower_ord_call(state, env, args, origin)
    } else if name == "chr" {
        return lower_chr_call(state, env, args, origin)
    } else if name == "utf8_len" {
        return lower_utf8_len_call(state, env, args, origin)
    } else if name == "int_to_str" {
        return lower_int_to_str_call(state, env, args, origin)
    } else if name == "file_exists" {
        return lower_file_exists_call(state, env, args, origin)
    } else if name == "read_file" {
        return lower_read_file_call(state, env, args, origin)
    } else if name == "write_file" {
        return lower_write_file_call(state, env, args, origin)
    } else if name == "argc" {
        return lower_argc_call(state, origin)
    } else if name == "arg" {
        return lower_arg_call(state, env, args, origin)
    } else if name == "foreign_i64" {
        return lower_foreign_i64_call(state, env, args, origin)
    }
    return lower_unknown_call(state, origin)
}

fn lower_foreign_i64_call(state: LowerState, env: LowerEnv, args: [ExprNode], origin: CoreOrigin) i64 {
    let name_slot = lower_expr(state, env, "str", args[0])
    let args_slot = lower_expr(state, env, "[i64]", args[1])
    let slot = new_slot(state, CoreType.IntType)
    emit_instr(state, slot, CoreOp.ForeignI64(name_slot, args_slot), origin)
    return slot
}

fn lower_print_call(state: LowerState, env: LowerEnv, args: [ExprNode], origin: CoreOrigin) i64 {
    let arg = lower_expr(state, env, "", args[0])
    let slot = new_slot(state, CoreType.VoidType)
    emit_instr(state, slot, CoreOp.Print(arg), origin)
    return slot
}

fn lower_len_call(state: LowerState, env: LowerEnv, args: [ExprNode], origin: CoreOrigin) i64 {
    let arg = lower_expr(state, env, "", args[0])
    let slot = new_slot(state, CoreType.IntType)
    emit_instr(state, slot, CoreOp.Len(arg), origin)
    return slot
}

fn lower_push_call(state: LowerState, env: LowerEnv, args: [ExprNode], origin: CoreOrigin) i64 {
    let array_slot = lower_expr(state, env, "", args[0])
    let array_ty = infer_expr_type(state, env, "", args[0])
    var element_ty = ""
    if is_array_text(array_ty) {
        element_ty = array_inner_text(array_ty)
    }
    let value_slot = lower_expr(state, env, element_ty, args[1])
    let slot = new_slot(state, CoreType.VoidType)
    emit_instr(state, slot, CoreOp.ArrayPush(array_slot, value_slot), origin)
    return slot
}

fn lower_char_at_call(state: LowerState, env: LowerEnv, args: [ExprNode], origin: CoreOrigin) i64 {
    let text = lower_expr(state, env, "str", args[0])
    let index = lower_expr(state, env, "i64", args[1])
    let slot = new_slot(state, CoreType.StrType)
    emit_instr(state, slot, CoreOp.CharAt(text, index), origin)
    return slot
}

fn lower_substring_call(state: LowerState, env: LowerEnv, args: [ExprNode], origin: CoreOrigin) i64 {
    let text = lower_expr(state, env, "str", args[0])
    let start = lower_expr(state, env, "i64", args[1])
    let end = lower_expr(state, env, "i64", args[2])
    let slot = new_slot(state, CoreType.StrType)
    emit_instr(state, slot, CoreOp.Substring(text, start, end), origin)
    return slot
}

fn lower_ord_call(state: LowerState, env: LowerEnv, args: [ExprNode], origin: CoreOrigin) i64 {
    let text = lower_expr(state, env, "str", args[0])
    let slot = new_slot(state, CoreType.IntType)
    emit_instr(state, slot, CoreOp.Ord(text), origin)
    return slot
}

fn lower_chr_call(state: LowerState, env: LowerEnv, args: [ExprNode], origin: CoreOrigin) i64 {
    let index = lower_expr(state, env, "i64", args[0])
    let slot = new_slot(state, CoreType.StrType)
    emit_instr(state, slot, CoreOp.Chr(index), origin)
    return slot
}

fn lower_utf8_len_call(state: LowerState, env: LowerEnv, args: [ExprNode], origin: CoreOrigin) i64 {
    let text = lower_expr(state, env, "str", args[0])
    let slot = new_slot(state, CoreType.IntType)
    emit_instr(state, slot, CoreOp.Utf8Len(text), origin)
    return slot
}

fn lower_int_to_str_call(state: LowerState, env: LowerEnv, args: [ExprNode], origin: CoreOrigin) i64 {
    let value = lower_expr(state, env, "i64", args[0])
    let slot = new_slot(state, CoreType.StrType)
    emit_instr(state, slot, CoreOp.IntToStr(value), origin)
    return slot
}

fn lower_file_exists_call(state: LowerState, env: LowerEnv, args: [ExprNode], origin: CoreOrigin) i64 {
    let path = lower_expr(state, env, "str", args[0])
    let slot = new_slot(state, CoreType.BoolType)
    emit_instr(state, slot, CoreOp.FileExists(path), origin)
    return slot
}

fn lower_read_file_call(state: LowerState, env: LowerEnv, args: [ExprNode], origin: CoreOrigin) i64 {
    let path = lower_expr(state, env, "str", args[0])
    let slot = new_slot(state, CoreType.StrType)
    emit_instr(state, slot, CoreOp.ReadFile(path), origin)
    return slot
}

fn lower_write_file_call(state: LowerState, env: LowerEnv, args: [ExprNode], origin: CoreOrigin) i64 {
    let path = lower_expr(state, env, "str", args[0])
    let text = lower_expr(state, env, "str", args[1])
    let slot = new_slot(state, CoreType.VoidType)
    emit_instr(state, slot, CoreOp.WriteFile(path, text), origin)
    return slot
}

fn lower_argc_call(state: LowerState, origin: CoreOrigin) i64 {
    let slot = new_slot(state, CoreType.IntType)
    emit_instr(state, slot, CoreOp.Argc, origin)
    return slot
}

fn lower_arg_call(state: LowerState, env: LowerEnv, args: [ExprNode], origin: CoreOrigin) i64 {
    let index = lower_expr(state, env, "i64", args[0])
    let slot = new_slot(state, CoreType.StrType)
    emit_instr(state, slot, CoreOp.Arg(index), origin)
    return slot
}

fn lower_match(state: LowerState, env: LowerEnv, expected: str, scrutinee: ExprNode,
               arms: [MatchArmNode], origin: CoreOrigin) i64 {
    let result_ty = infer_match_type(state, env, expected, scrutinee, arms)
    let result_slot = new_slot(state, core_type_of(state.program, result_ty))
    let scrutinee_slot = lower_expr(state, env, "", scrutinee)
    let scrutinee_ty = infer_expr_type(state, env, "", scrutinee)
    let merge_label = reserve_block(state, origin)
    var default_done = false
    var i = 0
    while i < len(arms) and not default_done {
        let arm = arms[i]
        let pattern = arm.pattern
        let variant_name = pattern_variant_name(pattern)
        let bind_name = pattern_bind_name(pattern)
        if variant_name != "" {
            let arm_label = reserve_block(state, origin_of(pattern.span))
            let next_label = reserve_block(state, origin_of(pattern.span))
            let condition_slot = new_slot(state, CoreType.BoolType)
            emit_instr(state, condition_slot, CoreOp.IsVariant(scrutinee_slot, variant_name), origin_of(pattern.span))
            terminate_block(state, CoreTerminator.Branch(condition_slot, arm_label, next_label))
            start_block(state, arm_label)
            let arm_env = env_child(env)
            var payload = empty_strings()
            let enum_index = find_enum(state.program, scrutinee_ty)
            if enum_index >= 0 {
                payload = variant_payload(state.program.enums[enum_index], variant_name)
            }
            let args = pattern_args(pattern)
            var j = 0
            while j < len(args) {
                let arg_name = pattern_bind_name(args[j])
                if arg_name != "" {
                    var arg_ty = ""
                    if j < len(payload) {
                        arg_ty = payload[j]
                    }
                    let arg_slot = new_slot(state, core_type_of(state.program, arg_ty))
                    emit_instr(state, arg_slot, CoreOp.GetPayload(scrutinee_slot, variant_name, j),
                               origin_of(args[j].span))
                    push(arm_env.bindings, LowerBinding(name: arg_name, ty: arg_ty, slot: arg_slot))
                }
                j = j + 1
            }
            let body_slot = lower_expr(state, arm_env, result_ty, arm.body)
            emit_instr(state, result_slot, CoreOp.Copy(body_slot), origin_of(arm.span))
            terminate_block(state, CoreTerminator.Jump(merge_label))
            start_block(state, next_label)
        } else {
            let arm_label = reserve_block(state, origin_of(pattern.span))
            terminate_block(state, CoreTerminator.Jump(arm_label))
            start_block(state, arm_label)
            let arm_env = env_child(env)
            if bind_name != "" {
                let bind_slot = new_slot(state, core_type_of(state.program, scrutinee_ty))
                emit_instr(state, bind_slot, CoreOp.Copy(scrutinee_slot), origin_of(pattern.span))
                push(arm_env.bindings, LowerBinding(name: bind_name, ty: scrutinee_ty, slot: bind_slot))
            }
            let body_slot = lower_expr(state, arm_env, result_ty, arm.body)
            emit_instr(state, result_slot, CoreOp.Copy(body_slot), origin_of(arm.span))
            terminate_block(state, CoreTerminator.Jump(merge_label))
            default_done = true
        }
        i = i + 1
    }
    if not default_done {
        terminate_block(state, CoreTerminator.Fault("X-RUNTIME-MATCH", "no match arm matched", origin))
    }
    start_block(state, merge_label)
    return result_slot
}

fn lower_binding_stmt(state: LowerState, env: LowerEnv, name: str, annotation: OptionalType,
                      expr: ExprNode, origin: CoreOrigin) void {
    let expected = optional_type_text(annotation)
    let temp = lower_expr(state, env, expected, expr)
    var binding_ty = expected
    if binding_ty == "" {
        binding_ty = infer_expr_type(state, env, "", expr)
    }
    let slot = new_slot(state, core_type_of(state.program, binding_ty))
    emit_instr(state, slot, CoreOp.Copy(temp), origin)
    push(env.bindings, LowerBinding(name: name, ty: binding_ty, slot: slot))
}

fn lower_assign_stmt(state: LowerState, env: LowerEnv, name: str, expr: ExprNode,
                     origin: CoreOrigin) void {
    let slot = binding_slot(env, name)
    let target_ty = binding_type(env, name)
    let temp = lower_expr(state, env, target_ty, expr)
    emit_instr(state, slot, CoreOp.Copy(temp), origin)
}

fn lower_index_assign_stmt(state: LowerState, env: LowerEnv, base: ExprNode, index: ExprNode,
                           rhs: ExprNode, origin: CoreOrigin) void {
    let base_slot = lower_expr(state, env, "", base)
    let base_ty = infer_expr_type(state, env, "", base)
    var element_ty = ""
    if is_array_text(base_ty) {
        element_ty = array_inner_text(base_ty)
    }
    let index_slot = lower_expr(state, env, "i64", index)
    let check_slot = new_slot(state, CoreType.VoidType)
    emit_instr(state, check_slot, CoreOp.CheckIndex(base_slot, index_slot), origin)
    let rhs_slot = lower_expr(state, env, element_ty, rhs)
    let set_slot = new_slot(state, CoreType.VoidType)
    emit_instr(state, set_slot, CoreOp.ArraySet(base_slot, index_slot, rhs_slot), origin)
}

fn lower_return_value(state: LowerState, env: LowerEnv, expr: ExprNode) void {
    let slot = lower_expr(state, env, state.return_type, expr)
    terminate_block(state, CoreTerminator.ReturnValue(slot))
}

fn lower_return_stmt(state: LowerState, env: LowerEnv, value: OptionalExpr, origin: CoreOrigin) void {
    match value {
        OptionalExpr.NoExpr => terminate_block(state, CoreTerminator.ReturnVoid),
        OptionalExpr.SomeExpr(expr) => lower_return_value(state, env, expr)
    }
}

fn lower_expr_stmt(state: LowerState, env: LowerEnv, expr: ExprNode, origin: CoreOrigin) void {
    let ignored = lower_expr(state, env, "", expr)
}

fn lower_block_stmt(state: LowerState, env: LowerEnv, block: BlockNode, origin: CoreOrigin) void {
    lower_block(state, env, block)
}

fn lower_else_some(state: LowerState, env: LowerEnv, block: BlockNode, merge_label: i64) void {
    lower_block(state, env, block)
    if block_is_open(state) {
        terminate_block(state, CoreTerminator.Jump(merge_label))
    }
}

fn lower_else_block(state: LowerState, env: LowerEnv, otherwise: OptionalBlock, merge_label: i64) void {
    match otherwise {
        OptionalBlock.NoBlock => terminate_block(state, CoreTerminator.Jump(merge_label)),
        OptionalBlock.SomeBlock(block) => lower_else_some(state, env, block, merge_label)
    }
}

fn lower_if_stmt(state: LowerState, env: LowerEnv, cond: ExprNode, then_block: BlockNode,
                 otherwise: OptionalBlock, origin: CoreOrigin) void {
    let condition_slot = lower_expr(state, env, "bool", cond)
    let then_label = reserve_block(state, origin)
    let else_label = reserve_block(state, origin)
    let merge_label = reserve_block(state, origin)
    terminate_block(state, CoreTerminator.Branch(condition_slot, then_label, else_label))
    start_block(state, then_label)
    lower_block(state, env, then_block)
    if block_is_open(state) {
        terminate_block(state, CoreTerminator.Jump(merge_label))
    }
    start_block(state, else_label)
    lower_else_block(state, env, otherwise, merge_label)
    start_block(state, merge_label)
}

fn lower_while_stmt(state: LowerState, env: LowerEnv, cond: ExprNode, body: BlockNode,
                    origin: CoreOrigin) void {
    let cond_label = reserve_block(state, origin)
    let body_label = reserve_block(state, origin)
    let exit_label = reserve_block(state, origin)
    terminate_block(state, CoreTerminator.Jump(cond_label))
    start_block(state, cond_label)
    let condition_slot = lower_expr(state, env, "bool", cond)
    terminate_block(state, CoreTerminator.Branch(condition_slot, body_label, exit_label))
    start_block(state, body_label)
    lower_block(state, env, body)
    if block_is_open(state) {
        terminate_block(state, CoreTerminator.Jump(cond_label))
    }
    start_block(state, exit_label)
}

fn lower_stmt(state: LowerState, env: LowerEnv, stmt: StmtNode) void {
    let origin = origin_of(stmt.span)
    match stmt.kind {
        StmtKind.Binding(name, annotation, mutable, expr) =>
            lower_binding_stmt(state, env, name, annotation, expr, origin),
        StmtKind.Assign(name, expr) => lower_assign_stmt(state, env, name, expr, origin),
        StmtKind.IndexAssign(base, index, rhs) => lower_index_assign_stmt(state, env, base, index, rhs, origin),
        StmtKind.Return(value) => lower_return_stmt(state, env, value, origin),
        StmtKind.ExprStmt(expr) => lower_expr_stmt(state, env, expr, origin),
        StmtKind.Block(block) => lower_block_stmt(state, env, block, origin),
        StmtKind.If(cond, then_block, otherwise) => lower_if_stmt(state, env, cond, then_block, otherwise, origin),
        StmtKind.While(cond, body) => lower_while_stmt(state, env, cond, body, origin)
    }
}

fn lower_block(state: LowerState, env: LowerEnv, block: BlockNode) void {
    let child = env_child(env)
    var i = 0
    while i < len(block.statements) {
        let stmt = block.statements[i]
        ensure_open(state, origin_of(stmt.span))
        lower_stmt(state, child, stmt)
        i = i + 1
    }
}

fn lower_function(program: ProgramNode, func: FunctionNode) CoreFunction {
    let origin = origin_of(func.span)
    if func.external {
        let external_params: [CoreParam] = []
        var j = 0
        while j < len(func.params) {
            push(external_params, CoreParam(name: func.params[j].name, ty: core_type_of(program, func.params[j].ty)))
            j = j + 1
        }
        return CoreFunction(name: func.name, params: external_params,
                            return_type: core_type_of(program, func.return_type),
                            slots: [], blocks: [], origin: origin, exported: false, external: true)
    }
    let state = new_lower_state(program, func.return_type)
    let root_env = start_env()
    var i = 0
    while i < len(func.params) {
        let param = func.params[i]
        let slot = new_slot(state, core_type_of(program, param.ty))
        push(root_env.bindings, LowerBinding(name: param.name, ty: param.ty, slot: slot))
        i = i + 1
    }
    let entry = reserve_block(state, origin)
    start_block(state, entry)
    i = 0
    while i < len(func.conditions) {
        let condition = func.conditions[i]
        let condition_slot = lower_expr(state, root_env, "bool", condition)
        let require_slot = new_slot(state, CoreType.VoidType)
        emit_instr(state, require_slot, CoreOp.Require(condition_slot, func.name), origin_of(condition.span))
        i = i + 1
    }
    lower_block(state, root_env, func.body)
    if block_is_open(state) {
        if func.return_type == "void" {
            terminate_block(state, CoreTerminator.ReturnVoid)
        } else {
            terminate_block(state, CoreTerminator.Fault("X-RUNTIME-NO-RETURN",
                                                        func.name + " finished without returning", origin))
        }
    }
    let params: [CoreParam] = []
    i = 0
    while i < len(func.params) {
        let param = func.params[i]
        push(params, CoreParam(name: param.name, ty: core_type_of(program, param.ty)))
        i = i + 1
    }
    return CoreFunction(name: func.name, params: params,
                        return_type: core_type_of(program, func.return_type),
                        slots: state.slot_types, blocks: state.blocks, origin: origin,
                        exported: func.exported, external: false)
}

fn lower_record(program: ProgramNode, decl: RecordDeclNode) CoreRecordDecl {
    let fields: [CoreFieldDecl] = []
    var i = 0
    while i < len(decl.fields) {
        let field = decl.fields[i]
        push(fields, CoreFieldDecl(name: field.name, ty: core_type_of(program, field.ty)))
        i = i + 1
    }
    return CoreRecordDecl(name: decl.name, fields: fields, origin: origin_of(decl.span))
}

fn lower_enum(program: ProgramNode, decl: EnumDeclNode) CoreEnumDecl {
    let variants: [CoreVariantDecl] = []
    var i = 0
    while i < len(decl.variants) {
        let variant = decl.variants[i]
        push(variants, CoreVariantDecl(name: variant.name, payload: core_types_of(program, variant.payload)))
        i = i + 1
    }
    return CoreEnumDecl(name: decl.name, variants: variants, origin: origin_of(decl.span))
}

pub fn lower(program: ProgramNode) CoreProgram {
    let records: [CoreRecordDecl] = []
    var i = 0
    while i < len(program.records) {
        push(records, lower_record(program, program.records[i]))
        i = i + 1
    }
    let enums: [CoreEnumDecl] = []
    i = 0
    while i < len(program.enums) {
        push(enums, lower_enum(program, program.enums[i]))
        i = i + 1
    }
    let functions: [CoreFunction] = []
    i = 0
    while i < len(program.functions) {
        push(functions, lower_function(program, program.functions[i]))
        i = i + 1
    }
    return CoreProgram(schema: 1, records: records, enums: enums, functions: functions)
}
