#include <stdio.h>
#include "collatz.h"

int main(int argc, char **argv) {
    (void)argv;
    if (argc > 4000001) return 1;
    uint64_t total;
    jot_collatz(6000000 + argc - 1, &total);
    printf("%llu\n", (unsigned long long)total);
    return 0;
}
