pub record Token(kind: str, text: str, start: i64, end: i64, line: i64, column: i64)

pub record LexIssue(code: str, message: str, line: i64, column: i64)

pub enum LexResult {
    Tokens([Token]),
    Failed(LexIssue)
}

fn starts_ident(ch: str) bool {
    let c = ord(ch)
    return c == 95 or (c >= 65 and c <= 90) or (c >= 97 and c <= 122)
}

fn is_ident_continue(ch: str) bool {
    let c = ord(ch)
    return starts_ident(ch) or (c >= 48 and c <= 57)
}

fn is_digit(ch: str) bool {
    let c = ord(ch)
    return c >= 48 and c <= 57
}

fn keyword_kind(word: str) str {
    if word == "fn" {
        return "fn"
    } else if word == "let" {
        return "let"
    } else if word == "var" {
        return "var"
    } else if word == "return" {
        return "return"
    } else if word == "if" {
        return "if"
    } else if word == "else" {
        return "else"
    } else if word == "while" {
        return "while"
    } else if word == "requires" {
        return "requires"
    } else if word == "record" {
        return "record"
    } else if word == "enum" {
        return "enum"
    } else if word == "match" {
        return "match"
    } else if word == "import" {
        return "import"
    } else if word == "pub" {
        return "pub"
    } else if word == "export" {
        return "export"
    } else if word == "extern" {
        return "extern"
    } else if word == "true" {
        return "true"
    } else if word == "false" {
        return "false"
    } else if word == "and" {
        return "and"
    } else if word == "or" {
        return "or"
    } else if word == "not" {
        return "not"
    } else if word == "i64" {
        return "i64"
    } else if word == "bool" {
        return "bool"
    } else if word == "str" {
        return "str"
    } else if word == "void" {
        return "void"
    }
    return "ident"
}

fn add_token(tokens: [Token], kind: str, text: str, start: i64, end: i64, line: i64, column: i64) void {
    push(tokens, Token(kind: kind, text: text, start: start, end: end, line: line, column: column))
}

fn failed(code: str, message: str, line: i64, column: i64) LexResult {
    return LexResult.Failed(LexIssue(code: code, message: message, line: line, column: column))
}

pub fn tokenize(source: str) LexResult {
    let n = len(source)
    var pos = 0
    var byte_pos = 0
    var line = 1
    var col = 1
    var tokens: [Token] = []

    while pos < n {
        let ch = char_at(source, pos)
        let c = ord(ch)
        if c == 32 or c == 9 or c == 13 {
            pos = pos + 1
            byte_pos = byte_pos + 1
            col = col + 1
        } else if c == 10 {
            pos = pos + 1
            byte_pos = byte_pos + 1
            line = line + 1
            col = 1
        } else if ch == "/" and pos + 1 < n and char_at(source, pos + 1) == "/" {
            pos = pos + 2
            byte_pos = byte_pos + 2
            col = col + 2
            while pos < n and char_at(source, pos) != "\n" {
                let skipped = char_at(source, pos)
                pos = pos + 1
                byte_pos = byte_pos + utf8_len(skipped)
                col = col + 1
            }
        } else if starts_ident(ch) {
            let start = byte_pos
            let start_pos = pos
            let start_line = line
            let start_col = col
            while pos < n and is_ident_continue(char_at(source, pos)) {
                pos = pos + 1
                byte_pos = byte_pos + 1
                col = col + 1
            }
            let word = substring(source, start_pos, pos)
            add_token(tokens, keyword_kind(word), word, start, byte_pos, start_line, start_col)
        } else if is_digit(ch) {
            let start = byte_pos
            let start_pos = pos
            let start_line = line
            let start_col = col
            while pos < n and is_digit(char_at(source, pos)) {
                pos = pos + 1
                byte_pos = byte_pos + 1
                col = col + 1
            }
            let word = substring(source, start_pos, pos)
            add_token(tokens, "int", word, start, byte_pos, start_line, start_col)
        } else if ch == "\"" {
            let start = byte_pos
            let start_line = line
            let start_col = col
            pos = pos + 1
            byte_pos = byte_pos + 1
            col = col + 1
            var value = ""
            var closed = false
            while pos < n and not closed {
                let item = char_at(source, pos)
                if item == "\"" {
                    pos = pos + 1
                    byte_pos = byte_pos + 1
                    col = col + 1
                    closed = true
                } else if item == "\n" or item == "\r" {
                    return failed("X-LEX-STRING", "newline in string literal", start_line, start_col)
                } else if item == "\\" {
                    let slash_line = line
                    let slash_col = col
                    pos = pos + 1
                    byte_pos = byte_pos + 1
                    col = col + 1
                    if pos >= n {
                        return failed("X-LEX-STRING", "unterminated escape", slash_line, slash_col)
                    }
                    let escaped = char_at(source, pos)
                    if escaped == "n" {
                        value = value + "\n"
                    } else if escaped == "t" {
                        value = value + "\t"
                    } else if escaped == "r" {
                        value = value + "\r"
                    } else if escaped == "\\" {
                        value = value + "\\"
                    } else if escaped == "\"" {
                        value = value + "\""
                    } else if escaped == "0" {
                        value = value + "\0"
                    } else {
                        return failed("X-LEX-ESCAPE", "unknown escape \\" + escaped, slash_line, slash_col)
                    }
                    pos = pos + 1
                    byte_pos = byte_pos + 1
                    col = col + 1
                } else {
                    value = value + item
                    pos = pos + 1
                    byte_pos = byte_pos + utf8_len(item)
                    col = col + 1
                }
            }
            if not closed {
                return failed("X-LEX-STRING", "unterminated string literal", start_line, start_col)
            }
            add_token(tokens, "str", value, start, byte_pos, start_line, start_col)
        } else if ch == "=" and pos + 1 < n and char_at(source, pos + 1) == "=" {
            let start_line = line
            let start_col = col
            let start = byte_pos
            pos = pos + 2
            byte_pos = byte_pos + 2
            col = col + 2
            add_token(tokens, "==", "==", start, byte_pos, start_line, start_col)
        } else if ch == "=" and pos + 1 < n and char_at(source, pos + 1) == ">" {
            let start_line = line
            let start_col = col
            let start = byte_pos
            pos = pos + 2
            byte_pos = byte_pos + 2
            col = col + 2
            add_token(tokens, "=>", "=>", start, byte_pos, start_line, start_col)
        } else if ch == "!" and pos + 1 < n and char_at(source, pos + 1) == "=" {
            let start_line = line
            let start_col = col
            let start = byte_pos
            pos = pos + 2
            byte_pos = byte_pos + 2
            col = col + 2
            add_token(tokens, "!=", "!=", start, byte_pos, start_line, start_col)
        } else if ch == "<" and pos + 1 < n and char_at(source, pos + 1) == "=" {
            let start_line = line
            let start_col = col
            let start = byte_pos
            pos = pos + 2
            byte_pos = byte_pos + 2
            col = col + 2
            add_token(tokens, "<=", "<=", start, byte_pos, start_line, start_col)
        } else if ch == ">" and pos + 1 < n and char_at(source, pos + 1) == "=" {
            let start_line = line
            let start_col = col
            let start = byte_pos
            pos = pos + 2
            byte_pos = byte_pos + 2
            col = col + 2
            add_token(tokens, ">=", ">=", start, byte_pos, start_line, start_col)
        } else if ch == "+" or ch == "-" or ch == "*" or ch == "/"
            or ch == "%" or ch == "(" or ch == ")" or ch == "{" or ch == "}"
            or ch == ":" or ch == "," or ch == ";" or ch == "=" or ch == "<" or ch == ">"
            or ch == "." or ch == "[" or ch == "]" {
            add_token(tokens, ch, ch, byte_pos, byte_pos + 1, line, col)
            pos = pos + 1
            byte_pos = byte_pos + 1
            col = col + 1
        } else {
            return failed("X-LEX-CHAR", "unexpected character '" + ch + "'", line, col)
        }
    }
    add_token(tokens, "EOF", "", byte_pos, byte_pos, line, col)
    return LexResult.Tokens(tokens)
}

fn print_tokens(tokens: [Token]) i64 {
    var i = 0
    while i < len(tokens) {
        let token = tokens[i]
        if token.kind != "EOF" {
            print(token.kind + "\t" + int_to_str(token.start) + "\t" + int_to_str(token.end))
        }
        i = i + 1
    }
    return 0
}

fn print_issue(path: str, issue: LexIssue) i64 {
    print(path + ":" + int_to_str(issue.line) + ":" + int_to_str(issue.column)
          + ": error[" + issue.code + "]: " + issue.message)
    return 1
}

fn main() i64 {
    if argc() < 1 {
        print("usage: lexer.x FILE")
        return 2
    }
    let path = arg(0)
    let source = read_file(path)
    return match tokenize(source) {
        LexResult.Tokens(tokens) => print_tokens(tokens),
        LexResult.Failed(issue) => print_issue(path, issue)
    }
}
