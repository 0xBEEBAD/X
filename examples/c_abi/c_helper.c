#include <stdint.h>

__declspec(dllexport) int64_t c_add(int64_t a, int64_t b) {
    return a + b;
}

__declspec(dllexport) int64_t c_mul(int64_t a, int64_t b) {
    return a * b;
}

__declspec(dllexport) int64_t c_weighted(int64_t a, int64_t b, int64_t c) {
    return a * b + c;
}
