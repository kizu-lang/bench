#include <stdio.h>
#include "sieve.h"

static uint8_t flags[2000000];

int main(int argc, char **argv) {
    (void)argv;
    uint64_t total = 0;
    for (int i = 0; i < 300 + argc - 1; ++i) total += jot_sieve(sizeof flags, flags);
    printf("%llu\n", (unsigned long long)total);
    return 0;
}
