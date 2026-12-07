#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

static inline uint64_t next_rng(uint64_t *state) {
    uint64_t x = *state;
    x ^= x << 13;
    x ^= x >> 7;
    x ^= x << 17;
    *state = x;
    return x;
}

static inline void heap_push(uint64_t *hd, int32_t *hn, int64_t *size, uint64_t d, int32_t node) {
    int64_t i = (*size)++;
    while (i > 0) {
        int64_t p = (i - 1) >> 1;
        if (hd[p] <= d) break;
        hd[i] = hd[p];
        hn[i] = hn[p];
        i = p;
    }
    hd[i] = d;
    hn[i] = node;
}

static inline void heap_pop(uint64_t *hd, int32_t *hn, int64_t *size, uint64_t *out_d, int32_t *out_n) {
    *out_d = hd[0];
    *out_n = hn[0];
    int64_t sz = --(*size);
    uint64_t last_d = hd[sz];
    int32_t last_n = hn[sz];
    int64_t i = 0;
    for (;;) {
        int64_t l = (i << 1) + 1;
        if (l >= sz) break;
        int64_t best = l;
        int64_t r = l + 1;
        if (r < sz && hd[r] < hd[l]) best = r;
        if (last_d <= hd[best]) break;
        hd[i] = hd[best];
        hn[i] = hn[best];
        i = best;
    }
    hd[i] = last_d;
    hn[i] = last_n;
}

static uint64_t run_dijkstra(
    int64_t n,
    const int32_t *row_ptr,
    const int32_t *col_idx,
    const uint32_t *weight,
    uint64_t *dist,
    uint64_t *hd,
    int32_t *hn,
    int64_t src
) {
    const uint64_t inf = 0x3FFFFFFFFFFFFFFFULL;
    for (int64_t i = 0; i < n; i++) dist[i] = inf;
    dist[src] = 0;
    int64_t hsize = 0;
    heap_push(hd, hn, &hsize, 0, (int32_t)src);
    while (hsize > 0) {
        uint64_t du = 0;
        int32_t u32 = 0;
        heap_pop(hd, hn, &hsize, &du, &u32);
        int64_t u = (int64_t)u32;
        if (du != dist[u]) continue;
        int64_t e0 = (int64_t)row_ptr[u];
        int64_t e1 = (int64_t)row_ptr[u + 1];
        for (int64_t e = e0; e < e1; e++) {
            int64_t v = (int64_t)col_idx[e];
            uint64_t nd = du + (uint64_t)weight[e];
            if (nd < dist[v]) {
                dist[v] = nd;
                heap_push(hd, hn, &hsize, nd, (int32_t)v);
            }
        }
    }
    uint64_t sum = 0;
    uint64_t xh = 0;
    for (int64_t i = 0; i < n; i++) {
        uint64_t d = dist[i];
        if (d < inf) {
            sum += d;
            xh ^= d * (uint64_t)(i + 1);
        }
    }
    return sum ^ xh;
}

int main(void) {
    const int64_t n = 120000;
    const int64_t deg = 8;
    const int64_t m = n * deg;
    int32_t *row_ptr = (int32_t *)malloc((size_t)(n + 1) * sizeof(int32_t));
    int32_t *col_idx = (int32_t *)malloc((size_t)m * sizeof(int32_t));
    uint32_t *weight = (uint32_t *)malloc((size_t)m * sizeof(uint32_t));
    uint64_t *dist = (uint64_t *)malloc((size_t)n * sizeof(uint64_t));
    uint64_t *hd = (uint64_t *)malloc((size_t)(m + 16) * sizeof(uint64_t));
    int32_t *hn = (int32_t *)malloc((size_t)(m + 16) * sizeof(int32_t));

    uint64_t rng = 0xD1B54A32D192ED03ULL;
    for (int64_t u = 0; u < n; u++) {
        row_ptr[u] = (int32_t)(u * deg);
        for (int64_t k = 0; k < deg; k++) {
            uint64_t rv = next_rng(&rng);
            int64_t target;
            if (k == 0) target = (u + 1) % n;
            else if (k == 1) target = (u + 97) % n;
            else target = (int64_t)(rv % (uint64_t)n);
            uint32_t w = (uint32_t)(((rv >> 24) & 1023ULL) + 1ULL);
            col_idx[u * deg + k] = (int32_t)target;
            weight[u * deg + k] = w;
        }
    }
    row_ptr[n] = (int32_t)m;

    uint64_t acc = 0;
    const int64_t sources[5] = { 0, 17321, 51203, 88811, 115007 };
    for (int64_t s = 0; s < 5; s++) {
        acc ^= run_dijkstra(n, row_ptr, col_idx, weight, dist, hd, hn, sources[s]);
    }
    printf("%" PRIu64 "\n", acc);

    free(row_ptr);
    free(col_idx);
    free(weight);
    free(dist);
    free(hd);
    free(hn);
    return 0;
}
