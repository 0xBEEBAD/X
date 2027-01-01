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
    var data: [i64] = []
    var i = 0
    while i < 256 {
        push(data, (i * 37 + 11) % 251)
        i = i + 1
    }
    var total = 0
    var round = 0
    while round < rounds {
        var j = 0
        while j < 256 {
            let b = data[j]
            if b % 2 == 0 {
                total = total + b
            } else {
                total = total - b
            }
            j = j + 1
        }
        round = round + 1
    }
    print(total)
    return 0
}
