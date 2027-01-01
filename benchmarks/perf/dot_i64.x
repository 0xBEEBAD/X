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
    let rounds = parse_i64(arg(0))
    var a: [i64] = []
    var b: [i64] = []
    var i = 0
    while i < 1024 {
        push(a, (i * 13 + 7) % 17)
        push(b, (i * 29 + 3) % 19)
        i = i + 1
    }
    var total = 0
    var round = 0
    while round < rounds {
        var j = 0
        while j < len(a) {
            total = total + a[j] * b[j]
            j = j + 1
        }
        round = round + 1
    }
    print(total)
    return 0
}
