pub record CoreOrigin(start: i64, end: i64, line: i64, column: i64, source: str)

pub enum CoreType {
    IntType,
    BoolType,
    StrType,
    VoidType,
    RecordType(str),
    EnumType(str),
    ArrayType(CoreType)
}

pub record CoreParam(name: str, ty: CoreType)

pub record CoreFieldDecl(name: str, ty: CoreType)

pub record CoreRecordDecl(name: str, fields: [CoreFieldDecl], origin: CoreOrigin)

pub record CoreVariantDecl(name: str, payload: [CoreType])

pub record CoreEnumDecl(name: str, variants: [CoreVariantDecl], origin: CoreOrigin)

pub record CoreFieldValue(name: str, value: i64)

pub enum CoreOp {
    ConstInt(i64),
    ConstBool(bool),
    ConstStr(str),
    Copy(i64),
    NegInt(i64),
    NotBool(i64),
    AddInt(i64, i64),
    SubInt(i64, i64),
    MulInt(i64, i64),
    DivInt(i64, i64),
    ModInt(i64, i64),
    AddStr(i64, i64),
    LtInt(i64, i64),
    LeInt(i64, i64),
    GtInt(i64, i64),
    GeInt(i64, i64),
    Eq(i64, i64),
    Ne(i64, i64),
    ArrayNew(CoreType, [i64]),
    ArrayIndex(i64, i64),
    CheckIndex(i64, i64),
    ArraySet(i64, i64, i64),
    ArrayPush(i64, i64),
    Len(i64),
    RecordNew(str, [CoreFieldValue]),
    FieldGet(i64, str),
    EnumNew(str, str, [i64]),
    IsVariant(i64, str),
    GetPayload(i64, str, i64),
    CallUser(str, [i64]),
    Print(i64),
    CharAt(i64, i64),
    Substring(i64, i64, i64),
    Ord(i64),
    Chr(i64),
    Utf8Len(i64),
    IntToStr(i64),
    FileExists(i64),
    ReadFile(i64),
    WriteFile(i64, i64),
    Argc,
    Arg(i64),
    Require(i64, str),
    ForeignI64(i64, i64)
}

pub record CoreInstr(dest: i64, op: CoreOp, origin: CoreOrigin)

pub enum CoreTerminator {
    Open,
    Jump(i64),
    Branch(i64, i64, i64),
    ReturnValue(i64),
    ReturnVoid,
    Fault(str, str, CoreOrigin)
}

pub record CoreBlock(label: i64, instructions: [CoreInstr], terminator: CoreTerminator, origin: CoreOrigin)

pub record CoreFunction(
    name: str,
    params: [CoreParam],
    return_type: CoreType,
    slots: [CoreType],
    blocks: [CoreBlock],
    origin: CoreOrigin,
    exported: bool,
    external: bool
)

pub record CoreProgram(schema: i64, records: [CoreRecordDecl], enums: [CoreEnumDecl], functions: [CoreFunction])

pub fn type_text(ty: CoreType) str {
    return match ty {
        CoreType.IntType => "i64",
        CoreType.BoolType => "bool",
        CoreType.StrType => "str",
        CoreType.VoidType => "void",
        CoreType.RecordType(name) => "(record " + name + ")",
        CoreType.EnumType(name) => "(enum " + name + ")",
        CoreType.ArrayType(inner) => "(array " + type_text(inner) + ")"
    }
}

fn quote_text(text: str) str {
    var out = "\""
    var i = 0
    while i < len(text) {
        let ch = char_at(text, i)
        if ch == "\\" {
            out = out + "\\\\"
        } else if ch == "\"" {
            out = out + "\\\""
        } else if ch == "\n" {
            out = out + "\\n"
        } else if ch == "\t" {
            out = out + "\\t"
        } else if ch == "\r" {
            out = out + "\\r"
        } else if ch == "\0" {
            out = out + "\\0"
        } else {
            out = out + ch
        }
        i = i + 1
    }
    return out + "\""
}

fn origin_text(origin: CoreOrigin) str {
    return "@" + int_to_str(origin.line) + ":" + int_to_str(origin.column)
}

fn render_origin(origin: CoreOrigin) str {
    return origin_text(origin)
}

fn render_types(items: [CoreType]) str {
    var out = ""
    var i = 0
    while i < len(items) {
        out = out + " " + type_text(items[i])
        i = i + 1
    }
    return out
}

fn render_slots(items: [i64]) str {
    var out = ""
    var i = 0
    while i < len(items) {
        out = out + " " + int_to_str(items[i])
        i = i + 1
    }
    return out
}

fn render_field_decl(field: CoreFieldDecl) str {
    return "(field " + field.name + " " + type_text(field.ty) + ")"
}

fn render_record(decl: CoreRecordDecl) str {
    var out = "(record " + decl.name
    var i = 0
    while i < len(decl.fields) {
        out = out + " " + render_field_decl(decl.fields[i])
        i = i + 1
    }
    return out + " " + render_origin(decl.origin) + ")"
}

fn render_variant(variant: CoreVariantDecl) str {
    return "(variant " + variant.name + render_types(variant.payload) + ")"
}

fn render_enum(decl: CoreEnumDecl) str {
    var out = "(enum " + decl.name
    var i = 0
    while i < len(decl.variants) {
        out = out + " " + render_variant(decl.variants[i])
        i = i + 1
    }
    return out + " " + render_origin(decl.origin) + ")"
}

fn render_field_value(field: CoreFieldValue) str {
    return "(field " + field.name + " " + int_to_str(field.value) + ")"
}

fn render_field_values(fields: [CoreFieldValue]) str {
    var out = ""
    var i = 0
    while i < len(fields) {
        out = out + " " + render_field_value(fields[i])
        i = i + 1
    }
    return out
}

fn render_op(op: CoreOp) str {
    return match op {
        CoreOp.ConstInt(value) => "(const-int " + int_to_str(value) + ")",
        CoreOp.ConstBool(value) => "(const-bool " + bool_text(value) + ")",
        CoreOp.ConstStr(text) => "(const-str " + quote_text(text) + ")",
        CoreOp.Copy(slot) => "(copy " + int_to_str(slot) + ")",
        CoreOp.NegInt(slot) => "(neg-int " + int_to_str(slot) + ")",
        CoreOp.NotBool(slot) => "(not-bool " + int_to_str(slot) + ")",
        CoreOp.AddInt(left, right) => "(add-int " + int_to_str(left) + " " + int_to_str(right) + ")",
        CoreOp.SubInt(left, right) => "(sub-int " + int_to_str(left) + " " + int_to_str(right) + ")",
        CoreOp.MulInt(left, right) => "(mul-int " + int_to_str(left) + " " + int_to_str(right) + ")",
        CoreOp.DivInt(left, right) => "(div-int " + int_to_str(left) + " " + int_to_str(right) + ")",
        CoreOp.ModInt(left, right) => "(mod-int " + int_to_str(left) + " " + int_to_str(right) + ")",
        CoreOp.AddStr(left, right) => "(add-str " + int_to_str(left) + " " + int_to_str(right) + ")",
        CoreOp.LtInt(left, right) => "(lt-int " + int_to_str(left) + " " + int_to_str(right) + ")",
        CoreOp.LeInt(left, right) => "(le-int " + int_to_str(left) + " " + int_to_str(right) + ")",
        CoreOp.GtInt(left, right) => "(gt-int " + int_to_str(left) + " " + int_to_str(right) + ")",
        CoreOp.GeInt(left, right) => "(ge-int " + int_to_str(left) + " " + int_to_str(right) + ")",
        CoreOp.Eq(left, right) => "(eq " + int_to_str(left) + " " + int_to_str(right) + ")",
        CoreOp.Ne(left, right) => "(ne " + int_to_str(left) + " " + int_to_str(right) + ")",
        CoreOp.ArrayNew(element, items) =>
            "(array-new " + type_text(element) + render_slots(items) + ")",
        CoreOp.ArrayIndex(base, index) => "(array-index " + int_to_str(base) + " " + int_to_str(index) + ")",
        CoreOp.CheckIndex(base, index) => "(check-index " + int_to_str(base) + " " + int_to_str(index) + ")",
        CoreOp.ArraySet(base, index, value) =>
            "(array-set " + int_to_str(base) + " " + int_to_str(index) + " " + int_to_str(value) + ")",
        CoreOp.ArrayPush(array, value) => "(array-push " + int_to_str(array) + " " + int_to_str(value) + ")",
        CoreOp.Len(slot) => "(len " + int_to_str(slot) + ")",
        CoreOp.RecordNew(name, fields) => "(record-new " + name + render_field_values(fields) + ")",
        CoreOp.FieldGet(base, name) => "(field-get " + int_to_str(base) + " " + name + ")",
        CoreOp.EnumNew(name, variant, args) =>
            "(enum-new " + name + " " + variant + render_slots(args) + ")",
        CoreOp.IsVariant(slot, name) => "(is-variant " + int_to_str(slot) + " " + name + ")",
        CoreOp.GetPayload(slot, name, index) =>
            "(get-payload " + int_to_str(slot) + " " + name + " " + int_to_str(index) + ")",
        CoreOp.CallUser(name, args) => "(call " + name + render_slots(args) + ")",
        CoreOp.Print(slot) => "(print " + int_to_str(slot) + ")",
        CoreOp.CharAt(text, index) => "(char-at " + int_to_str(text) + " " + int_to_str(index) + ")",
        CoreOp.Substring(text, start, end) =>
            "(substring " + int_to_str(text) + " " + int_to_str(start) + " " + int_to_str(end) + ")",
        CoreOp.Ord(text) => "(ord " + int_to_str(text) + ")",
        CoreOp.Chr(index) => "(chr " + int_to_str(index) + ")",
        CoreOp.Utf8Len(text) => "(utf8-len " + int_to_str(text) + ")",
        CoreOp.IntToStr(value) => "(int-to-str " + int_to_str(value) + ")",
        CoreOp.FileExists(path) => "(file-exists " + int_to_str(path) + ")",
        CoreOp.ReadFile(path) => "(read-file " + int_to_str(path) + ")",
        CoreOp.WriteFile(path, text) => "(write-file " + int_to_str(path) + " " + int_to_str(text) + ")",
        CoreOp.Argc => "(argc)",
        CoreOp.Arg(index) => "(arg " + int_to_str(index) + ")",
        CoreOp.Require(condition, name) =>
            "(require " + int_to_str(condition) + " " + quote_text(name) + ")",
        CoreOp.ForeignI64(name, args) =>
            "(foreign-i64 " + int_to_str(name) + " " + int_to_str(args) + ")"
    }
}

fn bool_text(value: bool) str {
    if value {
        return "true"
    }
    return "false"
}

fn render_instr(instr: CoreInstr) str {
    return "(instr " + int_to_str(instr.dest) + " " + render_op(instr.op) + " " + render_origin(instr.origin) + ")"
}

fn render_terminator(term: CoreTerminator) str {
    return match term {
        CoreTerminator.Open => "(open)",
        CoreTerminator.Jump(label) => "(jump " + int_to_str(label) + ")",
        CoreTerminator.Branch(condition, yes, no) =>
            "(branch " + int_to_str(condition) + " " + int_to_str(yes) + " " + int_to_str(no) + ")",
        CoreTerminator.ReturnValue(slot) => "(return " + int_to_str(slot) + ")",
        CoreTerminator.ReturnVoid => "(return-void)",
        CoreTerminator.Fault(code, message, origin) =>
            "(fault " + code + " " + quote_text(message) + " " + render_origin(origin) + ")"
    }
}

fn render_block(block: CoreBlock) str {
    var out = "(block " + int_to_str(block.label)
    var i = 0
    while i < len(block.instructions) {
        out = out + " " + render_instr(block.instructions[i])
        i = i + 1
    }
    return out + " " + render_terminator(block.terminator) + " " + render_origin(block.origin) + ")"
}

fn render_param(param: CoreParam) str {
    return "(param " + param.name + " " + type_text(param.ty) + ")"
}

fn render_function(func: CoreFunction) str {
    var out = "(fn " + func.name + " (params"
    var i = 0
    while i < len(func.params) {
        out = out + " " + render_param(func.params[i])
        i = i + 1
    }
    out = out + ") (result " + type_text(func.return_type) + ") (slots"
    i = 0
    while i < len(func.slots) {
        out = out + " " + type_text(func.slots[i])
        i = i + 1
    }
    out = out + ")"
    i = 0
    while i < len(func.blocks) {
        out = out + " " + render_block(func.blocks[i])
        i = i + 1
    }
    return out + " " + render_origin(func.origin) + ")"
}

fn concat_core_parts(parts: [str], lo: i64, hi: i64) str {
    if lo >= hi {
        return ""
    }
    if hi - lo == 1 {
        return parts[lo]
    }
    let mid = lo + (hi - lo) / 2
    return concat_core_parts(parts, lo, mid) + concat_core_parts(parts, mid, hi)
}

pub fn render_core(program: CoreProgram) str {
    let parts: [str] = []
    var i = 0
    while i < len(program.records) {
        push(parts, " " + render_record(program.records[i]))
        i = i + 1
    }
    i = 0
    while i < len(program.enums) {
        push(parts, " " + render_enum(program.enums[i]))
        i = i + 1
    }
    i = 0
    while i < len(program.functions) {
        push(parts, " " + render_function(program.functions[i]))
        i = i + 1
    }
    return "(core " + int_to_str(program.schema) + concat_core_parts(parts, 0, len(parts)) + ")"
}
