#include <stdio.h>
#include "nbody.h"

int main(int argc, char **argv) {
    (void)argv;
    Body bodies[5];
    printf("%lld\n", (long long)jot_nbody(20000000 + argc - 1, bodies));
    return 0;
}
