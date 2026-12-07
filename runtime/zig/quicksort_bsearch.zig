const std = @import("std");
const allocator = std.heap.c_allocator;
extern "c" fn printf([*:0]const u8, ...) c_int;
fn allocate(comptime T: type, n: usize) []T {
    const result = allocator.alloc(T, n) catch @panic("allocation failed");
    @memset(result, 0);
    return result;
}

fn next_rng(state: *u64) u64 {
    var x: u64 = state.*;
    x ^= x << 13;
    x ^= x >> 7;
    x ^= x << 17;
    state.* = x;
    return x;
}

fn insertion_sort(a: []i64, lo: i64, hi: i64) void {
    {
        var i: i64 = lo + 1;
        while (i <= hi) : (i += 1) {
            const key: i64 = a[@intCast(i)];
            var j: i64 = i - 1;
            while (j >= lo and a[@intCast(j)] > key) {
                a[@intCast(j + 1)] = a[@intCast(j)];
                j -= 1;
            }
            a[@intCast(j + 1)] = key;
        }
    }
}

fn sift_down(a: []i64, base: i64, start: i64, count: i64) void {
    var root: i64 = start;
    while (true) {
        const left: i64 = (root << 1) + 1;
        if (left >= count) {
            break;
        }
        var swap_idx: i64 = root;
        if (a[@intCast(base + swap_idx)] < a[@intCast(base + left)]) {
            swap_idx = left;
        }
        const right: i64 = left + 1;
        if (right < count and a[@intCast(base + swap_idx)] < a[@intCast(base + right)]) {
            swap_idx = right;
        }
        if (swap_idx == root) {
            return;
        }
        const tmp: i64 = a[@intCast(base + root)];
        a[@intCast(base + root)] = a[@intCast(base + swap_idx)];
        a[@intCast(base + swap_idx)] = tmp;
        root = swap_idx;
    }
}

fn heap_sort(a: []i64, lo: i64, hi: i64) void {
    const count: i64 = hi - lo + 1;
    {
        var start: i64 = count - 2 >> 1;
        while (start >= 0) : (start -= 1) {
            sift_down(a, lo, start, count);
        }
    }
    {
        var end: i64 = count - 1;
        while (end > 0) : (end -= 1) {
            const tmp: i64 = a[@intCast(lo + end)];
            a[@intCast(lo + end)] = a[@intCast(lo)];
            a[@intCast(lo)] = tmp;
            sift_down(a, lo, 0, end);
        }
    }
}

fn median3(a: []i64, lo: i64, mid: i64, hi: i64) i64 {
    if (a[@intCast(mid)] < a[@intCast(lo)]) {
        const t: i64 = a[@intCast(lo)];
        a[@intCast(lo)] = a[@intCast(mid)];
        a[@intCast(mid)] = t;
    }
    if (a[@intCast(hi)] < a[@intCast(lo)]) {
        const t: i64 = a[@intCast(lo)];
        a[@intCast(lo)] = a[@intCast(hi)];
        a[@intCast(hi)] = t;
    }
    if (a[@intCast(hi)] < a[@intCast(mid)]) {
        const t: i64 = a[@intCast(mid)];
        a[@intCast(mid)] = a[@intCast(hi)];
        a[@intCast(hi)] = t;
    }
    return a[@intCast(mid)];
}

fn introsort(a: []i64, lo: i64, hi: i64, depth: i64) void {
    var l: i64 = lo;
    var r: i64 = hi;
    var d: i64 = depth;
    while (r - l > 16) {
        if (d == 0) {
            heap_sort(a, l, r);
            return;
        }
        d -= 1;
        const mid: i64 = l + (r - l >> 1);
        const pivot: i64 = median3(a, l, mid, r);
        var i: i64 = l;
        var j: i64 = r;
        while (true) {
            while (a[@intCast(i)] < pivot) {
                i += 1;
            }
            while (a[@intCast(j)] > pivot) {
                j -= 1;
            }
            if (i >= j) {
                break;
            }
            const t: i64 = a[@intCast(i)];
            a[@intCast(i)] = a[@intCast(j)];
            a[@intCast(j)] = t;
            i += 1;
            j -= 1;
        }
        if (j - l < r - j) {
            introsort(a, l, j, d);
            l = j + 1;
        } else {
            introsort(a, j + 1, r, d);
            r = j;
        }
    }
    if (l < r) {
        insertion_sort(a, l, r);
    }
}

fn lower_bound(a: []const i64, n: i64, target: i64) i64 {
    var lo: i64 = 0;
    var hi: i64 = n;
    while (lo < hi) {
        const mid: i64 = lo + (hi - lo >> 1);
        if (a[@intCast(mid)] < target) {
            lo = mid + 1;
        } else {
            hi = mid;
        }
    }
    return lo;
}

pub fn main() void {
    const n: i64 = 1000000;
    const queries: i64 = 2000000;
    const data = allocate(i64, @as(usize, @intCast(n)));
    defer allocator.free(data);
    var rng: u64 = 0x6C62272E07BB0142;
    {
        var i: i64 = 0;
        while (i < n) : (i += 1) {
            const rv: u64 = next_rng(&rng);
            const v: i64 = if ((i & 15) == 0) @as(i64, @bitCast((rv & 65535))) else @as(i64, @bitCast((rv >> 1))) - @as(i64, 0x2000000000000000);
            data[@intCast(i)] = v;
        }
    }
    introsort(data, 0, n - 1, 40);
    var sorted_ok: i64 = 1;
    {
        var i: i64 = 1;
        while (i < n) : (i += 1) {
            if (data[@intCast(i - 1)] > data[@intCast(i)]) {
                sorted_ok = 0;
                break;
            }
        }
    }
    var sum_idx: u64 = 0;
    {
        var i: i64 = 0;
        while (i < queries) : (i += 1) {
            const rv: u64 = next_rng(&rng);
            const q: i64 = @as(i64, @bitCast((rv >> 1))) - @as(i64, 0x2000000000000000);
            sum_idx +%= @as(u64, @bitCast(lower_bound(data, n, q)));
        }
    }
    _ = printf("%lld\n%lld\n%lld\n%lld\n%llu\n", sorted_ok, data[0], data[@intCast(@divTrunc(n, 2))], data[@intCast(n - 1)], sum_idx);
}
