fn next_rng(state: &mut u64) -> u64 {
    let mut x: u64 = *state;
    x ^= x << 13;
    x ^= x >> 7;
    x ^= x << 17;
    *state = x;
    x
}

fn insertion_sort(a: &mut [i64], lo: i64, hi: i64) {
    for i in lo + 1..=hi {
        let key: i64 = a[i as usize];
        let mut j: i64 = i - 1;
        while j >= lo && a[j as usize] > key {
            a[(j + 1) as usize] = a[j as usize];
            j -= 1;
        }
        a[(j + 1) as usize] = key;
    }
}

fn sift_down(a: &mut [i64], base: i64, start: i64, count: i64) {
    let mut root: i64 = start;
    loop {
        let left: i64 = (root << 1) + 1;
        if left >= count {
            break;
        }
        let mut swap_idx: i64 = root;
        if a[(base + swap_idx) as usize] < a[(base + left) as usize] {
            swap_idx = left;
        }
        let right: i64 = left + 1;
        if right < count && a[(base + swap_idx) as usize] < a[(base + right) as usize] {
            swap_idx = right;
        }
        if swap_idx == root {
            return;
        }
        let tmp: i64 = a[(base + root) as usize];
        a[(base + root) as usize] = a[(base + swap_idx) as usize];
        a[(base + swap_idx) as usize] = tmp;
        root = swap_idx;
    }
}

fn heap_sort(a: &mut [i64], lo: i64, hi: i64) {
    let count: i64 = hi - lo + 1;
    let mut start: i64 = count - 2 >> 1;
    while start >= 0 {
        sift_down(a, lo, start, count);
        start -= 1;
    }
    let mut end: i64 = count - 1;
    while end > 0 {
        let tmp: i64 = a[(lo + end) as usize];
        a[(lo + end) as usize] = a[lo as usize];
        a[lo as usize] = tmp;
        sift_down(a, lo, 0, end);
        end -= 1;
    }
}

fn median3(a: &mut [i64], lo: i64, mid: i64, hi: i64) -> i64 {
    if a[mid as usize] < a[lo as usize] {
        let t: i64 = a[lo as usize];
        a[lo as usize] = a[mid as usize];
        a[mid as usize] = t;
    }
    if a[hi as usize] < a[lo as usize] {
        let t: i64 = a[lo as usize];
        a[lo as usize] = a[hi as usize];
        a[hi as usize] = t;
    }
    if a[hi as usize] < a[mid as usize] {
        let t: i64 = a[mid as usize];
        a[mid as usize] = a[hi as usize];
        a[hi as usize] = t;
    }
    a[mid as usize]
}

fn introsort(a: &mut [i64], lo: i64, hi: i64, depth: i64) {
    let mut l: i64 = lo;
    let mut r: i64 = hi;
    let mut d: i64 = depth;
    while r - l > 16 {
        if d == 0 {
            heap_sort(a, l, r);
            return;
        }
        d -= 1;
        let mid: i64 = l + (r - l >> 1);
        let pivot: i64 = median3(a, l, mid, r);
        let mut i: i64 = l;
        let mut j: i64 = r;
        loop {
            while a[i as usize] < pivot {
                i += 1;
            }
            while a[j as usize] > pivot {
                j -= 1;
            }
            if i >= j {
                break;
            }
            let t: i64 = a[i as usize];
            a[i as usize] = a[j as usize];
            a[j as usize] = t;
            i += 1;
            j -= 1;
        }
        if j - l < r - j {
            introsort(a, l, j, d);
            l = j + 1;
        } else {
            introsort(a, j + 1, r, d);
            r = j;
        }
    }
    if l < r {
        insertion_sort(a, l, r);
    }
}

fn lower_bound(a: &[i64], n: i64, target: i64) -> i64 {
    let mut lo: i64 = 0;
    let mut hi: i64 = n;
    while lo < hi {
        let mid: i64 = lo + (hi - lo >> 1);
        if a[mid as usize] < target {
            lo = mid + 1;
        } else {
            hi = mid;
        }
    }
    lo
}

fn main() {
    let n: i64 = 1000000;
    let queries: i64 = 2000000;
    let mut data = vec![0; n as usize];
    let mut rng: u64 = 0x6C62272E07BB0142u64;
    for i in 0..n {
        let rv: u64 = next_rng(&mut rng);
        let v: i64 = if (i & 15) == 0 {
            (rv & 65535u64) as i64
        } else {
            ((rv >> 1) as i64) - 0x2000000000000000i64
        };
        data[i as usize] = v;
    }
    introsort(&mut data, 0, n - 1, 40);
    let mut sorted_ok: i64 = 1;
    for i in 1..n {
        if data[(i - 1) as usize] > data[i as usize] {
            sorted_ok = 0;
            break;
        }
    }
    let mut sum_idx: u64 = 0u64;
    for _ in 0..queries {
        let rv: u64 = next_rng(&mut rng);
        let q: i64 = ((rv >> 1) as i64) - 0x2000000000000000i64;
        sum_idx = sum_idx.wrapping_add(lower_bound(&data, n, q) as u64);
    }
    print!(
        "{}\n{}\n{}\n{}\n{}\n",
        sorted_ok,
        data[0],
        data[(n / 2) as usize],
        data[(n - 1) as usize],
        sum_idx
    );
}
