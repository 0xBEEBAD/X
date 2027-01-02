import bigint

// Python profile runtime: source -> lines -> AST -> evaluation.
// Supported: ints (arbitrary precision), bool, str, None; print/len/str calls;
// assignment, if/elif/else, while, pass; + - * // % **, unary + - not,
// comparisons (including chains), and/or with short-circuit operand return.

record Line(indent: i64, code: str)

enum Expr {
    IntLit(str),
    StrLit(str),
    BoolLit(bool),
    NoneLit,
    Name(str),
    Unary(str, Expr),
    Pow(Expr, Expr),
    BinChain(Expr, [str], [Expr]),
    Compare(Expr, [str], [Expr]),
    BoolChain(str, Expr, [Expr]),
    Call(str, [Expr])
}

enum Stmt {
    Pass,
    Assign(str, Expr),
    ExprStmt(Expr),
    If(Expr, [Stmt], [Stmt]),
    While(Expr, [Stmt])
}

enum PyVal {
    PyInt(Big),
    PyBool(bool),
    PyStr(str),
    PyNone
}

record PyEnv(names: [str], vals: [PyVal])

record State(env: PyEnv, bad: [i64], msg: [str])

record Scan(text: str, pos: [i64], bad: [i64], msg: [str])

// ---------- character helpers ----------

fn is_space(ch: str) bool {
    if ch == " " {
        return true
    }
    if ch == "\t" {
        return true
    }
    if ch == "\r" {
        return true
    }
    return false
}

fn is_digit(ch: str) bool {
    let c = ord(ch)
    return c >= 48 and c <= 57
}

fn is_ident_start(ch: str) bool {
    let c = ord(ch)
    if c >= 65 and c <= 90 {
        return true
    }
    if c >= 97 and c <= 122 {
        return true
    }
    return c == 95
}

fn is_ident_char(ch: str) bool {
    if is_ident_start(ch) {
        return true
    }
    return is_digit(ch)
}

fn trim_left(text: str) str {
    let n = len(text)
    var i = 0
    while i < n and is_space(char_at(text, i)) {
        i = i + 1
    }
    if i == 0 {
        return text
    }
    return substring(text, i, n)
}

fn trim_right(text: str) str {
    var n = len(text)
    while n > 0 and is_space(char_at(text, n - 1)) {
        n = n - 1
    }
    if n == len(text) {
        return text
    }
    return substring(text, 0, n)
}

fn trim_text(text: str) str {
    return trim_right(trim_left(text))
}

fn scan_ident_end(text: str, start: i64) i64 {
    let n = len(text)
    var i = start
    while i < n and is_ident_char(char_at(text, i)) {
        i = i + 1
    }
    return i
}

fn starts_keyword(code: str, keyword: str) bool {
    let k = len(keyword)
    if len(code) < k {
        return false
    }
    if substring(code, 0, k) != keyword {
        return false
    }
    if len(code) == k {
        return true
    }
    return not is_ident_char(char_at(code, k))
}

// ---------- source lines ----------

// Remove a trailing comment that starts at '#' outside a string literal.
fn strip_comment(text: str) str {
    let n = len(text)
    var i = 0
    var quote = ""
    var cut = n
    var scanning = true
    while scanning and i < n {
        let ch = char_at(text, i)
        if quote != "" {
            if ch == "\\" {
                i = i + 2
            } else if ch == quote {
                quote = ""
                i = i + 1
            } else {
                i = i + 1
            }
        } else if ch == "#" {
            cut = i
            scanning = false
        } else if ch == "\"" or ch == "'" {
            quote = ch
            i = i + 1
        } else {
            i = i + 1
        }
    }
    return substring(text, 0, cut)
}

fn append_clean_line(lines: [Line], raw: str, bad: [i64], msg: [str]) void {
    let no_comment = strip_comment(raw)
    let trimmed = trim_right(no_comment)
    if trimmed == "" {
        return
    }
    let n = len(trimmed)
    var i = 0
    var indent = 0
    var scanning = true
    while scanning and i < n {
        let ch = char_at(trimmed, i)
        if ch == " " {
            indent = indent + 1
            i = i + 1
        } else if ch == "\t" {
            indent = indent + 4
            i = i + 1
        } else {
            scanning = false
        }
    }
    let code = substring(trimmed, i, n)
    push(lines, Line(indent: indent, code: code))
}

fn split_lines(source: str, bad: [i64], msg: [str]) [Line] {
    let lines: [Line] = []
    let n = len(source)
    var line_text = ""
    var i = 0
    while i < n {
        let ch = char_at(source, i)
        if ch == "\n" or ch == "\r" {
            append_clean_line(lines, line_text, bad, msg)
            line_text = ""
        } else {
            line_text = line_text + ch
        }
        i = i + 1
    }
    if len(line_text) > 0 {
        append_clean_line(lines, line_text, bad, msg)
    }
    return lines
}

// ---------- expression scanner ----------

fn scan_skip(scan: Scan) void {
    let n = len(scan.text)
    var i = scan.pos[0]
    while i < n and is_space(char_at(scan.text, i)) {
        i = i + 1
    }
    scan.pos[0] = i
}

fn scan_fail(scan: Scan, message: str) void {
    if scan.bad[0] == 0 {
        scan.bad[0] = 1
        scan.msg[0] = message
    }
}

fn accept_keyword(scan: Scan, keyword: str) bool {
    scan_skip(scan)
    let start = scan.pos[0]
    let end = scan_ident_end(scan.text, start)
    if end > start and substring(scan.text, start, end) == keyword {
        scan.pos[0] = end
        return true
    }
    return false
}

fn bool_chain_op(e: Expr) str {
    return match e {
        Expr.BoolChain(op, first, rest) => op,
        _ => ""
    }
}

fn bool_chain_first(e: Expr) Expr {
    return match e {
        Expr.BoolChain(op, first, rest) => first,
        _ => Expr.NoneLit
    }
}

fn bool_chain_rest(e: Expr) [Expr] {
    let empty: [Expr] = []
    return match e {
        Expr.BoolChain(op, first, rest) => rest,
        _ => empty
    }
}

fn append_bool(left: Expr, op: str, right: Expr) Expr {
    if bool_chain_op(left) == op {
        let parts = bool_chain_rest(left)
        push(parts, right)
        let first = bool_chain_first(left)
        return Expr.BoolChain(op, first, parts)
    }
    let single: [Expr] = []
    push(single, right)
    return Expr.BoolChain(op, left, single)
}

fn parse_bool(scan: Scan, min_prec: i64) Expr {
    var left = Expr.NoneLit
    if accept_keyword(scan, "not") {
        let operand = parse_bool(scan, 3)
        left = Expr.Unary("not", operand)
    } else {
        let first = parse_add(scan)
        if scan.bad[0] != 0 {
            return first
        }
        let ops: [str] = []
        let rights: [Expr] = []
        var comparing = true
        while comparing and scan.bad[0] == 0 {
            let op = match_cmp_op(scan)
            if op == "" {
                comparing = false
            } else {
                let right = parse_add(scan)
                push(ops, op)
                push(rights, right)
                if scan.bad[0] != 0 {
                    comparing = false
                }
            }
        }
        if len(ops) == 0 {
            left = first
        } else {
            left = Expr.Compare(first, ops, rights)
        }
    }
    if scan.bad[0] != 0 {
        return left
    }
    var looping = true
    while looping and scan.bad[0] == 0 {
        var matched = false
        if min_prec <= 2 {
            if accept_keyword(scan, "and") {
                matched = true
                let right = parse_bool(scan, 3)
                if scan.bad[0] == 0 {
                    left = append_bool(left, "and", right)
                }
            }
        }
        if not matched and min_prec <= 1 {
            if accept_keyword(scan, "or") {
                matched = true
                let right = parse_bool(scan, 2)
                if scan.bad[0] == 0 {
                    left = append_bool(left, "or", right)
                }
            }
        }
        if not matched {
            looping = false
        }
    }
    return left
}

fn match_cmp_op(scan: Scan) str {
    scan_skip(scan)
    let text = scan.text
    let n = len(text)
    let p = scan.pos[0]
    if p >= n {
        return ""
    }
    let ch = char_at(text, p)
    var two = ""
    if p + 1 < n {
        two = char_at(text, p + 1)
    }
    if ch == "<" {
        if two == "=" {
            scan.pos[0] = p + 2
            return "<="
        }
        scan.pos[0] = p + 1
        return "<"
    }
    if ch == ">" {
        if two == "=" {
            scan.pos[0] = p + 2
            return ">="
        }
        scan.pos[0] = p + 1
        return ">"
    }
    if ch == "=" and two == "=" {
        scan.pos[0] = p + 2
        return "=="
    }
    if ch == "!" and two == "=" {
        scan.pos[0] = p + 2
        return "!="
    }
    return ""
}

fn parse_add(scan: Scan) Expr {
    let first = parse_mul(scan)
    if scan.bad[0] != 0 {
        return first
    }
    let ops: [str] = []
    let rest: [Expr] = []
    var looping = true
    while looping and scan.bad[0] == 0 {
        scan_skip(scan)
        let text = scan.text
        let n = len(text)
        let p = scan.pos[0]
        var op = ""
        if p < n {
            let ch = char_at(text, p)
            if ch == "+" {
                op = "+"
                scan.pos[0] = p + 1
            } else if ch == "-" {
                op = "-"
                scan.pos[0] = p + 1
            }
        }
        if op == "" {
            looping = false
        } else {
            let right = parse_mul(scan)
            push(ops, op)
            push(rest, right)
            if scan.bad[0] != 0 {
                looping = false
            }
        }
    }
    if len(ops) == 0 {
        return first
    }
    return Expr.BinChain(first, ops, rest)
}

fn parse_mul(scan: Scan) Expr {
    let first = parse_unary(scan)
    if scan.bad[0] != 0 {
        return first
    }
    let ops: [str] = []
    let rest: [Expr] = []
    var looping = true
    while looping and scan.bad[0] == 0 {
        scan_skip(scan)
        let text = scan.text
        let n = len(text)
        let p = scan.pos[0]
        var op = ""
        if p < n {
            let ch = char_at(text, p)
            if ch == "*" {
                op = "*"
                scan.pos[0] = p + 1
            } else if ch == "%" {
                op = "%"
                scan.pos[0] = p + 1
            } else if ch == "/" {
                if p + 1 < n and char_at(text, p + 1) == "/" {
                    op = "//"
                    scan.pos[0] = p + 2
                } else {
                    scan_fail(scan, "true division is not supported")
                }
            }
        }
        if op == "" {
            looping = false
        } else {
            let right = parse_unary(scan)
            push(ops, op)
            push(rest, right)
            if scan.bad[0] != 0 {
                looping = false
            }
        }
    }
    if len(ops) == 0 {
        return first
    }
    return Expr.BinChain(first, ops, rest)
}

fn parse_unary(scan: Scan) Expr {
    scan_skip(scan)
    if scan.bad[0] != 0 {
        return Expr.NoneLit
    }
    let text = scan.text
    let n = len(text)
    let p = scan.pos[0]
    if p >= n {
        scan_fail(scan, "expected expression")
        return Expr.NoneLit
    }
    let ch = char_at(text, p)
    if ch == "-" or ch == "+" {
        scan.pos[0] = p + 1
        let operand = parse_unary(scan)
        return Expr.Unary(ch, operand)
    }
    var base = Expr.NoneLit
    if ch == "(" {
        scan.pos[0] = p + 1
        base = parse_bool(scan, 0)
        if scan.bad[0] != 0 {
            return base
        }
        scan_skip(scan)
        if scan.pos[0] >= n {
            scan_fail(scan, "expected ')'")
            return base
        }
        if char_at(text, scan.pos[0]) != ")" {
            scan_fail(scan, "expected ')'")
            return base
        }
        scan.pos[0] = scan.pos[0] + 1
    } else if ch == "'" or ch == "\"" {
        base = parse_string(scan)
    } else if is_digit(ch) {
        base = parse_number(scan)
    } else if is_ident_start(ch) {
        base = parse_name_call(scan)
    } else {
        scan_fail(scan, "unexpected character '" + ch + "'")
        return Expr.NoneLit
    }
    if scan.bad[0] != 0 {
        return base
    }
    scan_skip(scan)
    let q = scan.pos[0]
    if q + 1 < n and char_at(text, q) == "*" and char_at(text, q + 1) == "*" {
        scan.pos[0] = q + 2
        let exponent = parse_unary(scan)
        return Expr.Pow(base, exponent)
    }
    return base
}

fn parse_string(scan: Scan) Expr {
    let text = scan.text
    let n = len(text)
    let quote = char_at(text, scan.pos[0])
    var i = scan.pos[0] + 1
    var out = ""
    var done = false
    while not done and i < n {
        let ch = char_at(text, i)
        if ch == "\\" {
            if i + 1 >= n {
                scan_fail(scan, "unterminated string escape")
                i = n
            } else {
                let esc = char_at(text, i + 1)
                if esc == "n" {
                    out = out + "\n"
                } else if esc == "t" {
                    out = out + "\t"
                } else if esc == "r" {
                    out = out + "\r"
                } else if esc == "\\" {
                    out = out + "\\"
                } else if esc == "'" {
                    out = out + "'"
                } else if esc == "\"" {
                    out = out + "\""
                } else if esc == "0" {
                    out = out + "\0"
                } else {
                    out = out + "\\" + esc
                }
                i = i + 2
            }
        } else if ch == quote {
            i = i + 1
            done = true
        } else {
            out = out + ch
            i = i + 1
        }
    }
    if not done and scan.bad[0] == 0 {
        scan_fail(scan, "unterminated string literal")
        return Expr.NoneLit
    }
    scan.pos[0] = i
    return Expr.StrLit(out)
}

fn parse_number(scan: Scan) Expr {
    let text = scan.text
    let n = len(text)
    var i = scan.pos[0]
    var digits = ""
    var started = false
    var looping = true
    while looping and i < n {
        let ch = char_at(text, i)
        if is_digit(ch) {
            if started or ch != "0" {
                digits = digits + ch
                started = true
            }
            i = i + 1
        } else if ch == "_" {
            i = i + 1
        } else {
            looping = false
        }
    }
    if digits == "" {
        digits = "0"
    }
    scan.pos[0] = i
    return Expr.IntLit(digits)
}

fn parse_name_call(scan: Scan) Expr {
    let text = scan.text
    let start = scan.pos[0]
    let end = scan_ident_end(text, start)
    let name = substring(text, start, end)
    scan.pos[0] = end
    if name == "True" {
        return Expr.BoolLit(true)
    }
    if name == "False" {
        return Expr.BoolLit(false)
    }
    if name == "None" {
        return Expr.NoneLit
    }
    if name == "and" or name == "or" or name == "not" {
        scan_fail(scan, "unexpected keyword " + name)
        return Expr.NoneLit
    }
    scan_skip(scan)
    if scan.pos[0] < len(text) {
        if char_at(text, scan.pos[0]) == "(" {
            scan.pos[0] = scan.pos[0] + 1
            let args = parse_call_args(scan)
            return Expr.Call(name, args)
        }
    }
    return Expr.Name(name)
}

fn parse_call_args(scan: Scan) [Expr] {
    let args: [Expr] = []
    let text = scan.text
    scan_skip(scan)
    if scan.bad[0] != 0 {
        return args
    }
    if scan.pos[0] < len(text) {
        if char_at(text, scan.pos[0]) == ")" {
            scan.pos[0] = scan.pos[0] + 1
            return args
        }
    }
    var more = true
    while more and scan.bad[0] == 0 {
        let e = parse_bool(scan, 0)
        push(args, e)
        scan_skip(scan)
        if scan.bad[0] != 0 {
            more = false
        } else if scan.pos[0] >= len(text) {
            scan_fail(scan, "expected ')'")
            more = false
        } else if char_at(text, scan.pos[0]) == "," {
            scan.pos[0] = scan.pos[0] + 1
            scan_skip(scan)
            if scan.pos[0] < len(text) {
                if char_at(text, scan.pos[0]) == ")" {
                    scan.pos[0] = scan.pos[0] + 1
                    more = false
                }
            }
        } else if char_at(text, scan.pos[0]) == ")" {
            scan.pos[0] = scan.pos[0] + 1
            more = false
        } else {
            scan_fail(scan, "expected ',' or ')'")
            more = false
        }
    }
    return args
}

fn parse_expr(text: str, bad: [i64], msg: [str]) Expr {
    let scan = Scan(text: text, pos: [0], bad: [0], msg: [""])
    let e = parse_bool(scan, 0)
    scan_skip(scan)
    if scan.bad[0] == 0 and scan.pos[0] < len(text) {
        scan_fail(scan, "unexpected text: " + substring(text, scan.pos[0], len(text)))
    }
    if scan.bad[0] != 0 {
        bad[0] = 1
        if msg[0] == "" {
            msg[0] = scan.msg[0]
        }
    }
    return e
}

fn parse_arg_text(text: str, bad: [i64], msg: [str]) [Expr] {
    let args: [Expr] = []
    let scan = Scan(text: text, pos: [0], bad: [0], msg: [""])
    scan_skip(scan)
    var more = true
    while more and scan.bad[0] == 0 {
        if scan.pos[0] >= len(text) {
            more = false
        } else {
            let e = parse_bool(scan, 0)
            push(args, e)
            scan_skip(scan)
            if scan.bad[0] == 0 and scan.pos[0] < len(text) {
                if char_at(text, scan.pos[0]) == "," {
                    scan.pos[0] = scan.pos[0] + 1
                    scan_skip(scan)
                    if scan.pos[0] >= len(text) {
                        more = false
                    }
                } else {
                    more = false
                }
            } else {
                more = false
            }
        }
    }
    scan_skip(scan)
    if scan.bad[0] == 0 and scan.pos[0] < len(text) {
        scan_fail(scan, "unexpected text after arguments")
    }
    if scan.bad[0] != 0 {
        bad[0] = 1
        if msg[0] == "" {
            msg[0] = scan.msg[0]
        }
    }
    return args
}

// ---------- statement parser ----------

fn find_header_colon(code: str, start: i64) i64 {
    let n = len(code)
    var i = start
    var quote = ""
    var depth = 0
    while i < n {
        let ch = char_at(code, i)
        if quote != "" {
            if ch == "\\" {
                i = i + 2
            } else if ch == quote {
                quote = ""
                i = i + 1
            } else {
                i = i + 1
            }
        } else if ch == "\"" or ch == "'" {
            quote = ch
            i = i + 1
        } else if ch == "(" or ch == "[" or ch == "{" {
            depth = depth + 1
            i = i + 1
        } else if ch == ")" or ch == "]" or ch == "}" {
            depth = depth - 1
            i = i + 1
        } else if ch == ":" and depth == 0 {
            return i
        } else {
            i = i + 1
        }
    }
    return -1
}

fn split_semicolons(code: str) [str] {
    let parts: [str] = []
    let n = len(code)
    var start = 0
    var i = 0
    var quote = ""
    var depth = 0
    while i < n {
        let ch = char_at(code, i)
        if quote != "" {
            if ch == "\\" {
                i = i + 2
            } else if ch == quote {
                quote = ""
                i = i + 1
            } else {
                i = i + 1
            }
        } else if ch == "\"" or ch == "'" {
            quote = ch
            i = i + 1
        } else if ch == "(" or ch == "[" or ch == "{" {
            depth = depth + 1
            i = i + 1
        } else if ch == ")" or ch == "]" or ch == "}" {
            depth = depth - 1
            i = i + 1
        } else if ch == ";" and depth == 0 {
            push(parts, substring(code, start, i))
            start = i + 1
            i = i + 1
        } else {
            i = i + 1
        }
    }
    push(parts, substring(code, start, n))
    return parts
}

fn parse_simple(code: str, bad: [i64], msg: [str]) Stmt {
    if code == "pass" {
        return Stmt.Pass
    }
    if is_ident_start(char_at(code, 0)) {
        let name_end = scan_ident_end(code, 0)
        let name = substring(code, 0, name_end)
        var j = name_end
        while j < len(code) and is_space(char_at(code, j)) {
            j = j + 1
        }
        if j < len(code) and char_at(code, j) == "=" {
            var is_eq = true
            if j + 1 < len(code) and char_at(code, j + 1) == "=" {
                is_eq = false
            }
            if is_eq {
                let rhs_text = trim_text(substring(code, j + 1, len(code)))
                if rhs_text == "" {
                    bad[0] = 1
                    msg[0] = "expected expression after '='"
                    return Stmt.Pass
                }
                let rhs = parse_expr(rhs_text, bad, msg)
                return Stmt.Assign(name, rhs)
            }
        }
    }
    if starts_keyword(code, "print") {
        let rest = trim_text(substring(code, 5, len(code)))
        var use_stmt = true
        if len(rest) > 0 and char_at(rest, 0) == "(" {
            use_stmt = false
        }
        if use_stmt {
            var args: [Expr] = []
            if len(rest) > 0 {
                args = parse_arg_text(rest, bad, msg)
            }
            return Stmt.ExprStmt(Expr.Call("print", args))
        }
    }
    let expr = parse_expr(code, bad, msg)
    return Stmt.ExprStmt(expr)
}

fn parse_simple_line(code: str, bad: [i64], msg: [str]) [Stmt] {
    let stmts: [Stmt] = []
    let parts = split_semicolons(code)
    var i = 0
    while i < len(parts) and bad[0] == 0 {
        let part = trim_text(parts[i])
        if part != "" {
            push(stmts, parse_simple(part, bad, msg))
        }
        i = i + 1
    }
    if len(stmts) == 0 and bad[0] == 0 {
        bad[0] = 1
        msg[0] = "empty statement"
    }
    return stmts
}

fn parse_indented_body(lines: [Line], pos: [i64], bad: [i64], msg: [str], indent: i64) [Stmt] {
    let empty: [Stmt] = []
    if pos[0] >= len(lines) {
        bad[0] = 1
        msg[0] = "expected an indented block"
        return empty
    }
    let next = lines[pos[0]]
    if next.indent <= indent {
        bad[0] = 1
        msg[0] = "expected an indented block"
        return empty
    }
    let body = parse_block(lines, pos, bad, msg, next.indent)
    if len(body) == 0 and bad[0] == 0 {
        bad[0] = 1
        msg[0] = "expected an indented block"
    }
    return body
}

fn parse_else_body(lines: [Line], pos: [i64], bad: [i64], msg: [str], indent: i64) [Stmt] {
    let code = lines[pos[0]].code
    let empty: [Stmt] = []
    let colon = find_header_colon(code, 4)
    if colon < 0 {
        bad[0] = 1
        msg[0] = "expected ':' after else"
        return empty
    }
    let between = trim_text(substring(code, 4, colon))
    if between != "" {
        bad[0] = 1
        msg[0] = "unexpected text before ':' in else"
        return empty
    }
    let rest = trim_text(substring(code, colon + 1, len(code)))
    pos[0] = pos[0] + 1
    if rest != "" {
        return parse_simple_line(rest, bad, msg)
    }
    return parse_indented_body(lines, pos, bad, msg, indent)
}

fn parse_if_chain(lines: [Line], pos: [i64], bad: [i64], msg: [str], indent: i64) Stmt {
    let code = lines[pos[0]].code
    var keyword = "if"
    if starts_keyword(code, "elif") {
        keyword = "elif"
    }
    let kw_len = len(keyword)
    let colon = find_header_colon(code, kw_len)
    if colon < 0 {
        bad[0] = 1
        msg[0] = "expected ':' in " + keyword + " statement"
        return Stmt.Pass
    }
    let cond_text = trim_text(substring(code, kw_len, colon))
    if cond_text == "" {
        bad[0] = 1
        msg[0] = "expected condition after " + keyword
        return Stmt.Pass
    }
    let cond = parse_expr(cond_text, bad, msg)
    let rest = trim_text(substring(code, colon + 1, len(code)))
    pos[0] = pos[0] + 1
    var body: [Stmt] = []
    if bad[0] == 0 {
        if rest != "" {
            body = parse_simple_line(rest, bad, msg)
        } else {
            body = parse_indented_body(lines, pos, bad, msg, indent)
        }
    }
    var orelse: [Stmt] = []
    if bad[0] == 0 and pos[0] < len(lines) {
        let next_line = lines[pos[0]]
        if next_line.indent == indent {
            if starts_keyword(next_line.code, "elif") {
                let nested = parse_if_chain(lines, pos, bad, msg, indent)
                push(orelse, nested)
            } else if starts_keyword(next_line.code, "else") {
                orelse = parse_else_body(lines, pos, bad, msg, indent)
            }
        }
    }
    return Stmt.If(cond, body, orelse)
}

fn parse_while(lines: [Line], pos: [i64], bad: [i64], msg: [str], indent: i64) Stmt {
    let code = lines[pos[0]].code
    let colon = find_header_colon(code, 5)
    if colon < 0 {
        bad[0] = 1
        msg[0] = "expected ':' in while statement"
        return Stmt.Pass
    }
    let cond_text = trim_text(substring(code, 5, colon))
    if cond_text == "" {
        bad[0] = 1
        msg[0] = "expected condition after while"
        return Stmt.Pass
    }
    let cond = parse_expr(cond_text, bad, msg)
    let rest = trim_text(substring(code, colon + 1, len(code)))
    pos[0] = pos[0] + 1
    var body: [Stmt] = []
    if bad[0] == 0 {
        if rest != "" {
            body = parse_simple_line(rest, bad, msg)
        } else {
            body = parse_indented_body(lines, pos, bad, msg, indent)
        }
    }
    return Stmt.While(cond, body)
}

fn parse_stmt(lines: [Line], pos: [i64], bad: [i64], msg: [str], indent: i64) [Stmt] {
    let code = lines[pos[0]].code
    let out: [Stmt] = []
    if starts_keyword(code, "if") {
        push(out, parse_if_chain(lines, pos, bad, msg, indent))
        return out
    }
    if starts_keyword(code, "while") {
        push(out, parse_while(lines, pos, bad, msg, indent))
        return out
    }
    if starts_keyword(code, "elif") or starts_keyword(code, "else") {
        bad[0] = 1
        msg[0] = "unexpected " + code
        return out
    }
    pos[0] = pos[0] + 1
    let simple = parse_simple_line(code, bad, msg)
    var i = 0
    while i < len(simple) {
        push(out, simple[i])
        i = i + 1
    }
    return out
}

fn parse_block(lines: [Line], pos: [i64], bad: [i64], msg: [str], indent: i64) [Stmt] {
    let stmts: [Stmt] = []
    var looping = true
    while looping and bad[0] == 0 and pos[0] < len(lines) {
        let line = lines[pos[0]]
        if line.indent < indent {
            looping = false
        } else if line.indent > indent {
            bad[0] = 1
            msg[0] = "unexpected indent"
        } else {
            let produced = parse_stmt(lines, pos, bad, msg, indent)
            var k = 0
            while k < len(produced) {
                push(stmts, produced[k])
                k = k + 1
            }
        }
    }
    return stmts
}

// ---------- values ----------

fn is_truthy(v: PyVal) bool {
    return match v {
        PyVal.PyNone => false,
        PyVal.PyBool(b) => b,
        PyVal.PyStr(s) => len(s) > 0,
        PyVal.PyInt(n) => not big_is_zero(n)
    }
}

fn bool_text(b: bool) str {
    if b {
        return "True"
    }
    return "False"
}

fn value_text(v: PyVal) str {
    return match v {
        PyVal.PyNone => "None",
        PyVal.PyBool(b) => bool_text(b),
        PyVal.PyStr(s) => s,
        PyVal.PyInt(n) => big_to_text(n)
    }
}

fn bool_big(b: bool) Big {
    if b {
        return big_from_i64(1)
    }
    return big_zero()
}

fn is_numeric(v: PyVal) bool {
    return match v {
        PyVal.PyInt(n) => true,
        PyVal.PyBool(b) => true,
        PyVal.PyStr(s) => false,
        PyVal.PyNone => false
    }
}

fn is_string(v: PyVal) bool {
    return match v {
        PyVal.PyStr(s) => true,
        _ => false
    }
}

fn is_none(v: PyVal) bool {
    return match v {
        PyVal.PyNone => true,
        _ => false
    }
}

fn value_string(v: PyVal) str {
    return match v {
        PyVal.PyStr(s) => s,
        _ => ""
    }
}

fn value_big(v: PyVal) Big {
    return match v {
        PyVal.PyInt(n) => n,
        PyVal.PyBool(b) => bool_big(b),
        _ => big_zero()
    }
}

fn str_cmp(a: str, b: str) i64 {
    let na = len(a)
    let nb = len(b)
    var n = na
    if nb < n {
        n = nb
    }
    var i = 0
    while i < n {
        let ca = ord(char_at(a, i))
        let cb = ord(char_at(b, i))
        if ca < cb {
            return -1
        }
        if ca > cb {
            return 1
        }
        i = i + 1
    }
    if na < nb {
        return -1
    }
    if na > nb {
        return 1
    }
    return 0
}

fn value_equal(a: PyVal, b: PyVal) bool {
    return match a {
        PyVal.PyNone => is_none(b),
        PyVal.PyStr(x) => match b {
            PyVal.PyStr(y) => x == y,
            _ => false
        },
        PyVal.PyBool(x) => match b {
            PyVal.PyBool(y) => x == y,
            PyVal.PyInt(y) => big_cmp(bool_big(x), y) == 0,
            _ => false
        },
        PyVal.PyInt(x) => match b {
            PyVal.PyInt(y) => big_cmp(x, y) == 0,
            PyVal.PyBool(y) => big_cmp(x, bool_big(y)) == 0,
            _ => false
        }
    }
}

fn order_int(cmp: i64, op: str) bool {
    if op == "<" {
        return cmp < 0
    }
    if op == "<=" {
        return cmp <= 0
    }
    if op == ">" {
        return cmp > 0
    }
    if op == ">=" {
        return cmp >= 0
    }
    if op == "==" {
        return cmp == 0
    }
    if op == "!=" {
        return cmp != 0
    }
    return false
}

fn compare_values(state: State, a: PyVal, b: PyVal, op: str) bool {
    if is_numeric(a) and is_numeric(b) {
        return order_int(big_cmp(value_big(a), value_big(b)), op)
    }
    if is_string(a) and is_string(b) {
        return order_int(str_cmp(value_string(a), value_string(b)), op)
    }
    if op == "==" {
        return value_equal(a, b)
    }
    if op == "!=" {
        return not value_equal(a, b)
    }
    state.bad[0] = 1
    state.msg[0] = "unorderable types"
    return false
}

// ---------- evaluation ----------

fn eval_name(state: State, name: str) PyVal {
    let env = state.env
    var i = 0
    while i < len(env.names) {
        if env.names[i] == name {
            return env.vals[i]
        }
        i = i + 1
    }
    state.bad[0] = 1
    state.msg[0] = "name '" + name + "' is not defined"
    return PyVal.PyNone
}

fn eval_unary(state: State, op: str, operand: Expr) PyVal {
    let v = eval_expr(state, operand)
    if state.bad[0] != 0 {
        return PyVal.PyNone
    }
    if op == "not" {
        return PyVal.PyBool(not is_truthy(v))
    }
    if not is_numeric(v) {
        state.bad[0] = 1
        state.msg[0] = "bad operand type for unary " + op
        return PyVal.PyNone
    }
    let n = value_big(v)
    if op == "-" {
        return PyVal.PyInt(big_neg(n))
    }
    if op == "+" {
        return PyVal.PyInt(n)
    }
    state.bad[0] = 1
    state.msg[0] = "unsupported unary operator " + op
    return PyVal.PyNone
}

fn eval_pow(state: State, base_expr: Expr, exp_expr: Expr) PyVal {
    let base = eval_expr(state, base_expr)
    if state.bad[0] != 0 {
        return PyVal.PyNone
    }
    let exp = eval_expr(state, exp_expr)
    if state.bad[0] != 0 {
        return PyVal.PyNone
    }
    if not is_numeric(base) or not is_numeric(exp) {
        state.bad[0] = 1
        state.msg[0] = "unsupported operand types for **"
        return PyVal.PyNone
    }
    let e = big_exponent_i64(value_big(exp))
    if e < 0 {
        state.bad[0] = 1
        state.msg[0] = "exponent must be a nonnegative integer fitting i64"
        return PyVal.PyNone
    }
    return PyVal.PyInt(big_pow(value_big(base), e))
}

fn text_repeat(text: str, count: i64) str {
    var out = ""
    var i = 0
    while i < count {
        out = out + text
        i = i + 1
    }
    return out
}

fn numeric_count(state: State, v: PyVal) i64 {
    let n = value_big(v)
    let k = big_exponent_i64(n)
    if k >= 0 {
        return k
    }
    if big_cmp(n, big_zero()) < 0 {
        return 0
    }
    state.bad[0] = 1
    state.msg[0] = "repetition count is too large"
    return 0
}

fn numeric_op(state: State, op: str, left: PyVal, right: PyVal) PyVal {
    if not is_numeric(left) or not is_numeric(right) {
        state.bad[0] = 1
        state.msg[0] = "unsupported operand type(s) for " + op
        return PyVal.PyNone
    }
    let a = value_big(left)
    let b = value_big(right)
    if op == "+" {
        return PyVal.PyInt(big_add(a, b))
    }
    if op == "-" {
        return PyVal.PyInt(big_sub(a, b))
    }
    if op == "*" {
        return PyVal.PyInt(big_mul(a, b))
    }
    if op == "//" or op == "%" {
        if big_is_zero(b) {
            state.bad[0] = 1
            state.msg[0] = "integer division or modulo by zero"
            return PyVal.PyNone
        }
        let parts = big_divmod(a, b)
        if op == "//" {
            return PyVal.PyInt(parts.q)
        }
        return PyVal.PyInt(parts.r)
    }
    state.bad[0] = 1
    state.msg[0] = "unsupported operator " + op
    return PyVal.PyNone
}

fn apply_binop(state: State, op: str, left: PyVal, right: PyVal) PyVal {
    if op == "+" {
        if is_string(left) and is_string(right) {
            return PyVal.PyStr(value_string(left) + value_string(right))
        }
    }
    if op == "*" {
        if is_string(left) or is_string(right) {
            if is_string(left) and is_string(right) {
                state.bad[0] = 1
                state.msg[0] = "can't multiply two strings"
                return PyVal.PyNone
            }
            if is_string(left) {
                if not is_numeric(right) {
                    state.bad[0] = 1
                    state.msg[0] = "can't multiply string by non-integer"
                    return PyVal.PyNone
                }
                return PyVal.PyStr(text_repeat(value_string(left), numeric_count(state, right)))
            }
            if not is_numeric(left) {
                state.bad[0] = 1
                state.msg[0] = "can't multiply non-integer by string"
                return PyVal.PyNone
            }
            return PyVal.PyStr(text_repeat(value_string(right), numeric_count(state, left)))
        }
    }
    return numeric_op(state, op, left, right)
}

fn eval_binchain(state: State, first: Expr, ops: [str], rest: [Expr]) PyVal {
    var acc = eval_expr(state, first)
    if state.bad[0] != 0 {
        return PyVal.PyNone
    }
    var i = 0
    while i < len(ops) and state.bad[0] == 0 {
        let rhs = eval_expr(state, rest[i])
        if state.bad[0] != 0 {
            return PyVal.PyNone
        }
        acc = apply_binop(state, ops[i], acc, rhs)
        if state.bad[0] != 0 {
            return PyVal.PyNone
        }
        i = i + 1
    }
    return acc
}

fn eval_compare(state: State, left: Expr, ops: [str], rights: [Expr]) PyVal {
    var prev = eval_expr(state, left)
    if state.bad[0] != 0 {
        return PyVal.PyNone
    }
    var i = 0
    while i < len(ops) and state.bad[0] == 0 {
        let right = eval_expr(state, rights[i])
        if state.bad[0] != 0 {
            return PyVal.PyNone
        }
        let ok = compare_values(state, prev, right, ops[i])
        if state.bad[0] != 0 {
            return PyVal.PyNone
        }
        if not ok {
            return PyVal.PyBool(false)
        }
        prev = right
        i = i + 1
    }
    return PyVal.PyBool(true)
}

fn eval_boolchain(state: State, op: str, first: Expr, rest: [Expr]) PyVal {
    let head = eval_expr(state, first)
    if state.bad[0] != 0 {
        return PyVal.PyNone
    }
    if op == "and" {
        if not is_truthy(head) {
            return head
        }
    } else {
        if is_truthy(head) {
            return head
        }
    }
    var acc = head
    var i = 0
    while i < len(rest) and state.bad[0] == 0 {
        acc = eval_expr(state, rest[i])
        if state.bad[0] != 0 {
            return PyVal.PyNone
        }
        if op == "and" {
            if not is_truthy(acc) {
                return acc
            }
        } else {
            if is_truthy(acc) {
                return acc
            }
        }
        i = i + 1
    }
    return acc
}

fn print_values(values: [PyVal]) void {
    var out = ""
    var i = 0
    while i < len(values) {
        if i > 0 {
            out = out + " "
        }
        out = out + value_text(values[i])
        i = i + 1
    }
    print(out)
}

fn eval_call(state: State, name: str, args: [Expr]) PyVal {
    if name == "print" {
        let values: [PyVal] = []
        var i = 0
        while i < len(args) and state.bad[0] == 0 {
            let v = eval_expr(state, args[i])
            if state.bad[0] == 0 {
                push(values, v)
            }
            i = i + 1
        }
        if state.bad[0] == 0 {
            print_values(values)
        }
        return PyVal.PyNone
    }
    if name == "len" {
        if len(args) != 1 {
            state.bad[0] = 1
            state.msg[0] = "len() takes exactly one argument"
            return PyVal.PyNone
        }
        let v = eval_expr(state, args[0])
        if state.bad[0] != 0 {
            return PyVal.PyNone
        }
        if is_string(v) {
            return PyVal.PyInt(big_from_i64(len(value_string(v))))
        }
        state.bad[0] = 1
        state.msg[0] = "len() expects a string"
        return PyVal.PyNone
    }
    if name == "str" {
        if len(args) != 1 {
            state.bad[0] = 1
            state.msg[0] = "str() takes exactly one argument"
            return PyVal.PyNone
        }
        let v = eval_expr(state, args[0])
        if state.bad[0] != 0 {
            return PyVal.PyNone
        }
        return PyVal.PyStr(value_text(v))
    }
    state.bad[0] = 1
    state.msg[0] = "unsupported function '" + name + "'"
    return PyVal.PyNone
}

fn eval_expr(state: State, e: Expr) PyVal {
    if state.bad[0] != 0 {
        return PyVal.PyNone
    }
    return match e {
        Expr.IntLit(text) => PyVal.PyInt(big_from_text(text)),
        Expr.StrLit(text) => PyVal.PyStr(text),
        Expr.BoolLit(flag) => PyVal.PyBool(flag),
        Expr.NoneLit => PyVal.PyNone,
        Expr.Name(name) => eval_name(state, name),
        Expr.Unary(op, operand) => eval_unary(state, op, operand),
        Expr.Pow(base, exponent) => eval_pow(state, base, exponent),
        Expr.BinChain(first, ops, rest) => eval_binchain(state, first, ops, rest),
        Expr.Compare(left, ops, rights) => eval_compare(state, left, ops, rights),
        Expr.BoolChain(op, first, rest) => eval_boolchain(state, op, first, rest),
        Expr.Call(name, args) => eval_call(state, name, args)
    }
}

// ---------- statements ----------

fn env_set(env: PyEnv, name: str, value: PyVal) void {
    var i = 0
    while i < len(env.names) {
        if env.names[i] == name {
            env.vals[i] = value
            return
        }
        i = i + 1
    }
    push(env.names, name)
    push(env.vals, value)
}

fn exec_assign(state: State, name: str, value: Expr) i64 {
    let v = eval_expr(state, value)
    if state.bad[0] == 0 {
        env_set(state.env, name, v)
    }
    return 0
}

fn exec_expr_stmt(state: State, expr: Expr) i64 {
    let ignored = eval_expr(state, expr)
    return 0
}

fn exec_block(state: State, stmts: [Stmt]) i64 {
    var i = 0
    while i < len(stmts) and state.bad[0] == 0 {
        exec_stmt(state, stmts[i])
        i = i + 1
    }
    return 0
}

fn exec_if(state: State, cond: Expr, body: [Stmt], orelse: [Stmt]) i64 {
    let c = eval_expr(state, cond)
    if state.bad[0] != 0 {
        return 0
    }
    if is_truthy(c) {
        return exec_block(state, body)
    }
    return exec_block(state, orelse)
}

fn exec_while(state: State, cond: Expr, body: [Stmt]) i64 {
    var looping = true
    while looping and state.bad[0] == 0 {
        let c = eval_expr(state, cond)
        if state.bad[0] != 0 {
            return 0
        }
        if is_truthy(c) {
            let ignored = exec_block(state, body)
        } else {
            looping = false
        }
    }
    return 0
}

fn exec_stmt(state: State, stmt: Stmt) i64 {
    return match stmt {
        Stmt.Pass => 0,
        Stmt.Assign(name, value) => exec_assign(state, name, value),
        Stmt.ExprStmt(expr) => exec_expr_stmt(state, expr),
        Stmt.If(cond, body, orelse) => exec_if(state, cond, body, orelse),
        Stmt.While(cond, body) => exec_while(state, cond, body)
    }
}

fn main() i64 {
    if argc() < 1 {
        print("usage: run.x FILE.py")
        return 2
    }
    let path = arg(0)
    if not file_exists(path) {
        print("python: can't open file '" + path + "'")
        return 1
    }
    let bad: [i64] = [0]
    let msg: [str] = [""]
    let source = read_file(path)
    let lines = split_lines(source, bad, msg)
    if bad[0] != 0 {
        print("SyntaxError: " + msg[0])
        return 2
    }
    let pos: [i64] = [0]
    let program = parse_block(lines, pos, bad, msg, 0)
    if bad[0] != 0 {
        print("SyntaxError: " + msg[0])
        return 2
    }
    let names: [str] = []
    let vals: [PyVal] = []
    let env = PyEnv(names: names, vals: vals)
    let state = State(env: env, bad: [0], msg: [""])
    exec_block(state, program)
    if state.bad[0] != 0 {
        print("python: error: " + state.msg[0])
        return 1
    }
    return 0
}
