#include "binarytrees.h"
#include <stdio.h>
#include <stdlib.h>

enum { BUILD_AND_CHECK, BUILD, CHECK };

static uint64_t nodes(int depth) {
    return (UINT64_C(1) << (depth + 1)) - 1;
}

int main(int argc, char **argv) {
    (void)argv;
    const int max = 18 + argc - 1;
    if (max > 29) return 1;
    const uint64_t stretch = nodes(max + 1);
    uint64_t *arena = malloc(stretch * sizeof *arena);
    if (!arena) return 1;
    uint64_t total = jot_binarytrees(stretch, arena, BUILD_AND_CHECK);
    const uint64_t live = nodes(max);
    uint64_t *scratch = arena + live;
    jot_binarytrees(live, arena, BUILD);
    for (int d = 4; d <= max; d += 2) {
        const uint64_t count = nodes(d);
        const uint64_t iterations = UINT64_C(1) << (max - d + 4);
        for (uint64_t i = 0; i < iterations; i++) {
            total += jot_binarytrees(count, scratch, BUILD_AND_CHECK);
        }
    }
    total += jot_binarytrees(live, arena, CHECK);
    free(arena);
    printf("%llu\n", (unsigned long long)total);
    return 0;
}
