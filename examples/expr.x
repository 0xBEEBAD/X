enum Expr {
    Int(i64),
    Add(Expr, Expr),
    Mul(Expr, Expr)
}

fn eval(e: Expr) i64 {
    return match e {
        Expr.Int(n) => n,
        Expr.Add(a, b) => eval(a) + eval(b),
        Expr.Mul(a, b) => eval(a) * eval(b)
    }
}

fn main() i64 {
    let expression = Expr.Add(
        Expr.Int(19),
        Expr.Mul(Expr.Int(6), Expr.Int(7))
    )
    print(eval(expression))
    return 0
}
