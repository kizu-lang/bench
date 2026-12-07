const std = @import("std");
const allocator = std.heap.c_allocator;
extern "c" fn printf([*:0]const u8, ...) c_int;
fn allocate(comptime T: type, n: usize) []T {
    const result = allocator.alloc(T, n) catch @panic("allocation failed");
    @memset(result, 0);
    return result;
}

fn rol64(x: u64, n: u64) u64 {
    return (x << @intCast(n)) | (x >> @intCast(64 -% n));
}

fn keccak_f1600(st: []u64, rc: []const u64) void {
    var a00: u64 = st[0];
    var a01: u64 = st[1];
    var a02: u64 = st[2];
    var a03: u64 = st[3];
    var a04: u64 = st[4];
    var a05: u64 = st[5];
    var a06: u64 = st[6];
    var a07: u64 = st[7];
    var a08: u64 = st[8];
    var a09: u64 = st[9];
    var a10: u64 = st[10];
    var a11: u64 = st[11];
    var a12: u64 = st[12];
    var a13: u64 = st[13];
    var a14: u64 = st[14];
    var a15: u64 = st[15];
    var a16: u64 = st[16];
    var a17: u64 = st[17];
    var a18: u64 = st[18];
    var a19: u64 = st[19];
    var a20: u64 = st[20];
    var a21: u64 = st[21];
    var a22: u64 = st[22];
    var a23: u64 = st[23];
    var a24: u64 = st[24];
    {
        var round: i64 = 0;
        while (round < 24) : (round += 1) {
            const c0: u64 = (((a00 ^ a05) ^ a10) ^ a15) ^ a20;
            const c1: u64 = (((a01 ^ a06) ^ a11) ^ a16) ^ a21;
            const c2: u64 = (((a02 ^ a07) ^ a12) ^ a17) ^ a22;
            const c3: u64 = (((a03 ^ a08) ^ a13) ^ a18) ^ a23;
            const c4: u64 = (((a04 ^ a09) ^ a14) ^ a19) ^ a24;
            const d0: u64 = c4 ^ rol64(c1, 1);
            const d1: u64 = c0 ^ rol64(c2, 1);
            const d2: u64 = c1 ^ rol64(c3, 1);
            const d3: u64 = c2 ^ rol64(c4, 1);
            const d4: u64 = c3 ^ rol64(c0, 1);
            const b00: u64 = a00 ^ d0;
            const b10: u64 = rol64(a01 ^ d1, 1);
            const b20: u64 = rol64(a02 ^ d2, 62);
            const b05: u64 = rol64(a03 ^ d3, 28);
            const b15: u64 = rol64(a04 ^ d4, 27);
            const b16: u64 = rol64(a05 ^ d0, 36);
            const b01: u64 = rol64(a06 ^ d1, 44);
            const b11: u64 = rol64(a07 ^ d2, 6);
            const b21: u64 = rol64(a08 ^ d3, 55);
            const b06: u64 = rol64(a09 ^ d4, 20);
            const b07: u64 = rol64(a10 ^ d0, 3);
            const b17: u64 = rol64(a11 ^ d1, 10);
            const b02: u64 = rol64(a12 ^ d2, 43);
            const b12: u64 = rol64(a13 ^ d3, 25);
            const b22: u64 = rol64(a14 ^ d4, 39);
            const b23: u64 = rol64(a15 ^ d0, 41);
            const b08: u64 = rol64(a16 ^ d1, 45);
            const b18: u64 = rol64(a17 ^ d2, 15);
            const b03: u64 = rol64(a18 ^ d3, 21);
            const b13: u64 = rol64(a19 ^ d4, 8);
            const b14: u64 = rol64(a20 ^ d0, 18);
            const b24: u64 = rol64(a21 ^ d1, 2);
            const b09: u64 = rol64(a22 ^ d2, 61);
            const b19: u64 = rol64(a23 ^ d3, 56);
            const b04: u64 = rol64(a24 ^ d4, 14);
            a00 = (b00 ^ (~b01 & b02)) ^ rc[@intCast(round)];
            a01 = b01 ^ (~b02 & b03);
            a02 = b02 ^ (~b03 & b04);
            a03 = b03 ^ (~b04 & b00);
            a04 = b04 ^ (~b00 & b01);
            a05 = b05 ^ (~b06 & b07);
            a06 = b06 ^ (~b07 & b08);
            a07 = b07 ^ (~b08 & b09);
            a08 = b08 ^ (~b09 & b05);
            a09 = b09 ^ (~b05 & b06);
            a10 = b10 ^ (~b11 & b12);
            a11 = b11 ^ (~b12 & b13);
            a12 = b12 ^ (~b13 & b14);
            a13 = b13 ^ (~b14 & b10);
            a14 = b14 ^ (~b10 & b11);
            a15 = b15 ^ (~b16 & b17);
            a16 = b16 ^ (~b17 & b18);
            a17 = b17 ^ (~b18 & b19);
            a18 = b18 ^ (~b19 & b15);
            a19 = b19 ^ (~b15 & b16);
            a20 = b20 ^ (~b21 & b22);
            a21 = b21 ^ (~b22 & b23);
            a22 = b22 ^ (~b23 & b24);
            a23 = b23 ^ (~b24 & b20);
            a24 = b24 ^ (~b20 & b21);
        }
    }
    st[0] = a00;
    st[1] = a01;
    st[2] = a02;
    st[3] = a03;
    st[4] = a04;
    st[5] = a05;
    st[6] = a06;
    st[7] = a07;
    st[8] = a08;
    st[9] = a09;
    st[10] = a10;
    st[11] = a11;
    st[12] = a12;
    st[13] = a13;
    st[14] = a14;
    st[15] = a15;
    st[16] = a16;
    st[17] = a17;
    st[18] = a18;
    st[19] = a19;
    st[20] = a20;
    st[21] = a21;
    st[22] = a22;
    st[23] = a23;
    st[24] = a24;
}

fn load_u64_le(buf: []const u8, off: i64) u64 {
    return ((((((@as(u64, @intCast(buf[@intCast(off)])) | (@as(u64, @intCast(buf[@intCast(off + 1)])) << 8)) | (@as(u64, @intCast(buf[@intCast(off + 2)])) << 16)) | (@as(u64, @intCast(buf[@intCast(off + 3)])) << 24)) | (@as(u64, @intCast(buf[@intCast(off + 4)])) << 32)) | (@as(u64, @intCast(buf[@intCast(off + 5)])) << 40)) | (@as(u64, @intCast(buf[@intCast(off + 6)])) << 48)) | (@as(u64, @intCast(buf[@intCast(off + 7)])) << 56);
}

fn sha3_256_hash(buf: []const u8, n: i64, rounds: i64, rc: []const u64, st: []u64) void {
    {
        var i: i64 = 0;
        while (i < 25) : (i += 1) {
            st[@intCast(i)] = 0;
        }
    }
    {
        var r: i64 = 0;
        while (r < rounds) : (r += 1) {
            {
                var off: i64 = 0;
                while (off + 136 <= n) : (off += 136) {
                    {
                        var w: i64 = 0;
                        while (w < 17) : (w += 1) {
                            st[@intCast(w)] ^= load_u64_le(buf, off + w * 8);
                        }
                    }
                    keccak_f1600(st, rc);
                }
            }
        }
    }
    st[0] ^= 0x06;
    st[16] ^= 0x8000000000000000;
    keccak_f1600(st, rc);
}

pub fn main() void {
    const rc: [24]u64 = [_]u64{
        0x0000000000000001,
        0x0000000000008082,
        0x800000000000808A,
        0x8000000080008000,
        0x000000000000808B,
        0x0000000080000001,
        0x8000000080008081,
        0x8000000000008009,
        0x000000000000008A,
        0x0000000000000088,
        0x0000000080008009,
        0x000000008000000A,
        0x000000008000808B,
        0x800000000000008B,
        0x8000000000008089,
        0x8000000000008003,
        0x8000000000008002,
        0x8000000000000080,
        0x000000000000800A,
        0x800000008000000A,
        0x8000000080008081,
        0x8000000000008080,
        0x0000000080000001,
        0x8000000080008008,
    };
    const buf_len: i64 = 136 * 2048;
    const rounds: i64 = 200;
    const buf = allocate(u8, @as(usize, @intCast(buf_len)));
    defer allocator.free(buf);
    var st: [25]u64 = undefined;
    var x: u64 = 0x243F6A8885A308D3;
    {
        var i: i64 = 0;
        while (i < buf_len) : (i += 1) {
            x ^= x << 13;
            x ^= x >> 7;
            x ^= x << 17;
            buf[@intCast(i)] = @as(u8, @truncate((x & 255)));
        }
    }
    sha3_256_hash(buf, buf_len, rounds, &rc, &st);
    _ = printf("%llu\n%llu\n%llu\n%llu\n", st[0], st[1], st[2], st[3]);
}
