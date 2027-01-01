import lexer
import syntax

pub record ParseIssue(code: str, message: str, line: i64, column: i64)

pub enum ParseResult {
    Parsed(ProgramNode),
    Failed(ParseIssue)
}

record ParserState(tokens: [Token], position: [i64], error_code: [str], error_message: [str], error_line: [i64], error_column: [i64])

record TypeResult(ty: str, span: SourceSpan)

fn zero_span() SourceSpan {
    return SourceSpan(start: 0, end: 0, line: 0, column: 0, source: "")
}

fn join_spans(left: SourceSpan, right: SourceSpan) SourceSpan {
    return SourceSpan(start: left.start, end: right.end, line: left.line, column: left.column, source: left.source)
}

fn token_span(token: Token) SourceSpan {
    return SourceSpan(start: token.start, end: token.end, line: token.line, column: token.column, source: "")
}

fn empty_expr() ExprNode {
    return ExprNode(span: zero_span(), kind: ExprKind.IntLit(0))
}

fn empty_block() BlockNode {
    return BlockNode(statements: [], span: zero_span())
}

fn empty_stmt() StmtNode {
    return StmtNode(span: zero_span(), kind: StmtKind.Return(OptionalExpr.NoExpr))
}

fn empty_pattern() PatternNode {
    return PatternNode(span: zero_span(), kind: PatternKind.Wildcard)
}

fn empty_function(public: bool, exported: bool, external: bool) FunctionNode {
    return FunctionNode(name: "", params: [], return_type: "void", conditions: [], body: empty_block(), span: zero_span(), public: public, exported: exported, external: external)
}

fn empty_record(public: bool) RecordDeclNode {
    return RecordDeclNode(name: "", fields: [], span: zero_span(), public: public)
}

fn empty_enum(public: bool) EnumDeclNode {
    return EnumDeclNode(name: "", variants: [], span: zero_span(), public: public)
}

fn empty_program() ProgramNode {
    return ProgramNode(imports: [], records: [], enums: [], functions: [])
}

fn current(state: ParserState) Token {
    let index = state.position[0]
    if index < len(state.tokens) {
        return state.tokens[index]
    }
    return state.tokens[len(state.tokens) - 1]
}

fn token_at(state: ParserState, offset: i64) Token {
    let index = state.position[0] + offset
    if index < len(state.tokens) {
        return state.tokens[index]
    }
    return state.tokens[len(state.tokens) - 1]
}

fn has_error(state: ParserState) bool {
    return state.error_code[0] != ""
}

fn fail_span(state: ParserState, code: str, message: str, span: SourceSpan) void {
    if state.error_code[0] == "" {
        state.error_code[0] = code
        state.error_message[0] = message
        state.error_line[0] = span.line
        state.error_column[0] = span.column
    }
}

fn fail(state: ParserState, code: str, message: str, token: Token) void {
    fail_span(state, code, message, token_span(token))
}

fn advance(state: ParserState) Token {
    let token = current(state)
    if token.kind != "EOF" {
        state.position[0] = state.position[0] + 1
    }
    return token
}

fn check(state: ParserState, kind: str) bool {
    return current(state).kind == kind
}

fn accept(state: ParserState, kind: str) bool {
    if check(state, kind) {
        advance(state)
        return true
    }
    return false
}

fn expect(state: ParserState, kind: str) Token {
    if check(state, kind) {
        return advance(state)
    }
    let token = current(state)
    fail(state, "X-PARSE-EXPECTED", "expected " + display_kind(kind) + ", found " + display_kind(token.kind), token)
    return token
}

fn display_kind(kind: str) str {
    if kind == "ident" {
        return "IDENT"
    } else if kind == "int" {
        return "INT"
    } else if kind == "str" {
        return "STRING"
    }
    return kind
}

fn parse_integer(state: ParserState, token: Token) i64 {
    var value = 0
    var i = 0
    while i < len(token.text) {
        let digit = ord(char_at(token.text, i)) - 48
        if value > 922337203685477580 or (value == 922337203685477580 and digit > 7) {
            fail(state, "X-INT-RANGE", "integer literal is outside i64", token)
            return 0
        }
        value = value * 10 + digit
        i = i + 1
    }
    return value
}

fn precedence(kind: str) i64 {
    if kind == "or" {
        return 1
    } else if kind == "and" {
        return 2
    } else if kind == "==" or kind == "!=" or kind == "<" or kind == "<="
        or kind == ">" or kind == ">=" {
        return 3
    } else if kind == "+" or kind == "-" {
        return 4
    } else if kind == "*" or kind == "/" or kind == "%" {
        return 5
    }
    return 0
}

fn parse_type(state: ParserState) TypeResult {
    if check(state, "[") {
        let opening = advance(state)
        let inner = parse_type(state)
        if has_error(state) {
            return TypeResult(ty: "", span: zero_span())
        }
        let closing = expect(state, "]")
        if has_error(state) {
            return TypeResult(ty: "", span: zero_span())
        }
        return TypeResult(ty: "[" + inner.ty + "]", span: join_spans(token_span(opening), token_span(closing)))
    }
    let token = advance(state)
    if token.kind == "i64" or token.kind == "bool" or token.kind == "str"
        or token.kind == "void" or token.kind == "ident" {
        return TypeResult(ty: token.text, span: token_span(token))
    }
    fail(state, "X-PARSE-TYPE", "expected a type, found " + display_kind(token.kind), token)
    return TypeResult(ty: "", span: token_span(token))
}

fn parse_comma_exprs(state: ParserState, closing: str, trailing: bool) [ExprNode] {
    let items: [ExprNode] = []
    if check(state, closing) {
        return items
    }
    var more = true
    while more and not has_error(state) {
        let item = parse_expression(state, 1)
        if has_error(state) {
            return items
        }
        push(items, item)
        if not accept(state, ",") {
            more = false
        } else if trailing and check(state, closing) {
            more = false
        }
    }
    return items
}

fn parse_record_literal(state: ParserState, name: Token) ExprNode {
    expect(state, "(")
    if has_error(state) {
        return empty_expr()
    }
    let fields: [FieldInitNode] = []
    var more = true
    while more and not has_error(state) {
        let field_name = expect(state, "ident")
        if has_error(state) {
            return empty_expr()
        }
        expect(state, ":")
        if has_error(state) {
            return empty_expr()
        }
        let expr = parse_expression(state, 1)
        if has_error(state) {
            return empty_expr()
        }
        push(fields, FieldInitNode(name: field_name.text, expr: expr,
                                   span: join_spans(token_span(field_name), expr.span)))
        if not accept(state, ",") {
            more = false
        } else if check(state, ")") {
            more = false
        }
    }
    let closing = expect(state, ")")
    if has_error(state) {
        return empty_expr()
    }
    return ExprNode(span: join_spans(token_span(name), token_span(closing)),
                    kind: ExprKind.RecordLit(name.text, fields))
}

fn parse_pattern(state: ParserState) PatternNode {
    let token = current(state)
    if token.kind != "ident" {
        fail(state, "X-PARSE-PATTERN", "expected a pattern", token)
        return empty_pattern()
    }
    advance(state)
    if token.text == "_" {
        return PatternNode(span: token_span(token), kind: PatternKind.Wildcard)
    }
    if not accept(state, ".") {
        return PatternNode(span: token_span(token), kind: PatternKind.Bind(token.text))
    }
    let variant = expect(state, "ident")
    if has_error(state) {
        return empty_pattern()
    }
    let args: [PatternNode] = []
    var end_span = token_span(variant)
    if accept(state, "(") {
        if not check(state, ")") {
            var more = true
            while more and not has_error(state) {
                let arg = parse_pattern(state)
                if has_error(state) {
                    return empty_pattern()
                }
                push(args, arg)
                if not accept(state, ",") {
                    more = false
                }
            }
        }
        let closing = expect(state, ")")
        if has_error(state) {
            return empty_pattern()
        }
        end_span = token_span(closing)
    }
    return PatternNode(span: join_spans(token_span(token), end_span),
                       kind: PatternKind.Variant(token.text, variant.text, args))
}

fn parse_arm(state: ParserState) MatchArmNode {
    let pattern = parse_pattern(state)
    if has_error(state) {
        return MatchArmNode(pattern: empty_pattern(), body: empty_expr(), span: zero_span())
    }
    expect(state, "=>")
    if has_error(state) {
        return MatchArmNode(pattern: empty_pattern(), body: empty_expr(), span: zero_span())
    }
    let body = parse_expression(state, 1)
    if has_error(state) {
        return MatchArmNode(pattern: empty_pattern(), body: empty_expr(), span: zero_span())
    }
    return MatchArmNode(pattern: pattern, body: body, span: join_spans(pattern.span, body.span))
}

fn parse_match_expression(state: ParserState) ExprNode {
    let start = expect(state, "match")
    let scrutinee = parse_expression(state, 1)
    if has_error(state) {
        return empty_expr()
    }
    expect(state, "{")
    if has_error(state) {
        return empty_expr()
    }
    if check(state, "}") {
        fail(state, "X-PARSE-MATCH", "match needs at least one arm", current(state))
        return empty_expr()
    }
    let arms: [MatchArmNode] = []
    var more = true
    while more and not has_error(state) {
        let arm = parse_arm(state)
        if has_error(state) {
            return empty_expr()
        }
        push(arms, arm)
        if not accept(state, ",") {
            more = false
        } else if check(state, "}") {
            more = false
        }
    }
    let closing = expect(state, "}")
    if has_error(state) {
        return empty_expr()
    }
    return ExprNode(span: join_spans(token_span(start), token_span(closing)),
                    kind: ExprKind.Match(scrutinee, arms))
}

fn parse_postfix(state: ParserState, expression: ExprNode) ExprNode {
    var current_expr = expression
    var looping = true
    while looping and not has_error(state) {
        if accept(state, ".") {
            let name = expect(state, "ident")
            if has_error(state) {
                return current_expr
            }
            current_expr = ExprNode(span: join_spans(current_expr.span, token_span(name)),
                                    kind: ExprKind.Member(current_expr, name.text))
        } else if accept(state, "(") {
            let args = parse_comma_exprs(state, ")", false)
            if has_error(state) {
                return current_expr
            }
            let closing = expect(state, ")")
            if has_error(state) {
                return current_expr
            }
            current_expr = ExprNode(span: join_spans(current_expr.span, token_span(closing)),
                                    kind: ExprKind.Call(current_expr, args))
        } else if accept(state, "[") {
            let index = parse_expression(state, 1)
            if has_error(state) {
                return current_expr
            }
            let closing = expect(state, "]")
            if has_error(state) {
                return current_expr
            }
            current_expr = ExprNode(span: join_spans(current_expr.span, token_span(closing)),
                                    kind: ExprKind.Index(current_expr, index))
        } else {
            looping = false
        }
    }
    return current_expr
}

fn parse_primary(state: ParserState) ExprNode {
    let token = current(state)
    if token.kind == "int" {
        advance(state)
        let value = parse_integer(state, token)
        if has_error(state) {
            return empty_expr()
        }
        return ExprNode(span: token_span(token), kind: ExprKind.IntLit(value))
    }
    if token.kind == "true" or token.kind == "false" {
        advance(state)
        return ExprNode(span: token_span(token), kind: ExprKind.BoolLit(token.kind == "true"))
    }
    if token.kind == "str" {
        advance(state)
        return ExprNode(span: token_span(token), kind: ExprKind.StrLit(token.text))
    }
    if token.kind == "[" {
        advance(state)
        let elements = parse_comma_exprs(state, "]", true)
        if has_error(state) {
            return empty_expr()
        }
        let closing = expect(state, "]")
        if has_error(state) {
            return empty_expr()
        }
        return parse_postfix(state, ExprNode(span: join_spans(token_span(token), token_span(closing)),
                                             kind: ExprKind.ArrayLit(elements)))
    }
    if token.kind == "match" {
        let expression = parse_match_expression(state)
        if has_error(state) {
            return empty_expr()
        }
        return parse_postfix(state, expression)
    }
    if token.kind == "ident" {
        advance(state)
        if check(state, "(") and token_at(state, 1).kind == "ident" and token_at(state, 2).kind == ":" {
            let literal = parse_record_literal(state, token)
            if has_error(state) {
                return empty_expr()
            }
            return parse_postfix(state, literal)
        }
        return parse_postfix(state, ExprNode(span: token_span(token), kind: ExprKind.Name(token.text)))
    }
    if token.kind == "(" {
        advance(state)
        let expression = parse_expression(state, 1)
        if has_error(state) {
            return empty_expr()
        }
        expect(state, ")")
        if has_error(state) {
            return empty_expr()
        }
        return parse_postfix(state, expression)
    }
    fail(state, "X-PARSE-EXPRESSION", "expected an expression, found " + display_kind(token.kind), token)
    return empty_expr()
}

fn parse_unary(state: ParserState) ExprNode {
    let token = current(state)
    if token.kind == "-" or token.kind == "not" {
        advance(state)
        let operand = parse_unary(state)
        if has_error(state) {
            return empty_expr()
        }
        return ExprNode(span: join_spans(token_span(token), operand.span),
                        kind: ExprKind.Unary(token.kind, operand))
    }
    return parse_primary(state)
}

fn parse_expression(state: ParserState, minimum: i64) ExprNode {
    var left = parse_unary(state)
    if has_error(state) {
        return empty_expr()
    }
    while precedence(current(state).kind) >= minimum {
        let operator = advance(state)
        let right = parse_expression(state, precedence(operator.kind) + 1)
        if has_error(state) {
            return empty_expr()
        }
        left = ExprNode(span: join_spans(left.span, right.span),
                        kind: ExprKind.Binary(operator.kind, left, right))
    }
    return left
}

fn parse_param(state: ParserState) ParamNode {
    let name = expect(state, "ident")
    if has_error(state) {
        return ParamNode(name: "", ty: "", span: zero_span())
    }
    expect(state, ":")
    if has_error(state) {
        return ParamNode(name: "", ty: "", span: zero_span())
    }
    let ty = parse_type(state)
    if has_error(state) {
        return ParamNode(name: "", ty: "", span: zero_span())
    }
    return ParamNode(name: name.text, ty: ty.ty, span: join_spans(token_span(name), ty.span))
}

fn invalid_assignment(state: ParserState, span: SourceSpan) StmtNode {
    fail_span(state, "X-PARSE-ASSIGN", "assignment target must be a name or array index", span)
    return empty_stmt()
}

fn parse_if(state: ParserState) StmtNode {
    let start = expect(state, "if")
    let cond = parse_expression(state, 1)
    if has_error(state) {
        return empty_stmt()
    }
    let then_block = parse_block(state)
    if has_error(state) {
        return empty_stmt()
    }
    var otherwise = OptionalBlock.NoBlock
    var end_span = then_block.span
    if accept(state, "else") {
        if check(state, "if") {
            let nested = parse_if(state)
            if has_error(state) {
                return empty_stmt()
            }
            otherwise = OptionalBlock.SomeBlock(BlockNode(statements: [nested], span: nested.span))
            end_span = nested.span
        } else if check(state, "{") {
            let block = parse_block(state)
            if has_error(state) {
                return empty_stmt()
            }
            otherwise = OptionalBlock.SomeBlock(block)
            end_span = block.span
        } else {
            fail(state, "X-PARSE-ELSE", "expected '{' or 'if' after else", current(state))
            return empty_stmt()
        }
    }
    return StmtNode(span: join_spans(token_span(start), end_span),
                    kind: StmtKind.If(cond, then_block, otherwise))
}

fn parse_statement(state: ParserState) StmtNode {
    let token = current(state)
    if token.kind == "let" or token.kind == "var" {
        advance(state)
        let name = expect(state, "ident")
        if has_error(state) {
            return empty_stmt()
        }
        var annotation = OptionalType.NoType
        if accept(state, ":") {
            let ty = parse_type(state)
            if has_error(state) {
                return empty_stmt()
            }
            annotation = OptionalType.SomeType(ty.ty)
        }
        expect(state, "=")
        if has_error(state) {
            return empty_stmt()
        }
        let expr = parse_expression(state, 1)
        if has_error(state) {
            return empty_stmt()
        }
        return StmtNode(span: join_spans(token_span(token), expr.span),
                        kind: StmtKind.Binding(name.text, annotation, token.kind == "var", expr))
    }
    if token.kind == "return" {
        advance(state)
        let kind = current(state).kind
        if kind == "}" or kind == ";" or kind == "EOF" {
            return StmtNode(span: token_span(token), kind: StmtKind.Return(OptionalExpr.NoExpr))
        }
        let expr = parse_expression(state, 1)
        if has_error(state) {
            return empty_stmt()
        }
        return StmtNode(span: join_spans(token_span(token), expr.span),
                        kind: StmtKind.Return(OptionalExpr.SomeExpr(expr)))
    }
    if token.kind == "if" {
        return parse_if(state)
    }
    if token.kind == "while" {
        advance(state)
        let cond = parse_expression(state, 1)
        if has_error(state) {
            return empty_stmt()
        }
        let body = parse_block(state)
        if has_error(state) {
            return empty_stmt()
        }
        return StmtNode(span: join_spans(token_span(token), body.span),
                        kind: StmtKind.While(cond, body))
    }
    let expr = parse_expression(state, 1)
    if has_error(state) {
        return empty_stmt()
    }
    if accept(state, "=") {
        let rhs = parse_expression(state, 1)
        if has_error(state) {
            return empty_stmt()
        }
        let span = join_spans(expr.span, rhs.span)
        return match expr.kind {
            ExprKind.Name(name) => StmtNode(span: span, kind: StmtKind.Assign(name, rhs)),
            ExprKind.Index(base, index) => StmtNode(span: span, kind: StmtKind.IndexAssign(base, index, rhs)),
            _ => invalid_assignment(state, expr.span)
        }
    }
    return StmtNode(span: expr.span, kind: StmtKind.ExprStmt(expr))
}

fn parse_block(state: ParserState) BlockNode {
    let start = expect(state, "{")
    if has_error(state) {
        return empty_block()
    }
    let statements: [StmtNode] = []
    while not check(state, "}") {
        if check(state, "EOF") {
            fail(state, "X-PARSE-BLOCK", "expected '}' before end of file", current(state))
            return empty_block()
        }
        if accept(state, ";") {
        } else {
            let statement = parse_statement(state)
            if has_error(state) {
                return empty_block()
            }
            push(statements, statement)
            accept(state, ";")
        }
    }
    let closing = expect(state, "}")
    if has_error(state) {
        return empty_block()
    }
    return BlockNode(statements: statements, span: join_spans(token_span(start), token_span(closing)))
}

fn parse_function(state: ParserState, public: bool, exported: bool, external: bool) FunctionNode {
    let start = expect(state, "fn")
    let name = expect(state, "ident")
    if has_error(state) {
        return empty_function(public, exported, external)
    }
    expect(state, "(")
    if has_error(state) {
        return empty_function(public, exported, external)
    }
    let params: [ParamNode] = []
    if not check(state, ")") {
        var more = true
        while more and not has_error(state) {
            let param = parse_param(state)
            if has_error(state) {
                return empty_function(public, exported, external)
            }
            push(params, param)
            if not accept(state, ",") {
                more = false
            }
        }
    }
    expect(state, ")")
    if has_error(state) {
        return empty_function(public, exported, external)
    }
    let return_type = parse_type(state)
    if has_error(state) {
        return empty_function(public, exported, external)
    }
    if external {
        if check(state, "requires") {
            fail(state, "X-PARSE-EXTERN", "extern fn cannot have requires clauses", current(state))
            return empty_function(public, exported, external)
        }
        return FunctionNode(name: name.text, params: params, return_type: return_type.ty,
                            conditions: [], body: empty_block(),
                            span: join_spans(token_span(start), return_type.span),
                            public: public, exported: exported, external: true)
    }
    let conditions: [ExprNode] = []
    while accept(state, "requires") and not has_error(state) {
        let condition = parse_expression(state, 1)
        if has_error(state) {
            return empty_function(public, exported, external)
        }
        push(conditions, condition)
    }
    let body = parse_block(state)
    if has_error(state) {
        return empty_function(public, exported, external)
    }
    return FunctionNode(name: name.text, params: params, return_type: return_type.ty,
                        conditions: conditions, body: body,
                        span: join_spans(token_span(start), body.span), public: public,
                        exported: exported, external: false)
}

fn parse_record(state: ParserState, public: bool) RecordDeclNode {
    let start = expect(state, "record")
    let name = expect(state, "ident")
    if has_error(state) {
        return empty_record(public)
    }
    expect(state, "(")
    if has_error(state) {
        return empty_record(public)
    }
    if check(state, ")") {
        fail(state, "X-PARSE-RECORD", "record needs at least one field", current(state))
        return empty_record(public)
    }
    let fields: [FieldDeclNode] = []
    var more = true
    while more and not has_error(state) {
        let field_name = expect(state, "ident")
        if has_error(state) {
            return empty_record(public)
        }
        expect(state, ":")
        if has_error(state) {
            return empty_record(public)
        }
        let ty = parse_type(state)
        if has_error(state) {
            return empty_record(public)
        }
        push(fields, FieldDeclNode(name: field_name.text, ty: ty.ty,
                                   span: join_spans(token_span(field_name), ty.span)))
        if not accept(state, ",") {
            more = false
        } else if check(state, ")") {
            more = false
        }
    }
    let closing = expect(state, ")")
    if has_error(state) {
        return empty_record(public)
    }
    return RecordDeclNode(name: name.text, fields: fields,
                          span: join_spans(token_span(start), token_span(closing)), public: public)
}

fn parse_enum(state: ParserState, public: bool) EnumDeclNode {
    let start = expect(state, "enum")
    let name = expect(state, "ident")
    if has_error(state) {
        return empty_enum(public)
    }
    expect(state, "{")
    if has_error(state) {
        return empty_enum(public)
    }
    if check(state, "}") {
        fail(state, "X-PARSE-ENUM", "enum needs at least one variant", current(state))
        return empty_enum(public)
    }
    let variants: [VariantDeclNode] = []
    var more = true
    while more and not has_error(state) {
        let variant_name = expect(state, "ident")
        if has_error(state) {
            return empty_enum(public)
        }
        var payload: [str] = []
        var end_span = token_span(variant_name)
        if accept(state, "(") {
            if not check(state, ")") {
                var payload_more = true
                while payload_more and not has_error(state) {
                    let ty = parse_type(state)
                    if has_error(state) {
                        return empty_enum(public)
                    }
                    push(payload, ty.ty)
                    end_span = ty.span
                    if not accept(state, ",") {
                        payload_more = false
                    }
                }
            }
            let closing = expect(state, ")")
            if has_error(state) {
                return empty_enum(public)
            }
            end_span = token_span(closing)
        }
        push(variants, VariantDeclNode(name: variant_name.text, payload: payload,
                                       span: join_spans(token_span(variant_name), end_span)))
        if not accept(state, ",") {
            more = false
        } else if check(state, "}") {
            more = false
        }
    }
    let closing = expect(state, "}")
    if has_error(state) {
        return empty_enum(public)
    }
    return EnumDeclNode(name: name.text, variants: variants,
                        span: join_spans(token_span(start), token_span(closing)), public: public)
}

fn parse_program_node(state: ParserState) ProgramNode {
    let imports: [ImportNode] = []
    let records: [RecordDeclNode] = []
    let enums: [EnumDeclNode] = []
    let functions: [FunctionNode] = []
    var seen_declaration = false
    while not check(state, "EOF") and not has_error(state) {
        if check(state, "import") {
            if seen_declaration {
                fail(state, "X-PARSE-IMPORT", "imports must appear before declarations", current(state))
                return empty_program()
            }
            let start = advance(state)
            let name = expect(state, "ident")
            if has_error(state) {
                return empty_program()
            }
            push(imports, ImportNode(name: name.text, span: join_spans(token_span(start), token_span(name))))
        } else {
            seen_declaration = true
            var public = false
            if accept(state, "pub") {
                public = true
            }
            var exported = false
            if accept(state, "export") {
                exported = true
                public = true
            }
            var external = false
            if accept(state, "extern") {
                external = true
            }
            if exported or external {
                if not check(state, "fn") {
                    fail(state, "X-PARSE-TOP", "expected fn after export or extern", current(state))
                    return empty_program()
                }
                let item = parse_function(state, public, exported, external)
                if has_error(state) {
                    return empty_program()
                }
                push(functions, item)
            } else if check(state, "fn") {
                let item = parse_function(state, public, false, false)
                if has_error(state) {
                    return empty_program()
                }
                push(functions, item)
            } else if check(state, "record") {
                let item = parse_record(state, public)
                if has_error(state) {
                    return empty_program()
                }
                push(records, item)
            } else if check(state, "enum") {
                let item = parse_enum(state, public)
                if has_error(state) {
                    return empty_program()
                }
                push(enums, item)
            } else {
                fail(state, "X-PARSE-TOP", "expected an import, fn, record or enum declaration",
                     current(state))
                return empty_program()
            }
        }
    }
    return ProgramNode(imports: imports, records: records, enums: enums, functions: functions)
}

pub fn parse(tokens: [Token]) ParseResult {
    let state = ParserState(tokens: tokens, position: [0], error_code: [""], error_message: [""],
                            error_line: [0], error_column: [0])
    let program = parse_program_node(state)
    if state.error_code[0] != "" {
        return ParseResult.Failed(ParseIssue(code: state.error_code[0], message: state.error_message[0],
                                             line: state.error_line[0], column: state.error_column[0]))
    }
    return ParseResult.Parsed(program)
}

fn print_lex_issue(path: str, issue: LexIssue) i64 {
    print(path + ":" + int_to_str(issue.line) + ":" + int_to_str(issue.column)
          + ": error[" + issue.code + "]: " + issue.message)
    return 1
}

fn print_parse_issue(path: str, issue: ParseIssue) i64 {
    print(path + ":" + int_to_str(issue.line) + ":" + int_to_str(issue.column)
          + ": error[" + issue.code + "]: " + issue.message)
    return 1
}

fn print_program(program: ProgramNode) i64 {
    print(render_program(program))
    return 0
}

fn parse_tokens(path: str, tokens: [Token]) i64 {
    return match parse(tokens) {
        ParseResult.Parsed(program) => print_program(program),
        ParseResult.Failed(issue) => print_parse_issue(path, issue)
    }
}

fn parse_file(path: str) i64 {
    let source = read_file(path)
    return match tokenize(source) {
        LexResult.Tokens(tokens) => parse_tokens(path, tokens),
        LexResult.Failed(issue) => print_lex_issue(path, issue)
    }
}

fn main() i64 {
    if argc() < 1 {
        print("usage: parser.x FILE")
        return 2
    }
    return parse_file(arg(0))
}
