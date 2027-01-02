import core

record EmitState(
    lines: [str],
    globals: [str],
    next_label: [i64],
    next_temp: [i64],
    next_global: [i64],
    ctexts: [str],
    cnames: [str],
    rtexts: [str],
    rnames: [str],
    rectexts: [str],
    recnames: [str],
    program: CoreProgram,
    entry_allocas: [str],
    param_flags: [i64],
    param_base: [i64],
    stack_dests: [i64],
    lengths: [i64],
    length_bases: [i64],
    slot_lengths: [i64]
)

fn new_state(program: CoreProgram, param_flags: [i64], param_base: [i64],
             lengths: [i64], length_bases: [i64]) EmitState {
    return EmitState(
        lines: [],
        globals: [],
        next_label: [0],
        next_temp: [0],
        next_global: [0],
        ctexts: [],
        cnames: [],
        rtexts: [],
        rnames: [],
        rectexts: [],
        recnames: [],
        program: program,
        entry_allocas: [],
        param_flags: param_flags,
        param_base: param_base,
        stack_dests: [],
        lengths: lengths,
        length_bases: length_bases,
        slot_lengths: []
    )
}

fn emit_line(state: EmitState, text: str) void {
    push(state.lines, text + "\n")
}

fn emit_global(state: EmitState, text: str) void {
    push(state.globals, text + "\n")
}

fn child_emit_state(state: EmitState, stack_dests: [i64], slot_lengths: [i64]) EmitState {
    return EmitState(
        lines: [],
        globals: state.globals,
        next_label: state.next_label,
        next_temp: state.next_temp,
        next_global: state.next_global,
        ctexts: state.ctexts,
        cnames: state.cnames,
        rtexts: state.rtexts,
        rnames: state.rnames,
        rectexts: state.rectexts,
        recnames: state.recnames,
        program: state.program,
        entry_allocas: [],
        param_flags: state.param_flags,
        param_base: state.param_base,
        stack_dests: stack_dests,
        lengths: state.lengths,
        length_bases: state.length_bases,
        slot_lengths: slot_lengths
    )
}

fn emit_entry_alloca(state: EmitState, element: str) str {
    let name = next_temp(state)
    push(state.entry_allocas, "  " + name + " = alloca " + element)
    return name
}

fn concat_parts(parts: [str], lo: i64, hi: i64) str {
    if lo >= hi {
        return ""
    }
    if hi - lo == 1 {
        return parts[lo]
    }
    let mid = lo + (hi - lo) / 2
    return concat_parts(parts, lo, mid) + concat_parts(parts, mid, hi)
}

fn next_temp(state: EmitState) str {
    let index = state.next_temp[0]
    state.next_temp[0] = index + 1
    return "%t" + int_to_str(index)
}

fn next_label(state: EmitState) str {
    let index = state.next_label[0]
    state.next_label[0] = index + 1
    return "x_l" + int_to_str(index)
}

fn hex_digit(value: i64) str {
    return char_at("0123456789ABCDEF", value)
}

fn hex_byte(value: i64) str {
    return chr(92) + hex_digit(value / 16) + hex_digit(value % 16)
}

fn encode_ir_bytes(text: str) str {
    var out = ""
    let count = len(text)
    var i = 0
    while i < count {
        let point = ord(char_at(text, i))
        if point < 128 {
            out = out + hex_byte(point)
        } else if point < 2048 {
            out = out + hex_byte(192 + point / 64)
            out = out + hex_byte(128 + point % 64)
        } else if point < 65536 {
            out = out + hex_byte(224 + point / 4096)
            out = out + hex_byte(128 + (point / 64) % 64)
            out = out + hex_byte(128 + point % 64)
        } else {
            out = out + hex_byte(240 + point / 262144)
            out = out + hex_byte(128 + (point / 4096) % 64)
            out = out + hex_byte(128 + (point / 64) % 64)
            out = out + hex_byte(128 + point % 64)
        }
        i = i + 1
    }
    return out
}

fn intern_raw(state: EmitState, text: str) str {
    var i = 0
    while i < len(state.rtexts) {
        if state.rtexts[i] == text {
            return state.rnames[i]
        }
        i = i + 1
    }
    let name = "@.b" + int_to_str(state.next_global[0])
    state.next_global[0] = state.next_global[0] + 1
    let size = utf8_len(text)
    var line = name + " = private unnamed_addr constant [" + int_to_str(size) + " x i8] "
    if size == 0 {
        line = line + "zeroinitializer"
    } else {
        line = line + "c\"" + encode_ir_bytes(text) + "\""
    }
    line = line + ", align 1"
    emit_global(state, line)
    push(state.rtexts, text)
    push(state.rnames, name)
    return name
}

fn intern_c(state: EmitState, text: str) str {
    var i = 0
    while i < len(state.ctexts) {
        if state.ctexts[i] == text {
            return state.cnames[i]
        }
        i = i + 1
    }
    let name = "@.c" + int_to_str(state.next_global[0])
    state.next_global[0] = state.next_global[0] + 1
    let size = utf8_len(text) + 1
    let line = name + " = private unnamed_addr constant [" + int_to_str(size) + " x i8] c\""
        + encode_ir_bytes(text) + "\\00\", align 1"
    emit_global(state, line)
    push(state.ctexts, text)
    push(state.cnames, name)
    return name
}

fn type_repr(ty: CoreType) str {
    return match ty {
        CoreType.IntType => "i64",
        CoreType.BoolType => "i1",
        CoreType.VoidType => "i8",
        _ => "ptr"
    }
}

fn type_return(ty: CoreType) str {
    return match ty {
        CoreType.VoidType => "void",
        _ => type_repr(ty)
    }
}

fn is_void_type(ty: CoreType) bool {
    return match ty {
        CoreType.VoidType => true,
        _ => false
    }
}

fn slot_type(func: CoreFunction, slot: i64) CoreType {
    if slot >= 0 and slot < len(func.slots) {
        return func.slots[slot]
    }
    return CoreType.VoidType
}

fn mangle_function(name: str) str {
    var out = "x_fn_"
    let count = len(name)
    var i = 0
    while i < count {
        let point = ord(char_at(name, i))
        let is_lower = point >= 97 and point <= 122
        let is_upper = point >= 65 and point <= 90
        let is_digit = point >= 48 and point <= 57
        if is_lower or is_upper or is_digit {
            out = out + char_at(name, i)
        } else if point < 256 {
            out = out + "_" + hex_digit(point / 16) + hex_digit(point % 16)
        } else {
            out = out + "_u" + int_to_str(point)
        }
        i = i + 1
    }
    return out
}

fn c_type_is_int(ty: CoreType) bool {
    return match ty {
        CoreType.IntType => true,
        _ => false
    }
}

fn c_type_is_bool(ty: CoreType) bool {
    return match ty {
        CoreType.BoolType => true,
        _ => false
    }
}

fn is_i64_array(ty: CoreType) bool {
    return match ty {
        CoreType.ArrayType(inner) => c_type_is_int(inner),
        _ => false
    }
}

fn record_name_if(ty: CoreType) str {
    return match ty {
        CoreType.RecordType(name) => name,
        _ => ""
    }
}

fn has_dot_text(text: str) bool {
    var i = 0
    while i < len(text) {
        if char_at(text, i) == "." {
            return true
        }
        i = i + 1
    }
    return false
}

fn find_record_index(program: CoreProgram, name: str) i64 {
    var i = 0
    while i < len(program.records) {
        if program.records[i].name == name {
            return i
        }
        i = i + 1
    }
    return -1
}

fn find_core_function(program: CoreProgram, name: str) i64 {
    var i = 0
    while i < len(program.functions) {
        if program.functions[i].name == name {
            return i
        }
        i = i + 1
    }
    return -1
}

record StackSummary(flags: [i64], base: [i64])

fn stack_zero_flags(count: i64) [i64] {
    var flags: [i64] = []
    var i = 0
    while i < count {
        push(flags, 0)
        i = i + 1
    }
    return flags
}

fn stack_param_base(program: CoreProgram) [i64] {
    var base: [i64] = []
    push(base, 0)
    var i = 0
    while i < len(program.functions) {
        push(base, base[i] + len(program.functions[i].params))
        i = i + 1
    }
    return base
}

fn stack_slot_tainted(slot: i64, taint: [i64]) bool {
    return slot >= 0 and slot < len(taint) and taint[slot] != 0
}

fn stack_any_tainted(slots: [i64], taint: [i64]) bool {
    var i = 0
    while i < len(slots) {
        if stack_slot_tainted(slots[i], taint) {
            return true
        }
        i = i + 1
    }
    return false
}

fn stack_any_field_tainted(fields: [CoreFieldValue], taint: [i64]) bool {
    var i = 0
    while i < len(fields) {
        if stack_slot_tainted(fields[i].value, taint) {
            return true
        }
        i = i + 1
    }
    return false
}

fn stack_copy_source(op: CoreOp) i64 {
    return match op {
        CoreOp.Copy(source) => source,
        _ => -1
    }
}

fn stack_call_arg_escapes(program: CoreProgram, name: str, arguments: [i64], taint: [i64],
                          flags: [i64], param_base: [i64]) bool {
    var any_tainted = false
    var i = 0
    while i < len(arguments) {
        if stack_slot_tainted(arguments[i], taint) {
            any_tainted = true
        }
        i = i + 1
    }
    if not any_tainted {
        return false
    }
    let callee_index = find_core_function(program, name)
    if callee_index < 0 {
        return true
    }
    let callee = program.functions[callee_index]
    if callee.external {
        return true
    }
    i = 0
    while i < len(arguments) {
        if stack_slot_tainted(arguments[i], taint) {
            if i >= len(callee.params) {
                return true
            }
            if not is_i64_array(callee.params[i].ty) {
                return true
            }
            if flags[param_base[callee_index] + i] != 0 {
                return true
            }
        }
        i = i + 1
    }
    return false
}

fn stack_op_escapes_param(program: CoreProgram, op: CoreOp, taint: [i64],
                          flags: [i64], param_base: [i64]) bool {
    return match op {
        CoreOp.ArrayNew(element, items) => stack_any_tainted(items, taint),
        CoreOp.ArraySet(array, index, value) => stack_slot_tainted(value, taint),
        CoreOp.ArrayPush(array, value) => stack_slot_tainted(value, taint),
        CoreOp.RecordNew(type_name, fields) => stack_any_field_tainted(fields, taint),
        CoreOp.EnumNew(enum_name, variant_name, payload) => stack_any_tainted(payload, taint),
        CoreOp.CallUser(name, arguments) =>
            stack_call_arg_escapes(program, name, arguments, taint, flags, param_base),
        CoreOp.ForeignI64(name, arguments) =>
            stack_slot_tainted(name, taint) or stack_slot_tainted(arguments, taint),
        _ => false
    }
}

fn stack_terminator_escapes_param(terminator: CoreTerminator, taint: [i64]) bool {
    return match terminator {
        CoreTerminator.ReturnValue(slot) => stack_slot_tainted(slot, taint),
        _ => false
    }
}

fn stack_param_escapes(program: CoreProgram, function_index: i64, param_index: i64,
                       flags: [i64], param_base: [i64]) bool {
    let func = program.functions[function_index]
    let taint = stack_zero_flags(len(func.slots))
    if param_index < 0 or param_index >= len(taint) {
        return true
    }
    taint[param_index] = 1
    var changed = true
    while changed {
        changed = false
        var bi = 0
        while bi < len(func.blocks) {
            let block = func.blocks[bi]
            var ii = 0
            while ii < len(block.instructions) {
                let instr = block.instructions[ii]
                let source = stack_copy_source(instr.op)
                if source >= 0 and source < len(taint) and taint[source] != 0 {
                    if instr.dest >= 0 and instr.dest < len(taint) and taint[instr.dest] == 0 {
                        taint[instr.dest] = 1
                        changed = true
                    }
                }
                ii = ii + 1
            }
            bi = bi + 1
        }
    }
    var bj = 0
    while bj < len(func.blocks) {
        let block = func.blocks[bj]
        var ij = 0
        while ij < len(block.instructions) {
            let instr = block.instructions[ij]
            if stack_op_escapes_param(program, instr.op, taint, flags, param_base) {
                return true
            }
            ij = ij + 1
        }
        if stack_terminator_escapes_param(block.terminator, taint) {
            return true
        }
        bj = bj + 1
    }
    return false
}

fn compute_stack_summary(program: CoreProgram) StackSummary {
    let base = stack_param_base(program)
    let flags = stack_zero_flags(base[len(program.functions)])
    var changed = true
    while changed {
        changed = false
        var fi = 0
        while fi < len(program.functions) {
            let func = program.functions[fi]
            if not func.external {
                var p = 0
                while p < len(func.params) {
                    if is_i64_array(func.params[p].ty) and flags[base[fi] + p] == 0 {
                        if stack_param_escapes(program, fi, p, flags, base) {
                            flags[base[fi] + p] = 1
                            changed = true
                        }
                    }
                    p = p + 1
                }
            }
            fi = fi + 1
        }
    }
    return StackSummary(flags: flags, base: base)
}

fn stack_op_is_i64_array_new(op: CoreOp) bool {
    return match op {
        CoreOp.ArrayNew(element, items) => c_type_is_int(element),
        _ => false
    }
}

fn stack_slot_in_list(slots: [i64], slot: i64) bool {
    var i = 0
    while i < len(slots) {
        if slots[i] == slot {
            return true
        }
        i = i + 1
    }
    return false
}

fn stack_field_in_list(fields: [CoreFieldValue], slot: i64) bool {
    var i = 0
    while i < len(fields) {
        if fields[i].value == slot {
            return true
        }
        i = i + 1
    }
    return false
}

fn stack_op_reads_slot(op: CoreOp, slot: i64) bool {
    return match op {
        CoreOp.ConstInt(value) => false,
        CoreOp.ConstBool(value) => false,
        CoreOp.ConstStr(text) => false,
        CoreOp.Copy(source) => source == slot,
        CoreOp.NegInt(operand) => operand == slot,
        CoreOp.NotBool(operand) => operand == slot,
        CoreOp.AddInt(left, right) => left == slot or right == slot,
        CoreOp.SubInt(left, right) => left == slot or right == slot,
        CoreOp.MulInt(left, right) => left == slot or right == slot,
        CoreOp.DivInt(left, right) => left == slot or right == slot,
        CoreOp.ModInt(left, right) => left == slot or right == slot,
        CoreOp.AddStr(left, right) => left == slot or right == slot,
        CoreOp.LtInt(left, right) => left == slot or right == slot,
        CoreOp.LeInt(left, right) => left == slot or right == slot,
        CoreOp.GtInt(left, right) => left == slot or right == slot,
        CoreOp.GeInt(left, right) => left == slot or right == slot,
        CoreOp.Eq(left, right) => left == slot or right == slot,
        CoreOp.Ne(left, right) => left == slot or right == slot,
        CoreOp.ArrayNew(element, items) => stack_slot_in_list(items, slot),
        CoreOp.ArrayIndex(array, index) => array == slot or index == slot,
        CoreOp.CheckIndex(array, index) => array == slot or index == slot,
        CoreOp.ArraySet(array, index, value) => array == slot or index == slot or value == slot,
        CoreOp.ArrayPush(array, value) => array == slot or value == slot,
        CoreOp.Len(source) => source == slot,
        CoreOp.RecordNew(type_name, fields) => stack_field_in_list(fields, slot),
        CoreOp.FieldGet(base, field_name) => base == slot,
        CoreOp.EnumNew(enum_name, variant_name, payload) => stack_slot_in_list(payload, slot),
        CoreOp.IsVariant(value, variant_name) => value == slot,
        CoreOp.GetPayload(value, variant_name, index) => value == slot,
        CoreOp.CallUser(name, arguments) => stack_slot_in_list(arguments, slot),
        CoreOp.Print(value) => value == slot,
        CoreOp.CharAt(text, index) => text == slot or index == slot,
        CoreOp.Substring(text, start, end) => text == slot or start == slot or end == slot,
        CoreOp.Ord(text) => text == slot,
        CoreOp.Chr(point) => point == slot,
        CoreOp.Utf8Len(text) => text == slot,
        CoreOp.IntToStr(source) => source == slot,
        CoreOp.FileExists(path) => path == slot,
        CoreOp.ReadFile(path) => path == slot,
        CoreOp.WriteFile(path, content) => path == slot or content == slot,
        CoreOp.Argc => false,
        CoreOp.Arg(index) => index == slot,
        CoreOp.Require(condition, name) => condition == slot,
        CoreOp.ForeignI64(name, arguments) => name == slot or arguments == slot
    }
}

fn stack_call_arg_stable(program: CoreProgram, name: str, arg_index: i64,
                         flags: [i64], param_base: [i64]) bool {
    let callee_index = find_core_function(program, name)
    if callee_index < 0 {
        return false
    }
    let callee = program.functions[callee_index]
    if callee.external or arg_index < 0 or arg_index >= len(callee.params) {
        return false
    }
    if not is_i64_array(callee.params[arg_index].ty) {
        return false
    }
    return flags[param_base[callee_index] + arg_index] == 0
}

fn stack_call_slot_escapes(program: CoreProgram, name: str, arguments: [i64], slot: i64,
                           flags: [i64], param_base: [i64]) bool {
    var i = 0
    while i < len(arguments) {
        if arguments[i] == slot and not stack_call_arg_stable(program, name, i, flags, param_base) {
            return true
        }
        i = i + 1
    }
    return false
}

fn stack_op_slot_escapes(program: CoreProgram, op: CoreOp, slot: i64,
                         flags: [i64], param_base: [i64]) bool {
    return match op {
        CoreOp.Eq(left, right) => false,
        CoreOp.Ne(left, right) => false,
        CoreOp.ArrayIndex(array, index) => index == slot,
        CoreOp.CheckIndex(array, index) => index == slot,
        CoreOp.ArraySet(array, index, value) => index == slot or value == slot,
        CoreOp.ArrayPush(array, value) => value == slot,
        CoreOp.Len(source) => false,
        CoreOp.Print(value) => false,
        CoreOp.CallUser(name, arguments) =>
            stack_call_slot_escapes(program, name, arguments, slot, flags, param_base),
        CoreOp.Copy(source) => source == slot,
        CoreOp.ArrayNew(element, items) => stack_slot_in_list(items, slot),
        CoreOp.RecordNew(type_name, fields) => stack_field_in_list(fields, slot),
        CoreOp.EnumNew(enum_name, variant_name, payload) => stack_slot_in_list(payload, slot),
        CoreOp.ForeignI64(name, arguments) => name == slot or arguments == slot,
        _ => true
    }
}

fn stack_terminator_uses_slot(terminator: CoreTerminator, slot: i64) bool {
    return match terminator {
        CoreTerminator.ReturnValue(value) => value == slot,
        CoreTerminator.Branch(condition, then_label, else_label) => condition == slot,
        _ => false
    }
}

fn stack_literal_is_safe(program: CoreProgram, func: CoreFunction, dest: i64,
                         flags: [i64], param_base: [i64]) bool {
    var binding = -1
    var dest_writes = 0
    var bi = 0
    while bi < len(func.blocks) {
        let block = func.blocks[bi]
        var ii = 0
        while ii < len(block.instructions) {
            let instr = block.instructions[ii]
            if instr.dest == dest {
                dest_writes = dest_writes + 1
            }
            if stack_op_reads_slot(instr.op, dest) {
                if binding != -1 {
                    return false
                }
                if stack_copy_source(instr.op) != dest {
                    return false
                }
                if instr.dest < len(func.params) or instr.dest >= len(func.slots) {
                    return false
                }
                binding = instr.dest
            }
            ii = ii + 1
        }
        bi = bi + 1
    }
    if dest_writes != 1 or binding < 0 {
        return false
    }
    if not is_i64_array(slot_type(func, binding)) {
        return false
    }
    var binding_writes = 0
    var bj = 0
    while bj < len(func.blocks) {
        let block = func.blocks[bj]
        var ij = 0
        while ij < len(block.instructions) {
            let instr = block.instructions[ij]
            if instr.dest == binding {
                binding_writes = binding_writes + 1
            }
            if stack_op_reads_slot(instr.op, binding) {
                if stack_op_slot_escapes(program, instr.op, binding, flags, param_base) {
                    return false
                }
            }
            ij = ij + 1
        }
        if stack_terminator_uses_slot(block.terminator, binding)
            or stack_terminator_uses_slot(block.terminator, dest) {
            return false
        }
        bj = bj + 1
    }
    if binding_writes != 1 {
        return false
    }
    return true
}

fn compute_stack_dests(program: CoreProgram, func: CoreFunction,
                       flags: [i64], param_base: [i64]) [i64] {
    let dests: [i64] = []
    var bi = 0
    while bi < len(func.blocks) {
        let block = func.blocks[bi]
        var ii = 0
        while ii < len(block.instructions) {
            let instr = block.instructions[ii]
            if stack_op_is_i64_array_new(instr.op) {
                if stack_literal_is_safe(program, func, instr.dest, flags, param_base) {
                    push(dests, instr.dest)
                }
            }
            ii = ii + 1
        }
        bi = bi + 1
    }
    return dests
}

record LengthSummary(lengths: [i64], base: [i64])

fn slot_base_for(program: CoreProgram) [i64] {
    var base: [i64] = []
    push(base, 0)
    var i = 0
    while i < len(program.functions) {
        push(base, base[i] + len(program.functions[i].slots))
        i = i + 1
    }
    return base
}

fn negative_values(count: i64) [i64] {
    var values: [i64] = []
    var i = 0
    while i < count {
        push(values, -1)
        i = i + 1
    }
    return values
}

fn call_user_name(op: CoreOp) str {
    return match op {
        CoreOp.CallUser(name, arguments) => name,
        _ => ""
    }
}

fn call_user_arguments(op: CoreOp) [i64] {
    return match op {
        CoreOp.CallUser(name, arguments) => arguments,
        _ => []
    }
}

fn op_may_push_array(program: CoreProgram, op: CoreOp, push_flags: [i64]) bool {
    return match op {
        CoreOp.ArrayPush(array, value) => true,
        CoreOp.ForeignI64(name, arguments) => true,
        CoreOp.CallUser(name, arguments) => call_may_push_array(program, name, push_flags),
        _ => false
    }
}

fn call_may_push_array(program: CoreProgram, name: str, push_flags: [i64]) bool {
    let index = find_core_function(program, name)
    if index < 0 {
        return true
    }
    if program.functions[index].external {
        return true
    }
    return push_flags[index] != 0
}

fn compute_array_push_flags(program: CoreProgram) [i64] {
    let flags = stack_zero_flags(len(program.functions))
    var i = 0
    while i < len(program.functions) {
        if program.functions[i].external {
            flags[i] = 1
        }
        i = i + 1
    }
    var changed = true
    var rounds = 0
    let limit = len(program.functions) + 1
    while changed and rounds < limit {
        changed = false
        rounds = rounds + 1
        var fi = 0
        while fi < len(program.functions) {
            if flags[fi] == 0 {
                let func = program.functions[fi]
                var bi = 0
                while bi < len(func.blocks) {
                    let block = func.blocks[bi]
                    var ii = 0
                    while ii < len(block.instructions) {
                        if op_may_push_array(program, block.instructions[ii].op, flags) {
                            flags[fi] = 1
                            changed = true
                        }
                        ii = ii + 1
                    }
                    bi = bi + 1
                }
            }
            fi = fi + 1
        }
    }
    return flags
}

fn stack_dest_count(func: CoreFunction, dest: i64) i64 {
    var bi = 0
    while bi < len(func.blocks) {
        let block = func.blocks[bi]
        var ii = 0
        while ii < len(block.instructions) {
            let instr = block.instructions[ii]
            if instr.dest == dest {
                return match instr.op {
                    CoreOp.ArrayNew(element, items) => len(items),
                    _ => -1
                }
            }
            ii = ii + 1
        }
        bi = bi + 1
    }
    return -1
}

fn stack_dest_binding(func: CoreFunction, dest: i64) i64 {
    var bi = 0
    while bi < len(func.blocks) {
        let block = func.blocks[bi]
        var ii = 0
        while ii < len(block.instructions) {
            let instr = block.instructions[ii]
            if stack_copy_source(instr.op) == dest and instr.dest != dest {
                return instr.dest
            }
            ii = ii + 1
        }
        bi = bi + 1
    }
    return -1
}

fn param_slot_written(func: CoreFunction, slot: i64) bool {
    var bi = 0
    while bi < len(func.blocks) {
        let block = func.blocks[bi]
        var ii = 0
        while ii < len(block.instructions) {
            if block.instructions[ii].dest == slot {
                return true
            }
            ii = ii + 1
        }
        bi = bi + 1
    }
    return false
}

fn call_arg_length(caller: CoreFunction, caller_index: i64, slot: i64,
                   slot_lengths: [i64], slot_base: [i64],
                   param_lengths: [i64], param_base: [i64]) i64 {
    if slot < 0 or slot >= len(caller.slots) {
        return -1
    }
    if slot < len(caller.params) {
        return param_lengths[param_base[caller_index] + slot]
    }
    return slot_lengths[slot_base[caller_index] + slot]
}

record ConstantResolution(known: bool, value: i64)

record SlotWriteInfo(count: i64, block: i64, index: i64)

record BranchInfo(is_branch: bool, condition: i64, yes: i64, no: i64)

// kind: 1 = iv < limit, 2 = iv <= limit, 3 = iv != limit, 4 = iv == limit.
// Only positive steps with non-negative initial values are recognised.
record HeaderComparison(found: bool, iv: i64, kind: i64, limit: i64)

record StepInfo(found: bool, step: i64)

record LoopShape(found: bool, header: i64, preheader: i64, body: i64,
                 exit_block: i64, iv: i64, init: i64, step: i64, trips: i64)

record PushLengthSummary(slots: [i64], lengths: [i64])

fn llvm_noop() void {
}

fn target_hits(label: i64, target: i64) i64 {
    if label == target {
        return 1
    }
    return 0
}

fn terminator_incoming_edges(term: CoreTerminator, target: i64) i64 {
    return match term {
        CoreTerminator.Jump(label) => target_hits(label, target),
        CoreTerminator.Branch(condition, yes, no) =>
            target_hits(yes, target) + target_hits(no, target),
        _ => 0
    }
}

fn terminator_jump_hits(term: CoreTerminator, target: i64) i64 {
    return match term {
        CoreTerminator.Jump(label) => target_hits(label, target),
        _ => 0
    }
}

fn branch_info(term: CoreTerminator) BranchInfo {
    return match term {
        CoreTerminator.Branch(condition, yes, no) =>
            BranchInfo(is_branch: true, condition: condition, yes: yes, no: no),
        _ => BranchInfo(is_branch: false, condition: -1, yes: -1, no: -1)
    }
}

fn jump_target(term: CoreTerminator) i64 {
    return match term {
        CoreTerminator.Jump(label) => label,
        _ => -1
    }
}

fn block_pred_count(func: CoreFunction, target: i64) i64 {
    var count = 0
    var i = 0
    while i < len(func.blocks) {
        count = count + terminator_incoming_edges(func.blocks[i].terminator, target)
        i = i + 1
    }
    return count
}

fn unique_jump_predecessor(func: CoreFunction, target: i64, excluded: i64) i64 {
    var found = -1
    var count = 0
    var i = 0
    while i < len(func.blocks) {
        let hits = terminator_jump_hits(func.blocks[i].terminator, target)
        if hits > 0 and i != excluded {
            count = count + hits
            found = i
        }
        i = i + 1
    }
    if count == 1 {
        return found
    }
    return -1
}

fn push_two_successors(yes: i64, no: i64, work: [i64]) void {
    push(work, yes)
    push(work, no)
}

fn push_terminator_successors(term: CoreTerminator, work: [i64]) void {
    match term {
        CoreTerminator.Jump(label) => push(work, label),
        CoreTerminator.Branch(condition, yes, no) => push_two_successors(yes, no, work),
        _ => llvm_noop()
    }
}

// True when target is reachable from the entry block (block 0) without
// passing through avoid. When avoid is -1, this is plain reachability.
fn block_reachable_avoiding(func: CoreFunction, target: i64, avoid: i64) bool {
    if target < 0 or target >= len(func.blocks) {
        return false
    }
    if target == avoid {
        return false
    }
    if len(func.blocks) == 0 {
        return false
    }
    let seen = stack_zero_flags(len(func.blocks))
    var work: [i64] = []
    push(work, 0)
    var head = 0
    while head < len(work) {
        let label = work[head]
        head = head + 1
        if label >= 0 and label < len(func.blocks) and label != avoid and seen[label] == 0 {
            seen[label] = 1
            if label == target {
                return true
            }
            push_terminator_successors(func.blocks[label].terminator, work)
        }
    }
    return false
}

// A block dominates itself and every reachable block that cannot be reached
// from entry without passing through it. Unreachable targets return false.
fn block_dominates(func: CoreFunction, dominator: i64, target: i64) bool {
    if dominator < 0 or target < 0 or dominator >= len(func.blocks)
        or target >= len(func.blocks) {
        return false
    }
    if dominator == target {
        return true
    }
    if not block_reachable_avoiding(func, target, -1) {
        return false
    }
    return not block_reachable_avoiding(func, target, dominator)
}

fn last_write_index_before(block: CoreBlock, slot: i64, before: i64) i64 {
    var limit = before
    if limit > len(block.instructions) {
        limit = len(block.instructions)
    }
    if limit < 0 {
        limit = 0
    }
    var found = -1
    var i = 0
    while i < limit {
        if block.instructions[i].dest == slot {
            found = i
        }
        i = i + 1
    }
    return found
}

fn last_write_index_in_block(block: CoreBlock, slot: i64) i64 {
    return last_write_index_before(block, slot, len(block.instructions))
}

fn block_write_count(block: CoreBlock, slot: i64) i64 {
    var count = 0
    var i = 0
    while i < len(block.instructions) {
        if block.instructions[i].dest == slot {
            count = count + 1
        }
        i = i + 1
    }
    return count
}

fn slot_write_info(func: CoreFunction, slot: i64) SlotWriteInfo {
    var count = 0
    var write_block = -1
    var write_index = -1
    var bi = 0
    while bi < len(func.blocks) {
        let block = func.blocks[bi]
        var ii = 0
        while ii < len(block.instructions) {
            if block.instructions[ii].dest == slot {
                count = count + 1
                write_block = bi
                write_index = ii
            }
            ii = ii + 1
        }
        bi = bi + 1
    }
    return SlotWriteInfo(count: count, block: write_block, index: write_index)
}

// Resolve a slot to an i64 constant as of the instruction position
// (block_index, instr_index). Only ConstInt and Copy chains are recognised.
// A definition earlier in the same block is local; otherwise the slot must
// have exactly one write in the function and that block must dominate the use.
fn resolve_slot_constant(func: CoreFunction, block_index: i64, instr_index: i64,
                         slot: i64, depth: i64) ConstantResolution {
    if depth <= 0 or block_index < 0 or block_index >= len(func.blocks) {
        return ConstantResolution(known: false, value: 0)
    }
    let block = func.blocks[block_index]
    let pos = last_write_index_before(block, slot, instr_index)
    if pos >= 0 {
        let op = block.instructions[pos].op
        return match op {
            CoreOp.ConstInt(value) => ConstantResolution(known: true, value: value),
            CoreOp.Copy(source) =>
                resolve_slot_constant(func, block_index, pos, source, depth - 1),
            _ => ConstantResolution(known: false, value: 0)
        }
    }
    let info = slot_write_info(func, slot)
    if info.count != 1 or info.block < 0 {
        return ConstantResolution(known: false, value: 0)
    }
    if info.block == block_index and info.index >= instr_index {
        return ConstantResolution(known: false, value: 0)
    }
    if not block_dominates(func, info.block, block_index) {
        return ConstantResolution(known: false, value: 0)
    }
    let op = func.blocks[info.block].instructions[info.index].op
    return match op {
        CoreOp.ConstInt(value) => ConstantResolution(known: true, value: value),
        CoreOp.Copy(source) =>
            resolve_slot_constant(func, info.block, info.index, source, depth - 1),
        _ => ConstantResolution(known: false, value: 0)
    }
}

fn array_new_count(element: CoreType, items: [i64]) ConstantResolution {
    if c_type_is_int(element) {
        return ConstantResolution(known: true, value: len(items))
    }
    return ConstantResolution(known: false, value: 0)
}

fn slot_read_uses(func: CoreFunction, slot: i64) i64 {
    var count = 0
    var bi = 0
    while bi < len(func.blocks) {
        let block = func.blocks[bi]
        var ii = 0
        while ii < len(block.instructions) {
            if stack_op_reads_slot(block.instructions[ii].op, slot) {
                count = count + 1
            }
            ii = ii + 1
        }
        if stack_terminator_uses_slot(block.terminator, slot) {
            count = count + 1
        }
        bi = bi + 1
    }
    return count
}

// Resolve the ArrayNew that directly defines slot before instr_index in the
// same preheader block. Copy chains are not followed here: the initializer
// must be a fresh ArrayNew, not a copy of another variable holding the array.
fn direct_array_new_count_before(func: CoreFunction, block_index: i64,
                                 instr_index: i64, slot: i64) ConstantResolution {
    if block_index < 0 or block_index >= len(func.blocks) {
        return ConstantResolution(known: false, value: 0)
    }
    let block = func.blocks[block_index]
    let pos = last_write_index_before(block, slot, instr_index)
    if pos < 0 {
        return ConstantResolution(known: false, value: 0)
    }
    let op = block.instructions[pos].op
    return match op {
        CoreOp.ArrayNew(element, items) => array_new_count(element, items),
        _ => ConstantResolution(known: false, value: 0)
    }
}

// The binding slot must receive the fresh array directly from its ArrayNew
// temporary, and that temporary must have no other use so no alias of the
// tracked slot can exist before or after the loop.
fn copy_initializer_count(func: CoreFunction, block_index: i64, instr_index: i64,
                          source: i64) ConstantResolution {
    if slot_read_uses(func, source) != 1 {
        return ConstantResolution(known: false, value: 0)
    }
    return direct_array_new_count_before(func, block_index, instr_index, source)
}

fn write_array_new_count(func: CoreFunction, block_index: i64, instr_index: i64,
                         slot: i64) ConstantResolution {
    if block_index < 0 or block_index >= len(func.blocks) {
        return ConstantResolution(known: false, value: 0)
    }
    let block = func.blocks[block_index]
    if instr_index < 0 or instr_index >= len(block.instructions) {
        return ConstantResolution(known: false, value: 0)
    }
    let instr = block.instructions[instr_index]
    if instr.dest != slot {
        return ConstantResolution(known: false, value: 0)
    }
    return match instr.op {
        CoreOp.ArrayNew(element, items) => array_new_count(element, items),
        CoreOp.Copy(source) =>
            copy_initializer_count(func, block_index, instr_index, source),
        _ => ConstantResolution(known: false, value: 0)
    }
}

fn ordered_comparison(func: CoreFunction, block_index: i64, instr_index: i64,
                      left: i64, right: i64, kind: i64) HeaderComparison {
    let left_const = resolve_slot_constant(func, block_index, instr_index, left, 8)
    let right_const = resolve_slot_constant(func, block_index, instr_index, right, 8)
    if not left_const.known and right_const.known {
        return HeaderComparison(found: true, iv: left, kind: kind, limit: right_const.value)
    }
    return HeaderComparison(found: false, iv: -1, kind: 0, limit: 0)
}

// For `const > iv` and `const >= iv`, which are equivalent to `iv < const`
// and `iv <= const` with the induction variable on the right.
fn reversed_comparison(func: CoreFunction, block_index: i64, instr_index: i64,
                       left: i64, right: i64, kind: i64) HeaderComparison {
    let left_const = resolve_slot_constant(func, block_index, instr_index, left, 8)
    let right_const = resolve_slot_constant(func, block_index, instr_index, right, 8)
    if left_const.known and not right_const.known {
        return HeaderComparison(found: true, iv: right, kind: kind, limit: left_const.value)
    }
    return HeaderComparison(found: false, iv: -1, kind: 0, limit: 0)
}

fn symmetric_comparison(func: CoreFunction, block_index: i64, instr_index: i64,
                        left: i64, right: i64, kind: i64) HeaderComparison {
    let left_const = resolve_slot_constant(func, block_index, instr_index, left, 8)
    let right_const = resolve_slot_constant(func, block_index, instr_index, right, 8)
    if left_const.known and not right_const.known {
        return HeaderComparison(found: true, iv: right, kind: kind, limit: left_const.value)
    }
    if right_const.known and not left_const.known {
        return HeaderComparison(found: true, iv: left, kind: kind, limit: right_const.value)
    }
    return HeaderComparison(found: false, iv: -1, kind: 0, limit: 0)
}

fn comparison_at(func: CoreFunction, block_index: i64, instr_index: i64,
                 op: CoreOp) HeaderComparison {
    return match op {
        CoreOp.LtInt(left, right) =>
            ordered_comparison(func, block_index, instr_index, left, right, 1),
        CoreOp.LeInt(left, right) =>
            ordered_comparison(func, block_index, instr_index, left, right, 2),
        CoreOp.GtInt(left, right) =>
            reversed_comparison(func, block_index, instr_index, left, right, 1),
        CoreOp.GeInt(left, right) =>
            reversed_comparison(func, block_index, instr_index, left, right, 2),
        CoreOp.Ne(left, right) =>
            symmetric_comparison(func, block_index, instr_index, left, right, 3),
        CoreOp.Eq(left, right) =>
            symmetric_comparison(func, block_index, instr_index, left, right, 4),
        _ => HeaderComparison(found: false, iv: -1, kind: 0, limit: 0)
    }
}

fn resolve_header_comparison_before(func: CoreFunction, block_index: i64, before: i64,
                                    slot: i64, depth: i64) HeaderComparison {
    if depth <= 0 or block_index < 0 or block_index >= len(func.blocks) {
        return HeaderComparison(found: false, iv: -1, kind: 0, limit: 0)
    }
    let block = func.blocks[block_index]
    let pos = last_write_index_before(block, slot, before)
    if pos < 0 {
        return HeaderComparison(found: false, iv: -1, kind: 0, limit: 0)
    }
    let op = block.instructions[pos].op
    return match op {
        CoreOp.Copy(source) =>
            resolve_header_comparison_before(func, block_index, pos, source, depth - 1),
        _ => comparison_at(func, block_index, pos, op)
    }
}

fn resolve_iv_init(func: CoreFunction, preheader_index: i64, iv: i64) ConstantResolution {
    if preheader_index < 0 or preheader_index >= len(func.blocks) {
        return ConstantResolution(known: false, value: 0)
    }
    let block = func.blocks[preheader_index]
    let pos = last_write_index_in_block(block, iv)
    if pos < 0 {
        return ConstantResolution(known: false, value: 0)
    }
    let op = block.instructions[pos].op
    return match op {
        CoreOp.ConstInt(value) => ConstantResolution(known: true, value: value),
        CoreOp.Copy(source) => resolve_slot_constant(func, preheader_index, pos, source, 8),
        _ => ConstantResolution(known: false, value: 0)
    }
}

fn step_from_add(func: CoreFunction, block_index: i64, instr_index: i64,
                 left: i64, right: i64, iv: i64) StepInfo {
    if left == iv and right != iv {
        let step_const = resolve_slot_constant(func, block_index, instr_index, right, 8)
        if step_const.known and step_const.value > 0 {
            return StepInfo(found: true, step: step_const.value)
        }
    }
    if right == iv and left != iv {
        let step_const = resolve_slot_constant(func, block_index, instr_index, left, 8)
        if step_const.known and step_const.value > 0 {
            return StepInfo(found: true, step: step_const.value)
        }
    }
    return StepInfo(found: false, step: 0)
}

fn resolve_add_step(func: CoreFunction, block_index: i64, before: i64, slot: i64,
                    iv: i64, depth: i64) StepInfo {
    if depth <= 0 or block_index < 0 or block_index >= len(func.blocks) {
        return StepInfo(found: false, step: 0)
    }
    let block = func.blocks[block_index]
    let pos = last_write_index_before(block, slot, before)
    if pos < 0 {
        return StepInfo(found: false, step: 0)
    }
    let op = block.instructions[pos].op
    return match op {
        CoreOp.Copy(source) => resolve_add_step(func, block_index, pos, source, iv, depth - 1),
        CoreOp.AddInt(left, right) => step_from_add(func, block_index, pos, left, right, iv),
        _ => StepInfo(found: false, step: 0)
    }
}

// Require exactly one write to iv in the body, through Copy chains, from
// `iv + positive_constant` (or `positive_constant + iv`).
fn resolve_step(func: CoreFunction, body_index: i64, iv: i64) StepInfo {
    if body_index < 0 or body_index >= len(func.blocks) {
        return StepInfo(found: false, step: 0)
    }
    let block = func.blocks[body_index]
    if block_write_count(block, iv) != 1 {
        return StepInfo(found: false, step: 0)
    }
    let pos = last_write_index_in_block(block, iv)
    if pos < 0 {
        return StepInfo(found: false, step: 0)
    }
    let op = block.instructions[pos].op
    return match op {
        CoreOp.Copy(source) => resolve_add_step(func, body_index, pos, source, iv, 8),
        CoreOp.AddInt(left, right) => step_from_add(func, body_index, pos, left, right, iv),
        _ => StepInfo(found: false, step: 0)
    }
}

fn counted_trips(kind: i64, init: i64, limit: i64, step: i64) ConstantResolution {
    if init < 0 or limit < 0 or step <= 0 {
        return ConstantResolution(known: false, value: 0)
    }
    let max_i64 = 9223372036854775807
    if kind == 1 {
        if init >= limit {
            return ConstantResolution(known: true, value: 0)
        }
        let diff = limit - init
        let quotient = diff / step
        let remainder = diff % step
        var trips = quotient
        if remainder != 0 {
            trips = trips + 1
        }
        return ConstantResolution(known: true, value: trips)
    }
    if kind == 2 {
        if init > limit {
            return ConstantResolution(known: true, value: 0)
        }
        let diff = limit - init
        let quotient = diff / step
        if quotient == max_i64 {
            return ConstantResolution(known: false, value: 0)
        }
        return ConstantResolution(known: true, value: quotient + 1)
    }
    if kind == 3 {
        if init == limit {
            return ConstantResolution(known: true, value: 0)
        }
        if init > limit {
            return ConstantResolution(known: false, value: 0)
        }
        let diff = limit - init
        if diff % step != 0 {
            return ConstantResolution(known: false, value: 0)
        }
        return ConstantResolution(known: true, value: diff / step)
    }
    if kind == 4 {
        if init == limit {
            return ConstantResolution(known: true, value: 1)
        }
        return ConstantResolution(known: true, value: 0)
    }
    return ConstantResolution(known: false, value: 0)
}

fn total_array_length(initial_count: i64, trips: i64, pushes: i64) ConstantResolution {
    if initial_count < 0 or trips < 0 or pushes <= 0 {
        return ConstantResolution(known: false, value: 0)
    }
    let max_i64 = 9223372036854775807
    let room = max_i64 - initial_count
    if trips > room / pushes {
        return ConstantResolution(known: false, value: 0)
    }
    return ConstantResolution(known: true, value: initial_count + trips * pushes)
}

fn op_is_call_or_foreign(op: CoreOp) bool {
    return match op {
        CoreOp.CallUser(_, _) => true,
        CoreOp.ForeignI64(_, _) => true,
        _ => false
    }
}

fn block_has_call(block: CoreBlock) bool {
    var i = 0
    while i < len(block.instructions) {
        if op_is_call_or_foreign(block.instructions[i].op) {
            return true
        }
        i = i + 1
    }
    return false
}

fn op_is_header_ok(op: CoreOp) bool {
    return match op {
        CoreOp.CallUser(_, _) => false,
        CoreOp.ForeignI64(_, _) => false,
        CoreOp.ArrayPush(_, _) => false,
        CoreOp.ArraySet(_, _, _) => false,
        _ => true
    }
}

fn block_header_ok(block: CoreBlock) bool {
    var i = 0
    while i < len(block.instructions) {
        if not op_is_header_ok(block.instructions[i].op) {
            return false
        }
        i = i + 1
    }
    return true
}

// Recognise a counted loop with:
//   preheader P (unique non-backedge predecessor) jumping to header H;
//   header H branching on a constant-limit comparison to body B or exit E;
//   single straight-line body B with only pure work, no calls, ending Jump(H);
//   each of H, B and E reachable, and B and E having only H as predecessor.
// The induction variable initial value and positive step are resolved to
// constants, so the trip count is known; otherwise the loop is rejected.
fn find_counted_push_loop(func: CoreFunction, header_index: i64) LoopShape {
    let none = LoopShape(found: false, header: -1, preheader: -1, body: -1,
                         exit_block: -1, iv: -1, init: 0, step: 0, trips: 0)
    if header_index < 0 or header_index >= len(func.blocks) {
        return none
    }
    let header = func.blocks[header_index]
    let branch = branch_info(header.terminator)
    if not branch.is_branch {
        return none
    }
    let body_index = branch.yes
    let exit_index = branch.no
    if body_index < 0 or body_index >= len(func.blocks) {
        return none
    }
    if exit_index < 0 or exit_index >= len(func.blocks) {
        return none
    }
    if body_index == header_index or exit_index == header_index
        or body_index == exit_index {
        return none
    }
    // The entry block has an implicit incoming edge that block_pred_count does
    // not count. Header, body and exit must therefore be distinct from block 0
    // so the explicit predecessor counts and dominance checks are complete.
    if header_index == 0 or body_index == 0 or exit_index == 0 {
        return none
    }
    if jump_target(func.blocks[body_index].terminator) != header_index {
        return none
    }
    if block_pred_count(func, header_index) != 2 {
        return none
    }
    if block_pred_count(func, body_index) != 1 {
        return none
    }
    if block_pred_count(func, exit_index) != 1 {
        return none
    }
    let preheader_index = unique_jump_predecessor(func, header_index, body_index)
    if preheader_index < 0 {
        return none
    }
    if preheader_index == header_index or preheader_index == body_index
        or preheader_index == exit_index {
        return none
    }
    if jump_target(func.blocks[preheader_index].terminator) != header_index {
        return none
    }
    if not block_reachable_avoiding(func, preheader_index, -1)
        or not block_reachable_avoiding(func, header_index, -1)
        or not block_reachable_avoiding(func, body_index, -1)
        or not block_reachable_avoiding(func, exit_index, -1) {
        return none
    }
    if block_has_call(header) or block_has_call(func.blocks[body_index]) {
        return none
    }
    if not block_header_ok(header) {
        return none
    }
    let comparison = resolve_header_comparison_before(
        func, header_index, len(header.instructions), branch.condition, 8)
    if not comparison.found {
        return none
    }
    let iv = comparison.iv
    if iv < 0 or iv >= len(func.slots) or not c_type_is_int(slot_type(func, iv)) {
        return none
    }
    if block_write_count(header, iv) != 0 {
        return none
    }
    let init = resolve_iv_init(func, preheader_index, iv)
    if not init.known {
        return none
    }
    let step = resolve_step(func, body_index, iv)
    if not step.found {
        return none
    }
    let trips = counted_trips(comparison.kind, init.value, comparison.limit, step.step)
    if not trips.known {
        return none
    }
    return LoopShape(found: true, header: header_index, preheader: preheader_index,
                     body: body_index, exit_block: exit_index, iv: iv,
                     init: init.value, step: step.step, trips: trips.value)
}

fn append_unique_slot(slots: [i64], slot: i64) void {
    if not stack_slot_in_list(slots, slot) {
        push(slots, slot)
    }
}

fn body_pushed_slots(func: CoreFunction, body_index: i64) [i64] {
    let slots: [i64] = []
    if body_index < 0 or body_index >= len(func.blocks) {
        return slots
    }
    let block = func.blocks[body_index]
    var i = 0
    while i < len(block.instructions) {
        match block.instructions[i].op {
            CoreOp.ArrayPush(array, value) => append_unique_slot(slots, array),
            _ => llvm_noop()
        }
        i = i + 1
    }
    return slots
}

fn array_push_uses_slot(op: CoreOp, slot: i64) bool {
    return match op {
        CoreOp.ArrayPush(array, value) => array == slot and value != slot,
        _ => false
    }
}

// Post-loop uses that only read the array pointer/length or mutate an element
// (never the length, never creating an alias that could later be pushed).
fn post_loop_op_allowed(op: CoreOp, slot: i64) bool {
    return match op {
        CoreOp.Len(source) => source == slot,
        CoreOp.ArrayIndex(array, index) => array == slot and index != slot,
        CoreOp.CheckIndex(array, index) => array == slot and index != slot,
        CoreOp.ArraySet(array, index, value) =>
            array == slot and index != slot and value != slot,
        CoreOp.Print(value) => value == slot,
        CoreOp.Eq(left, right) => left == slot or right == slot,
        CoreOp.Ne(left, right) => left == slot or right == slot,
        _ => false
    }
}

// Count the pushes to slot in the loop body, rejecting the fact unless every
// other use of slot is either the unique preheader initialisation or a
// post-loop read dominated by the exit block. Returns -1 when unsafe.
fn slot_loop_push_count(func: CoreFunction, shape: LoopShape, slot: i64) i64 {
    var pushes = 0
    var safe = true
    var bi = 0
    while bi < len(func.blocks) and safe {
        let block = func.blocks[bi]
        var ii = 0
        while ii < len(block.instructions) and safe {
            let instr = block.instructions[ii]
            let reads = stack_op_reads_slot(instr.op, slot)
            let writes = instr.dest == slot
            if bi == shape.preheader {
                if reads or writes {
                    if not writes or reads {
                        safe = false
                    }
                }
            } else if bi == shape.header {
                if reads or writes {
                    safe = false
                }
            } else if bi == shape.body {
                if writes {
                    safe = false
                }
                if reads {
                    if array_push_uses_slot(instr.op, slot) {
                        pushes = pushes + 1
                    } else {
                        safe = false
                    }
                }
            } else {
                if writes {
                    safe = false
                }
                if reads {
                    if not block_dominates(func, shape.exit_block, bi)
                        or not post_loop_op_allowed(instr.op, slot) {
                        safe = false
                    }
                }
            }
            ii = ii + 1
        }
        if safe and stack_terminator_uses_slot(block.terminator, slot) {
            if bi == shape.preheader or bi == shape.header or bi == shape.body
                or not block_dominates(func, shape.exit_block, bi) {
                safe = false
            }
        }
        bi = bi + 1
    }
    if not safe {
        return -1
    }
    if pushes <= 0 {
        return -1
    }
    return pushes
}

fn slot_push_loop_length(func: CoreFunction, shape: LoopShape, slot: i64) i64 {
    if slot < 0 or slot >= len(func.slots) {
        return -1
    }
    if not is_i64_array(slot_type(func, slot)) {
        return -1
    }
    let info = slot_write_info(func, slot)
    if info.count != 1 or info.block != shape.preheader {
        return -1
    }
    let initial = write_array_new_count(func, shape.preheader, info.index, slot)
    if not initial.known or initial.value < 0 {
        return -1
    }
    let pushes = slot_loop_push_count(func, shape, slot)
    if pushes <= 0 {
        return -1
    }
    let total = total_array_length(initial.value, shape.trips, pushes)
    if not total.known {
        return -1
    }
    return total.value
}

// Constant lengths for i64 arrays built by a counted push loop. For a tracked
// slot S the proved fact is `len(S) = C0 + trips * k` at the loop exit and at
// every later use. Preconditions, all checked over verified Core IR:
//   - Shape: preheader P is the unique non-backedge predecessor of header H
//     and jumps to H; H branches on one comparison to single body B (true) or
//     exit E (false); B is a straight-line block ending in Jump(H) with no
//     calls or foreign operations; H/B/E are reachable; H has exactly the
//     incoming edges P->H and B->H; B and E have only H as predecessor. This
//     makes P dominate H and E, and E dominate every path that reaches a
//     post-loop use. H, B and E are not block 0 because the entry block has an
//     implicit incoming edge that explicit predecessor counts do not include.
//     Header instructions may not push into or assign arrays.
//   - Count: the header comparison resolves to a constant limit and an i64
//     induction slot through ConstInt/Copy chains, in the form iv < limit,
//     iv <= limit, iv != limit, iv == limit, const > iv or const >= iv. The
//     last write to iv in P is a non-negative constant and B has exactly one
//     write to iv, through copies, from iv + positive_constant. Trip count is
//     computed from (iv < limit) / (iv <= limit) / (iv != limit) / (iv == limit);
//     unknown, parameter, len()-derived or non-dividing != bounds are rejected.
//   - Initialisation: S has exactly one write in the function, in P, from an
//     i64 ArrayNew (directly or a Copy of an ArrayNew temporary that is read
//     only by that Copy and produced in the same P). Thus every entry to H
//     reinitialises S, and no earlier alias of S can exist. C0 is the literal
//     item count.
//   - Push count and uses: in B, S appears only as the array operand of
//     unconditional ArrayPush operations (k per iteration); no other use of S
//     is allowed in P, H or B. Every use of S outside P/H/B must be in a block
//     dominated by E and may only be Len, ArrayIndex, CheckIndex, ArraySet of
//     an element (length unchanged), Print, Eq/Ne or ReturnValue. Copy,
//     record/enum storage, calls and pushes after the loop are rejected so the
//     slot cannot be aliased and mutated later. A write to S anywhere else, an
//     alias pushed in the loop, a helper called in the loop, a read of S inside
//     the loop, early returns/exits, unknown bounds or pushes outside B all
//     leave the slot dynamic (-1).
// Soundness: induction on iterations shows len(S) = C0 + t*k after t completed
// iterations, and the loop exits with t = trips. P re-runs the initialisation
// whenever the loop is entered again, and no alias or non-loop push can
// change S's length, so the single per-slot constant is valid at every use.
fn compute_push_loop_lengths(func: CoreFunction) PushLengthSummary {
    let slots: [i64] = []
    let lengths: [i64] = []
    var header_index = 0
    while header_index < len(func.blocks) {
        let shape = find_counted_push_loop(func, header_index)
        if shape.found {
            let pushed = body_pushed_slots(func, shape.body)
            var pi = 0
            while pi < len(pushed) {
                let slot = pushed[pi]
                if not stack_slot_in_list(slots, slot) {
                    let length = slot_push_loop_length(func, shape, slot)
                    if length >= 0 {
                        push(slots, slot)
                        push(lengths, length)
                    }
                }
                pi = pi + 1
            }
        }
        header_index = header_index + 1
    }
    return PushLengthSummary(slots: slots, lengths: lengths)
}

fn compute_constant_lengths(program: CoreProgram, summary: StackSummary) LengthSummary {
    let push_flags = compute_array_push_flags(program)
    let slot_base = slot_base_for(program)
    let lengths = negative_values(slot_base[len(slot_base) - 1])
    let param_lengths = negative_values(summary.base[len(summary.base) - 1])
    let param_base = summary.base

    // -2 means no call site has fixed this parameter yet; -1 means unknown
    // or conflicting lengths; non-negative values are proved constants.
    var fi = 0
    while fi < len(program.functions) {
        let func = program.functions[fi]
        if not func.external and not func.exported {
            var p = 0
            while p < len(func.params) {
                if param_slot_written(func, p) {
                    param_lengths[param_base[fi] + p] = -1
                } else {
                    param_lengths[param_base[fi] + p] = -2
                }
                p = p + 1
            }
        }
        fi = fi + 1
    }

    // A function that may push anywhere in its call graph keeps dynamic
    // lengths; only stable functions can use the literal counts below.
    fi = 0
    while fi < len(program.functions) {
        let func = program.functions[fi]
        if not func.external and push_flags[fi] == 0 {
            let dests = compute_stack_dests(program, func, summary.flags, param_base)
            var di = 0
            while di < len(dests) {
                let dest = dests[di]
                let count = stack_dest_count(func, dest)
                let binding = stack_dest_binding(func, dest)
                if count >= 0 and binding >= 0 and binding < len(func.slots) {
                    lengths[slot_base[fi] + binding] = count
                    lengths[slot_base[fi] + dest] = count
                }
                di = di + 1
            }
        }
        fi = fi + 1
    }

    // A literal-stable function has no pushes in its call graph, so the loop
    // above covers all of its constant lengths. Functions that do push may
    // still contain arrays built by a straight-line counted push loop and only
    // read after that loop exits; such slots receive their post-loop constant
    // length here. The structural check in compute_push_loop_lengths proves
    // that every use of the slot is dominated by the loop exit, so the single
    // per-slot constant is valid at every use in the function.
    fi = 0
    while fi < len(program.functions) {
        let func = program.functions[fi]
        if not func.external and push_flags[fi] != 0 {
            let facts = compute_push_loop_lengths(func)
            var pi = 0
            while pi < len(facts.slots) {
                let slot = facts.slots[pi]
                if slot >= 0 and slot < len(func.slots) {
                    let slot_index = slot_base[fi] + slot
                    if slot_index >= 0 and slot_index < len(lengths)
                        and lengths[slot_index] < 0 {
                        lengths[slot_index] = facts.lengths[pi]
                    }
                }
                pi = pi + 1
            }
        }
        fi = fi + 1
    }

    var changed = true
    var rounds = 0
    let limit = 4 * len(param_lengths) + 8
    while changed and rounds < limit {
        changed = false
        rounds = rounds + 1
        var unresolved_arg = false
        fi = 0
        while fi < len(program.functions) {
            let caller = program.functions[fi]
            if not caller.external {
                var bi = 0
                while bi < len(caller.blocks) {
                    let block = caller.blocks[bi]
                    var ii = 0
                    while ii < len(block.instructions) {
                        let op = block.instructions[ii].op
                        let callee_name = call_user_name(op)
                        if callee_name != "" {
                            let ci = find_core_function(program, callee_name)
                            if ci >= 0 and not program.functions[ci].external
                                and push_flags[ci] == 0 {
                                let callee = program.functions[ci]
                                let arguments = call_user_arguments(op)
                                var arg_i = 0
                                while arg_i < len(arguments) and arg_i < len(callee.params) {
                                    if is_i64_array(callee.params[arg_i].ty) {
                                        var known = -1
                                        if push_flags[fi] == 0 {
                                            known = call_arg_length(caller, fi, arguments[arg_i],
                                                lengths, slot_base, param_lengths, param_base)
                                        }
                                        let pindex = param_base[ci] + arg_i
                                        if known == -2 {
                                            unresolved_arg = true
                                        } else if known < 0 {
                                            if param_lengths[pindex] != -1 {
                                                param_lengths[pindex] = -1
                                                changed = true
                                            }
                                        } else {
                                            let old = param_lengths[pindex]
                                            if old == -2 {
                                                param_lengths[pindex] = known
                                                changed = true
                                            } else if old >= 0 and old != known {
                                                param_lengths[pindex] = -1
                                                changed = true
                                            }
                                        }
                                    }
                                    arg_i = arg_i + 1
                                }
                            }
                        }
                        ii = ii + 1
                    }
                    bi = bi + 1
                }
            }
            fi = fi + 1
        }
        if not changed and unresolved_arg {
            var converted = false
            var qi = 0
            while qi < len(param_lengths) {
                if param_lengths[qi] == -2 {
                    param_lengths[qi] = -1
                    converted = true
                }
                qi = qi + 1
            }
            changed = converted
        }
    }
    var qi = 0
    while qi < len(param_lengths) {
        if param_lengths[qi] == -2 {
            param_lengths[qi] = -1
        }
        qi = qi + 1
    }
    fi = 0
    while fi < len(program.functions) {
        let func = program.functions[fi]
        if not func.external and push_flags[fi] == 0 {
            var p = 0
            while p < len(func.params) {
                if is_i64_array(func.params[p].ty) {
                    let known = param_lengths[param_base[fi] + p]
                    if known >= 0 {
                        lengths[slot_base[fi] + p] = known
                    }
                }
                p = p + 1
            }
        }
        fi = fi + 1
    }
    return LengthSummary(lengths: lengths, base: slot_base)
}

fn c_layout_record(decl: CoreRecordDecl) bool {
    if len(decl.fields) == 0 {
        return false
    }
    var has_int = false
    var i = 0
    while i < len(decl.fields) {
        let ty = decl.fields[i].ty
        if c_type_is_int(ty) {
            has_int = true
        } else if not c_type_is_bool(ty) {
            return false
        }
        i = i + 1
    }
    return has_int
}

fn c_scalar_record(decl: CoreRecordDecl) bool {
    if len(decl.fields) != 1 {
        return false
    }
    return c_type_is_int(decl.fields[0].ty)
}

fn c_export_param_repr(state: EmitState, ty: CoreType) str {
    let rec_name = record_name_if(ty)
    if rec_name != "" {
        let index = find_record_index(state.program, rec_name)
        if index >= 0 and c_scalar_record(state.program.records[index]) {
            return "i64"
        }
        return "ptr"
    }
    if c_type_is_int(ty) {
        return "i64"
    }
    if c_type_is_bool(ty) {
        return "i8"
    }
    return "ptr"
}

fn c_export_uses_sret(state: EmitState, ty: CoreType) bool {
    let rec_name = record_name_if(ty)
    if rec_name == "" {
        return false
    }
    let index = find_record_index(state.program, rec_name)
    if index < 0 {
        return false
    }
    return not c_scalar_record(state.program.records[index])
}

fn c_export_return_repr(state: EmitState, ty: CoreType) str {
    if c_export_uses_sret(state, ty) {
        return "void"
    }
    let rec_name = record_name_if(ty)
    if rec_name != "" {
        return "i64"
    }
    if c_type_is_int(ty) {
        return "i64"
    }
    if c_type_is_bool(ty) {
        return "i8"
    }
    return "void"
}

fn args_text(args: [str]) str {
    var out = ""
    var i = 0
    while i < len(args) {
        if i > 0 {
            out = out + ", "
        }
        out = out + args[i]
        i = i + 1
    }
    return out
}

fn emit_runtime_call(state: EmitState, result: str, ret: str, name: str, args: [str]) void {
    var line = "  "
    if result != "" {
        line = line + result + " = "
    }
    line = line + "call " + ret + " @" + name + "(" + args_text(args) + ")"
    emit_line(state, line)
}

fn emit_user_call(state: EmitState, result: str, ret: str, name: str, args: [str]) void {
    var line = "  "
    if result != "" {
        line = line + result + " = "
    }
    line = line + "call " + ret + " @" + name + "(" + args_text(args) + ")"
    emit_line(state, line)
}

fn append_origin(state: EmitState, args: [str], origin: CoreOrigin) void {
    push(args, "i64 " + int_to_str(origin.line))
    push(args, "i64 " + int_to_str(origin.column))
    push(args, "ptr " + intern_c(state, origin.source))
}

fn emit_fault_call(state: EmitState, origin: CoreOrigin, code: str, message: str) void {
    let args: [str] = []
    push(args, "ptr " + intern_c(state, code))
    push(args, "ptr " + intern_c(state, message))
    push(args, "i64 " + int_to_str(origin.line))
    push(args, "i64 " + int_to_str(origin.column))
    push(args, "ptr " + intern_c(state, origin.source))
    emit_runtime_call(state, "", "void", "x_fault", args)
}

fn guard_fail_if_true(state: EmitState, condition: str, origin: CoreOrigin, code: str, message: str) void {
    let fail = next_label(state)
    let ok = next_label(state)
    emit_line(state, "  br i1 " + condition + ", label %" + fail + ", label %" + ok)
    emit_line(state, fail + ":")
    emit_fault_call(state, origin, code, message)
    emit_line(state, "  unreachable")
    emit_line(state, ok + ":")
}

fn guard_fail_if_false(state: EmitState, condition: str, origin: CoreOrigin, code: str, message: str) void {
    let fail = next_label(state)
    let ok = next_label(state)
    emit_line(state, "  br i1 " + condition + ", label %" + ok + ", label %" + fail)
    emit_line(state, fail + ":")
    emit_fault_call(state, origin, code, message)
    emit_line(state, "  unreachable")
    emit_line(state, ok + ":")
}

fn emit_load(state: EmitState, ty: CoreType, slot: i64) str {
    let value = next_temp(state)
    emit_line(state, "  " + value + " = load " + type_repr(ty) + ", ptr %s" + int_to_str(slot))
    return value
}

fn emit_store_raw(state: EmitState, ty: CoreType, slot: i64, value: str) void {
    emit_line(state, "  store " + type_repr(ty) + " " + value + ", ptr %s" + int_to_str(slot))
}

fn emit_store_void(state: EmitState, slot: i64) void {
    emit_line(state, "  store i8 0, ptr %s" + int_to_str(slot))
}

fn emit_box_int(state: EmitState, slot: i64) str {
    let value = emit_load(state, CoreType.IntType, slot)
    let boxed = next_temp(state)
    emit_line(state, "  " + boxed + " = call ptr @x_box_int(i64 " + value + ")")
    return boxed
}

fn emit_box_bool(state: EmitState, slot: i64) str {
    let value = emit_load(state, CoreType.BoolType, slot)
    let extended = next_temp(state)
    emit_line(state, "  " + extended + " = zext i1 " + value + " to i64")
    let boxed = next_temp(state)
    emit_line(state, "  " + boxed + " = call ptr @x_box_bool(i64 " + extended + ")")
    return boxed
}

fn emit_box_slot(state: EmitState, func: CoreFunction, slot: i64) str {
    let ty = slot_type(func, slot)
    return match ty {
        CoreType.IntType => emit_box_int(state, slot),
        CoreType.BoolType => emit_box_bool(state, slot),
        _ => emit_load(state, ty, slot)
    }
}

fn emit_store_boxed(state: EmitState, slot: i64, ty: CoreType, boxed: str) void {
    if ty == CoreType.IntType {
        let value = next_temp(state)
        emit_line(state, "  " + value + " = call i64 @x_unbox_int(ptr " + boxed + ")")
        emit_store_raw(state, CoreType.IntType, slot, value)
    } else if ty == CoreType.BoolType {
        let number = next_temp(state)
        emit_line(state, "  " + number + " = call i64 @x_unbox_bool(ptr " + boxed + ")")
        let value = next_temp(state)
        emit_line(state, "  " + value + " = icmp ne i64 " + number + ", 0")
        emit_store_raw(state, CoreType.BoolType, slot, value)
    } else {
        emit_store_raw(state, ty, slot, boxed)
    }
}

fn field_names_global(state: EmitState, type_name: str, names: [str]) str {
    var i = 0
    while i < len(state.rectexts) {
        if state.rectexts[i] == type_name {
            return state.recnames[i]
        }
        i = i + 1
    }
    let name = "@.rn" + int_to_str(state.next_global[0])
    state.next_global[0] = state.next_global[0] + 1
    var line = name + " = private unnamed_addr constant [" + int_to_str(len(names)) + " x ptr] ["
    i = 0
    while i < len(names) {
        if i > 0 {
            line = line + ", "
        }
        line = line + "ptr " + intern_c(state, names[i])
        i = i + 1
    }
    line = line + "]"
    emit_global(state, line)
    push(state.rectexts, type_name)
    push(state.recnames, name)
    return name
}

fn record_names_global(state: EmitState, type_name: str, fields: [CoreFieldValue]) str {
    let names: [str] = []
    var i = 0
    while i < len(fields) {
        push(names, fields[i].name)
        i = i + 1
    }
    return field_names_global(state, type_name, names)
}

fn emit_overflow_binary(state: EmitState, instr: CoreInstr, intrinsic: str, left: i64, right: i64) void {
    let a = emit_load(state, CoreType.IntType, left)
    let b = emit_load(state, CoreType.IntType, right)
    let pair = next_temp(state)
    emit_line(state, "  " + pair + " = call { i64, i1 } @" + intrinsic + "(i64 " + a + ", i64 " + b + ")")
    let value = next_temp(state)
    emit_line(state, "  " + value + " = extractvalue { i64, i1 } " + pair + ", 0")
    let overflow = next_temp(state)
    emit_line(state, "  " + overflow + " = extractvalue { i64, i1 } " + pair + ", 1")
    guard_fail_if_true(state, overflow, instr.origin, "X-ARITH-OVERFLOW", "i64 arithmetic overflow")
    emit_store_raw(state, CoreType.IntType, instr.dest, value)
}

fn emit_const_int(state: EmitState, instr: CoreInstr, value: i64) void {
    emit_store_raw(state, CoreType.IntType, instr.dest, int_to_str(value))
}

fn emit_const_bool(state: EmitState, instr: CoreInstr, value: bool) void {
    var text = "false"
    if value {
        text = "true"
    }
    emit_store_raw(state, CoreType.BoolType, instr.dest, text)
}

fn emit_const_str(state: EmitState, instr: CoreInstr, text: str) void {
    let args: [str] = []
    push(args, "ptr " + intern_raw(state, text))
    push(args, "i64 " + int_to_str(utf8_len(text)))
    let value = next_temp(state)
    emit_runtime_call(state, value, "ptr", "x_str_lit", args)
    emit_store_raw(state, CoreType.StrType, instr.dest, value)
}

fn emit_copy(state: EmitState, func: CoreFunction, instr: CoreInstr, source: i64) void {
    let ty = slot_type(func, source)
    let value = emit_load(state, ty, source)
    emit_store_raw(state, slot_type(func, instr.dest), instr.dest, value)
}

fn emit_neg_int(state: EmitState, instr: CoreInstr, operand: i64) void {
    let value = emit_load(state, CoreType.IntType, operand)
    let pair = next_temp(state)
    emit_line(state, "  " + pair + " = call { i64, i1 } @llvm.ssub.with.overflow.i64(i64 0, i64 " + value + ")")
    let result = next_temp(state)
    emit_line(state, "  " + result + " = extractvalue { i64, i1 } " + pair + ", 0")
    let overflow = next_temp(state)
    emit_line(state, "  " + overflow + " = extractvalue { i64, i1 } " + pair + ", 1")
    guard_fail_if_true(state, overflow, instr.origin, "X-ARITH-OVERFLOW", "i64 arithmetic overflow")
    emit_store_raw(state, CoreType.IntType, instr.dest, result)
}

fn emit_not_bool(state: EmitState, instr: CoreInstr, operand: i64) void {
    let value = emit_load(state, CoreType.BoolType, operand)
    let result = next_temp(state)
    emit_line(state, "  " + result + " = xor i1 " + value + ", true")
    emit_store_raw(state, CoreType.BoolType, instr.dest, result)
}

fn emit_add_int(state: EmitState, instr: CoreInstr, left: i64, right: i64) void {
    emit_overflow_binary(state, instr, "llvm.sadd.with.overflow.i64", left, right)
}

fn emit_sub_int(state: EmitState, instr: CoreInstr, left: i64, right: i64) void {
    emit_overflow_binary(state, instr, "llvm.ssub.with.overflow.i64", left, right)
}

fn emit_mul_int(state: EmitState, instr: CoreInstr, left: i64, right: i64) void {
    emit_overflow_binary(state, instr, "llvm.smul.with.overflow.i64", left, right)
}

fn emit_div_int(state: EmitState, instr: CoreInstr, left: i64, right: i64) void {
    let a = emit_load(state, CoreType.IntType, left)
    let b = emit_load(state, CoreType.IntType, right)
    let zero = next_temp(state)
    emit_line(state, "  " + zero + " = icmp eq i64 " + b + ", 0")
    guard_fail_if_true(state, zero, instr.origin, "X-ARITH-DIV-ZERO", "division by zero")
    let minimum = next_temp(state)
    emit_line(state, "  " + minimum + " = icmp eq i64 " + a + ", -9223372036854775808")
    let minus_one = next_temp(state)
    emit_line(state, "  " + minus_one + " = icmp eq i64 " + b + ", -1")
    let overflow = next_temp(state)
    emit_line(state, "  " + overflow + " = and i1 " + minimum + ", " + minus_one)
    guard_fail_if_true(state, overflow, instr.origin, "X-ARITH-OVERFLOW", "i64 arithmetic overflow")
    let quotient = next_temp(state)
    emit_line(state, "  " + quotient + " = sdiv i64 " + a + ", " + b)
    emit_store_raw(state, CoreType.IntType, instr.dest, quotient)
}

fn emit_mod_int(state: EmitState, instr: CoreInstr, left: i64, right: i64) void {
    let a = emit_load(state, CoreType.IntType, left)
    let b = emit_load(state, CoreType.IntType, right)
    let zero = next_temp(state)
    emit_line(state, "  " + zero + " = icmp eq i64 " + b + ", 0")
    guard_fail_if_true(state, zero, instr.origin, "X-ARITH-DIV-ZERO", "division by zero")
    let minus_one = next_temp(state)
    emit_line(state, "  " + minus_one + " = icmp eq i64 " + b + ", -1")
    let zero_result = next_label(state)
    let normal = next_label(state)
    let done = next_label(state)
    emit_line(state, "  br i1 " + minus_one + ", label %" + zero_result + ", label %" + normal)
    emit_line(state, zero_result + ":")
    emit_store_raw(state, CoreType.IntType, instr.dest, "0")
    emit_line(state, "  br label %" + done)
    emit_line(state, normal + ":")
    let remainder = next_temp(state)
    emit_line(state, "  " + remainder + " = srem i64 " + a + ", " + b)
    emit_store_raw(state, CoreType.IntType, instr.dest, remainder)
    emit_line(state, "  br label %" + done)
    emit_line(state, done + ":")
}

fn emit_add_str(state: EmitState, instr: CoreInstr, left: i64, right: i64) void {
    let a = emit_load(state, CoreType.StrType, left)
    let b = emit_load(state, CoreType.StrType, right)
    let args: [str] = []
    push(args, "ptr " + a)
    push(args, "ptr " + b)
    let value = next_temp(state)
    emit_runtime_call(state, value, "ptr", "x_str_concat", args)
    emit_store_raw(state, CoreType.StrType, instr.dest, value)
}

fn emit_int_compare(state: EmitState, instr: CoreInstr, left: i64, right: i64, predicate: str) void {
    let a = emit_load(state, CoreType.IntType, left)
    let b = emit_load(state, CoreType.IntType, right)
    let value = next_temp(state)
    emit_line(state, "  " + value + " = icmp " + predicate + " i64 " + a + ", " + b)
    emit_store_raw(state, CoreType.BoolType, instr.dest, value)
}

fn equality_kind(ty: CoreType) str {
    return match ty {
        CoreType.IntType => "int",
        CoreType.BoolType => "bool",
        _ => "heap"
    }
}

fn emit_equality(state: EmitState, func: CoreFunction, instr: CoreInstr, left: i64, right: i64, negate: bool) void {
    let ty = slot_type(func, left)
    let kind = equality_kind(ty)
    var value = ""
    if kind == "int" {
        let a = emit_load(state, CoreType.IntType, left)
        let b = emit_load(state, CoreType.IntType, right)
        let compared = next_temp(state)
        var predicate = "eq"
        if negate {
            predicate = "ne"
        }
        emit_line(state, "  " + compared + " = icmp " + predicate + " i64 " + a + ", " + b)
        value = compared
    } else if kind == "bool" {
        let a = emit_load(state, CoreType.BoolType, left)
        let b = emit_load(state, CoreType.BoolType, right)
        let compared = next_temp(state)
        var predicate = "eq"
        if negate {
            predicate = "ne"
        }
        emit_line(state, "  " + compared + " = icmp " + predicate + " i1 " + a + ", " + b)
        value = compared
    } else {
        let a = emit_load(state, ty, left)
        let b = emit_load(state, slot_type(func, right), right)
        let equal = next_temp(state)
        emit_line(state, "  " + equal + " = call i64 @x_equal(ptr " + a + ", ptr " + b + ")")
        let compared = next_temp(state)
        emit_line(state, "  " + compared + " = icmp ne i64 " + equal + ", 0")
        if negate {
            let inverted = next_temp(state)
            emit_line(state, "  " + inverted + " = xor i1 " + compared + ", true")
            value = inverted
        } else {
            value = compared
        }
    }
    emit_store_raw(state, CoreType.BoolType, instr.dest, value)
}

fn emit_stack_i64_array_new(state: EmitState, func: CoreFunction, instr: CoreInstr,
                            items: [i64]) void {
    let count = len(items)
    var cap = 4
    if count > 4 {
        cap = count
    }
    let buffer = emit_entry_alloca(state, "[" + int_to_str(5 + cap) + " x i64]")
    // These header offsets and the tag match XValue/XIntArray in runtime/xrt.c,
    // which asserts them. Items start at word 5, right after the 40-byte header.
    let items_head = next_temp(state)
    emit_line(state, "  " + items_head + " = getelementptr i8, ptr " + buffer + ", i64 8")
    let items_ptr = next_temp(state)
    emit_line(state, "  " + items_ptr + " = getelementptr i64, ptr " + buffer + ", i64 5")
    let len_head = next_temp(state)
    emit_line(state, "  " + len_head + " = getelementptr i8, ptr " + buffer + ", i64 16")
    let cap_head = next_temp(state)
    emit_line(state, "  " + cap_head + " = getelementptr i8, ptr " + buffer + ", i64 24")
    emit_line(state, "  store i32 6, ptr " + buffer)
    emit_line(state, "  store ptr " + items_ptr + ", ptr " + items_head)
    emit_line(state, "  store i64 " + int_to_str(count) + ", ptr " + len_head)
    emit_line(state, "  store i64 " + int_to_str(cap) + ", ptr " + cap_head)
    var i = 0
    while i < count {
        let raw = emit_load(state, CoreType.IntType, items[i])
        let cell = next_temp(state)
        emit_line(state, "  " + cell + " = getelementptr i64, ptr " + buffer + ", i64 "
                          + int_to_str(5 + i))
        emit_line(state, "  store i64 " + raw + ", ptr " + cell)
        i = i + 1
    }
    emit_store_raw(state, slot_type(func, instr.dest), instr.dest, buffer)
}

fn emit_array_new(state: EmitState, func: CoreFunction, instr: CoreInstr,
                  element: CoreType, items: [i64]) void {
    let count = len(items)
    if c_type_is_int(element) and stack_slot_in_list(state.stack_dests, instr.dest) {
        emit_stack_i64_array_new(state, func, instr, items)
        return
    }
    let args: [str] = []
    push(args, "i64 " + int_to_str(count))
    if count == 0 {
        push(args, "ptr null")
    } else if c_type_is_int(element) {
        let buffer = emit_entry_alloca(state, "[" + int_to_str(count) + " x i64]")
        var i = 0
        while i < count {
            let raw = emit_load(state, CoreType.IntType, items[i])
            let cell = next_temp(state)
            emit_line(state, "  " + cell + " = getelementptr [" + int_to_str(count) + " x i64], ptr "
                              + buffer + ", i64 0, i64 " + int_to_str(i))
            emit_line(state, "  store i64 " + raw + ", ptr " + cell)
            i = i + 1
        }
        push(args, "ptr " + buffer)
    } else {
        let buffer = emit_entry_alloca(state, "[" + int_to_str(count) + " x ptr]")
        var i = 0
        while i < count {
            let boxed = emit_box_slot(state, func, items[i])
            let cell = next_temp(state)
            emit_line(state, "  " + cell + " = getelementptr [" + int_to_str(count) + " x ptr], ptr "
                              + buffer + ", i64 0, i64 " + int_to_str(i))
            emit_line(state, "  store ptr " + boxed + ", ptr " + cell)
            i = i + 1
        }
        push(args, "ptr " + buffer)
    }
    let value = next_temp(state)
    if c_type_is_int(element) {
        emit_runtime_call(state, value, "ptr", "x_i64_array_new", args)
    } else {
        emit_runtime_call(state, value, "ptr", "x_array_new", args)
    }
    emit_store_raw(state, slot_type(func, instr.dest), instr.dest, value)
}

// These offsets match XValue/XIntArray in runtime/xrt.c, which asserts them.
fn emit_i64_array_length(state: EmitState, slot: i64, array: str) str {
    if slot >= 0 and slot < len(state.slot_lengths) and state.slot_lengths[slot] >= 0 {
        return int_to_str(state.slot_lengths[slot])
    }
    let length_ptr = next_temp(state)
    emit_line(state, "  " + length_ptr + " = getelementptr i8, ptr " + array + ", i64 16")
    let length = next_temp(state)
    emit_line(state, "  " + length + " = load i64, ptr " + length_ptr + ", !range !0")
    return length
}

fn emit_i64_array_items(state: EmitState, array: str) str {
    let items_ptr = next_temp(state)
    emit_line(state, "  " + items_ptr + " = getelementptr i8, ptr " + array + ", i64 8")
    let items = next_temp(state)
    emit_line(state, "  " + items + " = load ptr, ptr " + items_ptr)
    return items
}

fn emit_i64_array_bounds(state: EmitState, slot: i64, array: str, offset: str, origin: CoreOrigin) void {
    let length = emit_i64_array_length(state, slot, array)
    let bad = next_temp(state)
    // The length load carries !range !0 (non-negative), so one unsigned
    // compare rejects both negative indices and indices at or past the end.
    emit_line(state, "  " + bad + " = icmp uge i64 " + offset + ", " + length)
    guard_fail_if_true(state, bad, origin, "X-INDEX-BOUNDS", "array index is out of range")
}

fn emit_array_index(state: EmitState, func: CoreFunction, instr: CoreInstr, base: i64, index: i64) void {
    let base_type = slot_type(func, base)
    let array = emit_load(state, base_type, base)
    let offset = emit_load(state, CoreType.IntType, index)
    if is_i64_array(base_type) {
        emit_i64_array_bounds(state, base, array, offset, instr.origin)
        let items = emit_i64_array_items(state, array)
        let cell = next_temp(state)
        emit_line(state, "  " + cell + " = getelementptr i64, ptr " + items + ", i64 " + offset)
        let raw = next_temp(state)
        emit_line(state, "  " + raw + " = load i64, ptr " + cell)
        emit_store_raw(state, CoreType.IntType, instr.dest, raw)
    } else {
        let args: [str] = []
        push(args, "ptr " + array)
        push(args, "i64 " + offset)
        append_origin(state, args, instr.origin)
        let boxed = next_temp(state)
        emit_runtime_call(state, boxed, "ptr", "x_array_index", args)
        emit_store_boxed(state, instr.dest, slot_type(func, instr.dest), boxed)
    }
}

fn emit_check_index(state: EmitState, func: CoreFunction, instr: CoreInstr, base: i64, index: i64) void {
    let base_type = slot_type(func, base)
    let array = emit_load(state, base_type, base)
    let offset = emit_load(state, CoreType.IntType, index)
    if is_i64_array(base_type) {
        emit_i64_array_bounds(state, base, array, offset, instr.origin)
    } else {
        let args: [str] = []
        push(args, "ptr " + array)
        push(args, "i64 " + offset)
        append_origin(state, args, instr.origin)
        emit_runtime_call(state, "", "void", "x_check_index", args)
    }
    emit_store_void(state, instr.dest)
}

fn emit_array_set(state: EmitState, func: CoreFunction, instr: CoreInstr, base: i64, index: i64, value: i64) void {
    let base_type = slot_type(func, base)
    let array = emit_load(state, base_type, base)
    let offset = emit_load(state, CoreType.IntType, index)
    if is_i64_array(base_type) {
        emit_i64_array_bounds(state, base, array, offset, instr.origin)
        let raw = emit_load(state, CoreType.IntType, value)
        let items = emit_i64_array_items(state, array)
        let cell = next_temp(state)
        emit_line(state, "  " + cell + " = getelementptr i64, ptr " + items + ", i64 " + offset)
        emit_line(state, "  store i64 " + raw + ", ptr " + cell)
    } else {
        let args: [str] = []
        push(args, "ptr " + array)
        push(args, "i64 " + offset)
        let boxed = emit_box_slot(state, func, value)
        push(args, "ptr " + boxed)
        append_origin(state, args, instr.origin)
        emit_runtime_call(state, "", "void", "x_array_set", args)
    }
    emit_store_void(state, instr.dest)
}

fn emit_array_push(state: EmitState, func: CoreFunction, instr: CoreInstr, base: i64, value: i64) void {
    let base_type = slot_type(func, base)
    let array = emit_load(state, base_type, base)
    let args: [str] = []
    push(args, "ptr " + array)
    if is_i64_array(base_type) {
        let raw = emit_load(state, CoreType.IntType, value)
        push(args, "i64 " + raw)
        emit_runtime_call(state, "", "void", "x_i64_array_push", args)
    } else {
        let boxed = emit_box_slot(state, func, value)
        push(args, "ptr " + boxed)
        emit_runtime_call(state, "", "void", "x_array_push", args)
    }
    emit_store_void(state, instr.dest)
}

fn len_helper_name(ty: CoreType) str {
    return match ty {
        CoreType.StrType => "x_str_len_cp",
        _ => "x_array_len"
    }
}

fn emit_len(state: EmitState, func: CoreFunction, instr: CoreInstr, source: i64) void {
    let ty = slot_type(func, source)
    let value = emit_load(state, ty, source)
    if is_i64_array(ty) {
        let length = emit_i64_array_length(state, source, value)
        emit_store_raw(state, CoreType.IntType, instr.dest, length)
    } else {
        let args: [str] = []
        push(args, "ptr " + value)
        let length = next_temp(state)
        emit_runtime_call(state, length, "i64", len_helper_name(ty), args)
        emit_store_raw(state, CoreType.IntType, instr.dest, length)
    }
}

fn emit_record_new(state: EmitState, func: CoreFunction, instr: CoreInstr,
                   type_name: str, fields: [CoreFieldValue]) void {
    let count = len(fields)
    var names_arg = "ptr null"
    var values_arg = "ptr null"
    if count > 0 {
        names_arg = "ptr " + record_names_global(state, type_name, fields)
        let buffer = emit_entry_alloca(state, "[" + int_to_str(count) + " x ptr]")
        var i = 0
        while i < count {
            let boxed = emit_box_slot(state, func, fields[i].value)
            let cell = next_temp(state)
            emit_line(state, "  " + cell + " = getelementptr [" + int_to_str(count) + " x ptr], ptr "
                              + buffer + ", i64 0, i64 " + int_to_str(i))
            emit_line(state, "  store ptr " + boxed + ", ptr " + cell)
            i = i + 1
        }
        values_arg = "ptr " + buffer
    }
    let args: [str] = []
    push(args, "ptr " + intern_c(state, type_name))
    push(args, "i64 " + int_to_str(count))
    push(args, names_arg)
    push(args, values_arg)
    let value = next_temp(state)
    emit_runtime_call(state, value, "ptr", "x_record_new", args)
    emit_store_raw(state, slot_type(func, instr.dest), instr.dest, value)
}

fn emit_field_get(state: EmitState, func: CoreFunction, instr: CoreInstr, base: i64, field_name: str) void {
    let record_value = emit_load(state, slot_type(func, base), base)
    let args: [str] = []
    push(args, "ptr " + record_value)
    push(args, "ptr " + intern_c(state, field_name))
    let boxed = next_temp(state)
    emit_runtime_call(state, boxed, "ptr", "x_field_get", args)
    emit_store_boxed(state, instr.dest, slot_type(func, instr.dest), boxed)
}

fn emit_enum_new(state: EmitState, func: CoreFunction, instr: CoreInstr,
                 enum_name: str, variant_name: str, arguments: [i64]) void {
    let count = len(arguments)
    var values_arg = "ptr null"
    if count > 0 {
        let buffer = emit_entry_alloca(state, "[" + int_to_str(count) + " x ptr]")
        var i = 0
        while i < count {
            let boxed = emit_box_slot(state, func, arguments[i])
            let cell = next_temp(state)
            emit_line(state, "  " + cell + " = getelementptr [" + int_to_str(count) + " x ptr], ptr "
                              + buffer + ", i64 0, i64 " + int_to_str(i))
            emit_line(state, "  store ptr " + boxed + ", ptr " + cell)
            i = i + 1
        }
        values_arg = "ptr " + buffer
    }
    let args: [str] = []
    push(args, "ptr " + intern_c(state, enum_name))
    push(args, "ptr " + intern_c(state, variant_name))
    push(args, "i64 " + int_to_str(count))
    push(args, values_arg)
    let value = next_temp(state)
    emit_runtime_call(state, value, "ptr", "x_enum_new", args)
    emit_store_raw(state, slot_type(func, instr.dest), instr.dest, value)
}

fn emit_is_variant(state: EmitState, func: CoreFunction, instr: CoreInstr, value: i64, variant_name: str) void {
    let enum_value = emit_load(state, slot_type(func, value), value)
    let args: [str] = []
    push(args, "ptr " + enum_value)
    push(args, "ptr " + intern_c(state, variant_name))
    let number = next_temp(state)
    emit_runtime_call(state, number, "i64", "x_is_variant", args)
    let result = next_temp(state)
    emit_line(state, "  " + result + " = icmp ne i64 " + number + ", 0")
    emit_store_raw(state, CoreType.BoolType, instr.dest, result)
}

fn emit_get_payload(state: EmitState, func: CoreFunction, instr: CoreInstr, value: i64, index: i64) void {
    let enum_value = emit_load(state, slot_type(func, value), value)
    let args: [str] = []
    push(args, "ptr " + enum_value)
    push(args, "i64 " + int_to_str(index))
    let boxed = next_temp(state)
    emit_runtime_call(state, boxed, "ptr", "x_get_payload", args)
    emit_store_boxed(state, instr.dest, slot_type(func, instr.dest), boxed)
}

fn emit_call_user(state: EmitState, func: CoreFunction, instr: CoreInstr, name: str, arguments: [i64]) void {
    let llvm_args: [str] = []
    var i = 0
    while i < len(arguments) {
        let arg_slot = arguments[i]
        let arg_ty = slot_type(func, arg_slot)
        let loaded = emit_load(state, arg_ty, arg_slot)
        push(llvm_args, type_repr(arg_ty) + " " + loaded)
        i = i + 1
    }
    let dest_ty = slot_type(func, instr.dest)
    var mangled = mangle_function(name)
    let callee_index = find_core_function(state.program, name)
    if callee_index >= 0 and state.program.functions[callee_index].external {
        mangled = name
    }
    if is_void_type(dest_ty) {
        emit_user_call(state, "", "void", mangled, llvm_args)
        emit_store_void(state, instr.dest)
    } else {
        let result = next_temp(state)
        emit_user_call(state, result, type_repr(dest_ty), mangled, llvm_args)
        emit_store_raw(state, dest_ty, instr.dest, result)
    }
}

fn print_kind(ty: CoreType) str {
    return match ty {
        CoreType.IntType => "int",
        CoreType.BoolType => "bool",
        _ => "heap"
    }
}

fn emit_print(state: EmitState, func: CoreFunction, instr: CoreInstr, value: i64) void {
    let ty = slot_type(func, value)
    let kind = print_kind(ty)
    if kind == "int" {
        let number = emit_load(state, CoreType.IntType, value)
        let args: [str] = []
        push(args, "i64 " + number)
        emit_runtime_call(state, "", "void", "x_print_i64", args)
    } else if kind == "bool" {
        let flag = emit_load(state, CoreType.BoolType, value)
        let number = next_temp(state)
        emit_line(state, "  " + number + " = zext i1 " + flag + " to i64")
        let args: [str] = []
        push(args, "i64 " + number)
        emit_runtime_call(state, "", "void", "x_print_bool", args)
    } else {
        let heap_value = emit_load(state, ty, value)
        let args: [str] = []
        push(args, "ptr " + heap_value)
        emit_runtime_call(state, "", "void", "x_print_value", args)
    }
    emit_store_void(state, instr.dest)
}

fn emit_char_at(state: EmitState, func: CoreFunction, instr: CoreInstr, text: i64, index: i64) void {
    let string_value = emit_load(state, slot_type(func, text), text)
    let offset = emit_load(state, CoreType.IntType, index)
    let args: [str] = []
    push(args, "ptr " + string_value)
    push(args, "i64 " + offset)
    append_origin(state, args, instr.origin)
    let value = next_temp(state)
    emit_runtime_call(state, value, "ptr", "x_char_at", args)
    emit_store_raw(state, slot_type(func, instr.dest), instr.dest, value)
}

fn emit_substring(state: EmitState, func: CoreFunction, instr: CoreInstr,
                  text: i64, start: i64, end: i64) void {
    let string_value = emit_load(state, slot_type(func, text), text)
    let start_value = emit_load(state, CoreType.IntType, start)
    let end_value = emit_load(state, CoreType.IntType, end)
    let args: [str] = []
    push(args, "ptr " + string_value)
    push(args, "i64 " + start_value)
    push(args, "i64 " + end_value)
    append_origin(state, args, instr.origin)
    let value = next_temp(state)
    emit_runtime_call(state, value, "ptr", "x_substring", args)
    emit_store_raw(state, slot_type(func, instr.dest), instr.dest, value)
}

fn emit_ord(state: EmitState, func: CoreFunction, instr: CoreInstr, text: i64) void {
    let string_value = emit_load(state, slot_type(func, text), text)
    let args: [str] = []
    push(args, "ptr " + string_value)
    append_origin(state, args, instr.origin)
    let value = next_temp(state)
    emit_runtime_call(state, value, "i64", "x_ord", args)
    emit_store_raw(state, CoreType.IntType, instr.dest, value)
}

fn emit_chr(state: EmitState, instr: CoreInstr, point: i64) void {
    let number = emit_load(state, CoreType.IntType, point)
    let args: [str] = []
    push(args, "i64 " + number)
    append_origin(state, args, instr.origin)
    let value = next_temp(state)
    emit_runtime_call(state, value, "ptr", "x_chr", args)
    emit_store_raw(state, CoreType.StrType, instr.dest, value)
}

fn emit_utf8_len(state: EmitState, func: CoreFunction, instr: CoreInstr, text: i64) void {
    let string_value = emit_load(state, slot_type(func, text), text)
    let args: [str] = []
    push(args, "ptr " + string_value)
    let value = next_temp(state)
    emit_runtime_call(state, value, "i64", "x_utf8_len", args)
    emit_store_raw(state, CoreType.IntType, instr.dest, value)
}

fn emit_int_to_str(state: EmitState, instr: CoreInstr, source: i64) void {
    let number = emit_load(state, CoreType.IntType, source)
    let args: [str] = []
    push(args, "i64 " + number)
    let value = next_temp(state)
    emit_runtime_call(state, value, "ptr", "x_int_to_str", args)
    emit_store_raw(state, CoreType.StrType, instr.dest, value)
}

fn emit_file_exists(state: EmitState, func: CoreFunction, instr: CoreInstr, path: i64) void {
    let path_value = emit_load(state, slot_type(func, path), path)
    let args: [str] = []
    push(args, "ptr " + path_value)
    let number = next_temp(state)
    emit_runtime_call(state, number, "i64", "x_file_exists", args)
    let value = next_temp(state)
    emit_line(state, "  " + value + " = icmp ne i64 " + number + ", 0")
    emit_store_raw(state, CoreType.BoolType, instr.dest, value)
}

fn emit_read_file(state: EmitState, func: CoreFunction, instr: CoreInstr, path: i64) void {
    let path_value = emit_load(state, slot_type(func, path), path)
    let args: [str] = []
    push(args, "ptr " + path_value)
    append_origin(state, args, instr.origin)
    let value = next_temp(state)
    emit_runtime_call(state, value, "ptr", "x_read_file", args)
    emit_store_raw(state, slot_type(func, instr.dest), instr.dest, value)
}

fn emit_write_file(state: EmitState, func: CoreFunction, instr: CoreInstr, path: i64, content: i64) void {
    let path_value = emit_load(state, slot_type(func, path), path)
    let content_value = emit_load(state, slot_type(func, content), content)
    let args: [str] = []
    push(args, "ptr " + path_value)
    push(args, "ptr " + content_value)
    append_origin(state, args, instr.origin)
    emit_runtime_call(state, "", "void", "x_write_file", args)
    emit_store_void(state, instr.dest)
}

fn emit_argc(state: EmitState, instr: CoreInstr) void {
    let args: [str] = []
    let value = next_temp(state)
    emit_runtime_call(state, value, "i64", "x_argc", args)
    emit_store_raw(state, CoreType.IntType, instr.dest, value)
}

fn emit_arg(state: EmitState, instr: CoreInstr, index: i64) void {
    let offset = emit_load(state, CoreType.IntType, index)
    let args: [str] = []
    push(args, "i64 " + offset)
    append_origin(state, args, instr.origin)
    let value = next_temp(state)
    emit_runtime_call(state, value, "ptr", "x_arg", args)
    emit_store_raw(state, CoreType.StrType, instr.dest, value)
}

fn emit_require(state: EmitState, instr: CoreInstr, condition: i64, name: str) void {
    let flag = emit_load(state, CoreType.BoolType, condition)
    guard_fail_if_false(state, flag, instr.origin, "X-CONTRACT-REQUIRES",
                        "precondition failed in " + name)
    emit_store_void(state, instr.dest)
}

fn emit_foreign_i64(state: EmitState, func: CoreFunction, instr: CoreInstr,
                    name_slot: i64, args_slot: i64) void {
    let name_value = emit_load(state, CoreType.StrType, name_slot)
    let args_value = emit_load(state, slot_type(func, args_slot), args_slot)
    let args: [str] = []
    push(args, "ptr " + name_value)
    push(args, "ptr " + args_value)
    append_origin(state, args, instr.origin)
    let value = next_temp(state)
    emit_runtime_call(state, value, "i64", "x_foreign_i64", args)
    emit_store_raw(state, CoreType.IntType, instr.dest, value)
}

fn emit_instr(state: EmitState, func: CoreFunction, instr: CoreInstr) void {
    match instr.op {
        CoreOp.ConstInt(value) => emit_const_int(state, instr, value),
        CoreOp.ConstBool(value) => emit_const_bool(state, instr, value),
        CoreOp.ConstStr(text) => emit_const_str(state, instr, text),
        CoreOp.Copy(source) => emit_copy(state, func, instr, source),
        CoreOp.NegInt(operand) => emit_neg_int(state, instr, operand),
        CoreOp.NotBool(operand) => emit_not_bool(state, instr, operand),
        CoreOp.AddInt(left, right) => emit_add_int(state, instr, left, right),
        CoreOp.SubInt(left, right) => emit_sub_int(state, instr, left, right),
        CoreOp.MulInt(left, right) => emit_mul_int(state, instr, left, right),
        CoreOp.DivInt(left, right) => emit_div_int(state, instr, left, right),
        CoreOp.ModInt(left, right) => emit_mod_int(state, instr, left, right),
        CoreOp.AddStr(left, right) => emit_add_str(state, instr, left, right),
        CoreOp.LtInt(left, right) => emit_int_compare(state, instr, left, right, "slt"),
        CoreOp.LeInt(left, right) => emit_int_compare(state, instr, left, right, "sle"),
        CoreOp.GtInt(left, right) => emit_int_compare(state, instr, left, right, "sgt"),
        CoreOp.GeInt(left, right) => emit_int_compare(state, instr, left, right, "sge"),
        CoreOp.Eq(left, right) => emit_equality(state, func, instr, left, right, false),
        CoreOp.Ne(left, right) => emit_equality(state, func, instr, left, right, true),
        CoreOp.ArrayNew(element_type, items) => emit_array_new(state, func, instr, element_type, items),
        CoreOp.ArrayIndex(base, index) => emit_array_index(state, func, instr, base, index),
        CoreOp.CheckIndex(base, index) => emit_check_index(state, func, instr, base, index),
        CoreOp.ArraySet(base, index, value) => emit_array_set(state, func, instr, base, index, value),
        CoreOp.ArrayPush(base, value) => emit_array_push(state, func, instr, base, value),
        CoreOp.Len(source) => emit_len(state, func, instr, source),
        CoreOp.RecordNew(type_name, fields) => emit_record_new(state, func, instr, type_name, fields),
        CoreOp.FieldGet(base, field_name) => emit_field_get(state, func, instr, base, field_name),
        CoreOp.EnumNew(enum_name, variant_name, arguments) =>
            emit_enum_new(state, func, instr, enum_name, variant_name, arguments),
        CoreOp.IsVariant(value, variant_name) => emit_is_variant(state, func, instr, value, variant_name),
        CoreOp.GetPayload(value, variant_name, index) => emit_get_payload(state, func, instr, value, index),
        CoreOp.CallUser(name, arguments) => emit_call_user(state, func, instr, name, arguments),
        CoreOp.Print(value) => emit_print(state, func, instr, value),
        CoreOp.CharAt(text, index) => emit_char_at(state, func, instr, text, index),
        CoreOp.Substring(text, start, end) => emit_substring(state, func, instr, text, start, end),
        CoreOp.Ord(text) => emit_ord(state, func, instr, text),
        CoreOp.Chr(point) => emit_chr(state, instr, point),
        CoreOp.Utf8Len(text) => emit_utf8_len(state, func, instr, text),
        CoreOp.IntToStr(source) => emit_int_to_str(state, instr, source),
        CoreOp.FileExists(path) => emit_file_exists(state, func, instr, path),
        CoreOp.ReadFile(path) => emit_read_file(state, func, instr, path),
        CoreOp.WriteFile(path, content) => emit_write_file(state, func, instr, path, content),
        CoreOp.Argc => emit_argc(state, instr),
        CoreOp.Arg(index) => emit_arg(state, instr, index),
        CoreOp.Require(condition, name) => emit_require(state, instr, condition, name),
        CoreOp.ForeignI64(name, args) => emit_foreign_i64(state, func, instr, name, args)
    }
}

fn emit_jump(state: EmitState, label: i64) void {
    emit_line(state, "  br label %bb" + int_to_str(label))
}

fn emit_branch(state: EmitState, condition: i64, true_label: i64, false_label: i64) void {
    let flag = emit_load(state, CoreType.BoolType, condition)
    emit_line(state, "  br i1 " + flag + ", label %bb" + int_to_str(true_label)
                      + ", label %bb" + int_to_str(false_label))
}

fn emit_return_value(state: EmitState, func: CoreFunction, slot: i64) void {
    let ty = slot_type(func, slot)
    let value = emit_load(state, ty, slot)
    emit_line(state, "  ret " + type_repr(ty) + " " + value)
}

fn emit_return_void(state: EmitState) void {
    emit_line(state, "  ret void")
}

fn emit_fault_terminator(state: EmitState, origin: CoreOrigin, code: str, message: str) void {
    emit_fault_call(state, origin, code, message)
    emit_line(state, "  unreachable")
}

fn emit_terminator(state: EmitState, func: CoreFunction, block: CoreBlock) void {
    match block.terminator {
        CoreTerminator.Open => emit_line(state, "  unreachable"),
        CoreTerminator.Jump(label) => emit_jump(state, label),
        CoreTerminator.Branch(condition, then_label, else_label) =>
            emit_branch(state, condition, then_label, else_label),
        CoreTerminator.ReturnValue(slot) => emit_return_value(state, func, slot),
        CoreTerminator.ReturnVoid => emit_return_void(state),
        CoreTerminator.Fault(code, message, origin) =>
            emit_fault_terminator(state, origin, code, message)
    }
}

fn emit_block(state: EmitState, func: CoreFunction, block: CoreBlock) void {
    emit_line(state, "bb" + int_to_str(block.label) + ":")
    var i = 0
    while i < len(block.instructions) {
        emit_instr(state, func, block.instructions[i])
        i = i + 1
    }
    emit_terminator(state, func, block)
}

fn emit_function(state: EmitState, func: CoreFunction, func_index: i64) void {
    var instruction_count = 0
    var count_index = 0
    while count_index < len(func.blocks) {
        instruction_count = instruction_count + len(func.blocks[count_index].instructions)
        count_index = count_index + 1
    }
    let stack_dests = compute_stack_dests(state.program, func, state.param_flags, state.param_base)
    let local_lengths: [i64] = []
    let length_base = state.length_bases[func_index]
    var length_index = 0
    while length_index < len(func.slots) {
        push(local_lengths, state.lengths[length_base + length_index])
        length_index = length_index + 1
    }
    let body = child_emit_state(state, stack_dests, local_lengths)
    var block_index = 0
    while block_index < len(func.blocks) {
        emit_block(body, func, func.blocks[block_index])
        block_index = block_index + 1
    }
    var signature = "define internal " + type_return(func.return_type) + " @" + mangle_function(func.name) + "("
    var i = 0
    while i < len(func.params) {
        if i > 0 {
            signature = signature + ", "
        }
        signature = signature + type_repr(func.params[i].ty) + " %p" + int_to_str(i)
        i = i + 1
    }
    // Small functions are cheap to inline and their call overhead is visible
    // in checked array loops; larger functions stay under LLVM's cost model.
    if instruction_count <= 32 {
        signature = signature + ") alwaysinline {"
    } else {
        signature = signature + ") {"
    }
    emit_line(state, signature)
    emit_line(state, "entry:")
    i = 0
    while i < len(func.slots) {
        emit_line(state, "  %s" + int_to_str(i) + " = alloca " + type_repr(func.slots[i]))
        i = i + 1
    }
    i = 0
    while i < len(body.entry_allocas) {
        emit_line(state, body.entry_allocas[i])
        i = i + 1
    }
    i = 0
    while i < len(func.params) {
        emit_store_raw(state, func.params[i].ty, i, "%p" + int_to_str(i))
        i = i + 1
    }
    emit_line(state, "  br label %bb0")
    i = 0
    while i < len(body.lines) {
        push(state.lines, body.lines[i])
        i = i + 1
    }
    emit_line(state, "}")
    emit_line(state, "")
}

fn emit_external_function(state: EmitState, func: CoreFunction) void {
    var signature = "declare " + type_return(func.return_type) + " @" + func.name + "("
    var i = 0
    while i < len(func.params) {
        if i > 0 {
            signature = signature + ", "
        }
        signature = signature + type_repr(func.params[i].ty)
        i = i + 1
    }
    signature = signature + ")"
    emit_line(state, signature)
}

fn emit_c_struct_types(state: EmitState) void {
    let program = state.program
    var i = 0
    while i < len(program.records) {
        let decl = program.records[i]
        if c_layout_record(decl) and not has_dot_text(decl.name) {
            var line = "%struct." + decl.name + " = type { "
            var j = 0
            while j < len(decl.fields) {
                if j > 0 {
                    line = line + ", "
                }
                if c_type_is_int(decl.fields[j].ty) {
                    line = line + "i64"
                } else {
                    line = line + "i8"
                }
                j = j + 1
            }
            line = line + " }"
            emit_line(state, line)
        }
        i = i + 1
    }
    if len(program.records) > 0 {
        emit_line(state, "")
    }
}

fn emit_unpack_record_param(state: EmitState, decl: CoreRecordDecl, index: i64) str {
    let type_name = decl.name
    let count = len(decl.fields)
    let names: [str] = []
    var k = 0
    while k < count {
        push(names, decl.fields[k].name)
        k = k + 1
    }
    let names_global = field_names_global(state, type_name, names)
    let buffer = next_temp(state)
    emit_line(state, "  " + buffer + " = alloca [" + int_to_str(count) + " x ptr]")
    k = 0
    while k < count {
        let field = decl.fields[k]
        let field_ptr = next_temp(state)
        emit_line(state, "  " + field_ptr + " = getelementptr %struct." + type_name + ", ptr %a"
                          + int_to_str(index) + ", i32 0, i32 " + int_to_str(k))
        var boxed = ""
        if c_type_is_int(field.ty) {
            let loaded = next_temp(state)
            emit_line(state, "  " + loaded + " = load i64, ptr " + field_ptr)
            boxed = next_temp(state)
            emit_line(state, "  " + boxed + " = call ptr @x_box_int(i64 " + loaded + ")")
        } else {
            let loaded = next_temp(state)
            emit_line(state, "  " + loaded + " = load i8, ptr " + field_ptr)
            let extended = next_temp(state)
            emit_line(state, "  " + extended + " = zext i8 " + loaded + " to i64")
            boxed = next_temp(state)
            emit_line(state, "  " + boxed + " = call ptr @x_box_bool(i64 " + extended + ")")
        }
        let cell = next_temp(state)
        emit_line(state, "  " + cell + " = getelementptr [" + int_to_str(count) + " x ptr], ptr "
                          + buffer + ", i64 0, i64 " + int_to_str(k))
        emit_line(state, "  store ptr " + boxed + ", ptr " + cell)
        k = k + 1
    }
    let record_value = next_temp(state)
    emit_line(state, "  " + record_value + " = call ptr @x_record_new(ptr " + intern_c(state, type_name)
                      + ", i64 " + int_to_str(count) + ", ptr " + names_global + ", ptr " + buffer + ")")
    return record_value
}

fn emit_pack_record_result(state: EmitState, decl: CoreRecordDecl, source: str) void {
    var k = 0
    while k < len(decl.fields) {
        let field = decl.fields[k]
        let boxed = next_temp(state)
        emit_line(state, "  " + boxed + " = call ptr @x_field_get(ptr " + source + ", ptr "
                          + intern_c(state, field.name) + ")")
        let field_ptr = next_temp(state)
        emit_line(state, "  " + field_ptr + " = getelementptr %struct." + decl.name
                          + ", ptr %out, i32 0, i32 " + int_to_str(k))
        let value = next_temp(state)
        if c_type_is_int(field.ty) {
            emit_line(state, "  " + value + " = call i64 @x_unbox_int(ptr " + boxed + ")")
            emit_line(state, "  store i64 " + value + ", ptr " + field_ptr)
        } else {
            emit_line(state, "  " + value + " = call i64 @x_unbox_bool(ptr " + boxed + ")")
            let byte_value = next_temp(state)
            emit_line(state, "  " + byte_value + " = trunc i64 " + value + " to i8")
            emit_line(state, "  store i8 " + byte_value + ", ptr " + field_ptr)
        }
        k = k + 1
    }
}

fn emit_unpack_scalar_record_param(state: EmitState, decl: CoreRecordDecl, index: i64) str {
    let type_name = decl.name
    let names: [str] = []
    push(names, decl.fields[0].name)
    let names_global = field_names_global(state, type_name, names)
    let boxed = next_temp(state)
    emit_line(state, "  " + boxed + " = call ptr @x_box_int(i64 %a" + int_to_str(index) + ")")
    let buffer = next_temp(state)
    emit_line(state, "  " + buffer + " = alloca [1 x ptr]")
    let cell = next_temp(state)
    emit_line(state, "  " + cell + " = getelementptr [1 x ptr], ptr " + buffer + ", i64 0, i64 0")
    emit_line(state, "  store ptr " + boxed + ", ptr " + cell)
    let record_value = next_temp(state)
    emit_line(state, "  " + record_value + " = call ptr @x_record_new(ptr " + intern_c(state, type_name)
                      + ", i64 1, ptr " + names_global + ", ptr " + buffer + ")")
    return record_value
}

fn emit_pack_scalar_record_result(state: EmitState, decl: CoreRecordDecl, source: str) str {
    let boxed = next_temp(state)
    emit_line(state, "  " + boxed + " = call ptr @x_field_get(ptr " + source + ", ptr "
                      + intern_c(state, decl.fields[0].name) + ")")
    let value = next_temp(state)
    emit_line(state, "  " + value + " = call i64 @x_unbox_int(ptr " + boxed + ")")
    return value
}

fn emit_export_wrapper(state: EmitState, func: CoreFunction) void {
    let sret = c_export_uses_sret(state, func.return_type)
    var signature = "define dllexport " + c_export_return_repr(state, func.return_type) + " @" + func.name + "("
    var first = true
    if sret {
        let rec_name = record_name_if(func.return_type)
        signature = signature + "ptr sret(%struct." + rec_name + ") align 8 %out"
        first = false
    }
    var i = 0
    while i < len(func.params) {
        if not first {
            signature = signature + ", "
        }
        first = false
        signature = signature + c_export_param_repr(state, func.params[i].ty) + " %a" + int_to_str(i)
        i = i + 1
    }
    signature = signature + ") {"
    emit_line(state, signature)
    emit_line(state, "entry:")
    if sret {
        let rec_name = record_name_if(func.return_type)
        emit_line(state, "  store %struct." + rec_name + " zeroinitializer, ptr %out")
    }
    let call_args: [str] = []
    i = 0
    while i < len(func.params) {
        let ty = func.params[i].ty
        let rec_name = record_name_if(ty)
        if rec_name != "" {
            let rec_index = find_record_index(state.program, rec_name)
            let decl = state.program.records[rec_index]
            if c_scalar_record(decl) {
                let record_value = emit_unpack_scalar_record_param(state, decl, i)
                push(call_args, "ptr " + record_value)
            } else {
                let record_value = emit_unpack_record_param(state, decl, i)
                push(call_args, "ptr " + record_value)
            }
        } else if c_type_is_bool(ty) {
            let flag = next_temp(state)
            emit_line(state, "  " + flag + " = icmp ne i8 %a" + int_to_str(i) + ", 0")
            push(call_args, "i1 " + flag)
        } else {
            push(call_args, "i64 %a" + int_to_str(i))
        }
        i = i + 1
    }
    let mangled = mangle_function(func.name)
    let dest_ty = func.return_type
    if sret {
        let rec_name = record_name_if(dest_ty)
        let decl = state.program.records[find_record_index(state.program, rec_name)]
        let packed = next_temp(state)
        emit_user_call(state, packed, "ptr", mangled, call_args)
        emit_pack_record_result(state, decl, packed)
        emit_line(state, "  ret void")
    } else if is_void_type(dest_ty) {
        emit_user_call(state, "", "void", mangled, call_args)
        emit_line(state, "  ret void")
    } else if c_type_is_bool(dest_ty) {
        let result = next_temp(state)
        emit_user_call(state, result, "i1", mangled, call_args)
        let extended = next_temp(state)
        emit_line(state, "  " + extended + " = zext i1 " + result + " to i8")
        emit_line(state, "  ret i8 " + extended)
    } else if record_name_if(dest_ty) != "" {
        let rec_name = record_name_if(dest_ty)
        let decl = state.program.records[find_record_index(state.program, rec_name)]
        let result = next_temp(state)
        emit_user_call(state, result, "ptr", mangled, call_args)
        let unboxed = emit_pack_scalar_record_result(state, decl, result)
        emit_line(state, "  ret i64 " + unboxed)
    } else {
        let result = next_temp(state)
        emit_user_call(state, result, "i64", mangled, call_args)
        emit_line(state, "  ret i64 " + result)
    }
    emit_line(state, "}")
    emit_line(state, "")
}

fn find_main_index(program: CoreProgram) i64 {
    var i = 0
    while i < len(program.functions) {
        if program.functions[i].name == "main" {
            return i
        }
        i = i + 1
    }
    return -1
}

fn emit_main_wrapper(state: EmitState, program: CoreProgram) void {
    let main_index = find_main_index(program)
    if main_index < 0 {
        return
    }
    let main_fn = program.functions[main_index]
    emit_line(state, "define i32 @main(i32 %argc, ptr %argv) {")
    emit_line(state, "entry:")
    emit_line(state, "  call void @x_set_args(i32 %argc, ptr %argv)")
    let mangled = mangle_function(main_fn.name)
    if is_void_type(main_fn.return_type) {
        emit_line(state, "  call void @" + mangled + "()")
        emit_line(state, "  ret i32 0")
    } else {
        emit_line(state, "  %result = call i64 @" + mangled + "()")
        emit_line(state, "  %code = trunc i64 %result to i32")
        emit_line(state, "  ret i32 %code")
    }
    emit_line(state, "}")
}

fn emit_declarations(state: EmitState) void {
    emit_line(state, "; X Core LLVM IR")
    emit_line(state, "target triple = \"x86_64-pc-windows-msvc19.51.36257\"")
    emit_line(state, "")
    emit_line(state, "declare { i64, i1 } @llvm.sadd.with.overflow.i64(i64, i64)")
    emit_line(state, "declare { i64, i1 } @llvm.ssub.with.overflow.i64(i64, i64)")
    emit_line(state, "declare { i64, i1 } @llvm.smul.with.overflow.i64(i64, i64)")
    emit_line(state, "declare void @x_set_args(i32, ptr)")
    emit_line(state, "declare i64 @x_argc()")
    emit_line(state, "declare ptr @x_arg(i64, i64, i64, ptr)")
    emit_line(state, "declare ptr @x_box_int(i64)")
    emit_line(state, "declare ptr @x_box_bool(i64)")
    emit_line(state, "declare i64 @x_unbox_int(ptr)")
    emit_line(state, "declare i64 @x_unbox_bool(ptr)")
    emit_line(state, "declare ptr @x_str_lit(ptr, i64)")
    emit_line(state, "declare ptr @x_str_concat(ptr, ptr)")
    emit_line(state, "declare i64 @x_str_len_cp(ptr)")
    emit_line(state, "declare i64 @x_utf8_len(ptr)")
    emit_line(state, "declare ptr @x_char_at(ptr, i64, i64, i64, ptr)")
    emit_line(state, "declare ptr @x_substring(ptr, i64, i64, i64, i64, ptr)")
    emit_line(state, "declare i64 @x_ord(ptr, i64, i64, ptr)")
    emit_line(state, "declare ptr @x_chr(i64, i64, i64, ptr)")
    emit_line(state, "declare ptr @x_int_to_str(i64)")
    emit_line(state, "declare i64 @x_file_exists(ptr)")
    emit_line(state, "declare ptr @x_read_file(ptr, i64, i64, ptr)")
    emit_line(state, "declare void @x_write_file(ptr, ptr, i64, i64, ptr)")
    emit_line(state, "declare ptr @x_array_new(i64, ptr)")
    emit_line(state, "declare ptr @x_i64_array_new(i64, ptr)")
    emit_line(state, "declare ptr @x_array_index(ptr, i64, i64, i64, ptr)")
    emit_line(state, "declare void @x_check_index(ptr, i64, i64, i64, ptr)")
    emit_line(state, "declare void @x_array_set(ptr, i64, ptr, i64, i64, ptr)")
    emit_line(state, "declare void @x_array_push(ptr, ptr)")
    emit_line(state, "declare void @x_i64_array_push(ptr, i64)")
    emit_line(state, "declare i64 @x_array_len(ptr)")
    emit_line(state, "declare ptr @x_record_new(ptr, i64, ptr, ptr)")
    emit_line(state, "declare ptr @x_field_get(ptr, ptr)")
    emit_line(state, "declare ptr @x_enum_new(ptr, ptr, i64, ptr)")
    emit_line(state, "declare i64 @x_is_variant(ptr, ptr)")
    emit_line(state, "declare ptr @x_get_payload(ptr, i64)")
    emit_line(state, "declare i64 @x_equal(ptr, ptr)")
    emit_line(state, "declare void @x_print_i64(i64)")
    emit_line(state, "declare void @x_print_bool(i64)")
    emit_line(state, "declare void @x_print_value(ptr)")
    emit_line(state, "declare void @x_fault(ptr, ptr, i64, i64, ptr)")
    emit_line(state, "declare i64 @x_foreign_i64(ptr, ptr, i64, i64, ptr)")
    emit_line(state, "")
}

pub fn emit_llvm(program: CoreProgram) str {
    let summary = compute_stack_summary(program)
    let lengths = compute_constant_lengths(program, summary)
    let state = new_state(program, summary.flags, summary.base, lengths.lengths, lengths.base)
    emit_declarations(state)
    emit_c_struct_types(state)
    var i = 0
    while i < len(program.functions) {
        if program.functions[i].external {
            emit_external_function(state, program.functions[i])
        } else {
            emit_function(state, program.functions[i], i)
        }
        i = i + 1
    }
    i = 0
    while i < len(program.functions) {
        if program.functions[i].exported {
            emit_export_wrapper(state, program.functions[i])
        }
        i = i + 1
    }
    emit_main_wrapper(state, program)
    let body = concat_parts(state.lines, 0, len(state.lines))
    let globals = concat_parts(state.globals, 0, len(state.globals))
    return body + globals + "!0 = !{i64 0, i64 -9223372036854775808}\n"
}
