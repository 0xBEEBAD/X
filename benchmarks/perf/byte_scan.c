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
    int64_t data[256];
    for (int64_t i = 0; i < 256; i++) {
        data[i] = (i * 37 + 11) % 251;
    }
    int64_t total = 0;
    for (int64_t round = 0; round < rounds; round++) {
        for (int64_t j = 0; j < 256; j++) {
            int64_t b = data[j];
            int64_t next;
            if (b % 2 == 0) {
                if (__builtin_add_overflow(total, b, &next)) {
                    fprintf(stderr, "error[X-ARITH-OVERFLOW]: i64 arithmetic overflow\n");
                    return 1;
                }
            } else {
                if (__builtin_sub_overflow(total, b, &next)) {
                    fprintf(stderr, "error[X-ARITH-OVERFLOW]: i64 arithmetic overflow\n");
                    return 1;
                }
            }
            total = next;
        }
    }
    printf("%" PRId64 "\n", total);
    return 0;
}
