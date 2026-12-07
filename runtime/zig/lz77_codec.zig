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

fn fill_input(buf: []u8, n: i64, seed: u64) void {
    const dict = "GET /api/v2/records?status=active&limit=100 HTTP/1.1; Host: service.internal; Content-Type: application/json; {id:123456,user:alice_smith,role:admin,score:98765,tags:[systems,compiler,perf,memory],ok:true}; ";
    const dlen: i64 = @as(i64, dict.len);
    var rng: u64 = seed;
    var i: i64 = 0;
    while (i < n) {
        const r: u64 = next_rng(&rng);
        const choice: u64 = r & 7;
        if (choice < 5) {
            const off: i64 = @as(i64, @bitCast(((r >> 3) % @as(u64, @bitCast(dlen)))));
            const run: i64 = @as(i64, @bitCast((((r >> 16) & 31) +% 8)));
            {
                var j: i64 = 0;
                while (j < run and i < n) : (j += 1) {
                    buf[@intCast(i)] = dict[@intCast(@rem((off + j), dlen))];
                    i += 1;
                }
            }
        } else if (choice < 7 and i >= 256) {
            const dist: i64 = @as(i64, @bitCast((((r >> 3) & 4095) +% 1)));
            const actual_dist: i64 = if (dist > i) i else dist;
            const run: i64 = @as(i64, @bitCast((((r >> 20) & 63) +% 6)));
            {
                var j: i64 = 0;
                while (j < run and i < n) : (j += 1) {
                    buf[@intCast(i)] = buf[@intCast(i - actual_dist)];
                    i += 1;
                }
            }
        } else {
            buf[@intCast(i)] = @as(u8, @truncate((32 +% (r >> 8) % 95)));
            i += 1;
        }
    }
}

fn hash3(b0: u8, b1: u8, b2: u8) i64 {
    const v: u32 = ((@as(u32, @intCast(b0)) << 16) | (@as(u32, @intCast(b1)) << 8)) | @as(u32, @intCast(b2));
    return @as(i64, @intCast(((v *% 2654435761 >> 20) & 4095)));
}

fn lz77_compress(src: []const u8, n: i64, dst: []u8, head: []i32, prev: []i32) i64 {
    {
        var i: i64 = 0;
        while (i < 4096) : (i += 1) {
            head[@intCast(i)] = -1;
        }
    }
    {
        var i: i64 = 0;
        while (i < 32768) : (i += 1) {
            prev[@intCast(i)] = -1;
        }
    }
    var pos: i64 = 0;
    var out_pos: i64 = 0;
    while (pos < n) {
        const flag_pos: i64 = out_pos;
        out_pos += 1;
        var flags: u8 = 0;
        {
            var bit: i64 = 0;
            while (bit < 8 and pos < n) : (bit += 1) {
                var best_len: i64 = 0;
                var best_dist: i64 = 0;
                if (pos + 3 <= n) {
                    const h: i64 = hash3(src[@intCast(pos)], src[@intCast(pos + 1)], src[@intCast(pos + 2)]);
                    var cand: i64 = @as(i64, @intCast(head[@intCast(h)]));
                    prev[@intCast(pos & 32767)] = head[@intCast(h)];
                    head[@intCast(h)] = @as(i32, @truncate(pos));
                    var chain: i64 = 0;
                    var max_len: i64 = n - pos;
                    if (max_len > 258) {
                        max_len = 258;
                    }
                    while (cand >= 0 and chain < 16) {
                        const dist: i64 = pos - cand;
                        if (dist <= 0 or dist > 32768) {
                            break;
                        }
                        if (src[@intCast(cand + best_len)] == src[@intCast(pos + best_len)]) {
                            var mlen: i64 = 0;
                            while (mlen < max_len and src[@intCast(cand + mlen)] == src[@intCast(pos + mlen)]) {
                                mlen += 1;
                            }
                            if (mlen >= 3 and mlen > best_len) {
                                best_len = mlen;
                                best_dist = dist;
                                if (best_len == max_len) {
                                    break;
                                }
                            }
                        }
                        const next_cand: i64 = @as(i64, @intCast(prev[@intCast(cand & 32767)]));
                        if (next_cand >= cand) {
                            break;
                        }
                        cand = next_cand;
                        chain += 1;
                    }
                }
                if (best_len >= 3) {
                    flags |= @as(u8, @truncate((@as(u32, 1) << @intCast(bit))));
                    dst[@intCast(out_pos)] = @as(u8, @truncate(@as(u64, @bitCast(@as(i64, (best_len - 3))))));
                    const d: i64 = best_dist - 1;
                    dst[@intCast(out_pos + 1)] = @as(u8, @truncate(@as(u64, @bitCast(@as(i64, (d & 255))))));
                    dst[@intCast(out_pos + 2)] = @as(u8, @truncate(@as(u64, @bitCast(@as(i64, ((d >> 8) & 255))))));
                    out_pos += 3;
                    {
                        var step: i64 = 1;
                        while (step < best_len) : (step += 1) {
                            const p: i64 = pos + step;
                            if (p + 3 <= n) {
                                const h2: i64 = hash3(src[@intCast(p)], src[@intCast(p + 1)], src[@intCast(p + 2)]);
                                prev[@intCast(p & 32767)] = head[@intCast(h2)];
                                head[@intCast(h2)] = @as(i32, @truncate(p));
                            }
                        }
                    }
                    pos += best_len;
                } else {
                    dst[@intCast(out_pos)] = src[@intCast(pos)];
                    out_pos += 1;
                    pos += 1;
                }
            }
        }
        dst[@intCast(flag_pos)] = flags;
    }
    return out_pos;
}

fn lz77_decompress(src: []const u8, src_len: i64, dst: []u8, expected_len: i64) i64 {
    var in_pos: i64 = 0;
    var out_pos: i64 = 0;
    while (in_pos < src_len and out_pos < expected_len) {
        const flags = src[@intCast(in_pos)];
        in_pos += 1;
        {
            var bit: i64 = 0;
            while (bit < 8 and in_pos < src_len and out_pos < expected_len) : (bit += 1) {
                if ((@as(u32, @intCast((flags >> @intCast(bit)))) & 1) != 0) {
                    const mlen: i64 = @as(i64, @intCast(src[@intCast(in_pos)])) + 3;
                    const dist: i64 = (@as(i64, @intCast(src[@intCast(in_pos + 1)])) | (@as(i64, @intCast(src[@intCast(in_pos + 2)])) << 8)) + 1;
                    in_pos += 3;
                    const copy_src: i64 = out_pos - dist;
                    {
                        var j: i64 = 0;
                        while (j < mlen) : (j += 1) {
                            dst[@intCast(out_pos)] = dst[@intCast(copy_src + j)];
                            out_pos += 1;
                        }
                    }
                } else {
                    dst[@intCast(out_pos)] = src[@intCast(in_pos)];
                    out_pos += 1;
                    in_pos += 1;
                }
            }
        }
    }
    return out_pos;
}

fn fnv1a(buf: []const u8, n: i64) u64 {
    var h: u64 = 14695981039346656037;
    {
        var i: i64 = 0;
        while (i < n) : (i += 1) {
            h ^= @as(u64, @intCast(buf[@intCast(i)]));
            h *%= 1099511628211;
        }
    }
    return h;
}

pub fn main() void {
    const n: i64 = 2 * 1024 * 1024;
    const rounds: i64 = 8;
    const src = allocate(u8, @as(usize, @intCast(n)));
    defer allocator.free(src);
    const comp = allocate(u8, @as(usize, @intCast(n + @divTrunc(n, 4) + 64)));
    defer allocator.free(comp);
    const dec = allocate(u8, @as(usize, @intCast(n)));
    defer allocator.free(dec);
    const head = allocate(i32, 4096);
    defer allocator.free(head);
    const prev = allocate(i32, 32768);
    defer allocator.free(prev);
    var total_comp: i64 = 0;
    var checksum: u64 = 0;
    var mismatch: i64 = 0;
    {
        var round: i64 = 0;
        while (round < rounds) : (round += 1) {
            fill_input(src, n, 0x9E3779B97F4A7C15 ^ @as(u64, @bitCast((round + 1))) *% 0xBF58476D1CE4E5B9);
            const clen: i64 = lz77_compress(src, n, comp, head, prev);
            const dlen: i64 = lz77_decompress(comp, clen, dec, n);
            if (dlen != n) {
                mismatch += 1;
            }
            {
                var i: i64 = 0;
                while (i < n) : (i += 1) {
                    if (src[@intCast(i)] != dec[@intCast(i)]) {
                        mismatch += 1;
                        break;
                    }
                }
            }
            total_comp += clen;
            checksum ^= fnv1a(comp, clen) ^ fnv1a(dec, dlen);
        }
    }
    _ = printf("%lld\n%lld\n%llu\n", total_comp, mismatch, checksum);
}
