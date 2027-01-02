import bigint

// Python profile runtime: source -> lines -> AST -> evaluation.
// Supported: ints (arbitrary precision), bool, str, None, lists, tuples and
// dicts; print/len/str/bool calls, indexing, list append, dict get/keys/values/
// items; assignment, if/elif/else, while, for over range/list/tuple/string/dict,
// break/continue, pass, top-level def/return; + - * // % **, unary + - not,
// comparisons (including chains and in/not in), and/or with short-circuit
// operand return.

record Line(indent: i64, code: str)

record DictItems(keys: [Expr], vals: [Expr])

enum Expr {
    IntLit(str),
    StrLit(str),
    BoolLit(bool),
    NoneLit,
    Name(str),
    Unary(str, Expr),
    Pow(Expr, Expr),
    Binary(str, Expr, Expr),
    Compare2(str, Expr, Expr),
    BinChain(Expr, [str], [Expr]),
    Compare(Expr, [str], [Expr]),
    BoolChain(str, Expr, [Expr]),
    Call(str, [Expr]),
    ListLit([Expr]),
    TupleLit([Expr]),
    DictLit([Expr], [Expr]),
    Index(Expr, Expr),
    MethodCall(Expr, str, [Expr])
}

enum Stmt {
    Pass,
    Assign(str, Expr),
    ExprStmt(Expr),
    If(Expr, [Stmt], [Stmt]),
    While(Expr, [Stmt]),
    Def(str, [str], [Stmt]),
    Return(Expr),
    For(str, Expr, [Stmt]),
    IndexAssign(Expr, Expr, Expr),
    Break,
    Continue
}

enum PyVal {
    PyInt(Big),
    PyBool(bool),
    PyStr(str),
    PyNone,
    PyList([PyVal]),
    PyTuple([PyVal]),
    PyDict([PyVal], [PyVal])
}

record PyEnv(names: [str], vals: [PyVal])

record PyFunction(name: str, params: [str], body: [Stmt])

record State(
    frames: [PyEnv],
    depth: [i64],
    funcs: [PyFunction],
    bad: [i64],
    msg: [str],
    ret_flag: [i64],
    ret_val: [PyVal],
    flow: [i64],
    loop_depth: [i64]
)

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
        } else if len(ops) == 1 {
            left = Expr.Compare2(ops[0], first, rights[0])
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
    if accept_keyword(scan, "in") {
        return "in"
    }
    let saved = scan.pos[0]
    if accept_keyword(scan, "not") {
        scan_skip(scan)
        if accept_keyword(scan, "in") {
            return "not in"
        }
        scan.pos[0] = saved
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
    if len(ops) <= 4 {
        var built = first
        var j = 0
        while j < len(ops) {
            built = Expr.Binary(ops[j], built, rest[j])
            j = j + 1
        }
        return built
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
    if len(ops) <= 4 {
        var built = first
        var j = 0
        while j < len(ops) {
            built = Expr.Binary(ops[j], built, rest[j])
            j = j + 1
        }
        return built
    }
    return Expr.BinChain(first, ops, rest)
}

fn parse_list_items(scan: Scan) [Expr] {
    let items: [Expr] = []
    let text = scan.text
    let n = len(text)
    scan_skip(scan)
    if scan.bad[0] != 0 {
        return items
    }
    if scan.pos[0] < n {
        if char_at(text, scan.pos[0]) == "]" {
            scan.pos[0] = scan.pos[0] + 1
            return items
        }
    }
    var more = true
    while more and scan.bad[0] == 0 {
        let e = parse_bool(scan, 0)
        push(items, e)
        scan_skip(scan)
        if scan.bad[0] != 0 {
            more = false
        } else if scan.pos[0] >= n {
            scan_fail(scan, "expected ']'")
            more = false
        } else if char_at(text, scan.pos[0]) == "," {
            scan.pos[0] = scan.pos[0] + 1
            scan_skip(scan)
            if scan.pos[0] < n {
                if char_at(text, scan.pos[0]) == "]" {
                    scan.pos[0] = scan.pos[0] + 1
                    more = false
                }
            }
        } else if char_at(text, scan.pos[0]) == "]" {
            scan.pos[0] = scan.pos[0] + 1
            more = false
        } else {
            scan_fail(scan, "expected ',' or ']'")
            more = false
        }
    }
    return items
}

fn parse_dict_items(scan: Scan) DictItems {
    let keys: [Expr] = []
    let vals: [Expr] = []
    let text = scan.text
    let n = len(text)
    scan_skip(scan)
    if scan.bad[0] != 0 {
        return DictItems(keys: keys, vals: vals)
    }
    if scan.pos[0] < n {
        if char_at(text, scan.pos[0]) == "}" {
            scan.pos[0] = scan.pos[0] + 1
            return DictItems(keys: keys, vals: vals)
        }
    }
    var more = true
    while more and scan.bad[0] == 0 {
        let key = parse_bool(scan, 0)
        push(keys, key)
        scan_skip(scan)
        if scan.bad[0] != 0 {
            more = false
        } else if scan.pos[0] >= n or char_at(text, scan.pos[0]) != ":" {
            scan_fail(scan, "expected ':' after dictionary key")
            more = false
        } else {
            scan.pos[0] = scan.pos[0] + 1
            scan_skip(scan)
            let value = parse_bool(scan, 0)
            push(vals, value)
            scan_skip(scan)
            if scan.bad[0] != 0 {
                more = false
            } else if scan.pos[0] >= n {
                scan_fail(scan, "expected ',' or '}'")
                more = false
            } else if char_at(text, scan.pos[0]) == "," {
                scan.pos[0] = scan.pos[0] + 1
                scan_skip(scan)
                if scan.pos[0] < n {
                    if char_at(text, scan.pos[0]) == "}" {
                        scan.pos[0] = scan.pos[0] + 1
                        more = false
                    }
                }
            } else if char_at(text, scan.pos[0]) == "}" {
                scan.pos[0] = scan.pos[0] + 1
                more = false
            } else {
                scan_fail(scan, "expected ',' or '}'")
                more = false
            }
        }
    }
    return DictItems(keys: keys, vals: vals)
}

fn parse_tuple_after_first(scan: Scan, first: Expr) [Expr] {
    let items: [Expr] = []
    push(items, first)
    let text = scan.text
    let n = len(text)
    scan_skip(scan)
    if scan.pos[0] < n {
        if char_at(text, scan.pos[0]) == "," {
            scan.pos[0] = scan.pos[0] + 1
            scan_skip(scan)
        }
    }
    var more = true
    while more and scan.bad[0] == 0 {
        if scan.pos[0] < n and char_at(text, scan.pos[0]) == ")" {
            scan.pos[0] = scan.pos[0] + 1
            more = false
        } else if scan.pos[0] >= n {
            scan_fail(scan, "expected ')'")
            more = false
        } else {
            let e = parse_bool(scan, 0)
            push(items, e)
            scan_skip(scan)
            if scan.bad[0] != 0 {
                more = false
            } else if scan.pos[0] >= n {
                scan_fail(scan, "expected ')'")
                more = false
            } else if char_at(text, scan.pos[0]) == "," {
                scan.pos[0] = scan.pos[0] + 1
                scan_skip(scan)
            } else if char_at(text, scan.pos[0]) == ")" {
                scan.pos[0] = scan.pos[0] + 1
                more = false
            } else {
                scan_fail(scan, "expected ',' or ')'")
                more = false
            }
        }
    }
    return items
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
        scan_skip(scan)
        if scan.pos[0] >= n {
            scan_fail(scan, "expected expression inside '('")
            return base
        }
        if char_at(text, scan.pos[0]) == ")" {
            scan.pos[0] = scan.pos[0] + 1
            base = Expr.TupleLit([])
        } else {
            let first = parse_bool(scan, 0)
            if scan.bad[0] != 0 {
                return first
            }
            scan_skip(scan)
            if scan.pos[0] < n and char_at(text, scan.pos[0]) == "," {
                let items = parse_tuple_after_first(scan, first)
                base = Expr.TupleLit(items)
            } else {
                if scan.pos[0] >= n {
                    scan_fail(scan, "expected ')'")
                    return first
                }
                if char_at(text, scan.pos[0]) != ")" {
                    scan_fail(scan, "expected ')'")
                    return first
                }
                scan.pos[0] = scan.pos[0] + 1
                base = first
            }
        }
    } else if ch == "[" {
        scan.pos[0] = p + 1
        base = Expr.ListLit(parse_list_items(scan))
    } else if ch == "{" {
        scan.pos[0] = p + 1
        let items = parse_dict_items(scan)
        base = Expr.DictLit(items.keys, items.vals)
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
    var post = true
    while post and scan.bad[0] == 0 {
        scan_skip(scan)
        let pp = scan.pos[0]
        if pp < n and char_at(text, pp) == "[" {
            scan.pos[0] = pp + 1
            let index = parse_bool(scan, 0)
            scan_skip(scan)
            if scan.bad[0] == 0 {
                if scan.pos[0] >= n {
                    scan_fail(scan, "expected ']'")
                } else if char_at(text, scan.pos[0]) != "]" {
                    scan_fail(scan, "expected ']'")
                } else {
                    scan.pos[0] = scan.pos[0] + 1
                }
            }
            base = Expr.Index(base, index)
        } else if pp < n and char_at(text, pp) == "." {
            scan.pos[0] = pp + 1
            scan_skip(scan)
            let mp = scan.pos[0]
            if mp >= n or not is_ident_start(char_at(text, mp)) {
                scan_fail(scan, "expected method name after '.'")
                post = false
            } else {
                let mend = scan_ident_end(text, mp)
                let method = substring(text, mp, mend)
                scan.pos[0] = mend
                scan_skip(scan)
                if scan.pos[0] >= n or char_at(text, scan.pos[0]) != "(" {
                    scan_fail(scan, "expected '(' after method name")
                    post = false
                } else {
                    scan.pos[0] = scan.pos[0] + 1
                    let margs = parse_call_args(scan)
                    base = Expr.MethodCall(base, method, margs)
                }
            }
        } else {
            post = false
        }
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

fn find_single_equals(code: str) i64 {
    let n = len(code)
    var quote = ""
    var depth = 0
    var i = 0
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
        } else if ch == "'" or ch == "\"" {
            quote = ch
            i = i + 1
        } else if ch == "(" or ch == "[" or ch == "{" {
            depth = depth + 1
            i = i + 1
        } else if ch == ")" or ch == "]" or ch == "}" {
            depth = depth - 1
            i = i + 1
        } else if ch == "=" and depth == 0 {
            var prev = ""
            var next = ""
            if i > 0 {
                prev = char_at(code, i - 1)
            }
            if i + 1 < n {
                next = char_at(code, i + 1)
            }
            if prev != "=" and prev != "!" and prev != "<" and prev != ">"
                and next != "=" {
                return i
            }
            i = i + 1
        } else {
            i = i + 1
        }
    }
    return -1
}

fn assignment_bad(bad: [i64], msg: [str]) Stmt {
    bad[0] = 1
    msg[0] = "unsupported assignment target"
    return Stmt.Pass
}

fn assignment_from_target(bad: [i64], msg: [str], lhs: Expr, rhs: Expr) Stmt {
    return match lhs {
        Expr.Name(name) => Stmt.Assign(name, rhs),
        Expr.Index(base, index) => Stmt.IndexAssign(base, index, rhs),
        _ => assignment_bad(bad, msg)
    }
}

fn parse_simple(code: str, bad: [i64], msg: [str]) Stmt {
    if code == "pass" {
        return Stmt.Pass
    }
    if code == "break" {
        return Stmt.Break
    }
    if code == "continue" {
        return Stmt.Continue
    }
    if starts_keyword(code, "return") {
        let rest = trim_text(substring(code, 6, len(code)))
        if rest == "" {
            return Stmt.Return(Expr.NoneLit)
        }
        let value = parse_expr(rest, bad, msg)
        return Stmt.Return(value)
    }
    let eq = find_single_equals(code)
    if eq >= 0 {
        let lhs_text = trim_text(substring(code, 0, eq))
        let rhs_text = trim_text(substring(code, eq + 1, len(code)))
        if lhs_text == "" {
            bad[0] = 1
            msg[0] = "expected assignment target"
            return Stmt.Pass
        }
        if rhs_text == "" {
            bad[0] = 1
            msg[0] = "expected expression after '='"
            return Stmt.Pass
        }
        let lhs = parse_expr(lhs_text, bad, msg)
        if bad[0] != 0 {
            return Stmt.Pass
        }
        let rhs = parse_expr(rhs_text, bad, msg)
        if bad[0] != 0 {
            return Stmt.Pass
        }
        return assignment_from_target(bad, msg, lhs, rhs)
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

fn parse_def(lines: [Line], pos: [i64], bad: [i64], msg: [str], indent: i64) Stmt {
    let code = lines[pos[0]].code
    let colon = find_header_colon(code, 3)
    if colon < 0 {
        bad[0] = 1
        msg[0] = "expected ':' in def statement"
        return Stmt.Pass
    }
    let between = trim_text(substring(code, 3, colon))
    if len(between) == 0 {
        bad[0] = 1
        msg[0] = "expected function name after def"
        return Stmt.Pass
    }
    if not is_ident_start(char_at(between, 0)) {
        bad[0] = 1
        msg[0] = "expected function name after def"
        return Stmt.Pass
    }
    let name_end = scan_ident_end(between, 0)
    let fname = substring(between, 0, name_end)
    var i = name_end
    while i < len(between) and is_space(char_at(between, i)) {
        i = i + 1
    }
    if i >= len(between) {
        bad[0] = 1
        msg[0] = "expected '(' after function name"
        return Stmt.Pass
    }
    if char_at(between, i) != "(" {
        bad[0] = 1
        msg[0] = "expected '(' after function name"
        return Stmt.Pass
    }
    i = i + 1
    let params: [str] = []
    var more = true
    while more and bad[0] == 0 {
        while i < len(between) and is_space(char_at(between, i)) {
            i = i + 1
        }
        if i >= len(between) {
            bad[0] = 1
            msg[0] = "expected ')' in def parameter list"
            more = false
        } else if char_at(between, i) == ")" {
            i = i + 1
            more = false
        } else if is_ident_start(char_at(between, i)) {
            let e = scan_ident_end(between, i)
            push(params, substring(between, i, e))
            i = e
            while i < len(between) and is_space(char_at(between, i)) {
                i = i + 1
            }
            if i < len(between) {
                if char_at(between, i) == "," {
                    i = i + 1
                } else if char_at(between, i) == ")" {
                    i = i + 1
                    more = false
                } else {
                    bad[0] = 1
                    msg[0] = "expected ',' or ')' in def parameter list"
                    more = false
                }
            }
        } else {
            bad[0] = 1
            msg[0] = "expected parameter name in def"
            more = false
        }
    }
    if bad[0] != 0 {
        return Stmt.Pass
    }
    while i < len(between) and is_space(char_at(between, i)) {
        i = i + 1
    }
    if i < len(between) {
        bad[0] = 1
        msg[0] = "unexpected text in def header"
        return Stmt.Pass
    }
    let rest = trim_text(substring(code, colon + 1, len(code)))
    pos[0] = pos[0] + 1
    var body: [Stmt] = []
    if rest != "" {
        body = parse_simple_line(rest, bad, msg)
    } else {
        body = parse_indented_body(lines, pos, bad, msg, indent)
    }
    if bad[0] != 0 {
        return Stmt.Pass
    }
    return Stmt.Def(fname, params, body)
}

fn parse_for(lines: [Line], pos: [i64], bad: [i64], msg: [str], indent: i64) Stmt {
    let code = lines[pos[0]].code
    let colon = find_header_colon(code, 3)
    if colon < 0 {
        bad[0] = 1
        msg[0] = "expected ':' in for statement"
        return Stmt.Pass
    }
    let between = trim_text(substring(code, 3, colon))
    if len(between) == 0 {
        bad[0] = 1
        msg[0] = "expected loop variable after for"
        return Stmt.Pass
    }
    if not is_ident_start(char_at(between, 0)) {
        bad[0] = 1
        msg[0] = "expected loop variable after for"
        return Stmt.Pass
    }
    let name_end = scan_ident_end(between, 0)
    let varname = substring(between, 0, name_end)
    var i = name_end
    while i < len(between) and is_space(char_at(between, i)) {
        i = i + 1
    }
    if i + 2 > len(between) {
        bad[0] = 1
        msg[0] = "expected 'in' in for statement"
        return Stmt.Pass
    }
    if substring(between, i, i + 2) != "in" {
        bad[0] = 1
        msg[0] = "expected 'in' in for statement"
        return Stmt.Pass
    }
    if i + 2 < len(between) {
        if is_ident_char(char_at(between, i + 2)) {
            bad[0] = 1
            msg[0] = "expected 'in' in for statement"
            return Stmt.Pass
        }
    }
    i = i + 2
    while i < len(between) and is_space(char_at(between, i)) {
        i = i + 1
    }
    let header_text = trim_text(substring(between, i, len(between)))
    if header_text == "" {
        bad[0] = 1
        msg[0] = "expected range(...) after 'in'"
        return Stmt.Pass
    }
    let header = parse_expr(header_text, bad, msg)
    if bad[0] != 0 {
        return Stmt.Pass
    }
    let rest = trim_text(substring(code, colon + 1, len(code)))
    pos[0] = pos[0] + 1
    var body: [Stmt] = []
    if rest != "" {
        body = parse_simple_line(rest, bad, msg)
    } else {
        body = parse_indented_body(lines, pos, bad, msg, indent)
    }
    if bad[0] != 0 {
        return Stmt.Pass
    }
    return Stmt.For(varname, header, body)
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
    if starts_keyword(code, "def") {
        push(out, parse_def(lines, pos, bad, msg, indent))
        return out
    }
    if starts_keyword(code, "for") {
        push(out, parse_for(lines, pos, bad, msg, indent))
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
        PyVal.PyInt(n) => not big_is_zero(n),
        PyVal.PyList(items) => len(items) > 0,
        PyVal.PyTuple(items) => len(items) > 0,
        PyVal.PyDict(keys, vals) => len(keys) > 0
    }
}

fn bool_text(b: bool) str {
    if b {
        return "True"
    }
    return "False"
}

fn contains_char(text: str, needle: str) bool {
    var i = 0
    while i < len(text) {
        if char_at(text, i) == needle {
            return true
        }
        i = i + 1
    }
    return false
}

fn string_contains(text: str, needle: str) bool {
    let n = len(needle)
    if n == 0 {
        return true
    }
    let limit = len(text) - n
    var i = 0
    while i <= limit {
        if substring(text, i, i + n) == needle {
            return true
        }
        i = i + 1
    }
    return false
}

fn hex_digit(value: i64) str {
    if value < 10 {
        return int_to_str(value)
    }
    return char_at("abcdef", value - 10)
}

fn repr_string(text: str) str {
    var quote = "'"
    if contains_char(text, "'") and not contains_char(text, "\"") {
        quote = "\""
    }
    var out = quote
    var i = 0
    while i < len(text) {
        let ch = char_at(text, i)
        let code = ord(ch)
        if ch == "\\" {
            out = out + "\\\\"
        } else if ch == quote {
            out = out + "\\" + quote
        } else if ch == "\n" {
            out = out + "\\n"
        } else if ch == "\r" {
            out = out + "\\r"
        } else if ch == "\t" {
            out = out + "\\t"
        } else if code < 32 or code == 127 {
            out = out + "\\x" + hex_digit(code / 16) + hex_digit(code % 16)
        } else {
            out = out + ch
        }
        i = i + 1
    }
    return out + quote
}

fn list_repr(items: [PyVal]) str {
    var out = "["
    var i = 0
    while i < len(items) {
        if i > 0 {
            out = out + ", "
        }
        out = out + value_repr(items[i])
        i = i + 1
    }
    return out + "]"
}

fn tuple_repr(items: [PyVal]) str {
    var out = "("
    var i = 0
    while i < len(items) {
        if i > 0 {
            out = out + ", "
        }
        out = out + value_repr(items[i])
        i = i + 1
    }
    if len(items) == 1 {
        out = out + ","
    }
    return out + ")"
}

fn dict_repr(keys: [PyVal], vals: [PyVal]) str {
    var out = "{"
    var i = 0
    while i < len(keys) {
        if i > 0 {
            out = out + ", "
        }
        out = out + value_repr(keys[i]) + ": " + value_repr(vals[i])
        i = i + 1
    }
    return out + "}"
}

fn value_repr(v: PyVal) str {
    return match v {
        PyVal.PyNone => "None",
        PyVal.PyBool(b) => bool_text(b),
        PyVal.PyStr(s) => repr_string(s),
        PyVal.PyInt(n) => big_to_text(n),
        PyVal.PyList(items) => list_repr(items),
        PyVal.PyTuple(items) => tuple_repr(items),
        PyVal.PyDict(keys, vals) => dict_repr(keys, vals)
    }
}

fn value_text(v: PyVal) str {
    return match v {
        PyVal.PyStr(s) => s,
        _ => value_repr(v)
    }
}

fn bool_big(b: bool) Big {
    if b {
        return big_from_i64(1)
    }
    return big_zero()
}

fn type_name(v: PyVal) str {
    return match v {
        PyVal.PyInt(n) => "int",
        PyVal.PyBool(b) => "bool",
        PyVal.PyStr(s) => "str",
        PyVal.PyNone => "NoneType",
        PyVal.PyList(items) => "list",
        PyVal.PyTuple(items) => "tuple",
        PyVal.PyDict(keys, vals) => "dict"
    }
}

fn is_numeric(v: PyVal) bool {
    return match v {
        PyVal.PyInt(n) => true,
        PyVal.PyBool(b) => true,
        PyVal.PyStr(s) => false,
        PyVal.PyNone => false,
        PyVal.PyList(items) => false,
        PyVal.PyTuple(items) => false,
        PyVal.PyDict(keys, vals) => false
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

fn is_list(v: PyVal) bool {
    return match v {
        PyVal.PyList(items) => true,
        _ => false
    }
}

fn is_tuple(v: PyVal) bool {
    return match v {
        PyVal.PyTuple(items) => true,
        _ => false
    }
}

fn is_dict(v: PyVal) bool {
    return match v {
        PyVal.PyDict(keys, vals) => true,
        _ => false
    }
}

fn list_items(v: PyVal) [PyVal] {
    let empty: [PyVal] = []
    return match v {
        PyVal.PyList(items) => items,
        _ => empty
    }
}

fn tuple_items(v: PyVal) [PyVal] {
    let empty: [PyVal] = []
    return match v {
        PyVal.PyTuple(items) => items,
        _ => empty
    }
}

fn dict_keys(v: PyVal) [PyVal] {
    let empty: [PyVal] = []
    return match v {
        PyVal.PyDict(keys, vals) => keys,
        _ => empty
    }
}

fn dict_vals(v: PyVal) [PyVal] {
    let empty: [PyVal] = []
    return match v {
        PyVal.PyDict(keys, vals) => vals,
        _ => empty
    }
}

fn unhashable_type(v: PyVal) str {
    return match v {
        PyVal.PyList(items) => "list",
        PyVal.PyDict(keys, vals) => "dict",
        PyVal.PyTuple(items) => sequence_unhashable(items),
        _ => ""
    }
}

fn sequence_unhashable(items: [PyVal]) str {
    var i = 0
    while i < len(items) {
        let name = unhashable_type(items[i])
        if name != "" {
            return name
        }
        i = i + 1
    }
    return ""
}

fn is_hashable(v: PyVal) bool {
    return unhashable_type(v) == ""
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

fn dict_find_key(keys: [PyVal], key: PyVal) i64 {
    var i = 0
    while i < len(keys) {
        if value_equal(keys[i], key) {
            return i
        }
        i = i + 1
    }
    return -1
}

fn dict_equal(ak: [PyVal], av: [PyVal], bk: [PyVal], bv: [PyVal]) bool {
    if len(ak) != len(bk) {
        return false
    }
    var i = 0
    while i < len(ak) {
        let j = dict_find_key(bk, ak[i])
        if j < 0 {
            return false
        }
        if not value_equal(av[i], bv[j]) {
            return false
        }
        i = i + 1
    }
    return true
}

fn seq_equal(a: [PyVal], b: [PyVal]) bool {
    if len(a) != len(b) {
        return false
    }
    var i = 0
    while i < len(a) {
        if not value_equal(a[i], b[i]) {
            return false
        }
        i = i + 1
    }
    return true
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
        },
        PyVal.PyList(x) => match b {
            PyVal.PyList(y) => seq_equal(x, y),
            _ => false
        },
        PyVal.PyTuple(x) => match b {
            PyVal.PyTuple(y) => seq_equal(x, y),
            _ => false
        },
        PyVal.PyDict(xk, xv) => match b {
            PyVal.PyDict(yk, yv) => dict_equal(xk, xv, yk, yv),
            _ => false
        }
    }
}

fn value_contains(state: State, needle: PyVal, haystack: PyVal) bool {
    if is_list(haystack) {
        let items = list_items(haystack)
        var i = 0
        while i < len(items) {
            if value_equal(needle, items[i]) {
                return true
            }
            i = i + 1
        }
        return false
    }
    if is_tuple(haystack) {
        let items = tuple_items(haystack)
        var i = 0
        while i < len(items) {
            if value_equal(needle, items[i]) {
                return true
            }
            i = i + 1
        }
        return false
    }
    if is_dict(haystack) {
        let uname = unhashable_type(needle)
        if uname != "" {
            state.bad[0] = 1
            state.msg[0] = "unhashable type: '" + uname + "'"
            return false
        }
        let keys = dict_keys(haystack)
        var i = 0
        while i < len(keys) {
            if value_equal(needle, keys[i]) {
                return true
            }
            i = i + 1
        }
        return false
    }
    if is_string(haystack) {
        if not is_string(needle) {
            state.bad[0] = 1
            state.msg[0] = "'in <string>' requires string as left operand, not " + type_name(needle)
            return false
        }
        return string_contains(value_string(haystack), value_string(needle))
    }
    state.bad[0] = 1
    state.msg[0] = "argument of type '" + type_name(haystack) + "' is not iterable"
    return false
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

fn seq_order(state: State, a: [PyVal], b: [PyVal]) i64 {
    var n = len(a)
    if len(b) < n {
        n = len(b)
    }
    var i = 0
    while i < n {
        let left = a[i]
        let right = b[i]
        if not value_equal(left, right) {
            var cmp = 0
            if is_numeric(left) and is_numeric(right) {
                cmp = big_cmp(value_big(left), value_big(right))
            } else if is_string(left) and is_string(right) {
                cmp = str_cmp(value_string(left), value_string(right))
            } else if is_list(left) and is_list(right) {
                cmp = seq_order(state, list_items(left), list_items(right))
            } else if is_tuple(left) and is_tuple(right) {
                cmp = seq_order(state, tuple_items(left), tuple_items(right))
            } else {
                state.bad[0] = 1
                state.msg[0] = "unorderable types"
                return 0
            }
            if state.bad[0] != 0 {
                return 0
            }
            if cmp != 0 {
                return cmp
            }
        }
        i = i + 1
    }
    if len(a) < len(b) {
        return -1
    }
    if len(a) > len(b) {
        return 1
    }
    return 0
}

fn compare_values(state: State, a: PyVal, b: PyVal, op: str) bool {
    if op == "in" {
        return value_contains(state, a, b)
    }
    if op == "not in" {
        let found = value_contains(state, a, b)
        if state.bad[0] != 0 {
            return false
        }
        return not found
    }
    if is_numeric(a) and is_numeric(b) {
        return order_int(big_cmp(value_big(a), value_big(b)), op)
    }
    if is_string(a) and is_string(b) {
        return order_int(str_cmp(value_string(a), value_string(b)), op)
    }
    if (is_list(a) and is_list(b)) or (is_tuple(a) and is_tuple(b)) {
        if op == "==" {
            return value_equal(a, b)
        }
        if op == "!=" {
            return not value_equal(a, b)
        }
        var cmp = 0
        if is_list(a) {
            cmp = seq_order(state, list_items(a), list_items(b))
        } else {
            cmp = seq_order(state, tuple_items(a), tuple_items(b))
        }
        if state.bad[0] != 0 {
            return false
        }
        return order_int(cmp, op)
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
    let frames = state.frames
    let top = state.depth[0]
    let env = frames[top]
    var i = 0
    while i < len(env.names) {
        if env.names[i] == name {
            return env.vals[i]
        }
        i = i + 1
    }
    if top > 0 {
        let globals = frames[0]
        var g = 0
        while g < len(globals.names) {
            if globals.names[g] == name {
                return globals.vals[g]
            }
            g = g + 1
        }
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

fn find_function(state: State, name: str) i64 {
    var i = len(state.funcs) - 1
    while i >= 0 {
        let candidate = state.funcs[i]
        if candidate.name == name {
            return i
        }
        i = i - 1
    }
    return -1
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
        if is_list(v) {
            return PyVal.PyInt(big_from_i64(len(list_items(v))))
        }
        if is_tuple(v) {
            return PyVal.PyInt(big_from_i64(len(tuple_items(v))))
        }
        if is_dict(v) {
            return PyVal.PyInt(big_from_i64(len(dict_keys(v))))
        }
        state.bad[0] = 1
        state.msg[0] = "len() expects a string, list, tuple or dict"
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
    if name == "bool" {
        if len(args) > 1 {
            state.bad[0] = 1
            state.msg[0] = "bool() takes at most one argument"
            return PyVal.PyNone
        }
        if len(args) == 0 {
            return PyVal.PyBool(false)
        }
        let v = eval_expr(state, args[0])
        if state.bad[0] != 0 {
            return PyVal.PyNone
        }
        return PyVal.PyBool(is_truthy(v))
    }
    if name == "dict" {
        if len(args) != 0 {
            state.bad[0] = 1
            state.msg[0] = "dict() takes no arguments in this profile"
            return PyVal.PyNone
        }
        let empty_keys: [PyVal] = []
        let empty_vals: [PyVal] = []
        return PyVal.PyDict(empty_keys, empty_vals)
    }
    let values: [PyVal] = []
    var i = 0
    while i < len(args) and state.bad[0] == 0 {
        let v = eval_expr(state, args[i])
        if state.bad[0] == 0 {
            push(values, v)
        }
        i = i + 1
    }
    if state.bad[0] != 0 {
        return PyVal.PyNone
    }
    let index = find_function(state, name)
    if index < 0 {
        state.bad[0] = 1
        state.msg[0] = "unsupported function '" + name + "'"
        return PyVal.PyNone
    }
    let callee = state.funcs[index]
    if len(values) != len(callee.params) {
        state.bad[0] = 1
        state.msg[0] = callee.name + "() takes " + int_to_str(len(callee.params))
            + " positional arguments but " + int_to_str(len(values)) + " were given"
        return PyVal.PyNone
    }
    let local_names: [str] = []
    let local_vals: [PyVal] = []
    var k = 0
    while k < len(callee.params) {
        push(local_names, callee.params[k])
        push(local_vals, values[k])
        k = k + 1
    }
    let frame = PyEnv(names: local_names, vals: local_vals)
    let frames = state.frames
    let new_depth = state.depth[0] + 1
    state.depth[0] = new_depth
    if new_depth < len(frames) {
        frames[new_depth] = frame
    } else {
        push(frames, frame)
    }
    let saved_flag = state.ret_flag[0]
    let saved_val = state.ret_val[0]
    let saved_flow = state.flow[0]
    let saved_loop_depth = state.loop_depth[0]
    state.ret_flag[0] = 0
    state.flow[0] = 0
    state.loop_depth[0] = 0
    let ignored = run_block(state, callee.body)
    var result = PyVal.PyNone
    if state.ret_flag[0] == 1 {
        result = state.ret_val[0]
    }
    if state.bad[0] == 0 and state.flow[0] != 0 {
        state.bad[0] = 1
        if state.flow[0] == 1 {
            state.msg[0] = "'break' outside loop"
        } else {
            state.msg[0] = "'continue' outside loop"
        }
    }
    state.ret_flag[0] = saved_flag
    state.ret_val[0] = saved_val
    state.flow[0] = saved_flow
    state.loop_depth[0] = saved_loop_depth
    state.depth[0] = new_depth - 1
    return result
}

fn index_to_i64(state: State, v: PyVal) i64 {
    if not is_numeric(v) {
        state.bad[0] = 1
        state.msg[0] = "indices must be integers"
        return 0
    }
    let n = value_big(v)
    let k = big_exponent_i64(n)
    if k >= 0 {
        return k
    }
    let magnitude = big_exponent_i64(big_neg(n))
    if magnitude >= 0 {
        return 0 - magnitude
    }
    state.bad[0] = 1
    state.msg[0] = "index is too large"
    return 0
}

fn normalize_index(state: State, index: i64, count: i64) i64 {
    var i = index
    if i < 0 {
        i = i + count
    }
    if i < 0 or i >= count {
        state.bad[0] = 1
        state.msg[0] = "index out of range"
        return 0
    }
    return i
}

fn eval_index(state: State, base_expr: Expr, index_expr: Expr) PyVal {
    let base = eval_expr(state, base_expr)
    if state.bad[0] != 0 {
        return PyVal.PyNone
    }
    let index_val = eval_expr(state, index_expr)
    if state.bad[0] != 0 {
        return PyVal.PyNone
    }
    if is_dict(base) {
        let uname = unhashable_type(index_val)
        if uname != "" {
            state.bad[0] = 1
            state.msg[0] = "unhashable type: '" + uname + "'"
            return PyVal.PyNone
        }
        let keys = dict_keys(base)
        let at = dict_find_key(keys, index_val)
        if at < 0 {
            state.bad[0] = 1
            state.msg[0] = "key not found"
            return PyVal.PyNone
        }
        return dict_vals(base)[at]
    }
    let index = index_to_i64(state, index_val)
    if state.bad[0] != 0 {
        return PyVal.PyNone
    }
    if is_list(base) {
        let items = list_items(base)
        let i = normalize_index(state, index, len(items))
        if state.bad[0] != 0 {
            return PyVal.PyNone
        }
        return items[i]
    }
    if is_tuple(base) {
        let items = tuple_items(base)
        let i = normalize_index(state, index, len(items))
        if state.bad[0] != 0 {
            return PyVal.PyNone
        }
        return items[i]
    }
    if is_string(base) {
        let text = value_string(base)
        let i = normalize_index(state, index, len(text))
        if state.bad[0] != 0 {
            return PyVal.PyNone
        }
        return PyVal.PyStr(char_at(text, i))
    }
    state.bad[0] = 1
    state.msg[0] = "object is not subscriptable"
    return PyVal.PyNone
}

fn eval_elements(state: State, elems: [Expr]) [PyVal] {
    let values: [PyVal] = []
    var i = 0
    while i < len(elems) and state.bad[0] == 0 {
        let v = eval_expr(state, elems[i])
        if state.bad[0] == 0 {
            push(values, v)
        }
        i = i + 1
    }
    return values
}

fn eval_dict_items(state: State, keys: [Expr], vals: [Expr]) PyVal {
    let out_keys: [PyVal] = []
    let out_vals: [PyVal] = []
    var i = 0
    while i < len(keys) and state.bad[0] == 0 {
        let key = eval_expr(state, keys[i])
        if state.bad[0] != 0 {
            return PyVal.PyNone
        }
        let value = eval_expr(state, vals[i])
        if state.bad[0] != 0 {
            return PyVal.PyNone
        }
        let uname = unhashable_type(key)
        if uname != "" {
            state.bad[0] = 1
            state.msg[0] = "unhashable type: '" + uname + "'"
            return PyVal.PyNone
        }
        let at = dict_find_key(out_keys, key)
        if at >= 0 {
            out_vals[at] = value
        } else {
            push(out_keys, key)
            push(out_vals, value)
        }
        i = i + 1
    }
    return PyVal.PyDict(out_keys, out_vals)
}

fn eval_method(state: State, base_expr: Expr, method: str, args: [Expr]) PyVal {
    let base = eval_expr(state, base_expr)
    if state.bad[0] != 0 {
        return PyVal.PyNone
    }
    let values: [PyVal] = []
    var i = 0
    while i < len(args) and state.bad[0] == 0 {
        let v = eval_expr(state, args[i])
        if state.bad[0] == 0 {
            push(values, v)
        }
        i = i + 1
    }
    if state.bad[0] != 0 {
        return PyVal.PyNone
    }
    if method == "append" {
        if not is_list(base) {
            state.bad[0] = 1
            state.msg[0] = "append() is only supported on lists"
            return PyVal.PyNone
        }
        if len(values) != 1 {
            state.bad[0] = 1
            state.msg[0] = "append() takes exactly one argument"
            return PyVal.PyNone
        }
        push(list_items(base), values[0])
        return PyVal.PyNone
    }
    if method == "get" {
        if not is_dict(base) {
            state.bad[0] = 1
            state.msg[0] = "get() is only supported on dicts"
            return PyVal.PyNone
        }
        if len(values) < 1 or len(values) > 2 {
            state.bad[0] = 1
            state.msg[0] = "get() takes one or two arguments"
            return PyVal.PyNone
        }
        let key = values[0]
        let uname = unhashable_type(key)
        if uname != "" {
            state.bad[0] = 1
            state.msg[0] = "unhashable type: '" + uname + "'"
            return PyVal.PyNone
        }
        let at = dict_find_key(dict_keys(base), key)
        if at >= 0 {
            return dict_vals(base)[at]
        }
        if len(values) == 2 {
            return values[1]
        }
        return PyVal.PyNone
    }
    if method == "keys" or method == "values" or method == "items" {
        if not is_dict(base) {
            state.bad[0] = 1
            state.msg[0] = method + "() is only supported on dicts"
            return PyVal.PyNone
        }
        if len(values) != 0 {
            state.bad[0] = 1
            state.msg[0] = method + "() takes no arguments"
            return PyVal.PyNone
        }
        let keys = dict_keys(base)
        let vals = dict_vals(base)
        let out: [PyVal] = []
        var i = 0
        while i < len(keys) {
            if method == "keys" {
                push(out, keys[i])
            } else if method == "values" {
                push(out, vals[i])
            } else {
                let pair: [PyVal] = []
                push(pair, keys[i])
                push(pair, vals[i])
                push(out, PyVal.PyTuple(pair))
            }
            i = i + 1
        }
        return PyVal.PyList(out)
    }
    state.bad[0] = 1
    state.msg[0] = "unsupported method '" + method + "'"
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
        Expr.Binary(op, left, right) => apply_binop(state, op, eval_expr(state, left), eval_expr(state, right)),
        Expr.Compare2(op, left, right) => PyVal.PyBool(compare_values(state, eval_expr(state, left), eval_expr(state, right), op)),
        Expr.BinChain(first, ops, rest) => eval_binchain(state, first, ops, rest),
        Expr.Compare(left, ops, rights) => eval_compare(state, left, ops, rights),
        Expr.BoolChain(op, first, rest) => eval_boolchain(state, op, first, rest),
        Expr.Call(name, args) => eval_call(state, name, args),
        Expr.ListLit(elems) => PyVal.PyList(eval_elements(state, elems)),
        Expr.TupleLit(elems) => PyVal.PyTuple(eval_elements(state, elems)),
        Expr.DictLit(keys, vals) => eval_dict_items(state, keys, vals),
        Expr.Index(base, index) => eval_index(state, base, index),
        Expr.MethodCall(base, method, args) => eval_method(state, base, method, args)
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

fn assign_name(state: State, name: str, value: PyVal) void {
    let frames = state.frames
    env_set(frames[state.depth[0]], name, value)
}

fn finish_assign(state: State, name: str, value: PyVal) PyVal {
    assign_name(state, name, value)
    return PyVal.PyNone
}

fn finish_return(state: State, value: PyVal) PyVal {
    state.ret_val[0] = value
    state.ret_flag[0] = 1
    return PyVal.PyNone
}

fn set_flow(state: State, value: i64) PyVal {
    state.flow[0] = value
    return PyVal.PyNone
}

fn finish_index_assign(state: State, base_expr: Expr, index_expr: Expr, value: PyVal) PyVal {
    if state.bad[0] != 0 {
        return PyVal.PyNone
    }
    let target = eval_expr(state, base_expr)
    if state.bad[0] != 0 {
        return PyVal.PyNone
    }
    let index_val = eval_expr(state, index_expr)
    if state.bad[0] != 0 {
        return PyVal.PyNone
    }
    if is_list(target) {
        let items = list_items(target)
        let index = index_to_i64(state, index_val)
        if state.bad[0] != 0 {
            return PyVal.PyNone
        }
        let i = normalize_index(state, index, len(items))
        if state.bad[0] != 0 {
            return PyVal.PyNone
        }
        items[i] = value
        return PyVal.PyNone
    }
    if is_dict(target) {
        let uname = unhashable_type(index_val)
        if uname != "" {
            state.bad[0] = 1
            state.msg[0] = "unhashable type: '" + uname + "'"
            return PyVal.PyNone
        }
        let keys = dict_keys(target)
        let vals = dict_vals(target)
        let at = dict_find_key(keys, index_val)
        if at >= 0 {
            vals[at] = value
        } else {
            push(keys, index_val)
            push(vals, value)
        }
        return PyVal.PyNone
    }
    state.bad[0] = 1
    state.msg[0] = "object does not support item assignment"
    return PyVal.PyNone
}

fn run_block(state: State, stmts: [Stmt]) PyVal {
    var last = PyVal.PyNone
    var i = 0
    while i < len(stmts) and state.bad[0] == 0 and state.ret_flag[0] == 0
        and state.flow[0] == 0 {
        last = match stmts[i] {
            Stmt.Pass => PyVal.PyNone,
            Stmt.Assign(name, value) => finish_assign(state, name, eval_expr(state, value)),
            Stmt.IndexAssign(base, index, value) => finish_index_assign(state, base, index, eval_expr(state, value)),
            Stmt.ExprStmt(expr) => eval_expr(state, expr),
            Stmt.If(cond, body, orelse) => exec_if(state, cond, body, orelse),
            Stmt.While(cond, body) => exec_while(state, cond, body),
            Stmt.Def(name, params, body) => exec_def(state, name, params, body),
            Stmt.Return(expr) => finish_return(state, eval_expr(state, expr)),
            Stmt.For(name, header, body) => exec_for(state, name, header, body),
            Stmt.Break => set_flow(state, 1),
            Stmt.Continue => set_flow(state, 2)
        }
        i = i + 1
    }
    return last
}

fn exec_def(state: State, name: str, params: [str], body: [Stmt]) PyVal {
    push(state.funcs, PyFunction(name: name, params: params, body: body))
    return PyVal.PyNone
}

fn exec_if(state: State, cond: Expr, body: [Stmt], orelse: [Stmt]) PyVal {
    let c = eval_expr(state, cond)
    if state.bad[0] != 0 {
        return PyVal.PyNone
    }
    if is_truthy(c) {
        let ignored = run_block(state, body)
        return PyVal.PyNone
    }
    let ignored_else = run_block(state, orelse)
    return PyVal.PyNone
}

fn exec_while(state: State, cond: Expr, body: [Stmt]) PyVal {
    var looping = true
    state.loop_depth[0] = state.loop_depth[0] + 1
    while looping and state.bad[0] == 0 and state.ret_flag[0] == 0 {
        let c = eval_expr(state, cond)
        if state.bad[0] != 0 {
            state.loop_depth[0] = state.loop_depth[0] - 1
            return PyVal.PyNone
        }
        if is_truthy(c) {
            let ignored = run_block(state, body)
            if state.flow[0] == 1 {
                state.flow[0] = 0
                looping = false
            } else if state.flow[0] == 2 {
                state.flow[0] = 0
            }
        } else {
            looping = false
        }
    }
    state.loop_depth[0] = state.loop_depth[0] - 1
    return PyVal.PyNone
}

fn header_call_name(header: Expr) str {
    return match header {
        Expr.Call(name, args) => name,
        _ => ""
    }
}

fn header_call_args(header: Expr) [Expr] {
    let empty: [Expr] = []
    return match header {
        Expr.Call(name, args) => args,
        _ => empty
    }
}

fn exec_for(state: State, name: str, header: Expr, body: [Stmt]) PyVal {
    if header_call_name(header) == "range" {
        let args = header_call_args(header)
        let n = len(args)
        if n < 1 or n > 3 {
            state.bad[0] = 1
            state.msg[0] = "range() takes 1 to 3 arguments"
            return PyVal.PyNone
        }
        let vals: [PyVal] = []
        var i = 0
        while i < n and state.bad[0] == 0 {
            let v = eval_expr(state, args[i])
            if state.bad[0] == 0 {
                push(vals, v)
            }
            i = i + 1
        }
        if state.bad[0] != 0 {
            return PyVal.PyNone
        }
        var k = 0
        while k < n {
            if not is_numeric(vals[k]) {
                state.bad[0] = 1
                state.msg[0] = "range() arguments must be integers"
                return PyVal.PyNone
            }
            k = k + 1
        }
        var start = big_zero()
        var stop = big_zero()
        var step = big_from_i64(1)
        if n == 1 {
            stop = value_big(vals[0])
        } else if n == 2 {
            start = value_big(vals[0])
            stop = value_big(vals[1])
        } else {
            start = value_big(vals[0])
            stop = value_big(vals[1])
            step = value_big(vals[2])
        }
        if big_is_zero(step) {
            state.bad[0] = 1
            state.msg[0] = "range() arg 3 must not be zero"
            return PyVal.PyNone
        }
        let forward = big_cmp(step, big_zero()) > 0
        var current = start
        var looping = true
        state.loop_depth[0] = state.loop_depth[0] + 1
        while looping and state.bad[0] == 0 and state.ret_flag[0] == 0 {
            var go = false
            if forward {
                go = big_cmp(current, stop) < 0
            } else {
                go = big_cmp(current, stop) > 0
            }
            if go {
                assign_name(state, name, PyVal.PyInt(current))
                let ignored = run_block(state, body)
                if state.flow[0] == 1 {
                    state.flow[0] = 0
                    looping = false
                } else if state.bad[0] == 0 and state.ret_flag[0] == 0 {
                    if state.flow[0] == 2 {
                        state.flow[0] = 0
                    }
                    current = big_add(current, step)
                }
            } else {
                looping = false
            }
        }
        state.loop_depth[0] = state.loop_depth[0] - 1
        return PyVal.PyNone
    }
    let iter = eval_expr(state, header)
    if state.bad[0] != 0 {
        return PyVal.PyNone
    }
    var kind = 0
    var items: [PyVal] = []
    var text = ""
    var expected_size = -1
    if is_list(iter) {
        kind = 1
        items = list_items(iter)
    } else if is_tuple(iter) {
        kind = 2
        items = tuple_items(iter)
    } else if is_string(iter) {
        kind = 3
        text = value_string(iter)
    } else if is_dict(iter) {
        kind = 4
        items = dict_keys(iter)
        expected_size = len(items)
    } else {
        state.bad[0] = 1
        state.msg[0] = "object is not iterable"
        return PyVal.PyNone
    }
    state.loop_depth[0] = state.loop_depth[0] + 1
    var index = 0
    var looping = true
    while looping and state.bad[0] == 0 and state.ret_flag[0] == 0 {
        if kind == 4 and len(items) != expected_size {
            state.bad[0] = 1
            state.msg[0] = "dictionary changed size during iteration"
            looping = false
        }
        var next_value = PyVal.PyNone
        if kind == 3 {
            if index < len(text) {
                next_value = PyVal.PyStr(char_at(text, index))
            } else {
                looping = false
            }
        } else {
            if index < len(items) {
                next_value = items[index]
            } else {
                looping = false
            }
        }
        if looping {
            assign_name(state, name, next_value)
            let ignored = run_block(state, body)
            if state.flow[0] == 1 {
                state.flow[0] = 0
                looping = false
            } else {
                if state.flow[0] == 2 {
                    state.flow[0] = 0
                }
                index = index + 1
            }
        }
    }
    state.loop_depth[0] = state.loop_depth[0] - 1
    return PyVal.PyNone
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
    let globals = PyEnv(names: names, vals: vals)
    let frames: [PyEnv] = []
    push(frames, globals)
    let funcs: [PyFunction] = []
    let rets: [PyVal] = [PyVal.PyNone]
    let state = State(frames: frames, depth: [0], funcs: funcs, bad: [0], msg: [""],
                      ret_flag: [0], ret_val: rets, flow: [0], loop_depth: [0])
    let ignored = run_block(state, program)
    if state.bad[0] != 0 {
        print("python: error: " + state.msg[0])
        return 1
    }
    if state.ret_flag[0] != 0 {
        print("python: error: 'return' outside function")
        return 1
    }
    if state.flow[0] != 0 {
        if state.flow[0] == 1 {
            print("python: error: 'break' outside loop")
        } else {
            print("python: error: 'continue' outside loop")
        }
        return 1
    }
    return 0
}
