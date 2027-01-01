const std = @import("std");

pub fn count(args: std.process.Args) !usize {
    var it = try args.iterateAllocator(std.heap.page_allocator);
    defer it.deinit();
    _ = it.skip();
    var n: usize = 0;
    while (it.skip()) n += 1;
    return n;
}
