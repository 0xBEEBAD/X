fn add(a: i64, b: i64) i64
    requires a > 0
{
    return a + b
}

fn main() i64 {
    var total = 0
    var i = 1
    while i <= 3 {
        total = total + add(i, i)
        i = i + 1
    }
    print("sum = " + int_to_str(total))
    print(-7 / 3)
    print(-7 % 3)
    return 0
}
