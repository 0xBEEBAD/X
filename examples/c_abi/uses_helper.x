extern fn c_add(a: i64, b: i64) i64
extern fn c_mul(a: i64, b: i64) i64
extern fn c_weighted(a: i64, b: i64, c: i64) i64

fn main() i64 {
    print(c_add(19, 23))
    print(c_mul(6, 7))
    print(c_weighted(40, 3, 3))
    return 0
}
