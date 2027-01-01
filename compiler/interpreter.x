import core

pub record RunFault(code: str, message: str, line: i64, column: i64, source: str)

pub enum RunOutcome {
    Exited(i64),
    Faulted(RunFault)
}

record RunField(name: str, value: Value)

enum Value {
    VoidValue,
    IntValue(i64),
    BoolValue(bool),
    StrValue(str),
    RecordValue(str, [RunField]),
    EnumValue(str, str, [Value]),
    ArrayValue([Value])
}

record RunStep(next: i64, done: bool, result: Value)

record RunState(
    program: CoreProgram,
    args: [str],
    depth: [i64],
    fault_code: [str],
    fault_message: [str],
    fault_origin: [CoreOrigin],
    main_origin: CoreOrigin
)

fn zero_origin() CoreOrigin {
    return CoreOrigin(start: 0, end: 0, line: 1, column: 1, source: "")
}

fn has_fault(state: RunState) bool {
    return state.fault_code[0] != ""
}

fn set_fault(state: RunState, origin: CoreOrigin, code: str, message: str) void {
    if state.fault_code[0] == "" {
        state.fault_code[0] = code
        state.fault_message[0] = message
        state.fault_origin[0] = origin
    }
}

fn max_i64() i64 {
    return 9223372036854775807
}

fn min_i64() i64 {
    return 0 - 9223372036854775807 - 1
}

fn power_of_two(value: i64) i64 {
    if value <= 0 {
        return -1
    }
    var number = value
    var power = 0
    while number > 1 {
        if number % 2 != 0 {
            return -1
        }
        number = number / 2
        power = power + 1
    }
    return power
}

fn magnitude(value: i64) i64 {
    if value < 0 {
        return 0 - value
    }
    return value
}

fn checked_neg(state: RunState, origin: CoreOrigin, value: i64) Value {
    if value == min_i64() {
        set_fault(state, origin, "X-ARITH-OVERFLOW", "i64 arithmetic overflow")
        return Value.VoidValue
    }
    return Value.IntValue(0 - value)
}

fn checked_add(state: RunState, origin: CoreOrigin, left: i64, right: i64) Value {
    let high = max_i64()
    let low = min_i64()
    if left > 0 and right > 0 and left > high - right {
        set_fault(state, origin, "X-ARITH-OVERFLOW", "i64 arithmetic overflow")
        return Value.VoidValue
    }
    if left < 0 and right < 0 and left < low - right {
        set_fault(state, origin, "X-ARITH-OVERFLOW", "i64 arithmetic overflow")
        return Value.VoidValue
    }
    return Value.IntValue(left + right)
}

fn checked_sub(state: RunState, origin: CoreOrigin, left: i64, right: i64) Value {
    let high = max_i64()
    let low = min_i64()
    if left >= 0 and right < 0 and left > high + right {
        set_fault(state, origin, "X-ARITH-OVERFLOW", "i64 arithmetic overflow")
        return Value.VoidValue
    }
    if left < 0 and right > 0 and left < low + right {
        set_fault(state, origin, "X-ARITH-OVERFLOW", "i64 arithmetic overflow")
        return Value.VoidValue
    }
    return Value.IntValue(left - right)
}

fn checked_mul(state: RunState, origin: CoreOrigin, left: i64, right: i64) Value {
    if left == 0 or right == 0 {
        return Value.IntValue(0)
    }
    let high = max_i64()
    let low = min_i64()
    if left == low {
        if right == 1 {
            return Value.IntValue(low)
        }
        set_fault(state, origin, "X-ARITH-OVERFLOW", "i64 arithmetic overflow")
        return Value.VoidValue
    }
    if right == low {
        if left == 1 {
            return Value.IntValue(low)
        }
        set_fault(state, origin, "X-ARITH-OVERFLOW", "i64 arithmetic overflow")
        return Value.VoidValue
    }
    let negative = (left < 0 and right > 0) or (left > 0 and right < 0)
    let magnitude_left = magnitude(left)
    let magnitude_right = magnitude(right)
    if negative {
        let power = power_of_two(magnitude_left)
        if power > 0 {
            var needed = 1
            var step = 0
            while step < 63 - power {
                needed = needed * 2
                step = step + 1
            }
            if magnitude_right == needed {
                return Value.IntValue(low)
            }
        }
        if magnitude_left > high / magnitude_right {
            set_fault(state, origin, "X-ARITH-OVERFLOW", "i64 arithmetic overflow")
            return Value.VoidValue
        }
        return Value.IntValue(0 - magnitude_left * magnitude_right)
    }
    if magnitude_left > high / magnitude_right {
        set_fault(state, origin, "X-ARITH-OVERFLOW", "i64 arithmetic overflow")
        return Value.VoidValue
    }
    return Value.IntValue(magnitude_left * magnitude_right)
}

fn checked_div(state: RunState, origin: CoreOrigin, left: i64, right: i64) Value {
    if right == 0 {
        set_fault(state, origin, "X-ARITH-DIV-ZERO", "division by zero")
        return Value.VoidValue
    }
    if left == min_i64() and right == -1 {
        set_fault(state, origin, "X-ARITH-OVERFLOW", "i64 arithmetic overflow")
        return Value.VoidValue
    }
    return Value.IntValue(left / right)
}

fn checked_mod(state: RunState, origin: CoreOrigin, left: i64, right: i64) Value {
    if right == 0 {
        set_fault(state, origin, "X-ARITH-DIV-ZERO", "division by zero")
        return Value.VoidValue
    }
    return Value.IntValue(left % right)
}

fn int_of(value: Value) i64 {
    return match value {
        Value.IntValue(number) => number,
        _ => 0
    }
}

fn bool_of(value: Value) bool {
    return match value {
        Value.BoolValue(flag) => flag,
        _ => false
    }
}

fn str_of(value: Value) str {
    return match value {
        Value.StrValue(text) => text,
        _ => ""
    }
}

fn empty_values() [Value] {
    return []
}

fn array_of(value: Value) [Value] {
    return match value {
        Value.ArrayValue(items) => items,
        _ => empty_values()
    }
}

fn foreign_call_value(name: str, arguments: [Value]) Value {
    let numbers: [i64] = []
    var i = 0
    while i < len(arguments) {
        push(numbers, int_of(arguments[i]))
        i = i + 1
    }
    return Value.IntValue(foreign_i64(name, numbers))
}

fn bool_text(flag: bool) str {
    if flag {
        return "true"
    }
    return "false"
}

fn format_array(items: [Value]) str {
    var out = "["
    var i = 0
    while i < len(items) {
        if i > 0 {
            out = out + ", "
        }
        out = out + format_value(items[i])
        i = i + 1
    }
    return out + "]"
}

fn format_record(name: str, fields: [RunField]) str {
    var out = ""
    var i = 0
    while i < len(fields) {
        if i > 0 {
            out = out + ", "
        }
        out = out + fields[i].name + ": " + format_value(fields[i].value)
        i = i + 1
    }
    return name + " { " + out + " }"
}

fn format_enum(enum_name: str, variant_name: str, payload: [Value]) str {
    if len(payload) == 0 {
        return enum_name + "." + variant_name
    }
    var out = enum_name + "." + variant_name + "("
    var i = 0
    while i < len(payload) {
        if i > 0 {
            out = out + ", "
        }
        out = out + format_value(payload[i])
        i = i + 1
    }
    return out + ")"
}

fn format_value(value: Value) str {
    return match value {
        Value.VoidValue => "void",
        Value.IntValue(number) => int_to_str(number),
        Value.BoolValue(flag) => bool_text(flag),
        Value.StrValue(text) => text,
        Value.RecordValue(name, fields) => format_record(name, fields),
        Value.EnumValue(enum_name, variant_name, payload) => format_enum(enum_name, variant_name, payload),
        Value.ArrayValue(items) => format_array(items)
    }
}

fn make_array(frame: [Value], slots: [i64]) Value {
    let values: [Value] = []
    var i = 0
    while i < len(slots) {
        push(values, frame[slots[i]])
        i = i + 1
    }
    return Value.ArrayValue(values)
}

fn array_index_value(state: RunState, origin: CoreOrigin, frame: [Value],
                     base_slot: i64, index_slot: i64) Value {
    let items = array_of(frame[base_slot])
    let index = int_of(frame[index_slot])
    if index < 0 or index >= len(items) {
        set_fault(state, origin, "X-INDEX-BOUNDS", "array index is out of range")
        return Value.VoidValue
    }
    return items[index]
}

fn check_index_value(state: RunState, origin: CoreOrigin, frame: [Value],
                     base_slot: i64, index_slot: i64) Value {
    let items = array_of(frame[base_slot])
    let index = int_of(frame[index_slot])
    if index < 0 or index >= len(items) {
        set_fault(state, origin, "X-INDEX-BOUNDS", "array index is out of range")
        return Value.VoidValue
    }
    return Value.VoidValue
}

fn array_set_value(state: RunState, origin: CoreOrigin, frame: [Value],
                   base_slot: i64, index_slot: i64, value_slot: i64) Value {
    let items = array_of(frame[base_slot])
    let index = int_of(frame[index_slot])
    if index < 0 or index >= len(items) {
        set_fault(state, origin, "X-INDEX-BOUNDS", "array index is out of range")
        return Value.VoidValue
    }
    items[index] = frame[value_slot]
    return Value.VoidValue
}

fn array_push_value(frame: [Value], array_slot: i64, value_slot: i64) Value {
    let items = array_of(frame[array_slot])
    push(items, frame[value_slot])
    return Value.VoidValue
}

fn len_value(frame: [Value], slot: i64) Value {
    return match frame[slot] {
        Value.StrValue(text) => Value.IntValue(len(text)),
        Value.ArrayValue(items) => Value.IntValue(len(items)),
        _ => Value.IntValue(0)
    }
}

fn record_new_value(frame: [Value], name: str, fields: [CoreFieldValue]) Value {
    let values: [RunField] = []
    var i = 0
    while i < len(fields) {
        push(values, RunField(name: fields[i].name, value: frame[fields[i].value]))
        i = i + 1
    }
    return Value.RecordValue(name, values)
}

fn field_lookup(fields: [RunField], name: str) Value {
    var i = 0
    while i < len(fields) {
        if fields[i].name == name {
            return fields[i].value
        }
        i = i + 1
    }
    return Value.VoidValue
}

fn field_get_value(frame: [Value], base_slot: i64, name: str) Value {
    return match frame[base_slot] {
        Value.RecordValue(type_name, fields) => field_lookup(fields, name),
        _ => Value.VoidValue
    }
}

fn enum_new_value(frame: [Value], enum_name: str, variant_name: str, slots: [i64]) Value {
    let payload: [Value] = []
    var i = 0
    while i < len(slots) {
        push(payload, frame[slots[i]])
        i = i + 1
    }
    return Value.EnumValue(enum_name, variant_name, payload)
}

fn is_variant_value(frame: [Value], slot: i64, variant_name: str) Value {
    return match frame[slot] {
        Value.EnumValue(enum_name, variant, payload) => Value.BoolValue(variant == variant_name),
        _ => Value.BoolValue(false)
    }
}

fn get_payload_value(frame: [Value], slot: i64, variant_name: str, index: i64) Value {
    return match frame[slot] {
        Value.EnumValue(enum_name, variant, payload) => payload_or_void(payload, index),
        _ => Value.VoidValue
    }
}

fn payload_or_void(payload: [Value], index: i64) Value {
    if index >= 0 and index < len(payload) {
        return payload[index]
    }
    return Value.VoidValue
}

fn find_function_index(program: CoreProgram, name: str) i64 {
    var i = 0
    while i < len(program.functions) {
        if program.functions[i].name == name {
            return i
        }
        i = i + 1
    }
    return -1
}

fn call_user_value(state: RunState, frame: [Value], name: str, slots: [i64],
                   origin: CoreOrigin) Value {
    let index = find_function_index(state.program, name)
    if index < 0 {
        set_fault(state, origin, "X-RUNTIME-FUNCTION", "unknown function " + name)
        return Value.VoidValue
    }
    let arguments: [Value] = []
    var i = 0
    while i < len(slots) {
        push(arguments, frame[slots[i]])
        i = i + 1
    }
    let callee = state.program.functions[index]
    if callee.external {
        return foreign_call_value(callee.name, arguments)
    }
    return call_function(state, callee, arguments)
}

fn char_at_value(state: RunState, origin: CoreOrigin, frame: [Value],
                 text_slot: i64, index_slot: i64) Value {
    let text = str_of(frame[text_slot])
    let index = int_of(frame[index_slot])
    if index < 0 or index >= len(text) {
        set_fault(state, origin, "X-VALUE-RANGE", "char_at index is out of range")
        return Value.VoidValue
    }
    return Value.StrValue(char_at(text, index))
}

fn substring_value(state: RunState, origin: CoreOrigin, frame: [Value],
                   text_slot: i64, start_slot: i64, end_slot: i64) Value {
    let text = str_of(frame[text_slot])
    let start = int_of(frame[start_slot])
    let end = int_of(frame[end_slot])
    if start < 0 or start > end or end > len(text) {
        set_fault(state, origin, "X-VALUE-RANGE", "substring bounds are out of range")
        return Value.VoidValue
    }
    return Value.StrValue(substring(text, start, end))
}

fn ord_value(state: RunState, origin: CoreOrigin, frame: [Value], text_slot: i64) Value {
    let text = str_of(frame[text_slot])
    if len(text) != 1 {
        set_fault(state, origin, "X-VALUE-RANGE", "ord needs exactly one character")
        return Value.VoidValue
    }
    return Value.IntValue(ord(text))
}

fn chr_value(state: RunState, origin: CoreOrigin, frame: [Value], index_slot: i64) Value {
    let index = int_of(frame[index_slot])
    if index < 0 or index > 1114111 or (index >= 55296 and index <= 57343) {
        set_fault(state, origin, "X-VALUE-RANGE", "chr argument is not a Unicode scalar")
        return Value.VoidValue
    }
    return Value.StrValue(chr(index))
}

fn read_file_value(state: RunState, origin: CoreOrigin, frame: [Value], path_slot: i64) Value {
    let path = str_of(frame[path_slot])
    if not file_exists(path) {
        set_fault(state, origin, "X-IO-READ", "cannot read " + path + ": file not found")
        return Value.VoidValue
    }
    return Value.StrValue(read_file(path))
}

fn arg_value(state: RunState, origin: CoreOrigin, frame: [Value], index_slot: i64) Value {
    let index = int_of(frame[index_slot])
    if index < 0 or index >= len(state.args) {
        set_fault(state, origin, "X-VALUE-RANGE", "argument index is out of range")
        return Value.VoidValue
    }
    return Value.StrValue(state.args[index])
}

fn require_value(state: RunState, origin: CoreOrigin, frame: [Value],
                 condition_slot: i64, function_name: str) Value {
    if bool_of(frame[condition_slot]) {
        return Value.VoidValue
    }
    set_fault(state, origin, "X-CONTRACT-REQUIRES", "precondition failed in " + function_name)
    return Value.VoidValue
}

fn eval_op(state: RunState, frame: [Value], instr: CoreInstr) Value {
    let origin = instr.origin
    return match instr.op {
        CoreOp.ConstInt(number) => Value.IntValue(number),
        CoreOp.ConstBool(flag) => Value.BoolValue(flag),
        CoreOp.ConstStr(text) => Value.StrValue(text),
        CoreOp.Copy(slot) => frame[slot],
        CoreOp.NegInt(slot) => checked_neg(state, origin, int_of(frame[slot])),
        CoreOp.NotBool(slot) => Value.BoolValue(not bool_of(frame[slot])),
        CoreOp.AddInt(left, right) => checked_add(state, origin, int_of(frame[left]), int_of(frame[right])),
        CoreOp.SubInt(left, right) => checked_sub(state, origin, int_of(frame[left]), int_of(frame[right])),
        CoreOp.MulInt(left, right) => checked_mul(state, origin, int_of(frame[left]), int_of(frame[right])),
        CoreOp.DivInt(left, right) => checked_div(state, origin, int_of(frame[left]), int_of(frame[right])),
        CoreOp.ModInt(left, right) => checked_mod(state, origin, int_of(frame[left]), int_of(frame[right])),
        CoreOp.AddStr(left, right) => Value.StrValue(str_of(frame[left]) + str_of(frame[right])),
        CoreOp.LtInt(left, right) => Value.BoolValue(int_of(frame[left]) < int_of(frame[right])),
        CoreOp.LeInt(left, right) => Value.BoolValue(int_of(frame[left]) <= int_of(frame[right])),
        CoreOp.GtInt(left, right) => Value.BoolValue(int_of(frame[left]) > int_of(frame[right])),
        CoreOp.GeInt(left, right) => Value.BoolValue(int_of(frame[left]) >= int_of(frame[right])),
        CoreOp.Eq(left, right) => Value.BoolValue(frame[left] == frame[right]),
        CoreOp.Ne(left, right) => Value.BoolValue(frame[left] != frame[right]),
        CoreOp.ArrayNew(element, slots) => make_array(frame, slots),
        CoreOp.ArrayIndex(base, index) => array_index_value(state, origin, frame, base, index),
        CoreOp.CheckIndex(base, index) => check_index_value(state, origin, frame, base, index),
        CoreOp.ArraySet(base, index, value) => array_set_value(state, origin, frame, base, index, value),
        CoreOp.ArrayPush(array, value) => array_push_value(frame, array, value),
        CoreOp.Len(slot) => len_value(frame, slot),
        CoreOp.RecordNew(name, fields) => record_new_value(frame, name, fields),
        CoreOp.FieldGet(base, name) => field_get_value(frame, base, name),
        CoreOp.EnumNew(name, variant, slots) => enum_new_value(frame, name, variant, slots),
        CoreOp.IsVariant(slot, name) => is_variant_value(frame, slot, name),
        CoreOp.GetPayload(slot, name, index) => get_payload_value(frame, slot, name, index),
        CoreOp.CallUser(name, slots) => call_user_value(state, frame, name, slots, origin),
        CoreOp.Print(slot) => print_value(frame, slot),
        CoreOp.CharAt(text, index) => char_at_value(state, origin, frame, text, index),
        CoreOp.Substring(text, start, end) => substring_value(state, origin, frame, text, start, end),
        CoreOp.Ord(text) => ord_value(state, origin, frame, text),
        CoreOp.Chr(index) => chr_value(state, origin, frame, index),
        CoreOp.Utf8Len(text) => Value.IntValue(utf8_len(str_of(frame[text]))),
        CoreOp.IntToStr(value) => Value.StrValue(int_to_str(int_of(frame[value]))),
        CoreOp.FileExists(path) => Value.BoolValue(file_exists(str_of(frame[path]))),
        CoreOp.ReadFile(path) => read_file_value(state, origin, frame, path),
        CoreOp.WriteFile(path, text) => write_file_value(frame, path, text),
        CoreOp.Argc => Value.IntValue(len(state.args)),
        CoreOp.Arg(index) => arg_value(state, origin, frame, index),
        CoreOp.Require(condition, name) => require_value(state, origin, frame, condition, name),
        CoreOp.ForeignI64(name, args) =>
            foreign_call_value(str_of(frame[name]), array_of(frame[args]))
    }
}

fn print_value(frame: [Value], slot: i64) Value {
    print(format_value(frame[slot]))
    return Value.VoidValue
}

fn write_file_value(frame: [Value], path_slot: i64, text_slot: i64) Value {
    write_file(str_of(frame[path_slot]), str_of(frame[text_slot]))
    return Value.VoidValue
}

fn step_jump(label: i64) RunStep {
    return RunStep(next: label, done: false, result: Value.VoidValue)
}

fn step_branch(frame: [Value], slot: i64, yes: i64, no: i64) RunStep {
    if bool_of(frame[slot]) {
        return RunStep(next: yes, done: false, result: Value.VoidValue)
    }
    return RunStep(next: no, done: false, result: Value.VoidValue)
}

fn step_return_value(frame: [Value], slot: i64) RunStep {
    return RunStep(next: 0, done: true, result: frame[slot])
}

fn step_return_void() RunStep {
    return RunStep(next: 0, done: true, result: Value.VoidValue)
}

fn step_fault(state: RunState, origin: CoreOrigin, code: str, message: str) RunStep {
    set_fault(state, origin, code, message)
    return RunStep(next: 0, done: true, result: Value.VoidValue)
}

fn step_open(state: RunState, origin: CoreOrigin) RunStep {
    set_fault(state, origin, "X-RUNTIME-INTERNAL", "block has no terminator")
    return RunStep(next: 0, done: true, result: Value.VoidValue)
}

fn call_function(state: RunState, func: CoreFunction, arguments: [Value]) Value {
    if has_fault(state) {
        return Value.VoidValue
    }
    if len(arguments) != len(func.params) {
        set_fault(state, func.origin, "X-RUNTIME-ARGS",
                  func.name + " expected " + int_to_str(len(func.params)) + " arguments")
        return Value.VoidValue
    }
    if func.external {
        return foreign_call_value(func.name, arguments)
    }
    state.depth[0] = state.depth[0] + 1
    if state.depth[0] > 64 {
        state.depth[0] = state.depth[0] - 1
        set_fault(state, state.main_origin, "X-RUNTIME-DEPTH", "call stack exhausted")
        return Value.VoidValue
    }
    let frame: [Value] = []
    var i = 0
    while i < len(func.slots) {
        push(frame, Value.VoidValue)
        i = i + 1
    }
    i = 0
    while i < len(arguments) {
        frame[i] = arguments[i]
        i = i + 1
    }
    var block_index = 0
    var running = true
    var result = Value.VoidValue
    while running {
        let block = func.blocks[block_index]
        var instruction_index = 0
        while instruction_index < len(block.instructions) and not has_fault(state) {
            let instr = block.instructions[instruction_index]
            let outcome = eval_op(state, frame, instr)
            if not has_fault(state) {
                frame[instr.dest] = outcome
            }
            instruction_index = instruction_index + 1
        }
        if has_fault(state) {
            running = false
        } else {
            let step = match block.terminator {
                CoreTerminator.Open => step_open(state, block.origin),
                CoreTerminator.Jump(label) => step_jump(label),
                CoreTerminator.Branch(slot, yes, no) => step_branch(frame, slot, yes, no),
                CoreTerminator.ReturnValue(slot) => step_return_value(frame, slot),
                CoreTerminator.ReturnVoid => step_return_void(),
                CoreTerminator.Fault(code, message, origin) => step_fault(state, origin, code, message)
            }
            block_index = step.next
            if step.done {
                running = false
                result = step.result
            }
        }
    }
    state.depth[0] = state.depth[0] - 1
    return result
}

fn int_outcome(result: Value) RunOutcome {
    return match result {
        Value.IntValue(number) => RunOutcome.Exited(number),
        _ => RunOutcome.Exited(0)
    }
}

fn outcome_from_value(result: Value, return_type: CoreType) RunOutcome {
    return match return_type {
        CoreType.VoidType => RunOutcome.Exited(0),
        CoreType.IntType => int_outcome(result),
        _ => RunOutcome.Exited(0)
    }
}

pub fn execute(program: CoreProgram, args: [str]) RunOutcome {
    let index = find_function_index(program, "main")
    if index < 0 {
        return RunOutcome.Faulted(RunFault(code: "X-RUNTIME-FUNCTION", message: "unknown function main",
                                           line: 1, column: 1, source: ""))
    }
    let main_fn = program.functions[index]
    let state = RunState(program: program, args: args, depth: [0], fault_code: [""],
                         fault_message: [""], fault_origin: [zero_origin()],
                         main_origin: main_fn.origin)
    let result = call_function(state, main_fn, [])
    if has_fault(state) {
        let origin = state.fault_origin[0]
        return RunOutcome.Faulted(RunFault(code: state.fault_code[0], message: state.fault_message[0],
                                           line: origin.line, column: origin.column, source: origin.source))
    }
    return outcome_from_value(result, main_fn.return_type)
}
