const std = @import("std");
const allocator = std.heap.c_allocator;
extern "c" fn printf([*:0]const u8, ...) c_int;
fn allocate(comptime T: type, n: usize) []T {
    const result = allocator.alloc(T, n) catch @panic("allocation failed");
    @memset(result, 0);
    return result;
}

const IntTable = struct { keys: []u64, vals: []u64, states: []u8, cap: i64, len: i64, tombstones: i64 };

const StrTable = struct { offs: []i32, lens: []i32, hashes: []u64, vals: []u64, states: []u8, cap: i64, len: i64 };

fn next_rng(state: *u64) u64 {
    var x: u64 = state.*;
    x ^= x << 13;
    x ^= x >> 7;
    x ^= x << 17;
    state.* = x;
    return x;
}

fn hash_u64(k: u64) u64 {
    var x: u64 = k;
    x = (x ^ (x >> 30)) *% 0xBF58476D1CE4E5B9;
    x = (x ^ (x >> 27)) *% 0x94D049BB133111EB;
    return x ^ (x >> 31);
}

fn int_table_new(cap: i64) IntTable {
    var t: IntTable = undefined;
    t.keys = allocate(u64, @as(usize, @intCast(cap)));
    t.vals = allocate(u64, @as(usize, @intCast(cap)));
    t.states = allocate(u8, @as(usize, @intCast(cap)));
    t.cap = cap;
    t.len = 0;
    t.tombstones = 0;
    return t;
}

fn int_table_free(t: *IntTable) void {
    allocator.free(t.keys);
    allocator.free(t.vals);
    allocator.free(t.states);
}

fn int_table_rehash(t: *IntTable, new_cap: i64) void {
    var nt: IntTable = int_table_new(new_cap);
    const mask: u64 = @as(u64, @bitCast((new_cap - 1)));
    {
        var i: i64 = 0;
        while (i < t.cap) : (i += 1) {
            if (t.states[@intCast(i)] == 1) {
                const k: u64 = t.keys[@intCast(i)];
                var idx: i64 = @as(i64, @bitCast((hash_u64(k) & mask)));
                while (nt.states[@intCast(idx)] == 1) {
                    idx = idx + 1 & new_cap - 1;
                }
                nt.keys[@intCast(idx)] = k;
                nt.vals[@intCast(idx)] = t.vals[@intCast(i)];
                nt.states[@intCast(idx)] = 1;
                nt.len += 1;
            }
        }
    }
    int_table_free(t);
    t.* = nt;
}

fn int_table_put(t: *IntTable, key: u64, val: u64) void {
    if ((t.len + t.tombstones + 1) * 10 >= t.cap * 7) {
        const next_cap: i64 = if (t.len * 10 >= t.cap * 5) t.cap * 2 else t.cap;
        int_table_rehash(t, next_cap);
    }
    const mask: i64 = t.cap - 1;
    var idx: i64 = @as(i64, @bitCast((hash_u64(key) & @as(u64, @bitCast(mask)))));
    var first_tomb: i64 = -1;
    while (true) {
        const s: u8 = t.states[@intCast(idx)];
        if (s == 0) {
            const dst: i64 = if (first_tomb >= 0) first_tomb else idx;
            if (first_tomb >= 0) {
                t.tombstones -= 1;
            }
            t.keys[@intCast(dst)] = key;
            t.vals[@intCast(dst)] = val;
            t.states[@intCast(dst)] = 1;
            t.len += 1;
            return;
        }
        if (s == 1 and t.keys[@intCast(idx)] == key) {
            t.vals[@intCast(idx)] = val;
            return;
        }
        if (s == 2 and first_tomb < 0) {
            first_tomb = idx;
        }
        idx = idx + 1 & mask;
    }
}

fn int_table_get(t: *const IntTable, key: u64) u64 {
    const mask: i64 = t.cap - 1;
    var idx: i64 = @as(i64, @bitCast((hash_u64(key) & @as(u64, @bitCast(mask)))));
    while (true) {
        const s: u8 = t.states[@intCast(idx)];
        if (s == 0) {
            return 0;
        }
        if (s == 1 and t.keys[@intCast(idx)] == key) {
            return t.vals[@intCast(idx)];
        }
        idx = idx + 1 & mask;
    }
}

fn int_table_del(t: *IntTable, key: u64) bool {
    const mask: i64 = t.cap - 1;
    var idx: i64 = @as(i64, @bitCast((hash_u64(key) & @as(u64, @bitCast(mask)))));
    while (true) {
        const s: u8 = t.states[@intCast(idx)];
        if (s == 0) {
            return false;
        }
        if (s == 1 and t.keys[@intCast(idx)] == key) {
            t.states[@intCast(idx)] = 2;
            t.len -= 1;
            t.tombstones += 1;
            return true;
        }
        idx = idx + 1 & mask;
    }
}

fn hash_bytes(pool: []const u8, off: i32, len: i32) u64 {
    var h: u64 = 14695981039346656037;
    {
        var i: i64 = 0;
        while (i < @as(i64, @intCast(len))) : (i += 1) {
            h = (h ^ @as(u64, @intCast(pool[@intCast(@as(i64, @intCast(off)) + i)]))) *% 1099511628211;
        }
    }
    return h;
}

fn bytes_eq(pool: []const u8, off1: i32, len1: i32, off2: i32, len2: i32) bool {
    if (len1 != len2) {
        return false;
    }
    {
        var i: i64 = 0;
        while (i < @as(i64, @intCast(len1))) : (i += 1) {
            if (pool[@intCast(@as(i64, @intCast(off1)) + i)] != pool[@intCast(@as(i64, @intCast(off2)) + i)]) {
                return false;
            }
        }
    }
    return true;
}

fn str_table_new(cap: i64) StrTable {
    var t: StrTable = undefined;
    t.offs = allocate(i32, @as(usize, @intCast(cap)));
    t.lens = allocate(i32, @as(usize, @intCast(cap)));
    t.hashes = allocate(u64, @as(usize, @intCast(cap)));
    t.vals = allocate(u64, @as(usize, @intCast(cap)));
    t.states = allocate(u8, @as(usize, @intCast(cap)));
    t.cap = cap;
    t.len = 0;
    return t;
}

fn str_table_put(t: *StrTable, pool: []const u8, off: i32, len: i32, val: u64) void {
    const h: u64 = hash_bytes(pool, off, len);
    const mask: i64 = t.cap - 1;
    var idx: i64 = @as(i64, @bitCast((h & @as(u64, @bitCast(mask)))));
    while (true) {
        const s: u8 = t.states[@intCast(idx)];
        if (s == 0) {
            t.offs[@intCast(idx)] = off;
            t.lens[@intCast(idx)] = len;
            t.hashes[@intCast(idx)] = h;
            t.vals[@intCast(idx)] = val;
            t.states[@intCast(idx)] = 1;
            t.len += 1;
            return;
        }
        if (t.hashes[@intCast(idx)] == h and bytes_eq(pool, t.offs[@intCast(idx)], t.lens[@intCast(idx)], off, len)) {
            t.vals[@intCast(idx)] = val;
            return;
        }
        idx = idx + 1 & mask;
    }
}

fn str_table_get(t: *const StrTable, pool: []const u8, off: i32, len: i32) u64 {
    const h: u64 = hash_bytes(pool, off, len);
    const mask: i64 = t.cap - 1;
    var idx: i64 = @as(i64, @bitCast((h & @as(u64, @bitCast(mask)))));
    while (true) {
        const s: u8 = t.states[@intCast(idx)];
        if (s == 0) {
            return 0;
        }
        if (t.hashes[@intCast(idx)] == h and bytes_eq(pool, t.offs[@intCast(idx)], t.lens[@intCast(idx)], off, len)) {
            return t.vals[@intCast(idx)];
        }
        idx = idx + 1 & mask;
    }
}

pub fn main() void {
    var it: IntTable = int_table_new(1024);
    var rng: u64 = 0x517CC1B727220A95;
    var sum: u64 = 0;
    var del_count: i64 = 0;
    {
        var i: i64 = 0;
        while (i < 250000) : (i += 1) {
            const k: u64 = next_rng(&rng) & 131071;
            int_table_put(&it, k, @as(u64, @bitCast((i + 1))) *% 31);
        }
    }
    {
        var i: i64 = 0;
        while (i < 2400000) : (i += 1) {
            const rv: u64 = next_rng(&rng);
            const op: u64 = rv & 7;
            const k: u64 = (rv >> 3) & 131071;
            if (op < 4) {
                sum +%= int_table_get(&it, k);
            } else if (op < 6) {
                int_table_put(&it, k, @as(u64, @bitCast(i)) ^ rv);
            } else {
                if (int_table_del(&it, k)) {
                    del_count += 1;
                }
            }
        }
    }
    const num_keys: i64 = 65536;
    const pool = allocate(u8, @as(usize, @intCast(num_keys * 24)));
    defer allocator.free(pool);
    const ko = allocate(i32, @as(usize, @intCast(num_keys)));
    defer allocator.free(ko);
    const kl = allocate(i32, @as(usize, @intCast(num_keys)));
    defer allocator.free(kl);
    var pool_len: i32 = 0;
    {
        var i: i64 = 0;
        while (i < num_keys) : (i += 1) {
            const rv: u64 = next_rng(&rng);
            const klen: i32 = @as(i32, @intCast((8 +% ((rv >> 4) & 15))));
            ko[@intCast(i)] = pool_len;
            kl[@intCast(i)] = klen;
            {
                var j: i32 = 0;
                while (j < klen) : (j += 1) {
                    const c: u8 = @as(u8, @truncate((97 +% ((rv >> @intCast(@as(u64, @intCast((j & 31))))) +% @as(u64, @bitCast((i + @as(i64, @intCast(j)))))) % 26)));
                    pool[@intCast(pool_len)] = c;
                    pool_len += 1;
                }
            }
        }
    }
    var st: StrTable = str_table_new(131072);
    {
        var i: i64 = 0;
        while (i < num_keys) : (i += 1) {
            str_table_put(&st, pool, ko[@intCast(i)], kl[@intCast(i)], @as(u64, @bitCast(i)) *% 17 +% 3);
        }
    }
    {
        var i: i64 = 0;
        while (i < 1500000) : (i += 1) {
            const idx: i64 = @as(i64, @bitCast((next_rng(&rng) & 65535)));
            sum +%= str_table_get(&st, pool, ko[@intCast(idx)], kl[@intCast(idx)]);
        }
    }
    _ = printf("%lld\n%lld\n%lld\n%llu\n", it.len, del_count, st.len, sum);
    int_table_free(&it);
    allocator.free(st.offs);
    allocator.free(st.lens);
    allocator.free(st.hashes);
    allocator.free(st.vals);
    allocator.free(st.states);
}
