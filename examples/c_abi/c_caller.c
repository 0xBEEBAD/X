#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

#include "kernels.h"

_Static_assert(sizeof(Point) == 16, "Point must be two 64-bit words");
_Static_assert(sizeof(Flagged) == 16, "Flagged must be a value plus a bool byte");
_Static_assert(offsetof(Flagged, flag) == 8, "Flagged.flag must follow the value");
_Static_assert(sizeof(Tick) == 8, "Tick must be one 64-bit word");
_Static_assert(sizeof(Marked) == 16, "Marked must be a bool byte plus a value");
_Static_assert(offsetof(Marked, value) == 8, "Marked.value must be 8-byte aligned");

static int check(const char* label, int64_t actual, int64_t expected) {
    if (actual == expected) {
        return 0;
    }
    printf("%s: expected %lld, found %lld\n", label, (long long)expected, (long long)actual);
    return 1;
}

int main(int argc, char** argv) {
    int failures = 0;
    if (argc > 1 && strcmp(argv[1], "error") == 0) {
        printf("before\n");
        fflush(stdout);
        x_nonnegative(-1);
        printf("after\n");
        return 0;
    }

    x_ping();

    failures += check("x_add", x_add(19, 23), 42);

    Point point = {3, 4};
    failures += check("x_point_sum", x_point_sum(point), 7);
    Point swapped = x_swap_point(point);
    failures += check("x_swap_point.x", swapped.x, 4);
    failures += check("x_swap_point.y", swapped.y, 3);
    Point made = x_make_point(11, 12);
    failures += check("x_make_point.x", made.x, 11);
    failures += check("x_make_point.y", made.y, 12);

    Flagged flagged = {5, 1};
    failures += check("x_flagged_value", x_flagged_value(flagged), 5);
    Flagged flagged_on = x_make_flagged(9, 1);
    failures += check("x_make_flagged.value", flagged_on.value, 9);
    failures += check("x_make_flagged.flag", flagged_on.flag, 1);
    Flagged flagged_off = x_make_flagged(9, 0);
    failures += check("x_make_flagged.off", flagged_off.flag, 0);

    failures += check("x_not.true", x_not(1), 0);
    failures += check("x_not.false", x_not(0), 1);
    failures += check("x_nonnegative", x_nonnegative(7), 7);

    Tick tick = {10};
    failures += check("x_tick_add", x_tick_add(tick, 5), 15);
    Tick made_tick = x_make_tick(88);
    failures += check("x_make_tick", made_tick.value, 88);

    Marked marked = {1, 21};
    failures += check("x_marked_value", x_marked_value(marked), 21);
    Marked made_marked = x_make_marked(0, 34);
    failures += check("x_make_marked.flag", made_marked.flag, 0);
    failures += check("x_make_marked.value", made_marked.value, 34);

    if (failures != 0) {
        printf("%d check(s) failed\n", failures);
        return 1;
    }
    printf("c calls passed\n");
    return 0;
}
