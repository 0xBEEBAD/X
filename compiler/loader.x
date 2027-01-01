import lexer
import parser
import syntax

pub record LoadIssue(code: str, message: str, line: i64, column: i64, source: str)

pub enum LoadResult {
    Loaded(ProgramNode),
    Failed(LoadIssue)
}

record ModuleNode(name: str, path: str, ast: ProgramNode, root: bool)

record LoaderState(
    directory: str,
    separator: str,
    modules: [ModuleNode],
    status: [i64],
    error_code: [str],
    error_message: [str],
    error_line: [i64],
    error_column: [i64],
    error_source: [str]
)

record NameMapping(local: str, canonical: str, is_enum: bool)

record ModuleMaps(functions: [NameMapping], types: [NameMapping], type_names: [str], source: str)

fn empty_program() ProgramNode {
    return ProgramNode(imports: [], records: [], enums: [], functions: [])
}

fn empty_maps(source: str) ModuleMaps {
    return ModuleMaps(functions: [], types: [], type_names: [], source: source)
}

fn fail(state: LoaderState, code: str, message: str, line: i64, column: i64, source: str) void {
    if state.error_code[0] == "" {
        state.error_code[0] = code
        state.error_message[0] = message
        state.error_line[0] = line
        state.error_column[0] = column
        state.error_source[0] = source
    }
}

fn has_error(state: LoaderState) bool {
    return state.error_code[0] != ""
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

fn is_primitive_type(ty: str) bool {
    return ty == "i64" or ty == "bool" or ty == "str" or ty == "void"
}

fn loader_builtin_names() [str] {
    return ["len", "char_at", "substring", "ord", "chr", "utf8_len", "int_to_str",
            "file_exists", "read_file", "write_file", "argc", "arg", "print", "push"]
}

fn last_separator(path: str) i64 {
    var found = -1
    var i = 0
    while i < len(path) {
        let ch = char_at(path, i)
        if ch == "/" or ch == "\\" {
            found = i
        }
        i = i + 1
    }
    return found
}

fn path_separator(path: str) str {
    let index = last_separator(path)
    if index < 0 {
        return ""
    }
    if char_at(path, index) == "/" {
        return "/"
    }
    return "\\"
}

fn path_directory(path: str) str {
    let index = last_separator(path)
    if index < 0 {
        return ""
    }
    if index == 0 {
        return substring(path, 0, 1)
    }
    return substring(path, 0, index)
}

fn path_stem(path: str) str {
    let index = last_separator(path)
    var start = 0
    if index >= 0 {
        start = index + 1
    }
    var dot = -1
    var i = start
    while i < len(path) {
        if char_at(path, i) == "." {
            dot = i
        }
        i = i + 1
    }
    if dot > start {
        return substring(path, start, dot)
    }
    return substring(path, start, len(path))
}

fn join_module_path(state: LoaderState, name: str) str {
    if state.directory == "" {
        return name + ".x"
    }
    let directory = state.directory
    if char_at(directory, len(directory) - 1) == state.separator {
        return directory + name + ".x"
    }
    return directory + state.separator + name + ".x"
}

fn find_module(state: LoaderState, name: str) i64 {
    var i = 0
    while i < len(state.modules) {
        if state.modules[i].name == name {
            return i
        }
        i = i + 1
    }
    return -1
}

fn lex_failed(state: LoaderState, path: str, issue: LexIssue) ProgramNode {
    fail(state, issue.code, issue.message, issue.line, issue.column, path)
    return empty_program()
}

fn parse_failed(state: LoaderState, path: str, issue: ParseIssue) ProgramNode {
    fail(state, issue.code, issue.message, issue.line, issue.column, path)
    return empty_program()
}

fn parse_source(state: LoaderState, path: str, source: str) ProgramNode {
    return match tokenize(source) {
        LexResult.Tokens(tokens) => match parse(tokens) {
            ParseResult.Parsed(program) => program,
            ParseResult.Failed(issue) => parse_failed(state, path, issue)
        },
        LexResult.Failed(issue) => lex_failed(state, path, issue)
    }
}

fn load_module(state: LoaderState, name: str, path: str, root: bool,
               import_line: i64, import_column: i64, import_source: str) i64 {
    let existing = find_module(state, name)
    if existing >= 0 {
        if state.status[existing] == 0 {
            fail(state, "X-MODULE-CYCLE", "import cycle through module " + name,
                 import_line, import_column, import_source)
            return -1
        }
        return existing
    }
    if not file_exists(path) {
        if root {
            fail(state, "X-MODULE-NOT-FOUND", "cannot load module " + name + ": file not found",
                 1, 1, path)
        } else {
            fail(state, "X-MODULE-NOT-FOUND", "cannot find module " + name + ": " + path,
                 import_line, import_column, import_source)
        }
        return -1
    }
    let source = read_file(path)
    let ast = parse_source(state, path, source)
    if has_error(state) {
        return -1
    }
    let index = len(state.modules)
    push(state.modules, ModuleNode(name: name, path: path, ast: ast, root: root))
    push(state.status, 0)
    let seen_imports: [str] = []
    var i = 0
    while i < len(ast.imports) {
        let declaration = ast.imports[i]
        if contains(seen_imports, declaration.name) {
            fail(state, "X-MODULE-DUPLICATE-IMPORT", "module " + declaration.name + " is imported twice",
                 declaration.span.line, declaration.span.column, path)
            return -1
        }
        push(seen_imports, declaration.name)
        let child_path = join_module_path(state, declaration.name)
        if not file_exists(child_path) {
            fail(state, "X-MODULE-NOT-FOUND", "cannot find module " + declaration.name + ": " + child_path,
                 declaration.span.line, declaration.span.column, path)
            return -1
        }
        let child = load_module(state, declaration.name, child_path, false,
                                declaration.span.line, declaration.span.column, path)
        if child < 0 {
            return -1
        }
        i = i + 1
    }
    state.status[index] = 1
    return index
}

fn canonical_name(mod: ModuleNode, name: str) str {
    if mod.root {
        return name
    }
    return mod.name + "." + name
}

fn validate_exports(state: LoaderState, mod: ModuleNode) void {
    let seen_functions: [str] = []
    var i = 0
    while i < len(mod.ast.functions) {
        let func = mod.ast.functions[i]
        if (func.exported or func.external) and not mod.root {
            fail(state, "X-MODULE-C-ABI", "C ABI declarations must be in the entry module",
                 func.span.line, func.span.column, mod.path)
            return
        }
        if func.public {
            if contains(seen_functions, func.name) {
                fail(state, "X-MODULE-DUPLICATE-EXPORT", func.name + " is exported twice by " + mod.name,
                     func.span.line, func.span.column, mod.path)
                return
            }
            push(seen_functions, func.name)
        }
        i = i + 1
    }
    let seen_types: [str] = []
    i = 0
    while i < len(mod.ast.records) {
        let decl = mod.ast.records[i]
        if decl.public {
            if contains(seen_types, decl.name) {
                fail(state, "X-MODULE-DUPLICATE-EXPORT", decl.name + " is exported twice by " + mod.name,
                     decl.span.line, decl.span.column, mod.path)
                return
            }
            push(seen_types, decl.name)
        }
        i = i + 1
    }
    i = 0
    while i < len(mod.ast.enums) {
        let decl = mod.ast.enums[i]
        if decl.public {
            if contains(seen_types, decl.name) {
                fail(state, "X-MODULE-DUPLICATE-EXPORT", decl.name + " is exported twice by " + mod.name,
                     decl.span.line, decl.span.column, mod.path)
                return
            }
            push(seen_types, decl.name)
        }
        i = i + 1
    }
}

fn find_mapping(items: [NameMapping], local: str) i64 {
    var i = 0
    while i < len(items) {
        if items[i].local == local {
            return i
        }
        i = i + 1
    }
    return -1
}

fn mapped_name(items: [NameMapping], local: str) str {
    let index = find_mapping(items, local)
    if index >= 0 {
        return items[index].canonical
    }
    return local
}

fn mapped_enum_name(items: [NameMapping], local: str) str {
    let index = find_mapping(items, local)
    if index >= 0 and items[index].is_enum {
        return items[index].canonical
    }
    return local
}

fn type_names_of(items: [NameMapping]) [str] {
    let names: [str] = []
    var i = 0
    while i < len(items) {
        push(names, items[i].local)
        i = i + 1
    }
    return names
}

fn has_enum_named(mod: ModuleNode, name: str) bool {
    var i = 0
    while i < len(mod.ast.enums) {
        if mod.ast.enums[i].name == name {
            return true
        }
        i = i + 1
    }
    return false
}

fn put_type_mapping(items: [NameMapping], local: str, canonical: str, is_enum: bool) void {
    let index = find_mapping(items, local)
    if index >= 0 {
        items[index] = NameMapping(local: local, canonical: canonical, is_enum: is_enum)
        return
    }
    push(items, NameMapping(local: local, canonical: canonical, is_enum: is_enum))
}

fn build_maps(state: LoaderState, mod: ModuleNode) ModuleMaps {
    let functions: [NameMapping] = []
    var i = 0
    while i < len(mod.ast.functions) {
        let func = mod.ast.functions[i]
        push(functions, NameMapping(local: func.name, canonical: canonical_name(mod, func.name), is_enum: false))
        i = i + 1
    }
    let types: [NameMapping] = []
    i = 0
    while i < len(mod.ast.records) {
        let decl = mod.ast.records[i]
        put_type_mapping(types, decl.name, canonical_name(mod, decl.name), has_enum_named(mod, decl.name))
        i = i + 1
    }
    i = 0
    while i < len(mod.ast.enums) {
        let decl = mod.ast.enums[i]
        put_type_mapping(types, decl.name, canonical_name(mod, decl.name), true)
        i = i + 1
    }
    let builtins = loader_builtin_names()
    var import_index = 0
    while import_index < len(mod.ast.imports) {
        let declaration = mod.ast.imports[import_index]
        let target_index = find_module(state, declaration.name)
        if target_index < 0 {
            fail(state, "X-MODULE-NOT-FOUND", "cannot find module " + declaration.name + ": "
                 + join_module_path(state, declaration.name),
                 declaration.span.line, declaration.span.column, mod.path)
            return empty_maps(mod.path)
        }
        let target = state.modules[target_index]
        var j = 0
        while j < len(target.ast.functions) {
            let func = target.ast.functions[j]
            if func.public {
                if find_mapping(functions, func.name) >= 0 or contains(builtins, func.name) {
                    fail(state, "X-MODULE-CONFLICT",
                         "imported function " + func.name + " collides with an existing function",
                         declaration.span.line, declaration.span.column, mod.path)
                    return empty_maps(mod.path)
                }
                push(functions, NameMapping(local: func.name,
                                            canonical: canonical_name(target, func.name), is_enum: false))
            }
            j = j + 1
        }
        j = 0
        while j < len(target.ast.records) {
            let decl = target.ast.records[j]
            if decl.public {
                if find_mapping(types, decl.name) >= 0 or is_primitive_type(decl.name) {
                    fail(state, "X-MODULE-CONFLICT",
                         "imported type " + decl.name + " collides with an existing type",
                         declaration.span.line, declaration.span.column, mod.path)
                    return empty_maps(mod.path)
                }
                push(types, NameMapping(local: decl.name,
                                        canonical: canonical_name(target, decl.name), is_enum: false))
            }
            j = j + 1
        }
        j = 0
        while j < len(target.ast.enums) {
            let decl = target.ast.enums[j]
            if decl.public {
                if find_mapping(types, decl.name) >= 0 or is_primitive_type(decl.name) {
                    fail(state, "X-MODULE-CONFLICT",
                         "imported type " + decl.name + " collides with an existing type",
                         declaration.span.line, declaration.span.column, mod.path)
                    return empty_maps(mod.path)
                }
                push(types, NameMapping(local: decl.name,
                                        canonical: canonical_name(target, decl.name), is_enum: true))
            }
            j = j + 1
        }
        import_index = import_index + 1
    }
    return ModuleMaps(functions: functions, types: types, type_names: type_names_of(types), source: mod.path)
}

fn stamp_span(span: SourceSpan, source: str) SourceSpan {
    return SourceSpan(start: span.start, end: span.end, line: span.line, column: span.column, source: source)
}

fn resolve_type_name(ty: str, types: [NameMapping]) str {
    if is_array_type(ty) {
        return "[" + resolve_type_name(array_inner(ty), types) + "]"
    }
    return mapped_name(types, ty)
}

fn check_value_name(state: LoaderState, name: str, span: SourceSpan, ctx: ModuleMaps) void {
    if contains(ctx.type_names, name) {
        fail(state, "X-MODULE-VALUE-NAME", "value name " + name + " collides with a type; rename it",
             span.line, span.column, ctx.source)
    }
}

fn rebuild_pattern(state: LoaderState, ctx: ModuleMaps, pattern: PatternNode) PatternNode {
    let span = stamp_span(pattern.span, ctx.source)
    return match pattern.kind {
        PatternKind.Wildcard => PatternNode(span: span, kind: PatternKind.Wildcard),
        PatternKind.Bind(name) => bind_pattern(state, ctx, name, pattern.span, span),
        PatternKind.Variant(enum_name, variant_name, args) =>
            variant_pattern(state, ctx, enum_name, variant_name, args, span)
    }
}

fn bind_pattern(state: LoaderState, ctx: ModuleMaps, name: str, old_span: SourceSpan, span: SourceSpan) PatternNode {
    check_value_name(state, name, old_span, ctx)
    return PatternNode(span: span, kind: PatternKind.Bind(name))
}

fn variant_pattern(state: LoaderState, ctx: ModuleMaps, enum_name: str, variant_name: str,
                   args: [PatternNode], span: SourceSpan) PatternNode {
    let rebuilt_args: [PatternNode] = []
    var i = 0
    while i < len(args) {
        push(rebuilt_args, rebuild_pattern(state, ctx, args[i]))
        i = i + 1
    }
    return PatternNode(span: span,
                       kind: PatternKind.Variant(mapped_name(ctx.types, enum_name), variant_name, rebuilt_args))
}

fn rebuild_exprs(state: LoaderState, ctx: ModuleMaps, items: [ExprNode]) [ExprNode] {
    let rebuilt: [ExprNode] = []
    var i = 0
    while i < len(items) {
        push(rebuilt, rebuild_expr(state, ctx, items[i]))
        i = i + 1
    }
    return rebuilt
}

fn rebuild_expr(state: LoaderState, ctx: ModuleMaps, expr: ExprNode) ExprNode {
    let span = stamp_span(expr.span, ctx.source)
    return match expr.kind {
        ExprKind.IntLit(value) => ExprNode(span: span, kind: ExprKind.IntLit(value)),
        ExprKind.BoolLit(value) => ExprNode(span: span, kind: ExprKind.BoolLit(value)),
        ExprKind.StrLit(value) => ExprNode(span: span, kind: ExprKind.StrLit(value)),
        ExprKind.Name(name) => ExprNode(span: span, kind: ExprKind.Name(name)),
        ExprKind.Unary(op, operand) => unary_expr(state, ctx, op, operand, span),
        ExprKind.Binary(op, left, right) => binary_expr(state, ctx, op, left, right, span),
        ExprKind.Call(callee, args) => call_expr(state, ctx, callee, args, span),
        ExprKind.Member(base, name) => member_expr(state, ctx, base, name, span),
        ExprKind.Index(base, index) => index_expr(state, ctx, base, index, span),
        ExprKind.RecordLit(type_name, fields) => record_lit_expr(state, ctx, type_name, fields, span),
        ExprKind.ArrayLit(elements) => array_lit_expr(state, ctx, elements, span),
        ExprKind.Match(scrutinee, arms) => match_expr(state, ctx, scrutinee, arms, span)
    }
}

fn unary_expr(state: LoaderState, ctx: ModuleMaps, op: str, operand: ExprNode, span: SourceSpan) ExprNode {
    let new_operand = rebuild_expr(state, ctx, operand)
    return ExprNode(span: span, kind: ExprKind.Unary(op, new_operand))
}

fn binary_expr(state: LoaderState, ctx: ModuleMaps, op: str, left: ExprNode, right: ExprNode,
               span: SourceSpan) ExprNode {
    let new_left = rebuild_expr(state, ctx, left)
    let new_right = rebuild_expr(state, ctx, right)
    return ExprNode(span: span, kind: ExprKind.Binary(op, new_left, new_right))
}

fn rebuild_callee(state: LoaderState, ctx: ModuleMaps, callee: ExprNode) ExprNode {
    return match callee.kind {
        ExprKind.Name(name) => ExprNode(span: stamp_span(callee.span, ctx.source),
                                        kind: ExprKind.Name(mapped_name(ctx.functions, name))),
        _ => rebuild_expr(state, ctx, callee)
    }
}

fn call_expr(state: LoaderState, ctx: ModuleMaps, callee: ExprNode, args: [ExprNode],
             span: SourceSpan) ExprNode {
    let new_callee = rebuild_callee(state, ctx, callee)
    let new_args = rebuild_exprs(state, ctx, args)
    return ExprNode(span: span, kind: ExprKind.Call(new_callee, new_args))
}

fn rebuild_member_base(state: LoaderState, ctx: ModuleMaps, base: ExprNode) ExprNode {
    return match base.kind {
        ExprKind.Name(name) => ExprNode(span: stamp_span(base.span, ctx.source),
                                        kind: ExprKind.Name(mapped_enum_name(ctx.types, name))),
        _ => rebuild_expr(state, ctx, base)
    }
}

fn member_expr(state: LoaderState, ctx: ModuleMaps, base: ExprNode, name: str, span: SourceSpan) ExprNode {
    let new_base = rebuild_member_base(state, ctx, base)
    return ExprNode(span: span, kind: ExprKind.Member(new_base, name))
}

fn index_expr(state: LoaderState, ctx: ModuleMaps, base: ExprNode, index: ExprNode, span: SourceSpan) ExprNode {
    let new_base = rebuild_expr(state, ctx, base)
    let new_index = rebuild_expr(state, ctx, index)
    return ExprNode(span: span, kind: ExprKind.Index(new_base, new_index))
}

fn rebuild_field_init(state: LoaderState, ctx: ModuleMaps, field: FieldInitNode) FieldInitNode {
    let new_expr = rebuild_expr(state, ctx, field.expr)
    return FieldInitNode(name: field.name, expr: new_expr, span: stamp_span(field.span, ctx.source))
}

fn record_lit_expr(state: LoaderState, ctx: ModuleMaps, type_name: str, fields: [FieldInitNode],
                   span: SourceSpan) ExprNode {
    let new_fields: [FieldInitNode] = []
    var i = 0
    while i < len(fields) {
        push(new_fields, rebuild_field_init(state, ctx, fields[i]))
        i = i + 1
    }
    return ExprNode(span: span, kind: ExprKind.RecordLit(mapped_name(ctx.types, type_name), new_fields))
}

fn array_lit_expr(state: LoaderState, ctx: ModuleMaps, elements: [ExprNode], span: SourceSpan) ExprNode {
    let new_elements = rebuild_exprs(state, ctx, elements)
    return ExprNode(span: span, kind: ExprKind.ArrayLit(new_elements))
}

fn rebuild_arm(state: LoaderState, ctx: ModuleMaps, arm: MatchArmNode) MatchArmNode {
    let new_pattern = rebuild_pattern(state, ctx, arm.pattern)
    let new_body = rebuild_expr(state, ctx, arm.body)
    return MatchArmNode(pattern: new_pattern, body: new_body, span: stamp_span(arm.span, ctx.source))
}

fn match_expr(state: LoaderState, ctx: ModuleMaps, scrutinee: ExprNode, arms: [MatchArmNode],
              span: SourceSpan) ExprNode {
    let new_scrutinee = rebuild_expr(state, ctx, scrutinee)
    let new_arms: [MatchArmNode] = []
    var i = 0
    while i < len(arms) {
        push(new_arms, rebuild_arm(state, ctx, arms[i]))
        i = i + 1
    }
    return ExprNode(span: span, kind: ExprKind.Match(new_scrutinee, new_arms))
}

fn rebuild_optional_type(ctx: ModuleMaps, annotation: OptionalType) OptionalType {
    return match annotation {
        OptionalType.NoType => OptionalType.NoType,
        OptionalType.SomeType(ty) => OptionalType.SomeType(resolve_type_name(ty, ctx.types))
    }
}

fn rebuild_optional_expr(state: LoaderState, ctx: ModuleMaps, value: OptionalExpr) OptionalExpr {
    return match value {
        OptionalExpr.NoExpr => OptionalExpr.NoExpr,
        OptionalExpr.SomeExpr(expr) => OptionalExpr.SomeExpr(rebuild_expr(state, ctx, expr))
    }
}

fn rebuild_optional_block(state: LoaderState, ctx: ModuleMaps, value: OptionalBlock) OptionalBlock {
    return match value {
        OptionalBlock.NoBlock => OptionalBlock.NoBlock,
        OptionalBlock.SomeBlock(block) => OptionalBlock.SomeBlock(rebuild_block(state, ctx, block))
    }
}

fn rebuild_block(state: LoaderState, ctx: ModuleMaps, block: BlockNode) BlockNode {
    let statements: [StmtNode] = []
    var i = 0
    while i < len(block.statements) {
        push(statements, rebuild_stmt(state, ctx, block.statements[i]))
        i = i + 1
    }
    return BlockNode(statements: statements, span: stamp_span(block.span, ctx.source))
}

fn binding_stmt(state: LoaderState, ctx: ModuleMaps, name: str, annotation: OptionalType,
                mutable: bool, expr: ExprNode, old_span: SourceSpan, span: SourceSpan) StmtNode {
    check_value_name(state, name, old_span, ctx)
    let new_annotation = rebuild_optional_type(ctx, annotation)
    let new_expr = rebuild_expr(state, ctx, expr)
    return StmtNode(span: span, kind: StmtKind.Binding(name, new_annotation, mutable, new_expr))
}

fn assign_stmt(state: LoaderState, ctx: ModuleMaps, name: str, expr: ExprNode, span: SourceSpan) StmtNode {
    let new_expr = rebuild_expr(state, ctx, expr)
    return StmtNode(span: span, kind: StmtKind.Assign(name, new_expr))
}

fn index_assign_stmt(state: LoaderState, ctx: ModuleMaps, base: ExprNode, index: ExprNode,
                     rhs: ExprNode, span: SourceSpan) StmtNode {
    let new_base = rebuild_expr(state, ctx, base)
    let new_index = rebuild_expr(state, ctx, index)
    let new_rhs = rebuild_expr(state, ctx, rhs)
    return StmtNode(span: span, kind: StmtKind.IndexAssign(new_base, new_index, new_rhs))
}

fn return_stmt(state: LoaderState, ctx: ModuleMaps, value: OptionalExpr, span: SourceSpan) StmtNode {
    let new_value = rebuild_optional_expr(state, ctx, value)
    return StmtNode(span: span, kind: StmtKind.Return(new_value))
}

fn expr_stmt(state: LoaderState, ctx: ModuleMaps, expr: ExprNode, span: SourceSpan) StmtNode {
    let new_expr = rebuild_expr(state, ctx, expr)
    return StmtNode(span: span, kind: StmtKind.ExprStmt(new_expr))
}

fn if_stmt(state: LoaderState, ctx: ModuleMaps, cond: ExprNode, then_block: BlockNode,
           otherwise: OptionalBlock, span: SourceSpan) StmtNode {
    let new_cond = rebuild_expr(state, ctx, cond)
    let new_then = rebuild_block(state, ctx, then_block)
    let new_otherwise = rebuild_optional_block(state, ctx, otherwise)
    return StmtNode(span: span, kind: StmtKind.If(new_cond, new_then, new_otherwise))
}

fn while_stmt(state: LoaderState, ctx: ModuleMaps, cond: ExprNode, body: BlockNode,
              span: SourceSpan) StmtNode {
    let new_cond = rebuild_expr(state, ctx, cond)
    let new_body = rebuild_block(state, ctx, body)
    return StmtNode(span: span, kind: StmtKind.While(new_cond, new_body))
}

fn rebuild_stmt(state: LoaderState, ctx: ModuleMaps, stmt: StmtNode) StmtNode {
    let span = stamp_span(stmt.span, ctx.source)
    return match stmt.kind {
        StmtKind.Binding(name, annotation, mutable, expr) =>
            binding_stmt(state, ctx, name, annotation, mutable, expr, stmt.span, span),
        StmtKind.Assign(name, expr) => assign_stmt(state, ctx, name, expr, span),
        StmtKind.IndexAssign(base, index, rhs) => index_assign_stmt(state, ctx, base, index, rhs, span),
        StmtKind.Return(value) => return_stmt(state, ctx, value, span),
        StmtKind.ExprStmt(expr) => expr_stmt(state, ctx, expr, span),
        StmtKind.Block(block) => StmtNode(span: span, kind: StmtKind.Block(rebuild_block(state, ctx, block))),
        StmtKind.If(cond, then_block, otherwise) =>
            if_stmt(state, ctx, cond, then_block, otherwise, span),
        StmtKind.While(cond, body) => while_stmt(state, ctx, cond, body, span)
    }
}

fn rebuild_field_decl(ctx: ModuleMaps, field: FieldDeclNode) FieldDeclNode {
    return FieldDeclNode(name: field.name, ty: resolve_type_name(field.ty, ctx.types),
                         span: stamp_span(field.span, ctx.source))
}

fn rebuild_record_decl(mod: ModuleNode, ctx: ModuleMaps, decl: RecordDeclNode) RecordDeclNode {
    let fields: [FieldDeclNode] = []
    var i = 0
    while i < len(decl.fields) {
        push(fields, rebuild_field_decl(ctx, decl.fields[i]))
        i = i + 1
    }
    return RecordDeclNode(name: canonical_name(mod, decl.name), fields: fields,
                          span: stamp_span(decl.span, ctx.source), public: decl.public)
}

fn rebuild_variant(ctx: ModuleMaps, variant: VariantDeclNode) VariantDeclNode {
    let payload: [str] = []
    var i = 0
    while i < len(variant.payload) {
        push(payload, resolve_type_name(variant.payload[i], ctx.types))
        i = i + 1
    }
    return VariantDeclNode(name: variant.name, payload: payload, span: stamp_span(variant.span, ctx.source))
}

fn rebuild_enum_decl(mod: ModuleNode, ctx: ModuleMaps, decl: EnumDeclNode) EnumDeclNode {
    let variants: [VariantDeclNode] = []
    var i = 0
    while i < len(decl.variants) {
        push(variants, rebuild_variant(ctx, decl.variants[i]))
        i = i + 1
    }
    return EnumDeclNode(name: canonical_name(mod, decl.name), variants: variants,
                        span: stamp_span(decl.span, ctx.source), public: decl.public)
}

fn rebuild_param(state: LoaderState, ctx: ModuleMaps, param: ParamNode) ParamNode {
    check_value_name(state, param.name, param.span, ctx)
    return ParamNode(name: param.name, ty: resolve_type_name(param.ty, ctx.types),
                     span: stamp_span(param.span, ctx.source))
}

fn rebuild_function(state: LoaderState, mod: ModuleNode, ctx: ModuleMaps, func: FunctionNode) FunctionNode {
    let params: [ParamNode] = []
    var i = 0
    while i < len(func.params) {
        push(params, rebuild_param(state, ctx, func.params[i]))
        i = i + 1
    }
    let conditions = rebuild_exprs(state, ctx, func.conditions)
    let body = rebuild_block(state, ctx, func.body)
    return FunctionNode(name: canonical_name(mod, func.name), params: params,
                        return_type: resolve_type_name(func.return_type, ctx.types),
                        conditions: conditions, body: body,
                        span: stamp_span(func.span, ctx.source), public: func.public,
                        exported: func.exported, external: func.external)
}

fn rebuild_module(state: LoaderState, mod: ModuleNode, ctx: ModuleMaps) ProgramNode {
    let records: [RecordDeclNode] = []
    var i = 0
    while i < len(mod.ast.records) {
        push(records, rebuild_record_decl(mod, ctx, mod.ast.records[i]))
        i = i + 1
    }
    let enums: [EnumDeclNode] = []
    i = 0
    while i < len(mod.ast.enums) {
        push(enums, rebuild_enum_decl(mod, ctx, mod.ast.enums[i]))
        i = i + 1
    }
    let functions: [FunctionNode] = []
    i = 0
    while i < len(mod.ast.functions) {
        push(functions, rebuild_function(state, mod, ctx, mod.ast.functions[i]))
        i = i + 1
    }
    return ProgramNode(imports: [], records: records, enums: enums, functions: functions)
}

fn append_program(records: [RecordDeclNode], enums: [EnumDeclNode], functions: [FunctionNode],
                  program: ProgramNode) void {
    var i = 0
    while i < len(program.records) {
        push(records, program.records[i])
        i = i + 1
    }
    i = 0
    while i < len(program.enums) {
        push(enums, program.enums[i])
        i = i + 1
    }
    i = 0
    while i < len(program.functions) {
        push(functions, program.functions[i])
        i = i + 1
    }
}

fn failed_result(state: LoaderState) LoadResult {
    return LoadResult.Failed(LoadIssue(code: state.error_code[0], message: state.error_message[0],
                                      line: state.error_line[0], column: state.error_column[0],
                                      source: state.error_source[0]))
}

pub fn load(path: str) LoadResult {
    let state = LoaderState(directory: path_directory(path), separator: path_separator(path),
                            modules: [], status: [], error_code: [""], error_message: [""],
                            error_line: [0], error_column: [0], error_source: [""])
    let entry_name = path_stem(path)
    let root_index = load_module(state, entry_name, path, true, 0, 0, "")
    if has_error(state) {
        return failed_result(state)
    }
    if root_index < 0 {
        return failed_result(state)
    }
    var i = 0
    while i < len(state.modules) {
        validate_exports(state, state.modules[i])
        if has_error(state) {
            return failed_result(state)
        }
        i = i + 1
    }
    let records: [RecordDeclNode] = []
    let enums: [EnumDeclNode] = []
    let functions: [FunctionNode] = []
    i = 0
    while i < len(state.modules) {
        let mod = state.modules[i]
        let ctx = build_maps(state, mod)
        if has_error(state) {
            return failed_result(state)
        }
        let rebuilt = rebuild_module(state, mod, ctx)
        if has_error(state) {
            return failed_result(state)
        }
        append_program(records, enums, functions, rebuilt)
        i = i + 1
    }
    return LoadResult.Loaded(ProgramNode(imports: [], records: records, enums: enums, functions: functions))
}

fn print_load_issue(issue: LoadIssue) i64 {
    print(issue.source + ":" + int_to_str(issue.line) + ":" + int_to_str(issue.column)
          + ": error[" + issue.code + "]: " + issue.message)
    return 1
}

fn print_loaded(program: ProgramNode) i64 {
    print(render_program(program))
    return 0
}

fn load_file(path: str) i64 {
    return match load(path) {
        LoadResult.Loaded(program) => print_loaded(program),
        LoadResult.Failed(issue) => print_load_issue(issue)
    }
}

fn main() i64 {
    if argc() < 1 {
        print("usage: loader.x FILE")
        return 2
    }
    return load_file(arg(0))
}
