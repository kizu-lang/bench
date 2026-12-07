fn next_rng(state: &mut u64) -> u64 {
    let mut x: u64 = *state;
    x ^= x << 13;
    x ^= x >> 7;
    x ^= x << 17;
    *state = x;
    x
}

fn heap_push(hd: &mut [u64], hn: &mut [i32], size: &mut i64, d: u64, node: i32) {
    let mut i: i64 = *size;
    *size += 1;
    while i > 0 {
        let p: i64 = i - 1 >> 1;
        if hd[p as usize] <= d {
            break;
        }
        hd[i as usize] = hd[p as usize];
        hn[i as usize] = hn[p as usize];
        i = p;
    }
    hd[i as usize] = d;
    hn[i as usize] = node;
}

fn heap_pop(hd: &mut [u64], hn: &mut [i32], size: &mut i64, out_d: &mut u64, out_n: &mut i32) {
    *out_d = hd[0];
    *out_n = hn[0];
    *size -= 1;
    let sz = *size;
    let last_d: u64 = hd[sz as usize];
    let last_n: i32 = hn[sz as usize];
    let mut i: i64 = 0;
    loop {
        let l: i64 = (i << 1) + 1;
        if l >= sz {
            break;
        }
        let mut best: i64 = l;
        let r: i64 = l + 1;
        if r < sz && hd[r as usize] < hd[l as usize] {
            best = r;
        }
        if last_d <= hd[best as usize] {
            break;
        }
        hd[i as usize] = hd[best as usize];
        hn[i as usize] = hn[best as usize];
        i = best;
    }
    hd[i as usize] = last_d;
    hn[i as usize] = last_n;
}

fn run_dijkstra(
    n: i64,
    row_ptr: &[i32],
    col_idx: &[i32],
    weight: &[u32],
    dist: &mut [u64],
    hd: &mut [u64],
    hn: &mut [i32],
    src: i64,
) -> u64 {
    let inf: u64 = 0x3FFFFFFFFFFFFFFFu64;
    for i in 0..n {
        dist[i as usize] = inf;
    }
    dist[src as usize] = 0u64;
    let mut hsize: i64 = 0;
    heap_push(hd, hn, &mut hsize, 0u64, src as i32);
    while hsize > 0 {
        let mut du: u64 = 0u64;
        let mut node_id: i32 = 0;
        heap_pop(hd, hn, &mut hsize, &mut du, &mut node_id);
        let u: i64 = node_id as i64;
        if du != dist[u as usize] {
            continue;
        }
        let e0: i64 = row_ptr[u as usize] as i64;
        let e1: i64 = row_ptr[(u + 1) as usize] as i64;
        for e in e0..e1 {
            let v: i64 = col_idx[e as usize] as i64;
            let nd: u64 = du.wrapping_add(weight[e as usize] as u64);
            if nd < dist[v as usize] {
                dist[v as usize] = nd;
                heap_push(hd, hn, &mut hsize, nd, v as i32);
            }
        }
    }
    let mut sum: u64 = 0u64;
    let mut xh: u64 = 0u64;
    for i in 0..n {
        let d: u64 = dist[i as usize];
        if d < inf {
            sum = sum.wrapping_add(d);
            xh ^= d.wrapping_mul((i + 1) as u64);
        }
    }
    sum ^ xh
}

fn main() {
    let n: i64 = 120000;
    let deg: i64 = 8;
    let m: i64 = n * deg;
    let mut row_ptr = vec![0; (n + 1) as usize];
    let mut col_idx = vec![0; m as usize];
    let mut weight = vec![0; m as usize];
    let mut dist = vec![0; n as usize];
    let mut hd = vec![0; (m + 16) as usize];
    let mut hn = vec![0; (m + 16) as usize];
    let mut rng: u64 = 0xD1B54A32D192ED03u64;
    for u in 0..n {
        row_ptr[u as usize] = (u * deg) as i32;
        for k in 0..deg {
            let rv: u64 = next_rng(&mut rng);
            let target: i64;
            if k == 0 {
                target = (u + 1) % n;
            } else if k == 1 {
                target = (u + 97) % n;
            } else {
                target = (rv % (n as u64)) as i64;
            }
            let w: u32 = (rv >> 24 & 1023u64).wrapping_add(1u64) as u32;
            col_idx[(u * deg + k) as usize] = target as i32;
            weight[(u * deg + k) as usize] = w;
        }
    }
    row_ptr[n as usize] = m as i32;
    let mut acc: u64 = 0u64;
    let sources: [i64; 5] = [0, 17321, 51203, 88811, 115007];
    for s in 0..5 {
        acc ^= run_dijkstra(
            n,
            &row_ptr,
            &col_idx,
            &weight,
            &mut dist,
            &mut hd,
            &mut hn,
            sources[s as usize],
        );
    }
    print!("{}\n", acc);
}
