pub record SourceSpan(start: i64, end: i64, line: i64, column: i64, source: str)

pub enum OptionalType {
    NoType,
    SomeType(str)
}

pub enum OptionalExpr {
    NoExpr,
    SomeExpr(ExprNode)
}

pub enum OptionalBlock {
    NoBlock,
    SomeBlock(BlockNode)
}

pub record ImportNode(name: str, span: SourceSpan)

pub record FieldDeclNode(name: str, ty: str, span: SourceSpan)

pub record RecordDeclNode(name: str, fields: [FieldDeclNode], span: SourceSpan, public: bool)

pub record VariantDeclNode(name: str, payload: [str], span: SourceSpan)

pub record EnumDeclNode(name: str, variants: [VariantDeclNode], span: SourceSpan, public: bool)

pub record ParamNode(name: str, ty: str, span: SourceSpan)

pub record ProgramNode(imports: [ImportNode], records: [RecordDeclNode], enums: [EnumDeclNode], functions: [FunctionNode])

pub record FunctionNode(name: str, params: [ParamNode], return_type: str, conditions: [ExprNode], body: BlockNode, span: SourceSpan, public: bool, exported: bool, external: bool)

pub enum ExprKind {
    IntLit(i64),
    BoolLit(bool),
    StrLit(str),
    Name(str),
    Unary(str, ExprNode),
    Binary(str, ExprNode, ExprNode),
    Call(ExprNode, [ExprNode]),
    Member(ExprNode, str),
    Index(ExprNode, ExprNode),
    RecordLit(str, [FieldInitNode]),
    ArrayLit([ExprNode]),
    Match(ExprNode, [MatchArmNode])
}

pub record ExprNode(span: SourceSpan, kind: ExprKind)

pub record FieldInitNode(name: str, expr: ExprNode, span: SourceSpan)

pub enum PatternKind {
    Wildcard,
    Bind(str),
    Variant(str, str, [PatternNode])
}

pub record PatternNode(span: SourceSpan, kind: PatternKind)

pub record MatchArmNode(pattern: PatternNode, body: ExprNode, span: SourceSpan)

pub record BlockNode(statements: [StmtNode], span: SourceSpan)

pub enum StmtKind {
    Binding(str, OptionalType, bool, ExprNode),
    Assign(str, ExprNode),
    IndexAssign(ExprNode, ExprNode, ExprNode),
    Return(OptionalExpr),
    ExprStmt(ExprNode),
    Block(BlockNode),
    If(ExprNode, BlockNode, OptionalBlock),
    While(ExprNode, BlockNode)
}

pub record StmtNode(span: SourceSpan, kind: StmtKind)

pub fn render_program(program: ProgramNode) str {
    var out = "(program"
    var i = 0
    while i < len(program.imports) {
        out = out + " " + render_import(program.imports[i])
        i = i + 1
    }
    i = 0
    while i < len(program.records) {
        out = out + " " + render_record(program.records[i])
        i = i + 1
    }
    i = 0
    while i < len(program.enums) {
        out = out + " " + render_enum(program.enums[i])
        i = i + 1
    }
    i = 0
    while i < len(program.functions) {
        out = out + " " + render_function(program.functions[i])
        i = i + 1
    }
    return out + ")"
}

fn render_import(item: ImportNode) str {
    return "(import " + item.name + ")"
}

fn bool_word(value: bool) str {
    if value {
        return "true"
    }
    return "false"
}

fn render_field_decl(field: FieldDeclNode) str {
    return "(field " + field.name + " " + field.ty + ")"
}

fn render_record(decl: RecordDeclNode) str {
    var out = "(record " + bool_word(decl.public) + " " + decl.name
    var i = 0
    while i < len(decl.fields) {
        out = out + " " + render_field_decl(decl.fields[i])
        i = i + 1
    }
    return out + ")"
}

fn render_types(types: [str]) str {
    var out = ""
    var i = 0
    while i < len(types) {
        out = out + " " + types[i]
        i = i + 1
    }
    return out
}

fn render_variant(variant: VariantDeclNode) str {
    return "(variant " + variant.name + render_types(variant.payload) + ")"
}

fn render_enum(item: EnumDeclNode) str {
    var out = "(enum " + bool_word(item.public) + " " + item.name
    var i = 0
    while i < len(item.variants) {
        out = out + " " + render_variant(item.variants[i])
        i = i + 1
    }
    return out + ")"
}

fn render_param(param: ParamNode) str {
    return "(param " + param.name + " " + param.ty + ")"
}

fn render_params(params: [ParamNode]) str {
    var out = "(params"
    var i = 0
    while i < len(params) {
        out = out + " " + render_param(params[i])
        i = i + 1
    }
    return out + ")"
}

fn render_exprs(exprs: [ExprNode]) str {
    var out = ""
    var i = 0
    while i < len(exprs) {
        out = out + " " + render_expr(exprs[i])
        i = i + 1
    }
    return out
}

fn render_function(item: FunctionNode) str {
    return "(fn " + bool_word(item.public) + " " + bool_word(item.exported) + " " + bool_word(item.external)
        + " " + item.name + " " + render_params(item.params)
        + " (result " + item.return_type + ") (requires" + render_exprs(item.conditions)
        + ") (body " + render_block(item.body) + "))"
}

fn render_stmts(statements: [StmtNode]) str {
    var out = ""
    var i = 0
    while i < len(statements) {
        out = out + " " + render_stmt(statements[i])
        i = i + 1
    }
    return out
}

fn render_block(block: BlockNode) str {
    return "(block" + render_stmts(block.statements) + ")"
}

fn render_optional_type(annotation: OptionalType) str {
    return match annotation {
        OptionalType.NoType => "-",
        OptionalType.SomeType(ty) => ty
    }
}

fn render_optional_expr(value: OptionalExpr) str {
    return match value {
        OptionalExpr.NoExpr => "",
        OptionalExpr.SomeExpr(expr) => " " + render_expr(expr)
    }
}

fn render_optional_block(block: OptionalBlock) str {
    return match block {
        OptionalBlock.NoBlock => "",
        OptionalBlock.SomeBlock(body) => " " + render_block(body)
    }
}

fn render_binding(name: str, annotation: OptionalType, mutable: bool, expr: ExprNode) str {
    var keyword = "let"
    if mutable {
        keyword = "var"
    }
    return "(" + keyword + " " + name + " " + render_optional_type(annotation) + " "
        + render_expr(expr) + ")"
}

fn render_stmt(statement: StmtNode) str {
    return match statement.kind {
        StmtKind.Binding(name, annotation, mutable, expr) =>
            render_binding(name, annotation, mutable, expr),
        StmtKind.Assign(name, expr) => "(= " + name + " " + render_expr(expr) + ")",
        StmtKind.IndexAssign(base, index, expr) =>
            "(set-index " + render_expr(base) + " " + render_expr(index) + " " + render_expr(expr) + ")",
        StmtKind.Return(value) => "(return" + render_optional_expr(value) + ")",
        StmtKind.ExprStmt(expr) => "(expr " + render_expr(expr) + ")",
        StmtKind.Block(body) => render_block(body),
        StmtKind.If(cond, then_block, otherwise) =>
            "(if " + render_expr(cond) + " " + render_block(then_block) + render_optional_block(otherwise) + ")",
        StmtKind.While(cond, body) => "(while " + render_expr(cond) + " " + render_block(body) + ")"
    }
}

fn render_field_init(field: FieldInitNode) str {
    return "(field " + field.name + " " + render_expr(field.expr) + ")"
}

fn render_field_inits(fields: [FieldInitNode]) str {
    var out = ""
    var i = 0
    while i < len(fields) {
        out = out + " " + render_field_init(fields[i])
        i = i + 1
    }
    return out
}

fn render_pattern(pattern: PatternNode) str {
    return match pattern.kind {
        PatternKind.Wildcard => "_",
        PatternKind.Bind(name) => "(bind " + name + ")",
        PatternKind.Variant(enum_name, variant, args) =>
            "(variant " + enum_name + " " + variant + render_patterns(args) + ")"
    }
}

fn render_patterns(patterns: [PatternNode]) str {
    var out = ""
    var i = 0
    while i < len(patterns) {
        out = out + " " + render_pattern(patterns[i])
        i = i + 1
    }
    return out
}

fn render_arm(arm: MatchArmNode) str {
    return "(arm " + render_pattern(arm.pattern) + " " + render_expr(arm.body) + ")"
}

fn render_arms(arms: [MatchArmNode]) str {
    var out = ""
    var i = 0
    while i < len(arms) {
        out = out + " " + render_arm(arms[i])
        i = i + 1
    }
    return out
}

fn escape_str(text: str) str {
    var out = ""
    var i = 0
    while i < len(text) {
        let ch = char_at(text, i)
        let c = ord(ch)
        if ch == "\"" {
            out = out + "\\\""
        } else if ch == "\\" {
            out = out + "\\\\"
        } else if ch == "\n" {
            out = out + "\\n"
        } else if ch == "\t" {
            out = out + "\\t"
        } else if ch == "\r" {
            out = out + "\\r"
        } else if c == 0 {
            out = out + "\\0"
        } else {
            out = out + ch
        }
        i = i + 1
    }
    return out
}

fn render_expr(expr: ExprNode) str {
    return match expr.kind {
        ExprKind.IntLit(value) => "(int " + int_to_str(value) + ")",
        ExprKind.BoolLit(value) => "(bool " + bool_word(value) + ")",
        ExprKind.StrLit(value) => "(str \"" + escape_str(value) + "\")",
        ExprKind.Name(name) => "(name " + name + ")",
        ExprKind.Unary(op, operand) => "(unary " + op + " " + render_expr(operand) + ")",
        ExprKind.Binary(op, left, right) =>
            "(binary " + op + " " + render_expr(left) + " " + render_expr(right) + ")",
        ExprKind.Call(callee, args) => "(call " + render_expr(callee) + render_exprs(args) + ")",
        ExprKind.Member(base, name) => "(member " + render_expr(base) + " " + name + ")",
        ExprKind.Index(base, index) =>
            "(index " + render_expr(base) + " " + render_expr(index) + ")",
        ExprKind.RecordLit(type_name, fields) =>
            "(record-lit " + type_name + render_field_inits(fields) + ")",
        ExprKind.ArrayLit(elements) => "(array" + render_exprs(elements) + ")",
        ExprKind.Match(scrutinee, arms) =>
            "(match " + render_expr(scrutinee) + render_arms(arms) + ")"
    }
}
