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

static void insertion_sort(int64_t *a, int64_t lo, int64_t hi) {
    for (int64_t i = lo + 1; i <= hi; i++) {
        int64_t key = a[i];
        int64_t j = i - 1;
        while (j >= lo && a[j] > key) {
            a[j + 1] = a[j];
            j--;
        }
        a[j + 1] = key;
    }
}

static void sift_down(int64_t *a, int64_t base, int64_t start, int64_t count) {
    int64_t root = start;
    for (;;) {
        int64_t left = (root << 1) + 1;
        if (left >= count) break;
        int64_t swap_idx = root;
        if (a[base + swap_idx] < a[base + left]) swap_idx = left;
        int64_t right = left + 1;
        if (right < count && a[base + swap_idx] < a[base + right]) swap_idx = right;
        if (swap_idx == root) return;
        int64_t tmp = a[base + root];
        a[base + root] = a[base + swap_idx];
        a[base + swap_idx] = tmp;
        root = swap_idx;
    }
}

static void heap_sort(int64_t *a, int64_t lo, int64_t hi) {
    int64_t count = hi - lo + 1;
    for (int64_t start = (count - 2) >> 1; start >= 0; start--) {
        sift_down(a, lo, start, count);
    }
    for (int64_t end = count - 1; end > 0; end--) {
        int64_t tmp = a[lo + end];
        a[lo + end] = a[lo];
        a[lo] = tmp;
        sift_down(a, lo, 0, end);
    }
}

static inline int64_t median3(int64_t *a, int64_t lo, int64_t mid, int64_t hi) {
    if (a[mid] < a[lo]) { int64_t t = a[lo]; a[lo] = a[mid]; a[mid] = t; }
    if (a[hi] < a[lo]) { int64_t t = a[lo]; a[lo] = a[hi]; a[hi] = t; }
    if (a[hi] < a[mid]) { int64_t t = a[mid]; a[mid] = a[hi]; a[hi] = t; }
    return a[mid];
}

static void introsort(int64_t *a, int64_t lo, int64_t hi, int64_t depth) {
    int64_t l = lo, r = hi, d = depth;
    while (r - l > 16) {
        if (d == 0) {
            heap_sort(a, l, r);
            return;
        }
        d--;
        int64_t mid = l + ((r - l) >> 1);
        int64_t pivot = median3(a, l, mid, r);
        int64_t i = l, j = r;
        for (;;) {
            while (a[i] < pivot) i++;
            while (a[j] > pivot) j--;
            if (i >= j) break;
            int64_t t = a[i]; a[i] = a[j]; a[j] = t;
            i++; j--;
        }
        if (j - l < r - j) {
            introsort(a, l, j, d);
            l = j + 1;
        } else {
            introsort(a, j + 1, r, d);
            r = j;
        }
    }
    if (l < r) insertion_sort(a, l, r);
}

static int64_t lower_bound(const int64_t *a, int64_t n, int64_t target) {
    int64_t lo = 0, hi = n;
    while (lo < hi) {
        int64_t mid = lo + ((hi - lo) >> 1);
        if (a[mid] < target) lo = mid + 1;
        else hi = mid;
    }
    return lo;
}

int main(void) {
    const int64_t n = 1000000;
    const int64_t queries = 2000000;
    int64_t *data = (int64_t *)malloc((size_t)n * sizeof(int64_t));
    uint64_t rng = 0x6C62272E07BB0142ULL;
    for (int64_t i = 0; i < n; i++) {
        uint64_t rv = next_rng(&rng);
        int64_t v = ((i & 15) == 0)
            ? (int64_t)(rv & 65535ULL)
            : ((int64_t)(rv >> 1) - (int64_t)0x2000000000000000LL);
        data[i] = v;
    }
    introsort(data, 0, n - 1, 40);

    int64_t sorted_ok = 1;
    for (int64_t i = 1; i < n; i++) {
        if (data[i - 1] > data[i]) { sorted_ok = 0; break; }
    }

    uint64_t sum_idx = 0;
    for (int64_t i = 0; i < queries; i++) {
        uint64_t rv = next_rng(&rng);
        int64_t q = (int64_t)(rv >> 1) - (int64_t)0x2000000000000000LL;
        sum_idx += (uint64_t)lower_bound(data, n, q);
    }

    printf("%" PRId64 "\n%" PRId64 "\n%" PRId64 "\n%" PRId64 "\n%" PRIu64 "\n",
        sorted_ok, data[0], data[n / 2], data[n - 1], sum_idx);
    free(data);
    return 0;
}
