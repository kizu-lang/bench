const std = @import("std");
const allocator = std.heap.c_allocator;
extern "c" fn printf([*:0]const u8, ...) c_int;
fn allocate(comptime T: type, n: usize) []T {
    const result = allocator.alloc(T, n) catch @panic("allocation failed");
    @memset(result, 0);
    return result;
}

const Op = enum(i32) {
    nop,
    load_imm,
    mov,
    add,
    sub,
    mul,
    div,
    mod,
    xor,
    bit_and,
    shl,
    shr,
    cmp_lt,
    cmp_eq,
    jmp,
    jmp_if,
    load_arr,
    store_arr,
    call,
    ret,
    halt,
};

const Instr = struct { op: Op, a: i32, b: i32, c: i32 };

fn run_vm(code: []const Instr, regs: []i64, mem_buf: []i64, call_pc: []i64) i64 {
    var pc: i64 = 0;
    var sp: i64 = 0;
    var steps: i64 = 0;
    while (true) {
        const ins: Instr = code[
            @as(usize, @intCast(index_1: {
                const old = pc;
                pc += 1;
                break :index_1 old;
            }))
        ];
        steps += 1;
        switch (ins.op) {
            Op.nop => {},
            Op.load_imm => {
                regs[@intCast(ins.a)] = @as(i64, @intCast(ins.b));
            },
            Op.mov => {
                regs[@intCast(ins.a)] = regs[@intCast(ins.b)];
            },
            Op.add => {
                regs[@intCast(ins.a)] = regs[@intCast(ins.b)] +% regs[@intCast(ins.c)];
            },
            Op.sub => {
                regs[@intCast(ins.a)] = regs[@intCast(ins.b)] -% regs[@intCast(ins.c)];
            },
            Op.mul => {
                regs[@intCast(ins.a)] = regs[@intCast(ins.b)] *% regs[@intCast(ins.c)];
            },
            Op.div => {
                const d: i64 = regs[@intCast(ins.c)];
                if (d != 0) {
                    regs[@intCast(ins.a)] = @divTrunc(regs[@intCast(ins.b)], d);
                }
            },
            Op.mod => {
                const d: i64 = regs[@intCast(ins.c)];
                if (d != 0) {
                    regs[@intCast(ins.a)] = @rem(regs[@intCast(ins.b)], d);
                }
            },
            Op.xor => {
                regs[@intCast(ins.a)] = regs[@intCast(ins.b)] ^ regs[@intCast(ins.c)];
            },
            Op.bit_and => {
                regs[@intCast(ins.a)] = regs[@intCast(ins.b)] & regs[@intCast(ins.c)];
            },
            Op.shl => {
                regs[@intCast(ins.a)] = regs[@intCast(ins.b)] << @intCast(regs[@intCast(ins.c)] & 31);
            },
            Op.shr => {
                regs[@intCast(ins.a)] = regs[@intCast(ins.b)] >> @intCast((regs[@intCast(ins.c)] & 31));
            },
            Op.cmp_lt => {
                regs[@intCast(ins.a)] = if (regs[@intCast(ins.b)] < regs[@intCast(ins.c)]) 1 else 0;
            },
            Op.cmp_eq => {
                regs[@intCast(ins.a)] = if (regs[@intCast(ins.b)] == regs[@intCast(ins.c)]) 1 else 0;
            },
            Op.jmp => {
                pc = @as(i64, @intCast(ins.a));
            },
            Op.jmp_if => {
                if (regs[@intCast(ins.a)] != 0) {
                    pc = @as(i64, @intCast(ins.b));
                }
            },
            Op.load_arr => {
                const idx: i64 = regs[@intCast(ins.b)] & 4095;
                regs[@intCast(ins.a)] = mem_buf[@intCast(idx)];
            },
            Op.store_arr => {
                const idx: i64 = regs[@intCast(ins.a)] & 4095;
                mem_buf[@intCast(idx)] = regs[@intCast(ins.b)];
            },
            Op.call => {
                call_pc[@intCast(sp)] = pc;
                sp += 1;
                pc = @as(i64, @intCast(ins.a));
            },
            Op.ret => {
                sp -= 1;
                pc = call_pc[@intCast(sp)];
            },
            Op.halt => {
                return regs[0] ^ steps;
            },
        }
    }
}

pub fn main() void {
    const limit: i32 = 4000000;
    const code: [35]Instr = [_]Instr{
        .{ .op = Op.load_imm, .a = 0, .b = 0, .c = 0 },
        .{ .op = Op.load_imm, .a = 1, .b = 0, .c = 0 },
        .{ .op = Op.load_imm, .a = 2, .b = limit, .c = 0 },
        .{ .op = Op.load_imm, .a = 3, .b = 1, .c = 0 },
        .{ .op = Op.load_imm, .a = 4, .b = 7, .c = 0 },
        .{ .op = Op.load_imm, .a = 5, .b = 13, .c = 0 },
        .{ .op = Op.load_imm, .a = 6, .b = 3, .c = 0 },
        .{ .op = Op.load_imm, .a = 7, .b = 4095, .c = 0 },
        .{ .op = Op.load_imm, .a = 8, .b = 1103515245, .c = 0 },
        .{ .op = Op.load_imm, .a = 9, .b = 12345, .c = 0 },
        .{ .op = Op.call, .a = 20, .b = 0, .c = 0 },
        .{ .op = Op.load_arr, .a = 11, .b = 10, .c = 0 },
        .{ .op = Op.add, .a = 0, .b = 0, .c = 11 },
        .{ .op = Op.xor, .a = 0, .b = 0, .c = 10 },
        .{ .op = Op.add, .a = 1, .b = 1, .c = 3 },
        .{ .op = Op.cmp_lt, .a = 12, .b = 1, .c = 2 },
        .{ .op = Op.jmp_if, .a = 12, .b = 10, .c = 0 },
        .{ .op = Op.nop, .a = 0, .b = 0, .c = 0 },
        .{ .op = Op.mov, .a = 0, .b = 0, .c = 0 },
        .{ .op = Op.halt, .a = 0, .b = 0, .c = 0 },
        .{ .op = Op.mul, .a = 10, .b = 1, .c = 8 },
        .{ .op = Op.add, .a = 10, .b = 10, .c = 9 },
        .{ .op = Op.shr, .a = 13, .b = 10, .c = 4 },
        .{ .op = Op.xor, .a = 10, .b = 10, .c = 13 },
        .{ .op = Op.shl, .a = 14, .b = 10, .c = 6 },
        .{ .op = Op.add, .a = 10, .b = 10, .c = 14 },
        .{ .op = Op.bit_and, .a = 15, .b = 10, .c = 7 },
        .{ .op = Op.mod, .a = 13, .b = 1, .c = 5 },
        .{ .op = Op.cmp_eq, .a = 14, .b = 13, .c = 3 },
        .{ .op = Op.jmp_if, .a = 14, .b = 32, .c = 0 },
        .{ .op = Op.sub, .a = 10, .b = 10, .c = 15 },
        .{ .op = Op.jmp, .a = 33, .b = 0, .c = 0 },
        .{ .op = Op.div, .a = 10, .b = 10, .c = 5 },
        .{ .op = Op.store_arr, .a = 15, .b = 10, .c = 0 },
        .{ .op = Op.ret, .a = 0, .b = 0, .c = 0 },
    };
    var regs: [16]i64 = @splat(0);
    const mem_buf = allocate(i64, 4096);
    defer allocator.free(mem_buf);
    {
        var i: i64 = 0;
        while (i < 4096) : (i += 1) {
            mem_buf[@intCast(i)] = i * 31 + 7;
        }
    }
    var call_pc: [64]i64 = @splat(0);
    const res: i64 = run_vm(&code, &regs, mem_buf, &call_pc);
    _ = printf("%lld\n", res);
}
