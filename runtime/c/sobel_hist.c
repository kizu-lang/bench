#include <inttypes.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

static void sobel_and_hist(
    const uint8_t *src,
    uint8_t *dst,
    uint64_t *hist,
    int64_t w,
    int64_t h
) {
    for (int64_t i = 0; i < 256; i++) hist[i] = 0;
    for (int64_t x = 0; x < w; x++) {
        dst[x] = 0;
        dst[(h - 1) * w + x] = 0;
    }
    for (int64_t y = 1; y < h - 1; y++) {
        int64_t row_up = (y - 1) * w;
        int64_t row_mid = y * w;
        int64_t row_dn = (y + 1) * w;
        dst[row_mid] = 0;
        dst[row_mid + w - 1] = 0;
        for (int64_t x = 1; x < w - 1; x++) {
            int32_t p00 = (int32_t)src[row_up + x - 1];
            int32_t p01 = (int32_t)src[row_up + x];
            int32_t p02 = (int32_t)src[row_up + x + 1];
            int32_t p10 = (int32_t)src[row_mid + x - 1];
            int32_t p12 = (int32_t)src[row_mid + x + 1];
            int32_t p20 = (int32_t)src[row_dn + x - 1];
            int32_t p21 = (int32_t)src[row_dn + x];
            int32_t p22 = (int32_t)src[row_dn + x + 1];

            int32_t gx = -p00 + p02 - 2 * p10 + 2 * p12 - p20 + p22;
            int32_t gy = -p00 - 2 * p01 - p02 + p20 + 2 * p21 + p22;
            double sq = (double)(gx * gx + gy * gy);
            int32_t mag = (int32_t)sqrt(sq);
            if (mag > 255) mag = 255;
            dst[row_mid + x] = (uint8_t)mag;
        }
    }
    int64_t total = w * h;
    for (int64_t i = 0; i < total; i++) {
        hist[dst[i]]++;
    }
}

int main(void) {
    const int64_t w = 1024;
    const int64_t h = 1024;
    const int64_t total = w * h;
    const int64_t iters = 40;
    uint8_t *a = (uint8_t *)malloc((size_t)total);
    uint8_t *b = (uint8_t *)calloc((size_t)total, 1);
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
            sobel_and_hist(a, b, hist, w, h);
            a[(it * 997) % total] ^= (uint8_t)(it + 1);
        } else {
            sobel_and_hist(b, a, hist, w, h);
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
