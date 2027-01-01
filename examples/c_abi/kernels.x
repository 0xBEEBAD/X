record Point(x: i64, y: i64)
record Flagged(value: i64, flag: bool)
record Tick(value: i64)
record Marked(flag: bool, value: i64)

pub export fn x_add(a: i64, b: i64) i64 {
    return a + b
}

export fn x_swap_point(point: Point) Point {
    return Point(x: point.y, y: point.x)
}

export fn x_point_sum(point: Point) i64 {
    return point.x + point.y
}

export fn x_make_point(x: i64, y: i64) Point {
    return Point(x: x, y: y)
}

export fn x_flagged_value(flagged: Flagged) i64 {
    return flagged.value
}

export fn x_make_flagged(value: i64, flag: bool) Flagged {
    return Flagged(value: value, flag: flag)
}

export fn x_not(flag: bool) bool {
    return not flag
}

export fn x_nonnegative(a: i64) i64 requires a >= 0 {
    return a
}

export fn x_ping() void {
    print("ping")
}

export fn x_tick_add(tick: Tick, delta: i64) i64 {
    return tick.value + delta
}

export fn x_make_tick(value: i64) Tick {
    return Tick(value: value)
}

export fn x_marked_value(marked: Marked) i64 {
    return marked.value
}

export fn x_make_marked(flag: bool, value: i64) Marked {
    return Marked(flag: flag, value: value)
}

fn main() i64 {
    return 0
}
