fn sobel_and_hist(src: &[u8], dst: &mut [u8], hist: &mut [u64], w: i64, h: i64) {
    for i in 0..256 {
        hist[i as usize] = 0u64;
    }
    for x in 0..w {
        dst[x as usize] = 0;
        dst[((h - 1) * w + x) as usize] = 0;
    }
    for y in 1..h - 1 {
        let row_up: i64 = (y - 1) * w;
        let row_mid: i64 = y * w;
        let row_dn: i64 = (y + 1) * w;
        dst[row_mid as usize] = 0;
        dst[(row_mid + w - 1) as usize] = 0;
        for x in 1..w - 1 {
            let p00: i32 = src[(row_up + x - 1) as usize] as i32;
            let p01: i32 = src[(row_up + x) as usize] as i32;
            let p02: i32 = src[(row_up + x + 1) as usize] as i32;
            let p10: i32 = src[(row_mid + x - 1) as usize] as i32;
            let p12: i32 = src[(row_mid + x + 1) as usize] as i32;
            let p20: i32 = src[(row_dn + x - 1) as usize] as i32;
            let p21: i32 = src[(row_dn + x) as usize] as i32;
            let p22: i32 = src[(row_dn + x + 1) as usize] as i32;
            let gx: i32 = -p00 + p02 - 2 * p10 + 2 * p12 - p20 + p22;
            let gy: i32 = -p00 - 2 * p01 - p02 + p20 + 2 * p21 + p22;
            let sq: f64 = (gx * gx + gy * gy) as f64;
            let mut mag: i32 = sq.sqrt() as i32;
            if mag > 255 {
                mag = 255;
            }
            dst[(row_mid + x) as usize] = mag as u8;
        }
    }
    let total: i64 = w * h;
    for i in 0..total {
        hist[dst[i as usize] as usize] += 1;
    }
}

fn main() {
    let w: i64 = 1024;
    let h: i64 = 1024;
    let total: i64 = w * h;
    let iters: i64 = 40;
    let mut a = vec![0; total as usize];
    let mut b = vec![0; total as usize];
    let mut hist: [u64; 256] = [0; 256];
    let mut rng: u64 = 0xA0761D6478BD642Fu64;
    for i in 0..total {
        rng ^= rng << 13;
        rng ^= rng >> 7;
        rng ^= rng << 17;
        a[i as usize] = (i * 7 + i / w * 13 + ((rng & 31u64) as i64) & 255) as u8;
    }
    let mut acc: u64 = 0u64;
    for it in 0..iters {
        if (it & 1) == 0 {
            sobel_and_hist(&a, &mut b, &mut hist, w, h);
            a[(it * 997 % total) as usize] ^= (it + 1) as u8;
        } else {
            sobel_and_hist(&b, &mut a, &mut hist, w, h);
            b[(it * 997 % total) as usize] ^= (it + 1) as u8;
        }
        for bi in 0..256 {
            acc = acc
                .wrapping_mul(131u64)
                .wrapping_add(hist[bi as usize])
                .wrapping_add(bi as u64)
                ^ hist[bi as usize] << 7;
        }
    }
    print!("{}\n", acc);
}
