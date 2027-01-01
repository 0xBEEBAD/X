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
    int64_t n = parse_i64(argv[1]);
    int64_t sum = 0;
    for (int64_t i = 1; i <= n; i++) {
        int64_t next;
        if (__builtin_add_overflow(sum, i, &next)) {
            fprintf(stderr, "error[X-ARITH-OVERFLOW]: i64 arithmetic overflow\n");
            return 1;
        }
        sum = next;
    }
    printf("%" PRId64 "\n", sum);
    return 0;
}
