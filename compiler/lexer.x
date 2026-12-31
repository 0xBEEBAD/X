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

fn main() i64 {
    if argc() < 1 {
        print("usage: lexer.x FILE")
        return 2
    }
    let path = arg(0)
    let source = read_file(path)
    let n = len(source)
    var pos = 0
    var byte_pos = 0
    var line = 1
    var col = 1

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
            while pos < n and is_ident_continue(char_at(source, pos)) {
                pos = pos + 1
                byte_pos = byte_pos + 1
                col = col + 1
            }
            let word = substring(source, start_pos, pos)
            print(keyword_kind(word) + "\t" + int_to_str(start) + "\t" + int_to_str(byte_pos))
        } else if is_digit(ch) {
            let start = byte_pos
            while pos < n and is_digit(char_at(source, pos)) {
                pos = pos + 1
                byte_pos = byte_pos + 1
                col = col + 1
            }
            print("int\t" + int_to_str(start) + "\t" + int_to_str(byte_pos))
        } else if ch == "\"" {
            let start = byte_pos
            let start_line = line
            let start_col = col
            pos = pos + 1
            byte_pos = byte_pos + 1
            col = col + 1
            var closed = false
            while pos < n and not closed {
                let item = char_at(source, pos)
                if item == "\"" {
                    pos = pos + 1
                    byte_pos = byte_pos + 1
                    col = col + 1
                    closed = true
                } else if item == "\n" or item == "\r" {
                    print(path + ":" + int_to_str(start_line) + ":" + int_to_str(start_col)
                          + ": error[X-LEX-STRING]: newline in string literal")
                    return 1
                } else if item == "\\" {
                    let slash_line = line
                    let slash_col = col
                    pos = pos + 1
                    byte_pos = byte_pos + 1
                    col = col + 1
                    if pos >= n {
                        print(path + ":" + int_to_str(slash_line) + ":" + int_to_str(slash_col)
                              + ": error[X-LEX-STRING]: unterminated escape")
                        return 1
                    }
                    let escaped = char_at(source, pos)
                    if escaped == "n" or escaped == "t" or escaped == "r"
                        or escaped == "\\" or escaped == "\"" or escaped == "0" {
                        pos = pos + 1
                        byte_pos = byte_pos + 1
                        col = col + 1
                    } else {
                        print(path + ":" + int_to_str(slash_line) + ":" + int_to_str(slash_col)
                              + ": error[X-LEX-ESCAPE]: unknown escape")
                        return 1
                    }
                } else {
                    pos = pos + 1
                    byte_pos = byte_pos + utf8_len(item)
                    col = col + 1
                }
            }
            if not closed {
                print(path + ":" + int_to_str(start_line) + ":" + int_to_str(start_col)
                      + ": error[X-LEX-STRING]: unterminated string literal")
                return 1
            }
            print("str\t" + int_to_str(start) + "\t" + int_to_str(byte_pos))
        } else if ch == "=" and pos + 1 < n and char_at(source, pos + 1) == "=" {
            print("==\t" + int_to_str(byte_pos) + "\t" + int_to_str(byte_pos + 2))
            pos = pos + 2
            byte_pos = byte_pos + 2
            col = col + 2
        } else if ch == "=" and pos + 1 < n and char_at(source, pos + 1) == ">" {
            print("=>\t" + int_to_str(byte_pos) + "\t" + int_to_str(byte_pos + 2))
            pos = pos + 2
            byte_pos = byte_pos + 2
            col = col + 2
        } else if ch == "!" and pos + 1 < n and char_at(source, pos + 1) == "=" {
            print("!=\t" + int_to_str(byte_pos) + "\t" + int_to_str(byte_pos + 2))
            pos = pos + 2
            byte_pos = byte_pos + 2
            col = col + 2
        } else if ch == "<" and pos + 1 < n and char_at(source, pos + 1) == "=" {
            print("<=\t" + int_to_str(byte_pos) + "\t" + int_to_str(byte_pos + 2))
            pos = pos + 2
            byte_pos = byte_pos + 2
            col = col + 2
        } else if ch == ">" and pos + 1 < n and char_at(source, pos + 1) == "=" {
            print(">=\t" + int_to_str(byte_pos) + "\t" + int_to_str(byte_pos + 2))
            pos = pos + 2
            byte_pos = byte_pos + 2
            col = col + 2
        } else if ch == "+" or ch == "-" or ch == "*" or ch == "/"
            or ch == "%" or ch == "(" or ch == ")" or ch == "{" or ch == "}"
            or ch == ":" or ch == "," or ch == ";" or ch == "=" or ch == "<" or ch == ">"
            or ch == "." or ch == "[" or ch == "]" {
            print(ch + "\t" + int_to_str(byte_pos) + "\t" + int_to_str(byte_pos + 1))
            pos = pos + 1
            byte_pos = byte_pos + 1
            col = col + 1
        } else {
            print(path + ":" + int_to_str(line) + ":" + int_to_str(col)
                  + ": error[X-LEX-CHAR]: unexpected character")
            return 1
        }
    }
    return 0
}
