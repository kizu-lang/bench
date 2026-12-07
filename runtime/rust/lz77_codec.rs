fn next_rng(state: &mut u64) -> u64 {
    let mut x: u64 = *state;
    x ^= x << 13;
    x ^= x >> 7;
    x ^= x << 17;
    *state = x;
    x
}

fn fill_input(buf: &mut [u8], n: i64, seed: u64) {
    let dict = b"GET /api/v2/records?status=active&limit=100 HTTP/1.1; Host: service.internal; Content-Type: application/json; {id:123456,user:alice_smith,role:admin,score:98765,tags:[systems,compiler,perf,memory],ok:true}; ";
    let dlen: i64 = dict.len() as i64;
    let mut rng: u64 = seed;
    let mut i: i64 = 0;
    while i < n {
        let r: u64 = next_rng(&mut rng);
        let choice: u64 = r & 7u64;
        if choice < 5u64 {
            let off: i64 = ((r >> 3) % (dlen as u64)) as i64;
            let run: i64 = (r >> 16 & 31u64).wrapping_add(8u64) as i64;
            let mut j: i64 = 0;
            while j < run && i < n {
                buf[i as usize] = dict[((off + j) % dlen) as usize];
                i += 1;
                j += 1;
            }
        } else if choice < 7u64 && i >= 256 {
            let dist: i64 = (r >> 3 & 4095u64).wrapping_add(1u64) as i64;
            let actual_dist: i64 = if dist > i { i } else { dist };
            let run: i64 = (r >> 20 & 63u64).wrapping_add(6u64) as i64;
            let mut j: i64 = 0;
            while j < run && i < n {
                buf[i as usize] = buf[(i - actual_dist) as usize];
                i += 1;
                j += 1;
            }
        } else {
            buf[i as usize] = 32u64.wrapping_add((r >> 8) % 95u64) as u8;
            i += 1;
        }
    }
}

fn hash3(b0: u8, b1: u8, b2: u8) -> i64 {
    let v: u32 = (b0 as u32) << 16 | (b1 as u32) << 8 | (b2 as u32);
    (v.wrapping_mul(2654435761u32) >> 20 & 4095u32) as i64
}

fn lz77_compress(src: &[u8], n: i64, dst: &mut [u8], head: &mut [i32], prev: &mut [i32]) -> i64 {
    for i in 0..4096 {
        head[i as usize] = -1;
    }
    for i in 0..32768 {
        prev[i as usize] = -1;
    }
    let mut pos: i64 = 0;
    let mut out_pos: i64 = 0;
    while pos < n {
        let flag_pos: i64 = out_pos;
        out_pos += 1;
        let mut flags: u8 = 0;
        let mut bit: i64 = 0;
        while bit < 8 && pos < n {
            let mut best_len: i64 = 0;
            let mut best_dist: i64 = 0;
            if pos + 3 <= n {
                let h: i64 = hash3(
                    src[pos as usize],
                    src[(pos + 1) as usize],
                    src[(pos + 2) as usize],
                );
                let mut cand: i64 = head[h as usize] as i64;
                prev[(pos & 32767) as usize] = head[h as usize];
                head[h as usize] = pos as i32;
                let mut chain: i64 = 0;
                let mut max_len: i64 = n - pos;
                if max_len > 258 {
                    max_len = 258;
                }
                while cand >= 0 && chain < 16 {
                    let dist: i64 = pos - cand;
                    if dist <= 0 || dist > 32768 {
                        break;
                    }
                    if src[(cand + best_len) as usize] == src[(pos + best_len) as usize] {
                        let mut mlen: i64 = 0;
                        while mlen < max_len
                            && src[(cand + mlen) as usize] == src[(pos + mlen) as usize]
                        {
                            mlen += 1;
                        }
                        if mlen >= 3 && mlen > best_len {
                            best_len = mlen;
                            best_dist = dist;
                            if best_len == max_len {
                                break;
                            }
                        }
                    }
                    let next_cand: i64 = prev[(cand & 32767) as usize] as i64;
                    if next_cand >= cand {
                        break;
                    }
                    cand = next_cand;
                    chain += 1;
                }
            }
            if best_len >= 3 {
                flags |= (1u32 << bit) as u8;
                dst[out_pos as usize] = (best_len - 3) as u8;
                let d: i64 = best_dist - 1;
                dst[(out_pos + 1) as usize] = (d & 255) as u8;
                dst[(out_pos + 2) as usize] = (d >> 8 & 255) as u8;
                out_pos += 3;
                for step in 1..best_len {
                    let p: i64 = pos + step;
                    if p + 3 <= n {
                        let h2: i64 = hash3(
                            src[p as usize],
                            src[(p + 1) as usize],
                            src[(p + 2) as usize],
                        );
                        prev[(p & 32767) as usize] = head[h2 as usize];
                        head[h2 as usize] = p as i32;
                    }
                }
                pos += best_len;
            } else {
                dst[out_pos as usize] = src[pos as usize];
                out_pos += 1;
                pos += 1;
            }
            bit += 1;
        }
        dst[flag_pos as usize] = flags;
    }
    out_pos
}

fn lz77_decompress(src: &[u8], src_len: i64, dst: &mut [u8], expected_len: i64) -> i64 {
    let mut in_pos: i64 = 0;
    let mut out_pos: i64 = 0;
    while in_pos < src_len && out_pos < expected_len {
        let flags = src[in_pos as usize];
        in_pos += 1;
        let mut bit: i64 = 0;
        while bit < 8 && in_pos < src_len && out_pos < expected_len {
            if (((flags >> bit) as u32) & 1u32) != 0u32 {
                let mlen: i64 = (src[in_pos as usize] as i64) + 3;
                let dist: i64 = ((src[(in_pos + 1) as usize] as i64)
                    | (src[(in_pos + 2) as usize] as i64) << 8)
                    + 1;
                in_pos += 3;
                let copy_src: i64 = out_pos - dist;
                for j in 0..mlen {
                    dst[out_pos as usize] = dst[(copy_src + j) as usize];
                    out_pos += 1;
                }
            } else {
                dst[out_pos as usize] = src[in_pos as usize];
                out_pos += 1;
                in_pos += 1;
            }
            bit += 1;
        }
    }
    out_pos
}

fn fnv1a(buf: &[u8], n: i64) -> u64 {
    let mut h: u64 = 14695981039346656037u64;
    for i in 0..n {
        h ^= buf[i as usize] as u64;
        h = h.wrapping_mul(1099511628211u64);
    }
    h
}

fn main() {
    let n: i64 = 2 * 1024 * 1024;
    let rounds: i64 = 8;
    let mut src = vec![0; n as usize];
    let mut comp = vec![0; (n + n / 4 + 64) as usize];
    let mut dec = vec![0; n as usize];
    let mut head = vec![0; 4096];
    let mut prev = vec![0; 32768];
    let mut total_comp: i64 = 0;
    let mut checksum: u64 = 0u64;
    let mut mismatch: i64 = 0;
    for round in 0..rounds {
        fill_input(
            &mut src,
            n,
            0x9E3779B97F4A7C15u64 ^ ((round + 1) as u64).wrapping_mul(0xBF58476D1CE4E5B9u64),
        );
        let clen: i64 = lz77_compress(&src, n, &mut comp, &mut head, &mut prev);
        let dlen: i64 = lz77_decompress(&comp, clen, &mut dec, n);
        if dlen != n {
            mismatch += 1;
        }
        for i in 0..n {
            if src[i as usize] != dec[i as usize] {
                mismatch += 1;
                break;
            }
        }
        total_comp += clen;
        checksum ^= fnv1a(&comp, clen) ^ fnv1a(&dec, dlen);
    }
    print!("{}\n{}\n{}\n", total_comp, mismatch, checksum);
}
