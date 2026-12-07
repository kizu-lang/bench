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

fn heap_push(hd: []u64, hn: []i32, size: *i64, d: u64, node: i32) void {
    var i: i64 = size.*;
    size.* += 1;
    while (i > 0) {
        const p: i64 = i - 1 >> 1;
        if (hd[@intCast(p)] <= d) {
            break;
        }
        hd[@intCast(i)] = hd[@intCast(p)];
        hn[@intCast(i)] = hn[@intCast(p)];
        i = p;
    }
    hd[@intCast(i)] = d;
    hn[@intCast(i)] = node;
}

fn heap_pop(hd: []u64, hn: []i32, size: *i64, out_d: *u64, out_n: *i32) void {
    out_d.* = hd[0];
    out_n.* = hn[0];
    size.* -= 1;
    const sz = size.*;
    const last_d: u64 = hd[@intCast(sz)];
    const last_n: i32 = hn[@intCast(sz)];
    var i: i64 = 0;
    while (true) {
        const l: i64 = (i << 1) + 1;
        if (l >= sz) {
            break;
        }
        var best: i64 = l;
        const r: i64 = l + 1;
        if (r < sz and hd[@intCast(r)] < hd[@intCast(l)]) {
            best = r;
        }
        if (last_d <= hd[@intCast(best)]) {
            break;
        }
        hd[@intCast(i)] = hd[@intCast(best)];
        hn[@intCast(i)] = hn[@intCast(best)];
        i = best;
    }
    hd[@intCast(i)] = last_d;
    hn[@intCast(i)] = last_n;
}

fn run_dijkstra(n: i64, row_ptr: []const i32, col_idx: []const i32, weight: []const u32, dist: []u64, hd: []u64, hn: []i32, src: i64) u64 {
    const inf: u64 = 0x3FFFFFFFFFFFFFFF;
    {
        var i: i64 = 0;
        while (i < n) : (i += 1) {
            dist[@intCast(i)] = inf;
        }
    }
    dist[@intCast(src)] = 0;
    var hsize: i64 = 0;
    heap_push(hd, hn, &hsize, 0, @as(i32, @truncate(src)));
    while (hsize > 0) {
        var du: u64 = 0;
        var node_id: i32 = 0;
        heap_pop(hd, hn, &hsize, &du, &node_id);
        const u: i64 = @as(i64, @intCast(node_id));
        if (du != dist[@intCast(u)]) {
            continue;
        }
        const e0: i64 = @as(i64, @intCast(row_ptr[@intCast(u)]));
        const e1: i64 = @as(i64, @intCast(row_ptr[@intCast(u + 1)]));
        {
            var e: i64 = e0;
            while (e < e1) : (e += 1) {
                const v: i64 = @as(i64, @intCast(col_idx[@intCast(e)]));
                const nd: u64 = du +% @as(u64, @intCast(weight[@intCast(e)]));
                if (nd < dist[@intCast(v)]) {
                    dist[@intCast(v)] = nd;
                    heap_push(hd, hn, &hsize, nd, @as(i32, @truncate(v)));
                }
            }
        }
    }
    var sum: u64 = 0;
    var xh: u64 = 0;
    {
        var i: i64 = 0;
        while (i < n) : (i += 1) {
            const d: u64 = dist[@intCast(i)];
            if (d < inf) {
                sum +%= d;
                xh ^= d *% @as(u64, @bitCast((i + 1)));
            }
        }
    }
    return sum ^ xh;
}

pub fn main() void {
    const n: i64 = 120000;
    const deg: i64 = 8;
    const m: i64 = n * deg;
    const row_ptr = allocate(i32, @as(usize, @intCast(n + 1)));
    defer allocator.free(row_ptr);
    const col_idx = allocate(i32, @as(usize, @intCast(m)));
    defer allocator.free(col_idx);
    const weight = allocate(u32, @as(usize, @intCast(m)));
    defer allocator.free(weight);
    const dist = allocate(u64, @as(usize, @intCast(n)));
    defer allocator.free(dist);
    const hd = allocate(u64, @as(usize, @intCast(m + 16)));
    defer allocator.free(hd);
    const hn = allocate(i32, @as(usize, @intCast(m + 16)));
    defer allocator.free(hn);
    var rng: u64 = 0xD1B54A32D192ED03;
    {
        var u: i64 = 0;
        while (u < n) : (u += 1) {
            row_ptr[@intCast(u)] = @as(i32, @truncate((u * deg)));
            {
                var k: i64 = 0;
                while (k < deg) : (k += 1) {
                    const rv: u64 = next_rng(&rng);
                    var target: i64 = undefined;
                    if (k == 0) {
                        target = @rem((u + 1), n);
                    } else if (k == 1) {
                        target = @rem((u + 97), n);
                    } else {
                        target = @as(i64, @bitCast((rv % @as(u64, @bitCast(n)))));
                    }
                    const w: u32 = @as(u32, @truncate((((rv >> 24) & 1023) +% 1)));
                    col_idx[@intCast(u * deg + k)] = @as(i32, @truncate(target));
                    weight[@intCast(u * deg + k)] = w;
                }
            }
        }
    }
    row_ptr[@intCast(n)] = @as(i32, @truncate(m));
    var acc: u64 = 0;
    const sources: [5]i64 = [_]i64{
        0,
        17321,
        51203,
        88811,
        115007,
    };
    {
        var s: i64 = 0;
        while (s < 5) : (s += 1) {
            acc ^= run_dijkstra(n, row_ptr, col_idx, weight, dist, hd, hn, sources[@intCast(s)]);
        }
    }
    _ = printf("%llu\n", acc);
}
