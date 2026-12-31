pub record Point(x: i64, y: i64)

pub enum Shape {
    Circle(i64),
    Rect(i64, i64),
    Empty
}

pub fn area(s: Shape) i64 {
    return match s {
        Shape.Circle(radius) => radius * radius * 3,
        Shape.Rect(width, height) => width * height,
        Shape.Empty => 0
    }
}
