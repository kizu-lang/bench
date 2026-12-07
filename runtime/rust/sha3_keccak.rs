fn rol64(x: u64, n: u64) -> u64 {
    x << n | x >> 64u64.wrapping_sub(n)
}

fn keccak_f1600(st: &mut [u64], rc: &[u64]) {
    let mut a00: u64 = st[0];
    let mut a01: u64 = st[1];
    let mut a02: u64 = st[2];
    let mut a03: u64 = st[3];
    let mut a04: u64 = st[4];
    let mut a05: u64 = st[5];
    let mut a06: u64 = st[6];
    let mut a07: u64 = st[7];
    let mut a08: u64 = st[8];
    let mut a09: u64 = st[9];
    let mut a10: u64 = st[10];
    let mut a11: u64 = st[11];
    let mut a12: u64 = st[12];
    let mut a13: u64 = st[13];
    let mut a14: u64 = st[14];
    let mut a15: u64 = st[15];
    let mut a16: u64 = st[16];
    let mut a17: u64 = st[17];
    let mut a18: u64 = st[18];
    let mut a19: u64 = st[19];
    let mut a20: u64 = st[20];
    let mut a21: u64 = st[21];
    let mut a22: u64 = st[22];
    let mut a23: u64 = st[23];
    let mut a24: u64 = st[24];
    for round in 0..24 {
        let c0: u64 = a00 ^ a05 ^ a10 ^ a15 ^ a20;
        let c1: u64 = a01 ^ a06 ^ a11 ^ a16 ^ a21;
        let c2: u64 = a02 ^ a07 ^ a12 ^ a17 ^ a22;
        let c3: u64 = a03 ^ a08 ^ a13 ^ a18 ^ a23;
        let c4: u64 = a04 ^ a09 ^ a14 ^ a19 ^ a24;
        let d0: u64 = c4 ^ rol64(c1, 1u64);
        let d1: u64 = c0 ^ rol64(c2, 1u64);
        let d2: u64 = c1 ^ rol64(c3, 1u64);
        let d3: u64 = c2 ^ rol64(c4, 1u64);
        let d4: u64 = c3 ^ rol64(c0, 1u64);
        let b00: u64 = a00 ^ d0;
        let b10: u64 = rol64(a01 ^ d1, 1u64);
        let b20: u64 = rol64(a02 ^ d2, 62u64);
        let b05: u64 = rol64(a03 ^ d3, 28u64);
        let b15: u64 = rol64(a04 ^ d4, 27u64);
        let b16: u64 = rol64(a05 ^ d0, 36u64);
        let b01: u64 = rol64(a06 ^ d1, 44u64);
        let b11: u64 = rol64(a07 ^ d2, 6u64);
        let b21: u64 = rol64(a08 ^ d3, 55u64);
        let b06: u64 = rol64(a09 ^ d4, 20u64);
        let b07: u64 = rol64(a10 ^ d0, 3u64);
        let b17: u64 = rol64(a11 ^ d1, 10u64);
        let b02: u64 = rol64(a12 ^ d2, 43u64);
        let b12: u64 = rol64(a13 ^ d3, 25u64);
        let b22: u64 = rol64(a14 ^ d4, 39u64);
        let b23: u64 = rol64(a15 ^ d0, 41u64);
        let b08: u64 = rol64(a16 ^ d1, 45u64);
        let b18: u64 = rol64(a17 ^ d2, 15u64);
        let b03: u64 = rol64(a18 ^ d3, 21u64);
        let b13: u64 = rol64(a19 ^ d4, 8u64);
        let b14: u64 = rol64(a20 ^ d0, 18u64);
        let b24: u64 = rol64(a21 ^ d1, 2u64);
        let b09: u64 = rol64(a22 ^ d2, 61u64);
        let b19: u64 = rol64(a23 ^ d3, 56u64);
        let b04: u64 = rol64(a24 ^ d4, 14u64);
        a00 = b00 ^ !b01 & b02 ^ rc[round as usize];
        a01 = b01 ^ !b02 & b03;
        a02 = b02 ^ !b03 & b04;
        a03 = b03 ^ !b04 & b00;
        a04 = b04 ^ !b00 & b01;
        a05 = b05 ^ !b06 & b07;
        a06 = b06 ^ !b07 & b08;
        a07 = b07 ^ !b08 & b09;
        a08 = b08 ^ !b09 & b05;
        a09 = b09 ^ !b05 & b06;
        a10 = b10 ^ !b11 & b12;
        a11 = b11 ^ !b12 & b13;
        a12 = b12 ^ !b13 & b14;
        a13 = b13 ^ !b14 & b10;
        a14 = b14 ^ !b10 & b11;
        a15 = b15 ^ !b16 & b17;
        a16 = b16 ^ !b17 & b18;
        a17 = b17 ^ !b18 & b19;
        a18 = b18 ^ !b19 & b15;
        a19 = b19 ^ !b15 & b16;
        a20 = b20 ^ !b21 & b22;
        a21 = b21 ^ !b22 & b23;
        a22 = b22 ^ !b23 & b24;
        a23 = b23 ^ !b24 & b20;
        a24 = b24 ^ !b20 & b21;
    }
    st[0] = a00;
    st[1] = a01;
    st[2] = a02;
    st[3] = a03;
    st[4] = a04;
    st[5] = a05;
    st[6] = a06;
    st[7] = a07;
    st[8] = a08;
    st[9] = a09;
    st[10] = a10;
    st[11] = a11;
    st[12] = a12;
    st[13] = a13;
    st[14] = a14;
    st[15] = a15;
    st[16] = a16;
    st[17] = a17;
    st[18] = a18;
    st[19] = a19;
    st[20] = a20;
    st[21] = a21;
    st[22] = a22;
    st[23] = a23;
    st[24] = a24;
}

fn load_u64_le(buf: &[u8], off: i64) -> u64 {
    return (buf[off as usize] as u64)
        | (buf[(off + 1) as usize] as u64) << 8
        | (buf[(off + 2) as usize] as u64) << 16
        | (buf[(off + 3) as usize] as u64) << 24
        | (buf[(off + 4) as usize] as u64) << 32
        | (buf[(off + 5) as usize] as u64) << 40
        | (buf[(off + 6) as usize] as u64) << 48
        | (buf[(off + 7) as usize] as u64) << 56;
}

fn sha3_256_hash(buf: &[u8], n: i64, rounds: i64, rc: &[u64], st: &mut [u64]) {
    for i in 0..25 {
        st[i as usize] = 0u64;
    }
    for _ in 0..rounds {
        let mut off: i64 = 0;
        while off + 136 <= n {
            for w in 0..17 {
                st[w as usize] ^= load_u64_le(buf, off + w * 8);
            }
            keccak_f1600(st, rc);
            off += 136;
        }
    }
    st[0] ^= 0x06u64;
    st[16] ^= 0x8000000000000000u64;
    keccak_f1600(st, rc);
}

fn main() {
    let rc: [u64; 24] = [
        0x0000000000000001u64,
        0x0000000000008082u64,
        0x800000000000808Au64,
        0x8000000080008000u64,
        0x000000000000808Bu64,
        0x0000000080000001u64,
        0x8000000080008081u64,
        0x8000000000008009u64,
        0x000000000000008Au64,
        0x0000000000000088u64,
        0x0000000080008009u64,
        0x000000008000000Au64,
        0x000000008000808Bu64,
        0x800000000000008Bu64,
        0x8000000000008089u64,
        0x8000000000008003u64,
        0x8000000000008002u64,
        0x8000000000000080u64,
        0x000000000000800Au64,
        0x800000008000000Au64,
        0x8000000080008081u64,
        0x8000000000008080u64,
        0x0000000080000001u64,
        0x8000000080008008u64,
    ];
    let buf_len: i64 = 136 * 2048;
    let rounds: i64 = 200;
    let mut buf = vec![0; buf_len as usize];
    let mut st: [u64; 25] = [0; 25];
    let mut x: u64 = 0x243F6A8885A308D3u64;
    for i in 0..buf_len {
        x ^= x << 13;
        x ^= x >> 7;
        x ^= x << 17;
        buf[i as usize] = (x & 255u64) as u8;
    }
    sha3_256_hash(&buf, buf_len, rounds, &rc, &mut st);
    print!("{}\n{}\n{}\n{}\n", st[0], st[1], st[2], st[3]);
}
