fn parse_i64(text: str) i64 {
    var value = 0
    var i = 0
    while i < len(text) {
        value = value * 10 + (ord(char_at(text, i)) - 48)
        i = i + 1
    }
    return value
}

fn parse_factor(tokens: [i64], pos: [i64]) i64 {
    let index = pos[0]
    let token = tokens[index]
    if token == 103 {
        pos[0] = index + 1
        let value = parse_sum(tokens, pos)
        pos[0] = pos[0] + 1
        return value
    }
    pos[0] = index + 1
    return token
}

fn parse_term(tokens: [i64], pos: [i64]) i64 {
    var value = parse_factor(tokens, pos)
    while pos[0] < len(tokens) and tokens[pos[0]] == 102 {
        pos[0] = pos[0] + 1
        let factor = parse_factor(tokens, pos)
        value = value * factor
    }
    return value
}

fn parse_sum(tokens: [i64], pos: [i64]) i64 {
    var value = parse_term(tokens, pos)
    while pos[0] < len(tokens) {
        let token = tokens[pos[0]]
        if token == 100 {
            pos[0] = pos[0] + 1
            let term = parse_term(tokens, pos)
            value = value + term
        } else if token == 101 {
            pos[0] = pos[0] + 1
            let term = parse_term(tokens, pos)
            value = value - term
        } else {
            return value
        }
    }
    return value
}

fn main() i64 {
    let rounds = parse_i64(arg(0))
    var tokens: [i64] = [103, 103, 1, 100, 2, 104, 102, 4, 101, 103, 5, 100, 6, 104, 104, 102, 103, 7, 100, 8, 102, 9, 104]
    var total = 0
    var round = 0
    while round < rounds {
        tokens[2] = (tokens[2] % 9) + 1
        tokens[17] = (tokens[17] % 9) + 1
        let pos: [i64] = [0]
        let value = parse_sum(tokens, pos)
        total = total + value
        round = round + 1
    }
    print(total)
    return 0
}
