#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>

static int64_t parse_i64(const char* text) {
    int64_t value = 0;
    while (*text != '\0') {
        value = value * 10 + (*text - '0');
        text++;
    }
    return value;
}

int main(int argc, char** argv) {
    if (argc < 2) {
        return 2;
    }
    int64_t rounds = parse_i64(argv[1]);
    int64_t a[1024];
    int64_t b[1024];
    for (int64_t i = 0; i < 1024; i++) {
        a[i] = (i * 13 + 7) % 17;
        b[i] = (i * 29 + 3) % 19;
    }
    int64_t total = 0;
    for (int64_t round = 0; round < rounds; round++) {
        for (int64_t j = 0; j < 1024; j++) {
            int64_t product;
            if (__builtin_mul_overflow(a[j], b[j], &product)) {
                fprintf(stderr, "error[X-ARITH-OVERFLOW]: i64 arithmetic overflow\n");
                return 1;
            }
            int64_t next;
            if (__builtin_add_overflow(total, product, &next)) {
                fprintf(stderr, "error[X-ARITH-OVERFLOW]: i64 arithmetic overflow\n");
                return 1;
            }
            total = next;
        }
    }
    printf("%" PRId64 "\n", total);
    return 0;
}
