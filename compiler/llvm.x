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
    recnames: [str]
)

fn new_state() EmitState {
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
        recnames: []
    )
}

fn emit_line(state: EmitState, text: str) void {
    push(state.lines, text + "\n")
}

fn emit_global(state: EmitState, text: str) void {
    push(state.globals, text + "\n")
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

fn record_names_global(state: EmitState, type_name: str, fields: [CoreFieldValue]) str {
    var i = 0
    while i < len(state.rectexts) {
        if state.rectexts[i] == type_name {
            return state.recnames[i]
        }
        i = i + 1
    }
    let name = "@.rn" + int_to_str(state.next_global[0])
    state.next_global[0] = state.next_global[0] + 1
    var line = name + " = private unnamed_addr constant [" + int_to_str(len(fields)) + " x ptr] ["
    i = 0
    while i < len(fields) {
        if i > 0 {
            line = line + ", "
        }
        line = line + "ptr " + intern_c(state, fields[i].name)
        i = i + 1
    }
    line = line + "]"
    emit_global(state, line)
    push(state.rectexts, type_name)
    push(state.recnames, name)
    return name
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

fn emit_array_new(state: EmitState, func: CoreFunction, instr: CoreInstr, items: [i64]) void {
    let count = len(items)
    let args: [str] = []
    push(args, "i64 " + int_to_str(count))
    if count == 0 {
        push(args, "ptr null")
    } else {
        let buffer = next_temp(state)
        emit_line(state, "  " + buffer + " = alloca [" + int_to_str(count) + " x ptr]")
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
    emit_runtime_call(state, value, "ptr", "x_array_new", args)
    emit_store_raw(state, slot_type(func, instr.dest), instr.dest, value)
}

fn emit_array_index(state: EmitState, func: CoreFunction, instr: CoreInstr, base: i64, index: i64) void {
    let array = emit_load(state, slot_type(func, base), base)
    let offset = emit_load(state, CoreType.IntType, index)
    let args: [str] = []
    push(args, "ptr " + array)
    push(args, "i64 " + offset)
    append_origin(state, args, instr.origin)
    let boxed = next_temp(state)
    emit_runtime_call(state, boxed, "ptr", "x_array_index", args)
    emit_store_boxed(state, instr.dest, slot_type(func, instr.dest), boxed)
}

fn emit_check_index(state: EmitState, func: CoreFunction, instr: CoreInstr, base: i64, index: i64) void {
    let array = emit_load(state, slot_type(func, base), base)
    let offset = emit_load(state, CoreType.IntType, index)
    let args: [str] = []
    push(args, "ptr " + array)
    push(args, "i64 " + offset)
    append_origin(state, args, instr.origin)
    emit_runtime_call(state, "", "void", "x_check_index", args)
    emit_store_void(state, instr.dest)
}

fn emit_array_set(state: EmitState, func: CoreFunction, instr: CoreInstr, base: i64, index: i64, value: i64) void {
    let array = emit_load(state, slot_type(func, base), base)
    let offset = emit_load(state, CoreType.IntType, index)
    let boxed = emit_box_slot(state, func, value)
    let args: [str] = []
    push(args, "ptr " + array)
    push(args, "i64 " + offset)
    push(args, "ptr " + boxed)
    append_origin(state, args, instr.origin)
    emit_runtime_call(state, "", "void", "x_array_set", args)
    emit_store_void(state, instr.dest)
}

fn emit_array_push(state: EmitState, func: CoreFunction, instr: CoreInstr, base: i64, value: i64) void {
    let array = emit_load(state, slot_type(func, base), base)
    let boxed = emit_box_slot(state, func, value)
    let args: [str] = []
    push(args, "ptr " + array)
    push(args, "ptr " + boxed)
    emit_runtime_call(state, "", "void", "x_array_push", args)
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
    let args: [str] = []
    push(args, "ptr " + value)
    let length = next_temp(state)
    emit_runtime_call(state, length, "i64", len_helper_name(ty), args)
    emit_store_raw(state, CoreType.IntType, instr.dest, length)
}

fn emit_record_new(state: EmitState, func: CoreFunction, instr: CoreInstr,
                   type_name: str, fields: [CoreFieldValue]) void {
    let count = len(fields)
    var names_arg = "ptr null"
    var values_arg = "ptr null"
    if count > 0 {
        names_arg = "ptr " + record_names_global(state, type_name, fields)
        let buffer = next_temp(state)
        emit_line(state, "  " + buffer + " = alloca [" + int_to_str(count) + " x ptr]")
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
        let buffer = next_temp(state)
        emit_line(state, "  " + buffer + " = alloca [" + int_to_str(count) + " x ptr]")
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
    let mangled = mangle_function(name)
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
        CoreOp.ArrayNew(element_type, items) => emit_array_new(state, func, instr, items),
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
        CoreOp.Require(condition, name) => emit_require(state, instr, condition, name)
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

fn emit_function(state: EmitState, func: CoreFunction) void {
    var signature = "define " + type_return(func.return_type) + " @" + mangle_function(func.name) + "("
    var i = 0
    while i < len(func.params) {
        if i > 0 {
            signature = signature + ", "
        }
        signature = signature + type_repr(func.params[i].ty) + " %p" + int_to_str(i)
        i = i + 1
    }
    signature = signature + ") {"
    emit_line(state, signature)
    emit_line(state, "entry:")
    i = 0
    while i < len(func.slots) {
        emit_line(state, "  %s" + int_to_str(i) + " = alloca " + type_repr(func.slots[i]))
        i = i + 1
    }
    i = 0
    while i < len(func.params) {
        emit_store_raw(state, func.params[i].ty, i, "%p" + int_to_str(i))
        i = i + 1
    }
    emit_line(state, "  br label %bb0")
    i = 0
    while i < len(func.blocks) {
        emit_block(state, func, func.blocks[i])
        i = i + 1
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
    emit_line(state, "declare ptr @x_array_index(ptr, i64, i64, i64, ptr)")
    emit_line(state, "declare void @x_check_index(ptr, i64, i64, i64, ptr)")
    emit_line(state, "declare void @x_array_set(ptr, i64, ptr, i64, i64, ptr)")
    emit_line(state, "declare void @x_array_push(ptr, ptr)")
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
    emit_line(state, "")
}

pub fn emit_llvm(program: CoreProgram) str {
    let state = new_state()
    emit_declarations(state)
    var i = 0
    while i < len(program.functions) {
        emit_function(state, program.functions[i])
        i = i + 1
    }
    emit_main_wrapper(state, program)
    let body = concat_parts(state.lines, 0, len(state.lines))
    let globals = concat_parts(state.globals, 0, len(state.globals))
    return body + globals
}
