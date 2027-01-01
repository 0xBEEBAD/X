import core

pub record VerifyIssue(code: str, message: str, origin: CoreOrigin)

pub enum VerifyResult {
    Valid,
    Invalid(VerifyIssue)
}

record VerifyState(program: CoreProgram, error_code: [str], error_message: [str], error_origin: [CoreOrigin])

fn zero_origin() CoreOrigin {
    return CoreOrigin(start: 0, end: 0, line: 1, column: 1, source: "")
}

fn fail(state: VerifyState, code: str, message: str, origin: CoreOrigin) void {
    if state.error_code[0] == "" {
        state.error_code[0] = code
        state.error_message[0] = message
        state.error_origin[0] = origin
    }
}

fn has_error(state: VerifyState) bool {
    return state.error_code[0] != ""
}

fn noop() void {
}

fn count_noun(count: i64, singular: str, plural_form: str) str {
    if count == 1 {
        return int_to_str(count) + " " + singular
    }
    return int_to_str(count) + " " + plural_form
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

fn same_type(left: CoreType, right: CoreType) bool {
    return match left {
        CoreType.IntType => match right {
            CoreType.IntType => true,
            _ => false
        },
        CoreType.BoolType => match right {
            CoreType.BoolType => true,
            _ => false
        },
        CoreType.StrType => match right {
            CoreType.StrType => true,
            _ => false
        },
        CoreType.VoidType => match right {
            CoreType.VoidType => true,
            _ => false
        },
        CoreType.RecordType(left_name) => match right {
            CoreType.RecordType(right_name) => left_name == right_name,
            _ => false
        },
        CoreType.EnumType(left_name) => match right {
            CoreType.EnumType(right_name) => left_name == right_name,
            _ => false
        },
        CoreType.ArrayType(left_inner) => match right {
            CoreType.ArrayType(right_inner) => same_type(left_inner, right_inner),
            _ => false
        }
    }
}

fn is_array_type(ty: CoreType) bool {
    return match ty {
        CoreType.ArrayType(_) => true,
        _ => false
    }
}

fn is_valid_data_type(program: CoreProgram, ty: CoreType) bool {
    return match ty {
        CoreType.IntType => true,
        CoreType.BoolType => true,
        CoreType.StrType => true,
        CoreType.VoidType => false,
        CoreType.RecordType(name) => find_record(program, name) >= 0,
        CoreType.EnumType(name) => find_enum(program, name) >= 0,
        CoreType.ArrayType(inner) => is_valid_data_type(program, inner)
    }
}

fn is_valid_value_type(program: CoreProgram, ty: CoreType) bool {
    return match ty {
        CoreType.VoidType => true,
        _ => is_valid_data_type(program, ty)
    }
}

fn find_record(program: CoreProgram, name: str) i64 {
    var i = 0
    while i < len(program.records) {
        let decl = program.records[i]
        if decl.name == name {
            return i
        }
        i = i + 1
    }
    return -1
}

fn find_enum(program: CoreProgram, name: str) i64 {
    var i = 0
    while i < len(program.enums) {
        let decl = program.enums[i]
        if decl.name == name {
            return i
        }
        i = i + 1
    }
    return -1
}

fn find_function(program: CoreProgram, name: str) i64 {
    var i = 0
    while i < len(program.functions) {
        let func = program.functions[i]
        if func.name == name {
            return i
        }
        i = i + 1
    }
    return -1
}

fn find_field(decl: CoreRecordDecl, name: str) i64 {
    var i = 0
    while i < len(decl.fields) {
        let field = decl.fields[i]
        if field.name == name {
            return i
        }
        i = i + 1
    }
    return -1
}

fn find_variant(decl: CoreEnumDecl, name: str) i64 {
    var i = 0
    while i < len(decl.variants) {
        let variant = decl.variants[i]
        if variant.name == name {
            return i
        }
        i = i + 1
    }
    return -1
}

fn require_slot(state: VerifyState, func: CoreFunction, slot: i64, context: str, origin: CoreOrigin) CoreType {
    if slot < 0 or slot >= len(func.slots) {
        fail(state, "X-CORE-SLOT",
             context + ": slot " + int_to_str(slot) + " is out of range (function " + func.name
             + " has " + count_noun(len(func.slots), "slot", "slots") + ")", origin)
        return CoreType.VoidType
    }
    return func.slots[slot]
}

fn expect_slot(state: VerifyState, func: CoreFunction, slot: i64, expected: CoreType,
               context: str, origin: CoreOrigin) void {
    let actual = require_slot(state, func, slot, context, origin)
    if has_error(state) {
        return
    }
    if not same_type(actual, expected) {
        fail(state, "X-CORE-TYPE",
             context + ": expected " + type_text(expected) + ", found " + type_text(actual), origin)
    }
}

fn expect_slots(state: VerifyState, func: CoreFunction, instr: CoreInstr,
                slots: [i64], expected: [CoreType], label: str) void {
    var i = 0
    while i < len(slots) {
        expect_slot(state, func, slots[i], expected[i],
                    label + " operand " + int_to_str(i + 1), instr.origin)
        if has_error(state) {
            return
        }
        i = i + 1
    }
}

fn typed_op(state: VerifyState, func: CoreFunction, instr: CoreInstr,
            slots: [i64], expected: [CoreType], result: CoreType, label: str) CoreType {
    expect_slots(state, func, instr, slots, expected, label)
    if has_error(state) {
        return CoreType.VoidType
    }
    return result
}

fn check_dest(state: VerifyState, func: CoreFunction, instr: CoreInstr,
              result_type: CoreType, label: str) void {
    let dest = instr.dest
    if dest < 0 or dest >= len(func.slots) {
        fail(state, "X-CORE-SLOT",
             label + " destination slot " + int_to_str(dest) + " is out of range (function "
             + func.name + " has " + count_noun(len(func.slots), "slot", "slots") + ")", instr.origin)
        return
    }
    let actual = func.slots[dest]
    if not same_type(actual, result_type) {
        fail(state, "X-CORE-TYPE",
             label + " result in slot " + int_to_str(dest) + ": expected " + type_text(result_type)
             + ", found " + type_text(actual), instr.origin)
    }
}

fn op_name(op: CoreOp) str {
    return match op {
        CoreOp.ConstInt(_) => "const-int",
        CoreOp.ConstBool(_) => "const-bool",
        CoreOp.ConstStr(_) => "const-str",
        CoreOp.Copy(_) => "copy",
        CoreOp.NegInt(_) => "neg-int",
        CoreOp.NotBool(_) => "not-bool",
        CoreOp.AddInt(_, _) => "add-int",
        CoreOp.SubInt(_, _) => "sub-int",
        CoreOp.MulInt(_, _) => "mul-int",
        CoreOp.DivInt(_, _) => "div-int",
        CoreOp.ModInt(_, _) => "mod-int",
        CoreOp.AddStr(_, _) => "add-str",
        CoreOp.LtInt(_, _) => "lt-int",
        CoreOp.LeInt(_, _) => "le-int",
        CoreOp.GtInt(_, _) => "gt-int",
        CoreOp.GeInt(_, _) => "ge-int",
        CoreOp.Eq(_, _) => "eq",
        CoreOp.Ne(_, _) => "ne",
        CoreOp.ArrayNew(_, _) => "array-new",
        CoreOp.ArrayIndex(_, _) => "array-index",
        CoreOp.CheckIndex(_, _) => "check-index",
        CoreOp.ArraySet(_, _, _) => "array-set",
        CoreOp.ArrayPush(_, _) => "array-push",
        CoreOp.Len(_) => "len",
        CoreOp.RecordNew(_, _) => "record-new",
        CoreOp.FieldGet(_, _) => "field-get",
        CoreOp.EnumNew(_, _, _) => "enum-new",
        CoreOp.IsVariant(_, _) => "is-variant",
        CoreOp.GetPayload(_, _, _) => "get-payload",
        CoreOp.CallUser(_, _) => "call",
        CoreOp.Print(_) => "print",
        CoreOp.CharAt(_, _) => "char-at",
        CoreOp.Substring(_, _, _) => "substring",
        CoreOp.Ord(_) => "ord",
        CoreOp.Chr(_) => "chr",
        CoreOp.Utf8Len(_) => "utf8-len",
        CoreOp.IntToStr(_) => "int-to-str",
        CoreOp.FileExists(_) => "file-exists",
        CoreOp.ReadFile(_) => "read-file",
        CoreOp.WriteFile(_, _) => "write-file",
        CoreOp.Argc => "argc",
        CoreOp.Arg(_) => "arg",
        CoreOp.Require(_, _) => "require",
        CoreOp.ForeignI64(_, _) => "foreign-i64"
    }
}

fn op_result_type(state: VerifyState, func: CoreFunction, instr: CoreInstr, label: str) CoreType {
    return match instr.op {
        CoreOp.ConstInt(_) => CoreType.IntType,
        CoreOp.ConstBool(_) => CoreType.BoolType,
        CoreOp.ConstStr(_) => CoreType.StrType,
        CoreOp.Copy(slot) => copy_type(state, func, instr, slot, label),
        CoreOp.NegInt(slot) =>
            typed_op(state, func, instr, [slot], [CoreType.IntType], CoreType.IntType, label),
        CoreOp.NotBool(slot) =>
            typed_op(state, func, instr, [slot], [CoreType.BoolType], CoreType.BoolType, label),
        CoreOp.AddInt(left, right) =>
            typed_op(state, func, instr, [left, right],
                     [CoreType.IntType, CoreType.IntType], CoreType.IntType, label),
        CoreOp.SubInt(left, right) =>
            typed_op(state, func, instr, [left, right],
                     [CoreType.IntType, CoreType.IntType], CoreType.IntType, label),
        CoreOp.MulInt(left, right) =>
            typed_op(state, func, instr, [left, right],
                     [CoreType.IntType, CoreType.IntType], CoreType.IntType, label),
        CoreOp.DivInt(left, right) =>
            typed_op(state, func, instr, [left, right],
                     [CoreType.IntType, CoreType.IntType], CoreType.IntType, label),
        CoreOp.ModInt(left, right) =>
            typed_op(state, func, instr, [left, right],
                     [CoreType.IntType, CoreType.IntType], CoreType.IntType, label),
        CoreOp.AddStr(left, right) =>
            typed_op(state, func, instr, [left, right],
                     [CoreType.StrType, CoreType.StrType], CoreType.StrType, label),
        CoreOp.LtInt(left, right) =>
            typed_op(state, func, instr, [left, right],
                     [CoreType.IntType, CoreType.IntType], CoreType.BoolType, label),
        CoreOp.LeInt(left, right) =>
            typed_op(state, func, instr, [left, right],
                     [CoreType.IntType, CoreType.IntType], CoreType.BoolType, label),
        CoreOp.GtInt(left, right) =>
            typed_op(state, func, instr, [left, right],
                     [CoreType.IntType, CoreType.IntType], CoreType.BoolType, label),
        CoreOp.GeInt(left, right) =>
            typed_op(state, func, instr, [left, right],
                     [CoreType.IntType, CoreType.IntType], CoreType.BoolType, label),
        CoreOp.Eq(left, right) => equality_op(state, func, instr, left, right, label),
        CoreOp.Ne(left, right) => equality_op(state, func, instr, left, right, label),
        CoreOp.ArrayNew(element, items) =>
            array_new_type(state, func, instr, element, items, label),
        CoreOp.ArrayIndex(base, index) =>
            array_index_type(state, func, instr, base, index, label),
        CoreOp.CheckIndex(base, index) =>
            check_index_type(state, func, instr, base, index, label),
        CoreOp.ArraySet(base, index, value) =>
            array_set_type(state, func, instr, base, index, value, label),
        CoreOp.ArrayPush(array_slot, value_slot) =>
            array_push_type(state, func, instr, array_slot, value_slot, label),
        CoreOp.Len(value) => len_type(state, func, instr, value, label),
        CoreOp.RecordNew(name, fields) => record_new_type(state, func, instr, name, fields, label),
        CoreOp.FieldGet(base, field_name) => field_get_type(state, func, instr, base, field_name, label),
        CoreOp.EnumNew(enum_name, variant_name, args) =>
            enum_new_type(state, func, instr, enum_name, variant_name, args, label),
        CoreOp.IsVariant(value, variant_name) =>
            is_variant_type(state, func, instr, value, variant_name, label),
        CoreOp.GetPayload(value, variant_name, index) =>
            get_payload_type(state, func, instr, value, variant_name, index, label),
        CoreOp.CallUser(name, args) => call_user_type(state, func, instr, name, args, label),
        CoreOp.Print(value) => print_type(state, func, instr, value, label),
        CoreOp.CharAt(text, index) =>
            typed_op(state, func, instr, [text, index],
                     [CoreType.StrType, CoreType.IntType], CoreType.StrType, label),
        CoreOp.Substring(text, start, end) =>
            typed_op(state, func, instr, [text, start, end],
                     [CoreType.StrType, CoreType.IntType, CoreType.IntType], CoreType.StrType, label),
        CoreOp.Ord(text) =>
            typed_op(state, func, instr, [text], [CoreType.StrType], CoreType.IntType, label),
        CoreOp.Chr(index) =>
            typed_op(state, func, instr, [index], [CoreType.IntType], CoreType.StrType, label),
        CoreOp.Utf8Len(text) =>
            typed_op(state, func, instr, [text], [CoreType.StrType], CoreType.IntType, label),
        CoreOp.IntToStr(value) =>
            typed_op(state, func, instr, [value], [CoreType.IntType], CoreType.StrType, label),
        CoreOp.FileExists(path) =>
            typed_op(state, func, instr, [path], [CoreType.StrType], CoreType.BoolType, label),
        CoreOp.ReadFile(path) =>
            typed_op(state, func, instr, [path], [CoreType.StrType], CoreType.StrType, label),
        CoreOp.WriteFile(path, text) =>
            typed_op(state, func, instr, [path, text],
                     [CoreType.StrType, CoreType.StrType], CoreType.VoidType, label),
        CoreOp.Argc => CoreType.IntType,
        CoreOp.Arg(index) =>
            typed_op(state, func, instr, [index], [CoreType.IntType], CoreType.StrType, label),
        CoreOp.Require(condition, _) =>
            typed_op(state, func, instr, [condition], [CoreType.BoolType], CoreType.VoidType, label),
        CoreOp.ForeignI64(name_slot, args_slot) =>
            typed_op(state, func, instr, [name_slot, args_slot],
                     [CoreType.StrType, CoreType.ArrayType(CoreType.IntType)], CoreType.IntType, label)
    }
}

fn copy_type(state: VerifyState, func: CoreFunction, instr: CoreInstr, slot: i64, label: str) CoreType {
    return require_slot(state, func, slot, label + " operand", instr.origin)
}

fn equality_op(state: VerifyState, func: CoreFunction, instr: CoreInstr,
               left: i64, right: i64, label: str) CoreType {
    let left_ty = require_slot(state, func, left, label + " left operand", instr.origin)
    if has_error(state) {
        return CoreType.VoidType
    }
    if same_type(left_ty, CoreType.VoidType) {
        fail(state, "X-CORE-TYPE",
             label + " left operand: expected a non-void value, found void", instr.origin)
        return CoreType.VoidType
    }
    let right_ty = require_slot(state, func, right, label + " right operand", instr.origin)
    if has_error(state) {
        return CoreType.VoidType
    }
    if not same_type(right_ty, left_ty) {
        fail(state, "X-CORE-TYPE",
             label + " right operand: expected " + type_text(left_ty) + ", found " + type_text(right_ty),
             instr.origin)
        return CoreType.VoidType
    }
    return CoreType.BoolType
}

fn invalid_array_base(state: VerifyState, base_ty: CoreType, context: str, origin: CoreOrigin) CoreType {
    fail(state, "X-CORE-TYPE", context + ": expected an array, found " + type_text(base_ty), origin)
    return CoreType.VoidType
}

fn array_element_type(state: VerifyState, base_ty: CoreType, context: str, origin: CoreOrigin) CoreType {
    return match base_ty {
        CoreType.ArrayType(inner) => inner,
        _ => invalid_array_base(state, base_ty, context, origin)
    }
}

fn array_new_type(state: VerifyState, func: CoreFunction, instr: CoreInstr,
                  element: CoreType, items: [i64], label: str) CoreType {
    if not is_valid_data_type(state.program, element) {
        fail(state, "X-CORE-UNKNOWN-TYPE",
             label + " element type " + type_text(element) + " is invalid", instr.origin)
        return CoreType.VoidType
    }
    var i = 0
    while i < len(items) {
        expect_slot(state, func, items[i], element, label + " item " + int_to_str(i + 1), instr.origin)
        if has_error(state) {
            return CoreType.VoidType
        }
        i = i + 1
    }
    return CoreType.ArrayType(element)
}

fn array_index_type(state: VerifyState, func: CoreFunction, instr: CoreInstr,
                    base: i64, index: i64, label: str) CoreType {
    let base_ty = require_slot(state, func, base, label + " base", instr.origin)
    if has_error(state) {
        return CoreType.VoidType
    }
    let inner = array_element_type(state, base_ty, label + " base", instr.origin)
    if has_error(state) {
        return CoreType.VoidType
    }
    expect_slot(state, func, index, CoreType.IntType, label + " index", instr.origin)
    if has_error(state) {
        return CoreType.VoidType
    }
    return inner
}

fn check_index_type(state: VerifyState, func: CoreFunction, instr: CoreInstr,
                    base: i64, index: i64, label: str) CoreType {
    let base_ty = require_slot(state, func, base, label + " base", instr.origin)
    if has_error(state) {
        return CoreType.VoidType
    }
    if not is_array_type(base_ty) {
        fail(state, "X-CORE-TYPE",
             label + " base: expected an array, found " + type_text(base_ty), instr.origin)
        return CoreType.VoidType
    }
    expect_slot(state, func, index, CoreType.IntType, label + " index", instr.origin)
    if has_error(state) {
        return CoreType.VoidType
    }
    return CoreType.VoidType
}

fn array_set_type(state: VerifyState, func: CoreFunction, instr: CoreInstr,
                  base: i64, index: i64, value: i64, label: str) CoreType {
    let base_ty = require_slot(state, func, base, label + " base", instr.origin)
    if has_error(state) {
        return CoreType.VoidType
    }
    let inner = array_element_type(state, base_ty, label + " base", instr.origin)
    if has_error(state) {
        return CoreType.VoidType
    }
    expect_slot(state, func, index, CoreType.IntType, label + " index", instr.origin)
    if has_error(state) {
        return CoreType.VoidType
    }
    expect_slot(state, func, value, inner, label + " value", instr.origin)
    if has_error(state) {
        return CoreType.VoidType
    }
    return CoreType.VoidType
}

fn array_push_type(state: VerifyState, func: CoreFunction, instr: CoreInstr,
                   array_slot: i64, value_slot: i64, label: str) CoreType {
    let base_ty = require_slot(state, func, array_slot, label + " array", instr.origin)
    if has_error(state) {
        return CoreType.VoidType
    }
    let inner = array_element_type(state, base_ty, label + " array", instr.origin)
    if has_error(state) {
        return CoreType.VoidType
    }
    expect_slot(state, func, value_slot, inner, label + " value", instr.origin)
    if has_error(state) {
        return CoreType.VoidType
    }
    return CoreType.VoidType
}

fn len_type(state: VerifyState, func: CoreFunction, instr: CoreInstr, value: i64, label: str) CoreType {
    let value_ty = require_slot(state, func, value, label + " operand", instr.origin)
    if has_error(state) {
        return CoreType.VoidType
    }
    if not same_type(value_ty, CoreType.StrType) and not is_array_type(value_ty) {
        fail(state, "X-CORE-TYPE",
             label + " operand: expected a str or an array, found " + type_text(value_ty), instr.origin)
        return CoreType.VoidType
    }
    return CoreType.IntType
}

fn print_type(state: VerifyState, func: CoreFunction, instr: CoreInstr, value: i64, label: str) CoreType {
    let value_ty = require_slot(state, func, value, label + " operand", instr.origin)
    if has_error(state) {
        return CoreType.VoidType
    }
    if same_type(value_ty, CoreType.VoidType) {
        fail(state, "X-CORE-TYPE",
             label + " operand: expected a non-void value, found void", instr.origin)
        return CoreType.VoidType
    }
    return CoreType.VoidType
}

fn invalid_record_base(state: VerifyState, value_ty: CoreType, context: str, origin: CoreOrigin) str {
    fail(state, "X-CORE-TYPE", context + ": expected a record, found " + type_text(value_ty), origin)
    return ""
}

fn record_name_of(state: VerifyState, value_ty: CoreType, context: str, origin: CoreOrigin) str {
    return match value_ty {
        CoreType.RecordType(name) => name,
        _ => invalid_record_base(state, value_ty, context, origin)
    }
}

fn record_new_type(state: VerifyState, func: CoreFunction, instr: CoreInstr,
                   name: str, fields: [CoreFieldValue], label: str) CoreType {
    let record_index = find_record(state.program, name)
    if record_index < 0 {
        fail(state, "X-CORE-UNKNOWN-RECORD", label + ": unknown record " + name, instr.origin)
        return CoreType.VoidType
    }
    let decl = state.program.records[record_index]
    if len(fields) != len(decl.fields) {
        fail(state, "X-CORE-FIELD",
             label + ": record " + name + " has " + count_noun(len(decl.fields), "field", "fields")
             + ", found " + int_to_str(len(fields)), instr.origin)
        return CoreType.VoidType
    }
    var i = 0
    while i < len(fields) {
        let item = fields[i]
        let expected_field = decl.fields[i]
        if item.name != expected_field.name {
            fail(state, "X-CORE-FIELD",
                 label + ": field " + int_to_str(i + 1) + " of record " + name
                 + " must be " + expected_field.name + ", found " + item.name, instr.origin)
            return CoreType.VoidType
        }
        expect_slot(state, func, item.value, expected_field.ty,
                    label + " field " + expected_field.name, instr.origin)
        if has_error(state) {
            return CoreType.VoidType
        }
        i = i + 1
    }
    return CoreType.RecordType(name)
}

fn field_get_type(state: VerifyState, func: CoreFunction, instr: CoreInstr,
                  base: i64, field_name: str, label: str) CoreType {
    let base_ty = require_slot(state, func, base, label + " base", instr.origin)
    if has_error(state) {
        return CoreType.VoidType
    }
    let record_name = record_name_of(state, base_ty, label + " base", instr.origin)
    if has_error(state) {
        return CoreType.VoidType
    }
    let record_index = find_record(state.program, record_name)
    if record_index < 0 {
        fail(state, "X-CORE-UNKNOWN-RECORD", label + ": unknown record " + record_name, instr.origin)
        return CoreType.VoidType
    }
    let decl = state.program.records[record_index]
    let field_index = find_field(decl, field_name)
    if field_index < 0 {
        fail(state, "X-CORE-UNKNOWN-FIELD",
             label + ": record " + record_name + " has no field " + field_name, instr.origin)
        return CoreType.VoidType
    }
    return decl.fields[field_index].ty
}

fn invalid_enum_base(state: VerifyState, value_ty: CoreType, context: str, origin: CoreOrigin) str {
    fail(state, "X-CORE-TYPE", context + ": expected an enum, found " + type_text(value_ty), origin)
    return ""
}

fn enum_name_of(state: VerifyState, value_ty: CoreType, context: str, origin: CoreOrigin) str {
    return match value_ty {
        CoreType.EnumType(name) => name,
        _ => invalid_enum_base(state, value_ty, context, origin)
    }
}

fn enum_new_type(state: VerifyState, func: CoreFunction, instr: CoreInstr,
                 enum_name: str, variant_name: str, args: [i64], label: str) CoreType {
    let enum_index = find_enum(state.program, enum_name)
    if enum_index < 0 {
        fail(state, "X-CORE-UNKNOWN-ENUM", label + ": unknown enum " + enum_name, instr.origin)
        return CoreType.VoidType
    }
    let decl = state.program.enums[enum_index]
    let variant_index = find_variant(decl, variant_name)
    if variant_index < 0 {
        fail(state, "X-CORE-UNKNOWN-VARIANT",
             label + ": enum " + enum_name + " has no variant " + variant_name, instr.origin)
        return CoreType.VoidType
    }
    let variant = decl.variants[variant_index]
    if len(args) != len(variant.payload) {
        fail(state, "X-CORE-TYPE",
             label + ": " + enum_name + "." + variant_name + " takes "
             + count_noun(len(variant.payload), "payload argument", "payload arguments")
             + ", found " + int_to_str(len(args)), instr.origin)
        return CoreType.VoidType
    }
    var i = 0
    while i < len(args) {
        expect_slot(state, func, args[i], variant.payload[i],
                    label + " argument " + int_to_str(i + 1) + " of " + enum_name + "." + variant_name,
                    instr.origin)
        if has_error(state) {
            return CoreType.VoidType
        }
        i = i + 1
    }
    return CoreType.EnumType(enum_name)
}

fn is_variant_type(state: VerifyState, func: CoreFunction, instr: CoreInstr,
                   value: i64, variant_name: str, label: str) CoreType {
    let value_ty = require_slot(state, func, value, label + " value", instr.origin)
    if has_error(state) {
        return CoreType.VoidType
    }
    let enum_name = enum_name_of(state, value_ty, label + " value", instr.origin)
    if has_error(state) {
        return CoreType.VoidType
    }
    let enum_index = find_enum(state.program, enum_name)
    if enum_index < 0 {
        fail(state, "X-CORE-UNKNOWN-ENUM", label + ": unknown enum " + enum_name, instr.origin)
        return CoreType.VoidType
    }
    let decl = state.program.enums[enum_index]
    if find_variant(decl, variant_name) < 0 {
        fail(state, "X-CORE-UNKNOWN-VARIANT",
             label + ": enum " + enum_name + " has no variant " + variant_name, instr.origin)
        return CoreType.VoidType
    }
    return CoreType.BoolType
}

fn get_payload_type(state: VerifyState, func: CoreFunction, instr: CoreInstr,
                    value: i64, variant_name: str, payload_index: i64, label: str) CoreType {
    let value_ty = require_slot(state, func, value, label + " value", instr.origin)
    if has_error(state) {
        return CoreType.VoidType
    }
    let enum_name = enum_name_of(state, value_ty, label + " value", instr.origin)
    if has_error(state) {
        return CoreType.VoidType
    }
    let enum_index = find_enum(state.program, enum_name)
    if enum_index < 0 {
        fail(state, "X-CORE-UNKNOWN-ENUM", label + ": unknown enum " + enum_name, instr.origin)
        return CoreType.VoidType
    }
    let decl = state.program.enums[enum_index]
    let variant_index = find_variant(decl, variant_name)
    if variant_index < 0 {
        fail(state, "X-CORE-UNKNOWN-VARIANT",
             label + ": enum " + enum_name + " has no variant " + variant_name, instr.origin)
        return CoreType.VoidType
    }
    let variant = decl.variants[variant_index]
    if payload_index < 0 or payload_index >= len(variant.payload) {
        fail(state, "X-CORE-FIELD",
             label + ": variant " + enum_name + "." + variant_name + " has "
             + count_noun(len(variant.payload), "payload value", "payload values") + ", index "
             + int_to_str(payload_index) + " is out of range", instr.origin)
        return CoreType.VoidType
    }
    return variant.payload[payload_index]
}

fn call_user_type(state: VerifyState, func: CoreFunction, instr: CoreInstr,
                  name: str, args: [i64], label: str) CoreType {
    let function_index = find_function(state.program, name)
    if function_index < 0 {
        fail(state, "X-CORE-UNKNOWN-FUNCTION", label + ": unknown function " + name, instr.origin)
        return CoreType.VoidType
    }
    let callee = state.program.functions[function_index]
    if len(args) != len(callee.params) {
        fail(state, "X-CORE-TYPE",
             label + ": function " + name + " takes "
             + count_noun(len(callee.params), "argument", "arguments")
             + ", found " + int_to_str(len(args)), instr.origin)
        return CoreType.VoidType
    }
    var i = 0
    while i < len(args) {
        let param = callee.params[i]
        expect_slot(state, func, args[i], param.ty,
                    label + " argument " + int_to_str(i + 1) + " of " + name, instr.origin)
        if has_error(state) {
            return CoreType.VoidType
        }
        i = i + 1
    }
    return callee.return_type
}

fn check_instr(state: VerifyState, func: CoreFunction, instr: CoreInstr) void {
    if has_error(state) {
        return
    }
    let label = op_name(instr.op)
    let result = op_result_type(state, func, instr, label)
    if has_error(state) {
        return
    }
    check_dest(state, func, instr, result, label)
}

fn is_open(terminator: CoreTerminator) bool {
    return match terminator {
        CoreTerminator.Open => true,
        _ => false
    }
}

fn expect_label(state: VerifyState, func: CoreFunction, label: i64, context: str, origin: CoreOrigin) void {
    if label < 0 or label >= len(func.blocks) {
        fail(state, "X-CORE-LABEL",
             context + ": block label " + int_to_str(label) + " is out of range (function "
             + func.name + " has " + count_noun(len(func.blocks), "block", "blocks") + ")", origin)
    }
}

fn check_branch(state: VerifyState, func: CoreFunction, condition: i64,
                yes: i64, no: i64, origin: CoreOrigin) void {
    expect_slot(state, func, condition, CoreType.BoolType, "branch condition", origin)
    if has_error(state) {
        return
    }
    expect_label(state, func, yes, "branch true target", origin)
    if has_error(state) {
        return
    }
    expect_label(state, func, no, "branch false target", origin)
}

fn check_return_value(state: VerifyState, func: CoreFunction, slot: i64, origin: CoreOrigin) void {
    let slot_type = require_slot(state, func, slot, "return value", origin)
    if has_error(state) {
        return
    }
    if same_type(func.return_type, CoreType.VoidType) {
        fail(state, "X-CORE-TYPE",
             "return value: function " + func.name + " returns void, found " + type_text(slot_type),
             origin)
        return
    }
    if not same_type(slot_type, func.return_type) {
        fail(state, "X-CORE-TYPE",
             "return value in function " + func.name + ": expected " + type_text(func.return_type)
             + ", found " + type_text(slot_type), origin)
    }
}

fn check_return_void(state: VerifyState, func: CoreFunction, origin: CoreOrigin) void {
    if not same_type(func.return_type, CoreType.VoidType) {
        fail(state, "X-CORE-TYPE",
             "return void in function " + func.name + ": expected void, found "
             + type_text(func.return_type), origin)
    }
}

fn check_terminator(state: VerifyState, func: CoreFunction, block: CoreBlock) void {
    let origin = block.origin
    match block.terminator {
        CoreTerminator.Open => fail(state, "X-CORE-BLOCK",
                                    "block " + int_to_str(block.label) + " has no terminator", origin),
        CoreTerminator.Jump(target) => expect_label(state, func, target, "jump target", origin),
        CoreTerminator.Branch(condition, yes, no) =>
            check_branch(state, func, condition, yes, no, origin),
        CoreTerminator.ReturnValue(value) => check_return_value(state, func, value, origin),
        CoreTerminator.ReturnVoid => check_return_void(state, func, origin),
        CoreTerminator.Fault(_, _, _) => noop()
    }
}

fn check_block_body(state: VerifyState, func: CoreFunction, block: CoreBlock) void {
    var i = 0
    while i < len(block.instructions) {
        check_instr(state, func, block.instructions[i])
        if has_error(state) {
            return
        }
        i = i + 1
    }
    check_terminator(state, func, block)
}

fn check_function_body(state: VerifyState, func: CoreFunction) void {
    if func.external {
        return
    }
    if len(func.blocks) == 0 {
        fail(state, "X-CORE-BLOCK", "function " + func.name + " has no blocks", func.origin)
        return
    }
    var i = 0
    while i < len(func.blocks) {
        let block = func.blocks[i]
        if block.label != i {
            fail(state, "X-CORE-BLOCK",
                 "block " + int_to_str(i) + " has label " + int_to_str(block.label)
                 + ", expected " + int_to_str(i), block.origin)
            return
        }
        if is_open(block.terminator) {
            fail(state, "X-CORE-BLOCK",
                 "block " + int_to_str(block.label) + " has no terminator", block.origin)
            return
        }
        i = i + 1
    }
    i = 0
    while i < len(func.blocks) {
        check_block_body(state, func, func.blocks[i])
        if has_error(state) {
            return
        }
        i = i + 1
    }
}

fn check_bodies(state: VerifyState) void {
    let program = state.program
    var i = 0
    while i < len(program.functions) {
        check_function_body(state, program.functions[i])
        if has_error(state) {
            return
        }
        i = i + 1
    }
}

fn check_type_names(state: VerifyState) void {
    let program = state.program
    let seen: [str] = ["i64", "bool", "str", "void"]
    var i = 0
    while i < len(program.records) {
        let decl = program.records[i]
        if contains(seen, decl.name) {
            fail(state, "X-CORE-DUPLICATE-TYPE", "type " + decl.name + " is already declared", decl.origin)
            return
        }
        push(seen, decl.name)
        i = i + 1
    }
    i = 0
    while i < len(program.enums) {
        let decl = program.enums[i]
        if contains(seen, decl.name) {
            fail(state, "X-CORE-DUPLICATE-TYPE", "type " + decl.name + " is already declared", decl.origin)
            return
        }
        push(seen, decl.name)
        i = i + 1
    }
}

fn check_records(state: VerifyState) void {
    let program = state.program
    var i = 0
    while i < len(program.records) {
        let decl = program.records[i]
        let seen_fields: [str] = []
        var j = 0
        while j < len(decl.fields) {
            let field = decl.fields[j]
            if contains(seen_fields, field.name) {
                fail(state, "X-CORE-DUPLICATE-FIELD",
                     "record " + decl.name + " has duplicate field " + field.name, decl.origin)
                return
            }
            push(seen_fields, field.name)
            if not is_valid_data_type(program, field.ty) {
                fail(state, "X-CORE-UNKNOWN-TYPE",
                     "field " + decl.name + "." + field.name + " has invalid type " + type_text(field.ty),
                     decl.origin)
                return
            }
            j = j + 1
        }
        i = i + 1
    }
}

fn check_enums(state: VerifyState) void {
    let program = state.program
    var i = 0
    while i < len(program.enums) {
        let decl = program.enums[i]
        let seen_variants: [str] = []
        var j = 0
        while j < len(decl.variants) {
            let variant = decl.variants[j]
            if contains(seen_variants, variant.name) {
                fail(state, "X-CORE-DUPLICATE-VARIANT",
                     "enum " + decl.name + " has duplicate variant " + variant.name, decl.origin)
                return
            }
            push(seen_variants, variant.name)
            var k = 0
            while k < len(variant.payload) {
                let payload_ty = variant.payload[k]
                if not is_valid_data_type(program, payload_ty) {
                    fail(state, "X-CORE-UNKNOWN-TYPE",
                         "variant " + decl.name + "." + variant.name + " has invalid payload type "
                         + type_text(payload_ty), decl.origin)
                    return
                }
                k = k + 1
            }
            j = j + 1
        }
        i = i + 1
    }
}

fn check_functions(state: VerifyState) void {
    let program = state.program
    let seen_functions: [str] = []
    var i = 0
    while i < len(program.functions) {
        let func = program.functions[i]
        if contains(seen_functions, func.name) {
            fail(state, "X-CORE-DUPLICATE-FUNCTION",
                 "function " + func.name + " is already declared", func.origin)
            return
        }
        push(seen_functions, func.name)
        let seen_params: [str] = []
        var j = 0
        while j < len(func.params) {
            let param = func.params[j]
            if contains(seen_params, param.name) {
                fail(state, "X-CORE-DUPLICATE-PARAM",
                     "function " + func.name + " has duplicate parameter " + param.name, func.origin)
                return
            }
            push(seen_params, param.name)
            if not is_valid_data_type(program, param.ty) {
                fail(state, "X-CORE-UNKNOWN-TYPE",
                     "parameter " + param.name + " of function " + func.name + " has invalid type "
                     + type_text(param.ty), func.origin)
                return
            }
            j = j + 1
        }
        if not is_valid_value_type(program, func.return_type) {
            fail(state, "X-CORE-UNKNOWN-TYPE",
                 "function " + func.name + " has invalid return type " + type_text(func.return_type),
                 func.origin)
            return
        }
        i = i + 1
    }
}

fn check_main(state: VerifyState) void {
    let program = state.program
    if len(program.functions) == 0 {
        fail(state, "X-CORE-MAIN", "program needs a main function", zero_origin())
        return
    }
    let main_index = find_function(program, "main")
    if main_index < 0 {
        fail(state, "X-CORE-MAIN", "program needs a main function", program.functions[0].origin)
        return
    }
    let main_fn = program.functions[main_index]
    if main_fn.external or main_fn.exported {
        fail(state, "X-CORE-MAIN", "main cannot be a C ABI function", main_fn.origin)
        return
    }
    if len(main_fn.params) > 0 or (not same_type(main_fn.return_type, CoreType.IntType)
                                   and not same_type(main_fn.return_type, CoreType.VoidType)) {
        fail(state, "X-CORE-MAIN", "main must take no parameters and return i64 or void", main_fn.origin)
    }
}

fn check_function_slots(state: VerifyState, func: CoreFunction) void {
    let program = state.program
    if func.external {
        return
    }
    if len(func.params) > len(func.slots) {
        fail(state, "X-CORE-SLOT",
             "function " + func.name + " has " + count_noun(len(func.params), "parameter", "parameters")
             + " but only " + count_noun(len(func.slots), "slot", "slots"), func.origin)
        return
    }
    var i = 0
    while i < len(func.params) {
        let param = func.params[i]
        if not same_type(func.slots[i], param.ty) {
            fail(state, "X-CORE-SLOT",
                 "function " + func.name + " slot " + int_to_str(i) + " for parameter " + param.name
                 + ": expected " + type_text(param.ty) + ", found " + type_text(func.slots[i]),
                 func.origin)
            return
        }
        i = i + 1
    }
    i = 0
    while i < len(func.slots) {
        if not is_valid_value_type(program, func.slots[i]) {
            fail(state, "X-CORE-SLOT",
                 "function " + func.name + " slot " + int_to_str(i) + " has invalid type "
                 + type_text(func.slots[i]), func.origin)
            return
        }
        i = i + 1
    }
}

fn check_slots_all(state: VerifyState) void {
    let program = state.program
    var i = 0
    while i < len(program.functions) {
        check_function_slots(state, program.functions[i])
        if has_error(state) {
            return
        }
        i = i + 1
    }
}

fn verify_program(state: VerifyState) void {
    let program = state.program
    if program.schema != 1 {
        fail(state, "X-CORE-SCHEMA",
             "Core schema " + int_to_str(program.schema) + " is not supported (expected 1)", zero_origin())
        return
    }
    check_type_names(state)
    if has_error(state) {
        return
    }
    check_records(state)
    if has_error(state) {
        return
    }
    check_enums(state)
    if has_error(state) {
        return
    }
    check_functions(state)
    if has_error(state) {
        return
    }
    check_main(state)
    if has_error(state) {
        return
    }
    check_slots_all(state)
    if has_error(state) {
        return
    }
    check_bodies(state)
}

pub fn verify(program: CoreProgram) VerifyResult {
    let state = VerifyState(program: program, error_code: [""], error_message: [""],
                            error_origin: [zero_origin()])
    verify_program(state)
    if has_error(state) {
        return VerifyResult.Invalid(VerifyIssue(code: state.error_code[0],
                                                message: state.error_message[0],
                                                origin: state.error_origin[0]))
    }
    return VerifyResult.Valid
}
