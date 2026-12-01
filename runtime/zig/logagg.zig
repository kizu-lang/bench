const std = @import("std");

const Span = struct {
    start: i64 = 0,
    size: i64 = 0,
};

const Slot = struct {
    name: Span = .{},
    hash: u64 = 0,
    minimum: i64 = 0,
    maximum: i64 = 0,
    total: i64 = 0,
    count: i64 = 0,
};

const Reading = struct {
    end: i64 = 0,
    value: i64 = 0,
};

fn next_random(state: u64) u64 {
    return ((state * 1664525) + 1013904223) & 4294967295;
}

fn fnv_offset() u64 {
    return (@as(u64, @intCast(0xcbf29ce4)) << 32) | @as(u64, @intCast(0x84222325));
}

fn hash_byte(hash: u64, byte: u8) u64 {
    return (hash ^ @as(u64, @intCast(byte))) *% 1099511628211;
}

fn make_station_names(names: []u8, stations: []Span) void {
    const prefixes: []const u8 = "NorthSouthEast_West_Lake_Mount";
    const suffixes: []const u8 = "brookfieldhavenstonewoods";
    var station: i64 = 0;
    var offset: i64 = 0;
    while (station < 300) {
        const prefix: i64 = @rem(station, 6) * 5;
        const suffix: i64 = @rem(@divTrunc(station, 6), 5) * 5;
        const start: i64 = offset;
        var i: i64 = 0;
        while (i < 5) {
            const byte: u8 = prefixes[@intCast((prefix + i))];
            if (byte != '_') {
                names[@intCast(offset)] = byte;
                offset = offset + 1;
            }
            i = i + 1;
        }
        names[@intCast(offset)] = ' ';
        offset = offset + 1;
        i = 0;
        while (i < 5) {
            names[@intCast(offset)] = suffixes[@intCast((suffix + i))];
            offset = offset + 1;
            i = i + 1;
        }
        names[@intCast(offset)] = @as(u8, @intCast((65 + @divTrunc(station, 30))));
        offset = offset + 1;
        stations[@intCast(station)] = .{ .start = start, .size = (offset - start) };
        station = station + 1;
    }
}

fn generate(data: []u8, names: []const u8, stations: []const Span, lines: i64) i64 {
    var state: u64 = 1812433253;
    var offset: i64 = 0;
    var line: i64 = 0;
    while (line < lines) {
        state = next_random(state);
        const station: Span = stations[@intCast(@as(i64, @intCast(@rem((state >> 8), 300))))];
        var i: i64 = 0;
        while (i < station.size) {
            data[@intCast(offset)] = names[@intCast((station.start + i))];
            offset = offset + 1;
            i = i + 1;
        }
        data[@intCast(offset)] = ';';
        offset = offset + 1;
        state = next_random(state);
        var value: i64 = @as(i64, @intCast(@rem((state >> 8), 1999))) - 999;
        if (value < 0) {
            data[@intCast(offset)] = '-';
            offset = offset + 1;
            value = -value;
        }
        if (value >= 100) {
            data[@intCast(offset)] = @as(u8, @intCast((48 + @divTrunc(value, 100))));
            offset = offset + 1;
        }
        data[@intCast(offset)] = @as(u8, @intCast((48 + @rem(@divTrunc(value, 10), 10))));
        data[@intCast((offset + 1))] = '.';
        data[@intCast((offset + 2))] = @as(u8, @intCast((48 + @rem(value, 10))));
        data[@intCast((offset + 3))] = '\n';
        offset = offset + 4;
        line = line + 1;
    }
    return offset;
}

fn same_name(data: []const u8, left: Span, right: Span) bool {
    if (left.size != right.size) {
        return false;
    }
    var i: i64 = 0;
    while (i < left.size) {
        if (data[@intCast((left.start + i))] != data[@intCast((right.start + i))]) {
            return false;
        }
        i = i + 1;
    }
    return true;
}

fn lookup(data: []const u8, slots: []const Slot, name: Span, hash: u64) i64 {
    var index: i64 = @as(i64, @intCast((hash & 1023)));
    while (slots[@intCast(index)].count != 0) {
        if ((slots[@intCast(index)].hash == hash) and same_name(data, slots[@intCast(index)].name, name)) {
            return index;
        }
        index = (index + 1) & 1023;
    }
    return index;
}

fn parse_temperature(data: []const u8, start: i64) Reading {
    var index: i64 = start;
    const negative: bool = data[@intCast(index)] == '-';
    if (negative) {
        index = index + 1;
    }
    var whole: i64 = @as(i64, @intCast(data[@intCast(index)])) - 48;
    index = index + 1;
    if (data[@intCast(index)] != '.') {
        whole = ((whole * 10) + @as(i64, @intCast(data[@intCast(index)]))) - 48;
        index = index + 1;
    }
    var value: i64 = ((whole * 10) + @as(i64, @intCast(data[@intCast((index + 1))]))) - 48;
    if (negative) {
        value = -value;
    }
    return .{ .end = (index + 3), .value = value };
}

fn aggregate(data: []const u8, length_bytes: i64, slots: []Slot) void {
    var index: i64 = 0;
    while (index < length_bytes) {
        const start: i64 = index;
        var hash: u64 = fnv_offset();
        while (data[@intCast(index)] != ';') {
            hash = hash_byte(hash, data[@intCast(index)]);
            index = index + 1;
        }
        const name: Span = .{ .start = start, .size = (index - start) };
        const reading: Reading = parse_temperature(data, index + 1);
        index = reading.end;
        const slot: i64 = lookup(data, slots, name, hash);
        var prior: Slot = slots[@intCast(slot)];
        if (prior.count == 0) {
            slots[@intCast(slot)] = .{ .name = name, .hash = hash, .minimum = reading.value, .maximum = reading.value, .total = reading.value, .count = 1 };
        } else {
            if (reading.value < prior.minimum) {
                prior.minimum = reading.value;
            }
            if (reading.value > prior.maximum) {
                prior.maximum = reading.value;
            }
            prior.total = prior.total + reading.value;
            prior.count = prior.count + 1;
            slots[@intCast(slot)] = prior;
        }
    }
}

fn less_name(data: []const u8, left: Span, right: Span) bool {
    var i: i64 = 0;
    while ((i < left.size) and (i < right.size)) {
        const a: u8 = data[@intCast((left.start + i))];
        const b: u8 = data[@intCast((right.start + i))];
        if (a != b) {
            return a < b;
        }
        i = i + 1;
    }
    return left.size < right.size;
}

fn sort_stations(data: []const u8, slots: []const Slot, order: []i64) i64 {
    var index: i64 = 0;
    var size: i64 = 0;
    while (index < 1024) {
        if (slots[@intCast(index)].count != 0) {
            var pos: i64 = size;
            while ((pos > 0) and less_name(data, slots[@intCast(index)].name, slots[@intCast(order[@intCast((pos - 1))])].name)) {
                order[@intCast(pos)] = order[@intCast((pos - 1))];
                pos = pos - 1;
            }
            order[@intCast(pos)] = index;
            size = size + 1;
        }
        index = index + 1;
    }
    return size;
}

fn hash_temperature(hash: u64, value: i64) u64 {
    var current: u64 = hash;
    var magnitude: i64 = value;
    if (magnitude < 0) {
        current = hash_byte(current, '-');
        magnitude = -magnitude;
    }
    if (magnitude >= 100) {
        current = hash_byte(current, @as(u8, @intCast((48 + @divTrunc(magnitude, 100)))));
    }
    current = hash_byte(current, @as(u8, @intCast((48 + @rem(@divTrunc(magnitude, 10), 10)))));
    current = hash_byte(current, '.');
    return hash_byte(current, @as(u8, @intCast((48 + @rem(magnitude, 10)))));
}

fn render_summary(data: []const u8, slots: []const Slot, order: []const i64, size: i64) u64 {
    var hash: u64 = hash_byte(fnv_offset(), '{');
    var i: i64 = 0;
    while (i < size) {
        if (i != 0) {
            hash = hash_byte(hash, ',');
            hash = hash_byte(hash, ' ');
        }
        const row: Slot = slots[@intCast(order[@intCast(i)])];
        var j: i64 = 0;
        while (j < row.name.size) {
            hash = hash_byte(hash, data[@intCast((row.name.start + j))]);
            j = j + 1;
        }
        hash = hash_byte(hash, '=');
        hash = hash_temperature(hash, row.minimum);
        hash = hash_byte(hash, '/');
        var offset: i64 = @divTrunc(row.count, 2);
        if (row.total < 0) {
            offset = -offset;
        }
        hash = hash_temperature(hash, @divTrunc((row.total + offset), row.count));
        hash = hash_byte(hash, '/');
        hash = hash_temperature(hash, row.maximum);
        i = i + 1;
    }
    return hash_byte(hash, '}');
}

pub fn main(init: std.process.Init.Minimal) !void {
    const lines: i64 = 1250000 + (@as(i64, @intCast(init.args.vector.len)) - 1);
    const names = std.heap.page_allocator.alloc(u8, @intCast(3900)) catch @panic("out of memory");
    defer std.heap.page_allocator.free(names);
    @memset(names, 0);
    const stations = std.heap.page_allocator.alloc(Span, @intCast(300)) catch @panic("out of memory");
    defer std.heap.page_allocator.free(stations);
    @memset(stations, .{});
    const data = std.heap.page_allocator.alloc(u8, @intCast((lines * 20))) catch @panic("out of memory");
    defer std.heap.page_allocator.free(data);
    @memset(data, 0);
    const slots = std.heap.page_allocator.alloc(Slot, @intCast(1024)) catch @panic("out of memory");
    defer std.heap.page_allocator.free(slots);
    @memset(slots, .{});
    const order = std.heap.page_allocator.alloc(i64, @intCast(300)) catch @panic("out of memory");
    defer std.heap.page_allocator.free(order);
    @memset(order, 0);
    make_station_names(names, stations);
    const size: i64 = generate(data, names, stations, lines);
    var pass_index: i64 = 0;
    while (pass_index < 7) {
        aggregate(data, size, slots);
        pass_index = pass_index + 1;
    }
    const station_count: i64 = sort_stations(data, slots, order);
    var output_buffer: [64]u8 = undefined;
    const io = std.Io.Threaded.global_single_threaded.io();
    var output = std.Io.File.stdout().writerStreaming(io, &output_buffer);
    try output.interface.print("{d}\n", .{render_summary(data, slots, order, station_count)});
    try output.interface.flush();
}
