#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include "sobel_hist.h"

int main(void) {
    const int64_t w = 1024;
    const int64_t h = 1024;
    const int64_t total = w * h;
    const int64_t iters = 40;
    uint8_t *a = (uint8_t *)malloc((size_t)total);
    uint8_t *b = (uint8_t *)calloc((size_t)total, 1);
    if (!a || !b) return 1;
    uint64_t hist[256] = {0};

    uint64_t rng = 0xA0761D6478BD642FULL;
    for (int64_t i = 0; i < total; i++) {
        rng ^= rng << 13;
        rng ^= rng >> 7;
        rng ^= rng << 17;
        a[i] = (uint8_t)(((i * 7 + (i / w) * 13) + (int64_t)(rng & 31ULL)) & 255);
    }

    uint64_t acc = 0;
    for (int64_t it = 0; it < iters; it++) {
        if ((it & 1) == 0) {
            jot_sobel_hist(total, a, b, hist);
            a[(it * 997) % total] ^= (uint8_t)(it + 1);
        } else {
            jot_sobel_hist(total, b, a, hist);
            b[(it * 997) % total] ^= (uint8_t)(it + 1);
        }
        for (int64_t bi = 0; bi < 256; bi++) {
            acc = (acc * 131ULL + hist[bi] + (uint64_t)bi) ^ (hist[bi] << 7);
        }
    }
    printf("%" PRIu64 "\n", acc);
    free(a);
    free(b);
    return 0;
}
