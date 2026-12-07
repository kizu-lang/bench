#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static uint64_t next_rng(uint64_t *state) {
    uint64_t x = *state;
    x ^= x << 13;
    x ^= x >> 7;
    x ^= x << 17;
    *state = x;
    return x;
}

static void fill_input(uint8_t *buf, int64_t n, uint64_t seed) {
    static const char dict[] =
        "GET /api/v2/records?status=active&limit=100 HTTP/1.1; "
        "Host: service.internal; "
        "Content-Type: application/json; "
        "{id:123456,user:alice_smith,role:admin,score:98765,"
        "tags:[systems,compiler,perf,memory],ok:true}; ";
    const int64_t dlen = (int64_t)(sizeof(dict) - 1);
    uint64_t rng = seed;
    int64_t i = 0;
    while (i < n) {
        uint64_t r = next_rng(&rng);
        uint64_t choice = r & 7ULL;
        if (choice < 5ULL) {
            int64_t off = (int64_t)((r >> 3) % (uint64_t)dlen);
            int64_t run = (int64_t)(((r >> 16) & 31ULL) + 8ULL);
            for (int64_t j = 0; j < run && i < n; j++) {
                buf[i++] = (uint8_t)dict[(off + j) % dlen];
            }
        } else if (choice < 7ULL && i >= 256) {
            int64_t dist = (int64_t)(((r >> 3) & 4095ULL) + 1ULL);
            int64_t actual_dist = dist > i ? i : dist;
            int64_t run = (int64_t)(((r >> 20) & 63ULL) + 6ULL);
            for (int64_t j = 0; j < run && i < n; j++) {
                buf[i] = buf[i - actual_dist];
                i++;
            }
        } else {
            buf[i++] = (uint8_t)(32ULL + ((r >> 8) % 95ULL));
        }
    }
}

static inline int64_t hash3(uint8_t b0, uint8_t b1, uint8_t b2) {
    uint32_t v = ((uint32_t)b0 << 16) | ((uint32_t)b1 << 8) | (uint32_t)b2;
    return (int64_t)(((v * 2654435761U) >> 20) & 4095U);
}

static int64_t lz77_compress(
    const uint8_t *src,
    int64_t n,
    uint8_t *dst,
    int32_t *head,
    int32_t *prev
) {
    for (int64_t i = 0; i < 4096; i++) head[i] = -1;
    for (int64_t i = 0; i < 32768; i++) prev[i] = -1;
    int64_t pos = 0;
    int64_t out_pos = 0;
    while (pos < n) {
        int64_t flag_pos = out_pos++;
        uint8_t flags = 0;
        for (int64_t bit = 0; bit < 8 && pos < n; bit++) {
            int64_t best_len = 0;
            int64_t best_dist = 0;
            if (pos + 3 <= n) {
                int64_t h = hash3(src[pos], src[pos + 1], src[pos + 2]);
                int64_t cand = (int64_t)head[h];
                prev[pos & 32767] = head[h];
                head[h] = (int32_t)pos;
                int64_t chain = 0;
                int64_t max_len = n - pos;
                if (max_len > 258) max_len = 258;
                while (cand >= 0 && chain < 16) {
                    int64_t dist = pos - cand;
                    if (dist <= 0 || dist > 32768) break;
                    if (src[cand + best_len] == src[pos + best_len]) {
                        int64_t mlen = 0;
                        while (mlen < max_len && src[cand + mlen] == src[pos + mlen]) {
                            mlen++;
                        }
                        if (mlen >= 3 && mlen > best_len) {
                            best_len = mlen;
                            best_dist = dist;
                            if (best_len == max_len) break;
                        }
                    }
                    int64_t next_cand = (int64_t)prev[cand & 32767];
                    if (next_cand >= cand) break;
                    cand = next_cand;
                    chain++;
                }
            }
            if (best_len >= 3) {
                flags |= (uint8_t)(1U << bit);
                dst[out_pos] = (uint8_t)(best_len - 3);
                int64_t d = best_dist - 1;
                dst[out_pos + 1] = (uint8_t)(d & 255);
                dst[out_pos + 2] = (uint8_t)((d >> 8) & 255);
                out_pos += 3;
                for (int64_t step = 1; step < best_len; step++) {
                    int64_t p = pos + step;
                    if (p + 3 <= n) {
                        int64_t h2 = hash3(src[p], src[p + 1], src[p + 2]);
                        prev[p & 32767] = head[h2];
                        head[h2] = (int32_t)p;
                    }
                }
                pos += best_len;
            } else {
                dst[out_pos++] = src[pos++];
            }
        }
        dst[flag_pos] = flags;
    }
    return out_pos;
}

static int64_t lz77_decompress(
    const uint8_t *src,
    int64_t src_len,
    uint8_t *dst,
    int64_t expected_len
) {
    int64_t in_pos = 0;
    int64_t out_pos = 0;
    while (in_pos < src_len && out_pos < expected_len) {
        uint8_t flags = src[in_pos++];
        for (int64_t bit = 0; bit < 8 && in_pos < src_len && out_pos < expected_len; bit++) {
            if (((flags >> bit) & 1U) != 0) {
                int64_t mlen = (int64_t)src[in_pos] + 3;
                int64_t dist = ((int64_t)src[in_pos + 1] | ((int64_t)src[in_pos + 2] << 8)) + 1;
                in_pos += 3;
                int64_t copy_src = out_pos - dist;
                for (int64_t j = 0; j < mlen; j++) {
                    dst[out_pos++] = dst[copy_src + j];
                }
            } else {
                dst[out_pos++] = src[in_pos++];
            }
        }
    }
    return out_pos;
}

static uint64_t fnv1a(const uint8_t *buf, int64_t n) {
    uint64_t h = 14695981039346656037ULL;
    for (int64_t i = 0; i < n; i++) {
        h ^= (uint64_t)buf[i];
        h *= 1099511628211ULL;
    }
    return h;
}

int main(void) {
    const int64_t n = 2 * 1024 * 1024;
    const int64_t rounds = 8;
    uint8_t *src = (uint8_t *)calloc((size_t)n, 1);
    uint8_t *comp = (uint8_t *)calloc((size_t)(n + (n / 4) + 64), 1);
    uint8_t *dec = (uint8_t *)calloc((size_t)n, 1);
    int32_t *head = (int32_t *)malloc(4096 * sizeof(int32_t));
    int32_t *prev = (int32_t *)malloc(32768 * sizeof(int32_t));

    int64_t total_comp = 0;
    uint64_t checksum = 0;
    int64_t mismatch = 0;
    for (int64_t round = 0; round < rounds; round++) {
        fill_input(src, n, 0x9E3779B97F4A7C15ULL ^ ((uint64_t)(round + 1) * 0xBF58476D1CE4E5B9ULL));
        int64_t clen = lz77_compress(src, n, comp, head, prev);
        int64_t dlen = lz77_decompress(comp, clen, dec, n);
        if (dlen != n) mismatch++;
        for (int64_t i = 0; i < n; i++) {
            if (src[i] != dec[i]) {
                mismatch++;
                break;
            }
        }
        total_comp += clen;
        checksum ^= fnv1a(comp, clen) ^ fnv1a(dec, dlen);
    }
    printf("%" PRId64 "\n%" PRId64 "\n%" PRIu64 "\n", total_comp, mismatch, checksum);
    free(src);
    free(comp);
    free(dec);
    free(head);
    free(prev);
    return 0;
}
