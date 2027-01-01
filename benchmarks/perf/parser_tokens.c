#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

static int64_t parse_i64(const char* text) {
    int64_t value = 0;
    while (*text != '\0') {
        value = value * 10 + (*text - '0');
        text++;
    }
    return value;
}

static int64_t parse_sum(const int64_t* tokens, int64_t len, int64_t* pos);

static int64_t checked_add(int64_t a, int64_t b) {
    int64_t next;
    if (__builtin_add_overflow(a, b, &next)) {
        fprintf(stderr, "error[X-ARITH-OVERFLOW]: i64 arithmetic overflow\n");
        exit(1);
    }
    return next;
}

static int64_t checked_sub(int64_t a, int64_t b) {
    int64_t next;
    if (__builtin_sub_overflow(a, b, &next)) {
        fprintf(stderr, "error[X-ARITH-OVERFLOW]: i64 arithmetic overflow\n");
        exit(1);
    }
    return next;
}

static int64_t checked_mul(int64_t a, int64_t b) {
    int64_t next;
    if (__builtin_mul_overflow(a, b, &next)) {
        fprintf(stderr, "error[X-ARITH-OVERFLOW]: i64 arithmetic overflow\n");
        exit(1);
    }
    return next;
}

static int64_t parse_factor(const int64_t* tokens, int64_t len, int64_t* pos) {
    (void)len;
    int64_t index = *pos;
    int64_t token = tokens[index];
    if (token == 103) {
        *pos = index + 1;
        int64_t value = parse_sum(tokens, len, pos);
        *pos = *pos + 1;
        return value;
    }
    *pos = index + 1;
    return token;
}

static int64_t parse_term(const int64_t* tokens, int64_t len, int64_t* pos) {
    int64_t value = parse_factor(tokens, len, pos);
    while (*pos < len && tokens[*pos] == 102) {
        *pos = *pos + 1;
        int64_t factor = parse_factor(tokens, len, pos);
        value = checked_mul(value, factor);
    }
    return value;
}

static int64_t parse_sum(const int64_t* tokens, int64_t len, int64_t* pos) {
    int64_t value = parse_term(tokens, len, pos);
    while (*pos < len) {
        int64_t token = tokens[*pos];
        if (token == 100) {
            *pos = *pos + 1;
            int64_t term = parse_term(tokens, len, pos);
            value = checked_add(value, term);
        } else if (token == 101) {
            *pos = *pos + 1;
            int64_t term = parse_term(tokens, len, pos);
            value = checked_sub(value, term);
        } else {
            return value;
        }
    }
    return value;
}

int main(int argc, char** argv) {
    if (argc < 2) {
        return 2;
    }
    int64_t rounds = parse_i64(argv[1]);
    int64_t tokens[] = {103, 103, 1, 100, 2, 104, 102, 4, 101, 103, 5, 100, 6, 104, 104, 102, 103, 7, 100, 8, 102, 9, 104};
    int64_t len = (int64_t)(sizeof(tokens) / sizeof(tokens[0]));
    int64_t total = 0;
    for (int64_t round = 0; round < rounds; round++) {
        tokens[2] = (tokens[2] % 9) + 1;
        tokens[17] = (tokens[17] % 9) + 1;
        int64_t pos = 0;
        int64_t value = parse_sum(tokens, len, &pos);
        total = checked_add(total, value);
    }
    printf("%" PRId64 "\n", total);
    return 0;
}
