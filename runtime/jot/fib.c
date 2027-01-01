#include <stdio.h>
#include "fib.h"

int main(int argc, char **argv) {
    (void)argv;
    if (argc > 4) return 1;
    uint64_t stack[64];
    printf("%llu\n", (unsigned long long)jot_fib(4294967296ULL, stack, 42 + argc - 1));
    return 0;
}
