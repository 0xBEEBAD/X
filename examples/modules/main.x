import greet
import shapes

fn main() i64 {
    let p = Point(x: 3, y: 4)
    print(greet(p))

    let r = Shape.Rect(5, 6)
    print(area(r))
    print(match r {
        Shape.Circle(radius) => radius,
        Shape.Rect(width, height) => width + height,
        Shape.Empty => 0
    })
    return 0
}
