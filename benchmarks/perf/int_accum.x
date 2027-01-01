fn parse_i64(text: str) i64 {
    var value = 0
    var i = 0
    while i < len(text) {
        value = value * 10 + (ord(char_at(text, i)) - 48)
        i = i + 1
    }
    return value
}

fn main() i64 {
    let n = parse_i64(arg(0))
    var sum = 0
    var i = 1
    while i <= n {
        sum = sum + i
        i = i + 1
    }
    print(sum)
    return 0
}
