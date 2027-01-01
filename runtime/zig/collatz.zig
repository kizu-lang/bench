const std = @import("std");
pub fn main(init: std.process.Init.Minimal) !void {
    var total: i64 = 0;
    var n: i64 = 1;
    const extra: i64 = @intCast(try @import("args.zig").count(init.args));
    const limit: i64 = 6000000 + extra;
    while (n < limit) : (n += 1) {
        var x = n;
        var steps: i64 = 0;
        while (x != 1) {
            if (@rem(x, 2) == 0) {
                x = @divTrunc(x, 2);
            } else {
                x = 3 * x + 1;
            }
            steps += 1;
        }
        total += steps;
    }
    var output_buffer: [64]u8 = undefined;
    const io = std.Io.Threaded.global_single_threaded.io();
    var output = std.Io.File.stdout().writerStreaming(io, &output_buffer);
    try output.interface.print("{d}\n", .{total});
    try output.interface.flush();
}
