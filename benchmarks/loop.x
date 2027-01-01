fn main() i64 {
    let limit = 100000000 + argc()
    var i = 0
    var total = 0
    while i < limit {
        total = total + i
        i = i + 1
    }
    print(total)
    return 0
}
