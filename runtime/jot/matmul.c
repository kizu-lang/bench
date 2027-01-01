#include <stdio.h>
#include "matmul.h"

static double a[40000], b[40000], c[40000];

int main(int argc, char **argv) {
    (void)argv;
    if (argc > 39851) return 1;
    printf("%llu\n", (unsigned long long)jot_matmul(40000, 150 + argc - 1, a, b, c));
    return 0;
}
