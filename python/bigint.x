pub record Big(limbs: [i64], neg: bool)

pub record DivMod(q: Big, r: Big)

fn trimmed(limbs: [i64]) [i64] {
    var n = len(limbs)
    while n > 0 and limbs[n - 1] == 0 {
        n = n - 1
    }
    var out: [i64] = []
    var i = 0
    while i < n {
        push(out, limbs[i])
        i = i + 1
    }
    return out
}

fn normalized(limbs: [i64], neg: bool) Big {
    let clean = trimmed(limbs)
    if len(clean) == 0 {
        return Big(limbs: clean, neg: false)
    }
    return Big(limbs: clean, neg: neg)
}

fn clone(value: Big) Big {
    return normalized(value.limbs, value.neg)
}

fn cmp_mag(a: [i64], b: [i64]) i64 {
    if len(a) < len(b) {
        return -1
    }
    if len(a) > len(b) {
        return 1
    }
    var i = len(a) - 1
    while i >= 0 {
        if a[i] < b[i] {
            return -1
        }
        if a[i] > b[i] {
            return 1
        }
        i = i - 1
    }
    return 0
}

fn add_mag(a: [i64], b: [i64]) [i64] {
    var out: [i64] = []
    var carry = 0
    var i = 0
    while i < len(a) or i < len(b) {
        var sum = carry
        if i < len(a) {
            sum = sum + a[i]
        }
        if i < len(b) {
            sum = sum + b[i]
        }
        push(out, sum % 1000000000)
        carry = sum / 1000000000
        i = i + 1
    }
    if carry > 0 {
        push(out, carry)
    }
    return out
}

fn sub_mag(a: [i64], b: [i64]) [i64] {
    var out: [i64] = []
    var borrow = 0
    var i = 0
    while i < len(a) {
        var diff = a[i] - borrow
        if i < len(b) {
            diff = diff - b[i]
        }
        if diff < 0 {
            diff = diff + 1000000000
            borrow = 1
        } else {
            borrow = 0
        }
        push(out, diff)
        i = i + 1
    }
    return trimmed(out)
}

fn mul_mag(a: [i64], b: [i64]) [i64] {
    var out: [i64] = []
    var k = 0
    while k < len(a) + len(b) {
        push(out, 0)
        k = k + 1
    }
    var i = 0
    while i < len(a) {
        var carry = 0
        var j = 0
        while j < len(b) {
            let cur = out[i + j] + a[i] * b[j] + carry
            out[i + j] = cur % 1000000000
            carry = cur / 1000000000
            j = j + 1
        }
        out[i + len(b)] = carry
        i = i + 1
    }
    return out
}

fn mul_small(limbs: [i64], factor: i64) [i64] {
    if factor == 0 or len(limbs) == 0 {
        return []
    }
    var out: [i64] = []
    var carry = 0
    var i = 0
    while i < len(limbs) {
        let cur = limbs[i] * factor + carry
        push(out, cur % 1000000000)
        carry = cur / 1000000000
        i = i + 1
    }
    while carry > 0 {
        push(out, carry % 1000000000)
        carry = carry / 1000000000
    }
    return out
}

fn shift_base_add(limbs: [i64], digit: i64) [i64] {
    var out: [i64] = []
    var carry = digit
    var i = 0
    while i < len(limbs) {
        let cur = limbs[i] * 1000000000 + carry
        push(out, cur % 1000000000)
        carry = cur / 1000000000
        i = i + 1
    }
    if carry > 0 {
        push(out, carry)
    }
    return out
}

fn divmod_mag(a: [i64], b: [i64]) DivMod {
    var digits: [i64] = []
    var r: [i64] = []
    var i = len(a) - 1
    while i >= 0 {
        r = shift_base_add(r, a[i])
        var low = 0
        var high = 1000000000
        while low + 1 < high {
            let mid = (low + high) / 2
            if cmp_mag(mul_small(b, mid), r) <= 0 {
                low = mid
            } else {
                high = mid
            }
        }
        r = sub_mag(r, mul_small(b, low))
        if low != 0 or len(digits) > 0 {
            push(digits, low)
        }
        i = i - 1
    }
    var q: [i64] = []
    var k = len(digits) - 1
    while k >= 0 {
        push(q, digits[k])
        k = k - 1
    }
    return DivMod(q: Big(limbs: q, neg: false), r: Big(limbs: r, neg: false))
}

pub fn big_zero() Big {
    return Big(limbs: [], neg: false)
}

pub fn big_from_i64(value: i64) Big {
    if value == 0 {
        return big_zero()
    }
    let neg = value < 0
    var rest = value
    var limbs: [i64] = []
    if neg {
        // Divide the negative value directly so i64 min never needs negating.
        while rest < 0 {
            push(limbs, 0 - (rest % 1000000000))
            rest = rest / 1000000000
        }
    } else {
        while rest > 0 {
            push(limbs, rest % 1000000000)
            rest = rest / 1000000000
        }
    }
    return Big(limbs: limbs, neg: neg)
}

pub fn big_from_text(text: str) Big {
    let n = len(text)
    var neg = false
    var start = 0
    if n > 0 and char_at(text, 0) == "-" {
        neg = true
        start = 1
    }
    var limbs: [i64] = []
    var i = start
    while i < n {
        var carry = ord(char_at(text, i)) - 48
        var k = 0
        while k < len(limbs) {
            let cur = limbs[k] * 10 + carry
            limbs[k] = cur % 1000000000
            carry = cur / 1000000000
            k = k + 1
        }
        if carry > 0 {
            push(limbs, carry)
        }
        i = i + 1
    }
    return normalized(limbs, neg)
}

fn pad9(value: i64) str {
    var chunk = int_to_str(value)
    while len(chunk) < 9 {
        chunk = "0" + chunk
    }
    return chunk
}

pub fn big_to_text(value: Big) str {
    if len(value.limbs) == 0 {
        return "0"
    }
    var out = int_to_str(value.limbs[len(value.limbs) - 1])
    var i = len(value.limbs) - 2
    while i >= 0 {
        out = out + pad9(value.limbs[i])
        i = i - 1
    }
    if value.neg {
        return "-" + out
    }
    return out
}

pub fn big_is_zero(value: Big) bool {
    return len(value.limbs) == 0
}

pub fn big_neg(value: Big) Big {
    return normalized(value.limbs, not value.neg)
}

pub fn big_add(a: Big, b: Big) Big {
    if len(a.limbs) == 0 {
        return clone(b)
    }
    if len(b.limbs) == 0 {
        return clone(a)
    }
    if a.neg == b.neg {
        return normalized(add_mag(a.limbs, b.limbs), a.neg)
    }
    let order = cmp_mag(a.limbs, b.limbs)
    if order == 0 {
        return big_zero()
    }
    if order > 0 {
        return normalized(sub_mag(a.limbs, b.limbs), a.neg)
    }
    return normalized(sub_mag(b.limbs, a.limbs), b.neg)
}

pub fn big_sub(a: Big, b: Big) Big {
    return big_add(a, big_neg(b))
}

pub fn big_mul(a: Big, b: Big) Big {
    if len(a.limbs) == 0 or len(b.limbs) == 0 {
        return big_zero()
    }
    return normalized(mul_mag(a.limbs, b.limbs), a.neg != b.neg)
}

pub fn big_pow(a: Big, exponent: i64) Big {
    if exponent == 0 {
        return Big(limbs: [1], neg: false)
    }
    if len(a.limbs) == 0 {
        return big_zero()
    }
    var result = Big(limbs: [1], neg: false)
    var base = a
    var e = exponent
    while e > 0 {
        if e % 2 == 1 {
            result = big_mul(result, base)
        }
        e = e / 2
        if e > 0 {
            base = big_mul(base, base)
        }
    }
    return result
}

pub fn big_cmp(a: Big, b: Big) i64 {
    let a_neg = a.neg and len(a.limbs) > 0
    let b_neg = b.neg and len(b.limbs) > 0
    if a_neg and not b_neg {
        return -1
    }
    if not a_neg and b_neg {
        return 1
    }
    let order = cmp_mag(a.limbs, b.limbs)
    if a_neg {
        return 0 - order
    }
    return order
}

pub fn big_divmod(a: Big, b: Big) DivMod {
    let mag = divmod_mag(a.limbs, b.limbs)
    let q_mag = mag.q.limbs
    let r_mag = mag.r.limbs
    if len(r_mag) == 0 {
        return DivMod(q: normalized(q_mag, a.neg != b.neg), r: big_zero())
    }
    if a.neg == b.neg {
        return DivMod(q: normalized(q_mag, false), r: normalized(r_mag, b.neg))
    }
    let q_adj = add_mag(q_mag, [1])
    let r_adj = sub_mag(b.limbs, r_mag)
    return DivMod(q: normalized(q_adj, true), r: normalized(r_adj, b.neg))
}

pub fn big_exponent_i64(value: Big) i64 {
    if value.neg and len(value.limbs) > 0 {
        return -1
    }
    let n = len(value.limbs)
    if n > 3 {
        return -1
    }
    if n == 3 {
        if cmp_mag(value.limbs, [854775807, 223372036, 9]) > 0 {
            return -1
        }
    }
    var result = 0
    var i = n - 1
    while i >= 0 {
        result = result * 1000000000 + value.limbs[i]
        i = i - 1
    }
    return result
}
