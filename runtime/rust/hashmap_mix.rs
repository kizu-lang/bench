#[derive(Default)]
struct IntTable {
    keys: Vec<u64>,
    vals: Vec<u64>,
    states: Vec<u8>,
    cap: i64,
    len: i64,
    tombstones: i64,
}

#[derive(Default)]
struct StrTable {
    offs: Vec<i32>,
    lens: Vec<i32>,
    hashes: Vec<u64>,
    vals: Vec<u64>,
    states: Vec<u8>,
    cap: i64,
    len: i64,
}

fn next_rng(state: &mut u64) -> u64 {
    let mut x: u64 = *state;
    x ^= x << 13;
    x ^= x >> 7;
    x ^= x << 17;
    *state = x;
    x
}

fn hash_u64(k: u64) -> u64 {
    let mut x: u64 = k;
    x = (x ^ x >> 30).wrapping_mul(0xBF58476D1CE4E5B9u64);
    x = (x ^ x >> 27).wrapping_mul(0x94D049BB133111EBu64);
    x ^ x >> 31
}

fn int_table_new(cap: i64) -> IntTable {
    let mut t = IntTable::default();
    t.keys = vec![0; cap as usize];
    t.vals = vec![0; cap as usize];
    t.states = vec![0; cap as usize];
    t.cap = cap;
    t.len = 0;
    t.tombstones = 0;
    t
}

fn int_table_rehash(t: &mut IntTable, new_cap: i64) {
    let mut nt: IntTable = int_table_new(new_cap);
    let mask: u64 = (new_cap - 1) as u64;
    for i in 0..t.cap {
        if t.states[i as usize] == 1 {
            let k: u64 = t.keys[i as usize];
            let mut idx: i64 = (hash_u64(k) & mask) as i64;
            while nt.states[idx as usize] == 1 {
                idx = idx + 1 & new_cap - 1;
            }
            nt.keys[idx as usize] = k;
            nt.vals[idx as usize] = t.vals[i as usize];
            nt.states[idx as usize] = 1;
            nt.len += 1;
        }
    }

    *t = nt;
}

fn int_table_put(t: &mut IntTable, key: u64, val: u64) {
    if (t.len + t.tombstones + 1) * 10 >= t.cap * 7 {
        let next_cap: i64 = if t.len * 10 >= t.cap * 5 {
            t.cap * 2
        } else {
            t.cap
        };
        int_table_rehash(t, next_cap);
    }
    let mask: i64 = t.cap - 1;
    let mut idx: i64 = (hash_u64(key) & (mask as u64)) as i64;
    let mut first_tomb: i64 = -1;
    loop {
        let s: u8 = t.states[idx as usize];
        if s == 0 {
            let dst: i64 = if first_tomb >= 0 { first_tomb } else { idx };
            if first_tomb >= 0 {
                t.tombstones -= 1;
            }
            t.keys[dst as usize] = key;
            t.vals[dst as usize] = val;
            t.states[dst as usize] = 1;
            t.len += 1;
            return;
        }
        if s == 1 && t.keys[idx as usize] == key {
            t.vals[idx as usize] = val;
            return;
        }
        if s == 2 && first_tomb < 0 {
            first_tomb = idx;
        }
        idx = idx + 1 & mask;
    }
}

fn int_table_get(t: &IntTable, key: u64) -> u64 {
    let mask: i64 = t.cap - 1;
    let mut idx: i64 = (hash_u64(key) & (mask as u64)) as i64;
    loop {
        let s: u8 = t.states[idx as usize];
        if s == 0 {
            return 0u64;
        }
        if s == 1 && t.keys[idx as usize] == key {
            return t.vals[idx as usize];
        }
        idx = idx + 1 & mask;
    }
}

fn int_table_del(t: &mut IntTable, key: u64) -> bool {
    let mask: i64 = t.cap - 1;
    let mut idx: i64 = (hash_u64(key) & (mask as u64)) as i64;
    loop {
        let s: u8 = t.states[idx as usize];
        if s == 0 {
            return false;
        }
        if s == 1 && t.keys[idx as usize] == key {
            t.states[idx as usize] = 2;
            t.len -= 1;
            t.tombstones += 1;
            return true;
        }
        idx = idx + 1 & mask;
    }
}

fn hash_bytes(pool: &[u8], off: i32, len: i32) -> u64 {
    let mut h: u64 = 14695981039346656037u64;
    for i in 0..(len as i64) {
        h = (h ^ (pool[((off as i64) + i) as usize] as u64)).wrapping_mul(1099511628211u64);
    }
    h
}

fn bytes_eq(pool: &[u8], off1: i32, len1: i32, off2: i32, len2: i32) -> bool {
    if len1 != len2 {
        return false;
    }
    for i in 0..(len1 as i64) {
        if pool[((off1 as i64) + i) as usize] != pool[((off2 as i64) + i) as usize] {
            return false;
        }
    }
    true
}

fn str_table_new(cap: i64) -> StrTable {
    let mut t = StrTable::default();
    t.offs = vec![0; cap as usize];
    t.lens = vec![0; cap as usize];
    t.hashes = vec![0; cap as usize];
    t.vals = vec![0; cap as usize];
    t.states = vec![0; cap as usize];
    t.cap = cap;
    t.len = 0;
    t
}

fn str_table_put(t: &mut StrTable, pool: &[u8], off: i32, len: i32, val: u64) {
    let h: u64 = hash_bytes(pool, off, len);
    let mask: i64 = t.cap - 1;
    let mut idx: i64 = (h & (mask as u64)) as i64;
    loop {
        let s: u8 = t.states[idx as usize];
        if s == 0 {
            t.offs[idx as usize] = off;
            t.lens[idx as usize] = len;
            t.hashes[idx as usize] = h;
            t.vals[idx as usize] = val;
            t.states[idx as usize] = 1;
            t.len += 1;
            return;
        }
        if t.hashes[idx as usize] == h
            && bytes_eq(pool, t.offs[idx as usize], t.lens[idx as usize], off, len)
        {
            t.vals[idx as usize] = val;
            return;
        }
        idx = idx + 1 & mask;
    }
}

fn str_table_get(t: &StrTable, pool: &[u8], off: i32, len: i32) -> u64 {
    let h: u64 = hash_bytes(pool, off, len);
    let mask: i64 = t.cap - 1;
    let mut idx: i64 = (h & (mask as u64)) as i64;
    loop {
        let s: u8 = t.states[idx as usize];
        if s == 0 {
            return 0u64;
        }
        if t.hashes[idx as usize] == h
            && bytes_eq(pool, t.offs[idx as usize], t.lens[idx as usize], off, len)
        {
            return t.vals[idx as usize];
        }
        idx = idx + 1 & mask;
    }
}

fn main() {
    let mut it: IntTable = int_table_new(1024);
    let mut rng: u64 = 0x517CC1B727220A95u64;
    let mut sum: u64 = 0u64;
    let mut del_count: i64 = 0;
    for i in 0..250000 {
        let k: u64 = next_rng(&mut rng) & 131071u64;
        int_table_put(&mut it, k, ((i + 1) as u64).wrapping_mul(31u64));
    }
    for i in 0..2400000 {
        let rv: u64 = next_rng(&mut rng);
        let op: u64 = rv & 7u64;
        let k: u64 = rv >> 3 & 131071u64;
        if op < 4u64 {
            sum = sum.wrapping_add(int_table_get(&it, k));
        } else if op < 6u64 {
            int_table_put(&mut it, k, (i as u64) ^ rv);
        } else {
            if int_table_del(&mut it, k) {
                del_count += 1;
            }
        }
    }
    let num_keys: i64 = 65536;
    let mut pool = vec![0; (num_keys * 24) as usize];
    let mut ko = vec![0; num_keys as usize];
    let mut kl = vec![0; num_keys as usize];
    let mut pool_len: i32 = 0;
    for i in 0..num_keys {
        let rv: u64 = next_rng(&mut rng);
        let klen: i32 = 8u64.wrapping_add(rv >> 4 & 15u64) as i32;
        ko[i as usize] = pool_len;
        kl[i as usize] = klen;
        for j in 0..klen {
            let c: u8 = 97u64.wrapping_add(
                (rv >> ((j & 31) as u64)).wrapping_add((i + (j as i64)) as u64) % 26u64,
            ) as u8;
            pool[pool_len as usize] = c;
            pool_len += 1;
        }
    }
    let mut st: StrTable = str_table_new(131072);
    for i in 0..num_keys {
        str_table_put(
            &mut st,
            &pool,
            ko[i as usize],
            kl[i as usize],
            (i as u64).wrapping_mul(17u64).wrapping_add(3u64),
        );
    }
    for _ in 0..1500000 {
        let idx: i64 = (next_rng(&mut rng) & 65535u64) as i64;
        sum = sum.wrapping_add(str_table_get(
            &st,
            &pool,
            ko[idx as usize],
            kl[idx as usize],
        ));
    }
    print!("{}\n{}\n{}\n{}\n", it.len, del_count, st.len, sum);
}
