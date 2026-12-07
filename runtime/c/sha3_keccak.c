#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

static inline uint64_t rol64(uint64_t x, uint64_t n) {
    return (x << n) | (x >> (64 - n));
}

static void keccak_f1600(uint64_t *st, const uint64_t *rc) {
    uint64_t a00 = st[0],  a01 = st[1],  a02 = st[2],  a03 = st[3],  a04 = st[4];
    uint64_t a05 = st[5],  a06 = st[6],  a07 = st[7],  a08 = st[8],  a09 = st[9];
    uint64_t a10 = st[10], a11 = st[11], a12 = st[12], a13 = st[13], a14 = st[14];
    uint64_t a15 = st[15], a16 = st[16], a17 = st[17], a18 = st[18], a19 = st[19];
    uint64_t a20 = st[20], a21 = st[21], a22 = st[22], a23 = st[23], a24 = st[24];

    for (int64_t round = 0; round < 24; round++) {
        uint64_t c0 = a00 ^ a05 ^ a10 ^ a15 ^ a20;
        uint64_t c1 = a01 ^ a06 ^ a11 ^ a16 ^ a21;
        uint64_t c2 = a02 ^ a07 ^ a12 ^ a17 ^ a22;
        uint64_t c3 = a03 ^ a08 ^ a13 ^ a18 ^ a23;
        uint64_t c4 = a04 ^ a09 ^ a14 ^ a19 ^ a24;

        uint64_t d0 = c4 ^ rol64(c1, 1);
        uint64_t d1 = c0 ^ rol64(c2, 1);
        uint64_t d2 = c1 ^ rol64(c3, 1);
        uint64_t d3 = c2 ^ rol64(c4, 1);
        uint64_t d4 = c3 ^ rol64(c0, 1);

        uint64_t b00 = a00 ^ d0;
        uint64_t b10 = rol64(a01 ^ d1, 1);
        uint64_t b20 = rol64(a02 ^ d2, 62);
        uint64_t b05 = rol64(a03 ^ d3, 28);
        uint64_t b15 = rol64(a04 ^ d4, 27);

        uint64_t b16 = rol64(a05 ^ d0, 36);
        uint64_t b01 = rol64(a06 ^ d1, 44);
        uint64_t b11 = rol64(a07 ^ d2, 6);
        uint64_t b21 = rol64(a08 ^ d3, 55);
        uint64_t b06 = rol64(a09 ^ d4, 20);

        uint64_t b07 = rol64(a10 ^ d0, 3);
        uint64_t b17 = rol64(a11 ^ d1, 10);
        uint64_t b02 = rol64(a12 ^ d2, 43);
        uint64_t b12 = rol64(a13 ^ d3, 25);
        uint64_t b22 = rol64(a14 ^ d4, 39);

        uint64_t b23 = rol64(a15 ^ d0, 41);
        uint64_t b08 = rol64(a16 ^ d1, 45);
        uint64_t b18 = rol64(a17 ^ d2, 15);
        uint64_t b03 = rol64(a18 ^ d3, 21);
        uint64_t b13 = rol64(a19 ^ d4, 8);

        uint64_t b14 = rol64(a20 ^ d0, 18);
        uint64_t b24 = rol64(a21 ^ d1, 2);
        uint64_t b09 = rol64(a22 ^ d2, 61);
        uint64_t b19 = rol64(a23 ^ d3, 56);
        uint64_t b04 = rol64(a24 ^ d4, 14);

        a00 = (b00 ^ ((~b01) & b02)) ^ rc[round];
        a01 = b01 ^ ((~b02) & b03);
        a02 = b02 ^ ((~b03) & b04);
        a03 = b03 ^ ((~b04) & b00);
        a04 = b04 ^ ((~b00) & b01);

        a05 = b05 ^ ((~b06) & b07);
        a06 = b06 ^ ((~b07) & b08);
        a07 = b07 ^ ((~b08) & b09);
        a08 = b08 ^ ((~b09) & b05);
        a09 = b09 ^ ((~b05) & b06);

        a10 = b10 ^ ((~b11) & b12);
        a11 = b11 ^ ((~b12) & b13);
        a12 = b12 ^ ((~b13) & b14);
        a13 = b13 ^ ((~b14) & b10);
        a14 = b14 ^ ((~b10) & b11);

        a15 = b15 ^ ((~b16) & b17);
        a16 = b16 ^ ((~b17) & b18);
        a17 = b17 ^ ((~b18) & b19);
        a18 = b18 ^ ((~b19) & b15);
        a19 = b19 ^ ((~b15) & b16);

        a20 = b20 ^ ((~b21) & b22);
        a21 = b21 ^ ((~b22) & b23);
        a22 = b22 ^ ((~b23) & b24);
        a23 = b23 ^ ((~b24) & b20);
        a24 = b24 ^ ((~b20) & b21);
    }

    st[0] = a00;  st[1] = a01;  st[2] = a02;  st[3] = a03;  st[4] = a04;
    st[5] = a05;  st[6] = a06;  st[7] = a07;  st[8] = a08;  st[9] = a09;
    st[10] = a10; st[11] = a11; st[12] = a12; st[13] = a13; st[14] = a14;
    st[15] = a15; st[16] = a16; st[17] = a17; st[18] = a18; st[19] = a19;
    st[20] = a20; st[21] = a21; st[22] = a22; st[23] = a23; st[24] = a24;
}

static inline uint64_t load_u64_le(const uint8_t *buf, int64_t off) {
    return (uint64_t)buf[off]
        | ((uint64_t)buf[off + 1] << 8)
        | ((uint64_t)buf[off + 2] << 16)
        | ((uint64_t)buf[off + 3] << 24)
        | ((uint64_t)buf[off + 4] << 32)
        | ((uint64_t)buf[off + 5] << 40)
        | ((uint64_t)buf[off + 6] << 48)
        | ((uint64_t)buf[off + 7] << 56);
}

static void sha3_256_hash(const uint8_t *buf, int64_t n, int64_t rounds, const uint64_t *rc, uint64_t *st) {
    for (int64_t i = 0; i < 25; i++) st[i] = 0;
    for (int64_t r = 0; r < rounds; r++) {
        for (int64_t off = 0; off + 136 <= n; off += 136) {
            for (int64_t w = 0; w < 17; w++) {
                st[w] ^= load_u64_le(buf, off + w * 8);
            }
            keccak_f1600(st, rc);
        }
    }
    st[0] ^= 0x06ULL;
    st[16] ^= 0x8000000000000000ULL;
    keccak_f1600(st, rc);
}

int main(void) {
    static const uint64_t rc[24] = {
        0x0000000000000001ULL, 0x0000000000008082ULL, 0x800000000000808AULL, 0x8000000080008000ULL,
        0x000000000000808BULL, 0x0000000080000001ULL, 0x8000000080008081ULL, 0x8000000000008009ULL,
        0x000000000000008AULL, 0x0000000000000088ULL, 0x0000000080008009ULL, 0x000000008000000AULL,
        0x000000008000808BULL, 0x800000000000008BULL, 0x8000000000008089ULL, 0x8000000000008003ULL,
        0x8000000000008002ULL, 0x8000000000000080ULL, 0x000000000000800AULL, 0x800000008000000AULL,
        0x8000000080008081ULL, 0x8000000000008080ULL, 0x0000000080000001ULL, 0x8000000080008008ULL,
    };
    const int64_t buf_len = 136 * 2048;
    const int64_t rounds = 200;
    uint8_t *buf = (uint8_t *)malloc((size_t)buf_len);
    uint64_t st[25];
    uint64_t x = 0x243F6A8885A308D3ULL;
    for (int64_t i = 0; i < buf_len; i++) {
        x ^= x << 13;
        x ^= x >> 7;
        x ^= x << 17;
        buf[i] = (uint8_t)(x & 255ULL);
    }
    sha3_256_hash(buf, buf_len, rounds, rc, st);
    printf("%" PRIu64 "\n%" PRIu64 "\n%" PRIu64 "\n%" PRIu64 "\n", st[0], st[1], st[2], st[3]);
    free(buf);
    return 0;
}
