const std = @import("std");
fn fib(n: i64) i64 {
    if (n < 2) return n;
    return fib(n - 1) + fib(n - 2);
}
pub fn main(init: std.process.Init.Minimal) !void {
    var output_buffer: [64]u8 = undefined;
    const io = std.Io.Threaded.global_single_threaded.io();
    var output = std.Io.File.stdout().writerStreaming(io, &output_buffer);
    const extra: i64 = @intCast(try @import("args.zig").count(init.args));
    try output.interface.print("{d}\n", .{fib(42 + extra)});
    try output.interface.flush();
}
