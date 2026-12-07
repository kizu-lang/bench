const std = @import("std");
const allocator = std.heap.c_allocator;
extern "c" fn printf([*:0]const u8, ...) c_int;
fn allocate(comptime T: type, n: usize) []T {
    const result = allocator.alloc(T, n) catch @panic("allocation failed");
    @memset(result, 0);
    return result;
}

fn sobel_and_hist(src: []const u8, dst: []u8, hist: []u64, w: i64, h: i64) void {
    {
        var i: i64 = 0;
        while (i < 256) : (i += 1) {
            hist[@intCast(i)] = 0;
        }
    }
    {
        var x: i64 = 0;
        while (x < w) : (x += 1) {
            dst[@intCast(x)] = 0;
            dst[@intCast((h - 1) * w + x)] = 0;
        }
    }
    {
        var y: i64 = 1;
        while (y < h - 1) : (y += 1) {
            const row_up: i64 = (y - 1) * w;
            const row_mid: i64 = y * w;
            const row_dn: i64 = (y + 1) * w;
            dst[@intCast(row_mid)] = 0;
            dst[@intCast(row_mid + w - 1)] = 0;
            {
                var x: i64 = 1;
                while (x < w - 1) : (x += 1) {
                    const p00: i32 = @as(i32, @intCast(src[@intCast(row_up + x - 1)]));
                    const p01: i32 = @as(i32, @intCast(src[@intCast(row_up + x)]));
                    const p02: i32 = @as(i32, @intCast(src[@intCast(row_up + x + 1)]));
                    const p10: i32 = @as(i32, @intCast(src[@intCast(row_mid + x - 1)]));
                    const p12: i32 = @as(i32, @intCast(src[@intCast(row_mid + x + 1)]));
                    const p20: i32 = @as(i32, @intCast(src[@intCast(row_dn + x - 1)]));
                    const p21: i32 = @as(i32, @intCast(src[@intCast(row_dn + x)]));
                    const p22: i32 = @as(i32, @intCast(src[@intCast(row_dn + x + 1)]));
                    const gx: i32 = -p00 + p02 - 2 * p10 + 2 * p12 - p20 + p22;
                    const gy: i32 = -p00 - 2 * p01 - p02 + p20 + 2 * p21 + p22;
                    const sq: f64 = @as(f64, @floatFromInt((gx * gx + gy * gy)));
                    var mag: i32 = @as(i32, @intFromFloat(@sqrt(sq)));
                    if (mag > 255) {
                        mag = 255;
                    }
                    dst[@intCast(row_mid + x)] = @as(u8, @truncate(@as(u64, @bitCast(@as(i64, mag)))));
                }
            }
        }
    }
    const total: i64 = w * h;
    {
        var i: i64 = 0;
        while (i < total) : (i += 1) {
            hist[@intCast(dst[@intCast(i)])] += 1;
        }
    }
}

pub fn main() void {
    const w: i64 = 1024;
    const h: i64 = 1024;
    const total: i64 = w * h;
    const iters: i64 = 40;
    const a = allocate(u8, @as(usize, @intCast(total)));
    defer allocator.free(a);
    const b = allocate(u8, @as(usize, @intCast(total)));
    defer allocator.free(b);
    var hist: [256]u64 = @splat(0);
    var rng: u64 = 0xA0761D6478BD642F;
    {
        var i: i64 = 0;
        while (i < total) : (i += 1) {
            rng ^= rng << 13;
            rng ^= rng >> 7;
            rng ^= rng << 17;
            a[@intCast(i)] = @as(u8, @truncate(@as(u64, @bitCast(@as(i64, (i * 7 + @divTrunc(i, w) * 13 + @as(i64, @bitCast((rng & 31))) & 255))))));
        }
    }
    var acc: u64 = 0;
    {
        var it: i64 = 0;
        while (it < iters) : (it += 1) {
            if ((it & 1) == 0) {
                sobel_and_hist(a, b, &hist, w, h);
                a[@intCast(@rem(it * 997, total))] ^= @as(u8, @truncate(@as(u64, @bitCast(@as(i64, (it + 1))))));
            } else {
                sobel_and_hist(b, a, &hist, w, h);
                b[@intCast(@rem(it * 997, total))] ^= @as(u8, @truncate(@as(u64, @bitCast(@as(i64, (it + 1))))));
            }
            {
                var bi: i64 = 0;
                while (bi < 256) : (bi += 1) {
                    acc = acc *% 131 +% hist[@intCast(bi)] +% @as(u64, @bitCast(bi)) ^ (hist[@intCast(bi)] << 7);
                }
            }
        }
    }
    _ = printf("%llu\n", acc);
}
