#include <inttypes.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static inline uint64_t next_rng(uint64_t *state) {
    uint64_t x = *state;
    x ^= x << 13;
    x ^= x >> 7;
    x ^= x << 17;
    *state = x;
    return x;
}

static inline uint64_t hash_u64(uint64_t k) {
    uint64_t x = k;
    x = (x ^ (x >> 30)) * 0xBF58476D1CE4E5B9ULL;
    x = (x ^ (x >> 27)) * 0x94D049BB133111EBULL;
    return x ^ (x >> 31);
}

typedef struct {
    uint64_t *keys;
    uint64_t *vals;
    uint8_t *states;
    int64_t cap;
    int64_t len;
    int64_t tombstones;
} IntTable;

static IntTable int_table_new(int64_t cap) {
    IntTable t;
    t.keys = (uint64_t *)calloc((size_t)cap, sizeof(uint64_t));
    t.vals = (uint64_t *)calloc((size_t)cap, sizeof(uint64_t));
    t.states = (uint8_t *)calloc((size_t)cap, sizeof(uint8_t));
    t.cap = cap;
    t.len = 0;
    t.tombstones = 0;
    return t;
}

static void int_table_free(IntTable *t) {
    free(t->keys);
    free(t->vals);
    free(t->states);
}

static void int_table_rehash(IntTable *t, int64_t new_cap) {
    IntTable nt = int_table_new(new_cap);
    uint64_t mask = (uint64_t)(new_cap - 1);
    for (int64_t i = 0; i < t->cap; i++) {
        if (t->states[i] == 1) {
            uint64_t k = t->keys[i];
            int64_t idx = (int64_t)(hash_u64(k) & mask);
            while (nt.states[idx] == 1) {
                idx = (idx + 1) & (new_cap - 1);
            }
            nt.keys[idx] = k;
            nt.vals[idx] = t->vals[i];
            nt.states[idx] = 1;
            nt.len++;
        }
    }
    int_table_free(t);
    *t = nt;
}

static void int_table_put(IntTable *t, uint64_t key, uint64_t val) {
    if ((t->len + t->tombstones + 1) * 10 >= t->cap * 7) {
        int64_t next_cap = (t->len * 10 >= t->cap * 5) ? (t->cap * 2) : t->cap;
        int_table_rehash(t, next_cap);
    }
    int64_t mask = t->cap - 1;
    int64_t idx = (int64_t)(hash_u64(key) & (uint64_t)mask);
    int64_t first_tomb = -1;
    for (;;) {
        uint8_t s = t->states[idx];
        if (s == 0) {
            int64_t dst = (first_tomb >= 0) ? first_tomb : idx;
            if (first_tomb >= 0) t->tombstones--;
            t->keys[dst] = key;
            t->vals[dst] = val;
            t->states[dst] = 1;
            t->len++;
            return;
        }
        if (s == 1 && t->keys[idx] == key) {
            t->vals[idx] = val;
            return;
        }
        if (s == 2 && first_tomb < 0) first_tomb = idx;
        idx = (idx + 1) & mask;
    }
}

static uint64_t int_table_get(const IntTable *t, uint64_t key) {
    int64_t mask = t->cap - 1;
    int64_t idx = (int64_t)(hash_u64(key) & (uint64_t)mask);
    for (;;) {
        uint8_t s = t->states[idx];
        if (s == 0) return 0;
        if (s == 1 && t->keys[idx] == key) return t->vals[idx];
        idx = (idx + 1) & mask;
    }
}

static bool int_table_del(IntTable *t, uint64_t key) {
    int64_t mask = t->cap - 1;
    int64_t idx = (int64_t)(hash_u64(key) & (uint64_t)mask);
    for (;;) {
        uint8_t s = t->states[idx];
        if (s == 0) return false;
        if (s == 1 && t->keys[idx] == key) {
            t->states[idx] = 2;
            t->len--;
            t->tombstones++;
            return true;
        }
        idx = (idx + 1) & mask;
    }
}

static inline uint64_t hash_bytes(const uint8_t *pool, int32_t off, int32_t len) {
    uint64_t h = 14695981039346656037ULL;
    const uint8_t *p = pool + off;
    for (int64_t i = 0; i < (int64_t)len; i++) {
        h = (h ^ (uint64_t)p[i]) * 1099511628211ULL;
    }
    return h;
}

static inline bool bytes_eq(const uint8_t *pool, int32_t off1, int32_t len1, int32_t off2, int32_t len2) {
    if (len1 != len2) return false;
    const uint8_t *p1 = pool + off1;
    const uint8_t *p2 = pool + off2;
    for (int64_t i = 0; i < (int64_t)len1; i++) {
        if (p1[i] != p2[i]) return false;
    }
    return true;
}

typedef struct {
    int32_t *offs;
    int32_t *lens;
    uint64_t *hashes;
    uint64_t *vals;
    uint8_t *states;
    int64_t cap;
    int64_t len;
} StrTable;

static StrTable str_table_new(int64_t cap) {
    StrTable t;
    t.offs = (int32_t *)calloc((size_t)cap, sizeof(int32_t));
    t.lens = (int32_t *)calloc((size_t)cap, sizeof(int32_t));
    t.hashes = (uint64_t *)calloc((size_t)cap, sizeof(uint64_t));
    t.vals = (uint64_t *)calloc((size_t)cap, sizeof(uint64_t));
    t.states = (uint8_t *)calloc((size_t)cap, sizeof(uint8_t));
    t.cap = cap;
    t.len = 0;
    return t;
}

static void str_table_put(StrTable *t, const uint8_t *pool, int32_t off, int32_t len, uint64_t val) {
    uint64_t h = hash_bytes(pool, off, len);
    int64_t mask = t->cap - 1;
    int64_t idx = (int64_t)(h & (uint64_t)mask);
    for (;;) {
        uint8_t s = t->states[idx];
        if (s == 0) {
            t->offs[idx] = off;
            t->lens[idx] = len;
            t->hashes[idx] = h;
            t->vals[idx] = val;
            t->states[idx] = 1;
            t->len++;
            return;
        }
        if (t->hashes[idx] == h && bytes_eq(pool, t->offs[idx], t->lens[idx], off, len)) {
            t->vals[idx] = val;
            return;
        }
        idx = (idx + 1) & mask;
    }
}

static uint64_t str_table_get(const StrTable *t, const uint8_t *pool, int32_t off, int32_t len) {
    uint64_t h = hash_bytes(pool, off, len);
    int64_t mask = t->cap - 1;
    int64_t idx = (int64_t)(h & (uint64_t)mask);
    for (;;) {
        uint8_t s = t->states[idx];
        if (s == 0) return 0;
        if (t->hashes[idx] == h && bytes_eq(pool, t->offs[idx], t->lens[idx], off, len)) {
            return t->vals[idx];
        }
        idx = (idx + 1) & mask;
    }
}

int main(void) {
    IntTable it = int_table_new(1024);
    uint64_t rng = 0x517CC1B727220A95ULL;
    uint64_t sum = 0;
    int64_t del_count = 0;

    for (int64_t i = 0; i < 250000; i++) {
        uint64_t k = next_rng(&rng) & 131071ULL;
        int_table_put(&it, k, (uint64_t)(i + 1) * 31ULL);
    }
    for (int64_t i = 0; i < 2400000; i++) {
        uint64_t rv = next_rng(&rng);
        uint64_t op = rv & 7ULL;
        uint64_t k = (rv >> 3) & 131071ULL;
        if (op < 4ULL) {
            sum += int_table_get(&it, k);
        } else if (op < 6ULL) {
            int_table_put(&it, k, (uint64_t)i ^ rv);
        } else {
            if (int_table_del(&it, k)) del_count++;
        }
    }

    const int64_t num_keys = 65536;
    uint8_t *pool = (uint8_t *)malloc((size_t)(num_keys * 24));
    int32_t *ko = (int32_t *)malloc((size_t)num_keys * sizeof(int32_t));
    int32_t *kl = (int32_t *)malloc((size_t)num_keys * sizeof(int32_t));
    int32_t pool_len = 0;
    for (int64_t i = 0; i < num_keys; i++) {
        uint64_t rv = next_rng(&rng);
        int32_t klen = (int32_t)(8 + ((rv >> 4) & 15ULL));
        ko[i] = pool_len;
        kl[i] = klen;
        for (int32_t j = 0; j < klen; j++) {
            uint8_t c = (uint8_t)(97ULL + (((rv >> (uint64_t)(j & 31)) + (uint64_t)(i + (int64_t)j)) % 26ULL));
            pool[pool_len++] = c;
        }
    }
    StrTable st = str_table_new(131072);
    for (int64_t i = 0; i < num_keys; i++) {
        str_table_put(&st, pool, ko[i], kl[i], (uint64_t)i * 17ULL + 3ULL);
    }
    for (int64_t i = 0; i < 1500000; i++) {
        int64_t idx = (int64_t)(next_rng(&rng) & 65535ULL);
        sum += str_table_get(&st, pool, ko[idx], kl[idx]);
    }

    printf("%" PRId64 "\n%" PRId64 "\n%" PRId64 "\n%" PRIu64 "\n", it.len, del_count, st.len, sum);
    int_table_free(&it);
    free(st.offs); free(st.lens); free(st.hashes); free(st.vals); free(st.states);
    free(pool); free(ko); free(kl);
    return 0;
}
