const std = @import("std");

const Kind = enum { Null, Bool, Int, Float, String, Array, Object };

const Span = struct {
    start: i64 = 0,
    size: i64 = 0,
};

const Cursor = struct {
    position: i64 = 0,
    end: i64 = 0,
    nodes: i64 = 0,
    node_capacity: i64 = 0,
    text_size: i64 = 0,
    text_capacity: i64 = 0,
};

const Number = struct {
    kind: Kind = .Null,
    integer: i64 = 0,
    real: f64 = 0.0,
};

const Node = struct {
    kind: Kind = .Null,
    integer: i64 = 0,
    real: f64 = 0.0,
    text: Span = .{},
    key: Span = .{},
    child: i64 = 0,
    next: i64 = 0,
};

const Stats = struct {
    keys: i64 = 0,
    depth: i64 = 0,
    matches: i64 = 0,
    cents: i64 = 0,
    stock: i64 = 0,
    example: Span = .{},
};

const Output = struct {
    size: i64 = 0,
};

fn next_random(state: u64) u64 {
    return ((state * 1664525) + 1013904223) & 4294967295;
}

fn put(data: []u8, out: *Output, byte: u8) void {
    data[@intCast(out.size)] = byte;
    out.size = out.size + 1;
}

fn append_text(data: []u8, out: *Output, literal: []const u8) void {
    var i: i64 = 0;
    const limit: i64 = @as(i64, @intCast(literal.len));
    while (i < limit) {
        put(data, out, literal[@intCast(i)]);
        i = i + 1;
    }
}

fn append_key(data: []u8, out: *Output, key: []const u8) void {
    put(data, out, '"');
    append_text(data, out, key);
    put(data, out, '"');
    put(data, out, ':');
}

fn append_int(data: []u8, out: *Output, value: i64) void {
    if (value >= 10) {
        append_int(data, out, @divTrunc(value, 10));
    }
    put(data, out, @as(u8, @intCast((48 + @rem(value, 10)))));
}

fn generate(data: []u8, records: i64) i64 {
    var out: Output = .{ .size = 0 };
    var state: u64 = 2371611201;
    append_text(data, &out, "{");
    append_key(data, &out, "catalog");
    append_text(data, &out, "[");
    var i: i64 = 0;
    while (i < records) {
        if (i != 0) {
            append_text(data, &out, ",");
            put(data, &out, '\n');
            append_text(data, &out, " ");
        }
        state = next_random(state);
        const price: i64 = @as(i64, @intCast(@rem((state >> 8), 90000))) + 1000;
        state = next_random(state);
        const stock: i64 = @as(i64, @intCast(@rem((state >> 8), 500)));
        append_text(data, &out, "{");
        append_key(data, &out, "sku");
        append_int(data, &out, i + 1000);
        append_text(data, &out, ",");
        append_key(data, &out, "label");
        put(data, &out, '"');
        append_text(data, &out, "Caf");
        put(data, &out, '\\');
        append_text(data, &out, "u00e9 ");
        put(data, &out, '\\');
        put(data, &out, '"');
        append_text(data, &out, "Series");
        put(data, &out, '\\');
        put(data, &out, '"');
        append_text(data, &out, " ");
        put(data, &out, '\\');
        put(data, &out, '\\');
        append_text(data, &out, " warehouse");
        put(data, &out, '\\');
        append_text(data, &out, "nmodel ");
        append_int(data, &out, @rem(i, 1000));
        put(data, &out, '"');
        append_text(data, &out, ",");
        append_key(data, &out, "tag");
        put(data, &out, '"');
        if (@rem(stock, 3) == 0) {
            append_text(data, &out, "outdoor");
        } else {
            append_text(data, &out, "indoor");
        }
        put(data, &out, '"');
        append_text(data, &out, ",");
        append_key(data, &out, "active");
        if (@rem(stock, 5) == 0) {
            append_text(data, &out, "false");
        } else {
            append_text(data, &out, "true");
        }
        append_text(data, &out, ",");
        append_key(data, &out, "price");
        append_int(data, &out, @divTrunc(price, 100));
        put(data, &out, '.');
        put(data, &out, @as(u8, @intCast((48 + @rem(@divTrunc(price, 10), 10)))));
        put(data, &out, @as(u8, @intCast((48 + @rem(price, 10)))));
        append_text(data, &out, ",");
        append_key(data, &out, "availability");
        append_text(data, &out, "{");
        append_key(data, &out, "stock");
        append_int(data, &out, stock);
        append_text(data, &out, ",");
        append_key(data, &out, "bins");
        append_text(data, &out, "[1,3,-2]},");
        append_key(data, &out, "metrics");
        append_text(data, &out, "[1.25e-2,2E+1,null],");
        append_key(data, &out, "related");
        append_text(data, &out, "[]}");
        i = i + 1;
    }
    append_text(data, &out, "],");
    append_key(data, &out, "version");
    append_text(data, &out, "2,");
    append_key(data, &out, "meta");
    append_text(data, &out, "{}}");
    return out.size;
}

fn peek(data: []const u8, cursor: *const Cursor) u8 {
    if (cursor.position == cursor.end) {
        return 0;
    }
    return data[@intCast(cursor.position)];
}

fn take(data: []const u8, cursor: *Cursor) u8 {
    if (cursor.position == cursor.end) {
        @panic("invalid benchmark data");
    }
    const byte: u8 = data[@intCast(cursor.position)];
    cursor.position = cursor.position + 1;
    return byte;
}

fn expect(data: []const u8, cursor: *Cursor, expected: u8) void {
    if (take(data, cursor) != expected) {
        @panic("invalid benchmark data");
    }
}

fn whitespace(data: []const u8, cursor: *Cursor) void {
    while (cursor.position < cursor.end) {
        const byte: u8 = data[@intCast(cursor.position)];
        if ((byte != ' ') and (byte != '\n') and (byte != '\r') and (byte != '\t')) {
            return;
        }
        cursor.position = cursor.position + 1;
    }
}

fn keyword(data: []const u8, cursor: *Cursor, literal: []const u8) void {
    var i: i64 = 0;
    const limit: i64 = @as(i64, @intCast(literal.len));
    while (i < limit) {
        expect(data, cursor, literal[@intCast(i)]);
        i = i + 1;
    }
}

fn digit(byte: u8) bool {
    return (byte >= '0') and (byte <= '9');
}

fn hex_digit(byte: u8) i64 {
    if (digit(byte)) {
        return @as(i64, @intCast(byte)) - 48;
    }
    if ((byte >= 'a') and (byte <= 'f')) {
        return @as(i64, @intCast(byte)) - 87;
    }
    if ((byte >= 'A') and (byte <= 'F')) {
        return @as(i64, @intCast(byte)) - 55;
    }
    @panic("invalid benchmark data");
}

fn hex_quad(data: []const u8, cursor: *Cursor) i64 {
    var value: i64 = 0;
    var i: i64 = 0;
    while (i < 4) {
        value = (value << 4) | hex_digit(take(data, cursor));
        i = i + 1;
    }
    return value;
}

fn escape_scalar(data: []const u8, cursor: *Cursor) i64 {
    const byte: u8 = take(data, cursor);
    if ((byte == '"') or (byte == '\\') or (byte == '/')) {
        return @as(i64, @intCast(byte));
    }
    if (byte == 'b') {
        return 8;
    }
    if (byte == 'f') {
        return 12;
    }
    if (byte == 'n') {
        return 10;
    }
    if (byte == 'r') {
        return 13;
    }
    if (byte == 't') {
        return 9;
    }
    if (byte != 'u') {
        @panic("invalid benchmark data");
    }
    const value: i64 = hex_quad(data, cursor);
    if ((value >= 55296) and (value <= 56319)) {
        expect(data, cursor, '\\');
        expect(data, cursor, 'u');
        const low: i64 = hex_quad(data, cursor);
        if ((low < 56320) or (low > 57343)) {
            @panic("invalid benchmark data");
        }
        return (65536 + ((value - 55296) << 10)) + (low - 56320);
    }
    if ((value >= 56320) and (value <= 57343)) {
        @panic("invalid benchmark data");
    }
    return value;
}

fn utf8_scalar(data: []const u8, cursor: *Cursor, first: u8) i64 {
    var length_bytes: i64 = 0;
    var value: i64 = 0;
    var minimum: i64 = 0;
    if ((first >= 194) and (first <= 223)) {
        length_bytes = 1;
        value = @as(i64, @intCast((first & 31)));
        minimum = 128;
    } else {
        if ((first >= 224) and (first <= 239)) {
            length_bytes = 2;
            value = @as(i64, @intCast((first & 15)));
            minimum = 2048;
        } else {
            if ((first < 240) or (first > 244)) {
                @panic("invalid benchmark data");
            }
            length_bytes = 3;
            value = @as(i64, @intCast((first & 7)));
            minimum = 65536;
        }
    }
    var i: i64 = 0;
    while (i < length_bytes) {
        const byte: u8 = take(data, cursor);
        if ((byte & 192) != 128) {
            @panic("invalid benchmark data");
        }
        value = (value << 6) | @as(i64, @intCast((byte & 63)));
        i = i + 1;
    }
    if ((value < minimum) or (value > 1114111) or ((value >= 55296) and (value <= 57343))) {
        @panic("invalid benchmark data");
    }
    return value;
}

fn store_utf8(text: []u8, cursor: *Cursor, scalar: i64) void {
    var index: i64 = cursor.text_size;
    if ((index + 4) > cursor.text_capacity) {
        @panic("invalid benchmark data");
    }
    if (scalar < 128) {
        text[@intCast(index)] = @as(u8, @intCast(scalar));
        cursor.text_size = index + 1;
        return;
    }
    if (scalar < 2048) {
        text[@intCast(index)] = @as(u8, @intCast((192 | (scalar >> 6))));
        index = index + 1;
    } else {
        if (scalar < 65536) {
            text[@intCast(index)] = @as(u8, @intCast((224 | (scalar >> 12))));
        } else {
            text[@intCast(index)] = @as(u8, @intCast((240 | (scalar >> 18))));
            text[@intCast((index + 1))] = @as(u8, @intCast((128 | ((scalar >> 12) & 63))));
            index = index + 1;
        }
        text[@intCast((index + 1))] = @as(u8, @intCast((128 | ((scalar >> 6) & 63))));
        index = index + 2;
    }
    text[@intCast(index)] = @as(u8, @intCast((128 | (scalar & 63))));
    cursor.text_size = index + 1;
}

fn parse_string(data: []const u8, text: []u8, cursor: *Cursor) Span {
    expect(data, cursor, '"');
    const start: i64 = cursor.text_size;
    while (true) {
        const byte: u8 = take(data, cursor);
        if (byte == '"') {
            break;
        }
        if (byte < 32) {
            @panic("invalid benchmark data");
        }
        var scalar: i64 = @as(i64, @intCast(byte));
        if (byte == '\\') {
            scalar = escape_scalar(data, cursor);
        } else {
            if (byte >= 128) {
                scalar = utf8_scalar(data, cursor, byte);
            }
        }
        store_utf8(text, cursor, scalar);
    }
    return .{ .start = start, .size = (cursor.text_size - start) };
}

fn decimal_scale(value: f64, exponent: i64) f64 {
    var result: f64 = value;
    var remaining: i64 = exponent;
    while (remaining > 0) {
        result = result * 10.0;
        remaining = remaining - 1;
    }
    while (remaining < 0) {
        result = result / 10.0;
        remaining = remaining + 1;
    }
    return result;
}

fn parse_number(data: []const u8, cursor: *Cursor) Number {
    const negative: bool = peek(data, cursor) == '-';
    if (negative) {
        cursor.position = cursor.position + 1;
    }
    const first: u8 = peek(data, cursor);
    if (!digit(first)) {
        @panic("invalid benchmark data");
    }
    var integer: i64 = 0;
    var real: f64 = 0.0;
    var fits: bool = true;
    var last_digit: i64 = 7;
    if (negative) {
        last_digit = 8;
    }
    if (first == '0') {
        cursor.position = cursor.position + 1;
    } else {
        while (digit(peek(data, cursor))) {
            const d: i64 = @as(i64, @intCast(take(data, cursor))) - 48;
            real = (real * 10.0) + @as(f64, @floatFromInt(d));
            if (fits) {
                if ((integer < (-922337203685477580)) or ((integer == (-922337203685477580)) and (d > last_digit))) {
                    fits = false;
                } else {
                    integer = (integer * 10) - d;
                }
            }
        }
    }
    var is_float: bool = false;
    if (peek(data, cursor) == '.') {
        is_float = true;
        cursor.position = cursor.position + 1;
        if (!digit(peek(data, cursor))) {
            @panic("invalid benchmark data");
        }
        var factor: f64 = 0.1;
        while (digit(peek(data, cursor))) {
            const d: f64 = @as(f64, @floatFromInt((@as(i64, @intCast(take(data, cursor))) - 48)));
            real = real + (d * factor);
            factor = factor / 10.0;
        }
    }
    const marker: u8 = peek(data, cursor);
    if ((marker == 'e') or (marker == 'E')) {
        is_float = true;
        cursor.position = cursor.position + 1;
        const sign: u8 = peek(data, cursor);
        if ((sign == '-') or (sign == '+')) {
            cursor.position = cursor.position + 1;
        }
        if (!digit(peek(data, cursor))) {
            @panic("invalid benchmark data");
        }
        var exponent: i64 = 0;
        while (digit(peek(data, cursor))) {
            const d: i64 = @as(i64, @intCast(take(data, cursor))) - 48;
            if (exponent < 1000) {
                exponent = (exponent * 10) + d;
            }
        }
        if (sign == '-') {
            exponent = -exponent;
        }
        if (real != 0.0) {
            real = decimal_scale(real, exponent);
        }
    }
    if (is_float) {
        if (negative) {
            real = -real;
        }
        if ((real > 1.7976931348623157e+308) or (real < (-1.7976931348623157e+308))) {
            @panic("invalid benchmark data");
        }
        return .{ .kind = .Float, .integer = 0, .real = real };
    }
    if (!fits) {
        @panic("invalid benchmark data");
    }
    if (!negative) {
        integer = -integer;
    }
    return .{ .kind = .Int, .integer = integer, .real = 0.0 };
}

fn parse_value(data: []const u8, nodes: []Node, text: []u8, cursor: *Cursor, key: Span, depth: i64) i64 {
    if ((depth > 128) or (cursor.nodes == cursor.node_capacity)) {
        @panic("invalid benchmark data");
    }
    whitespace(data, cursor);
    const token: u8 = peek(data, cursor);
    const index: i64 = cursor.nodes;
    cursor.nodes = index + 1;
    var node: Node = .{ .kind = .Null, .integer = 0, .real = 0.0, .text = .{ .start = 0, .size = 0 }, .key = key, .child = (-1), .next = (-1) };
    if ((token == '{') or (token == '[')) {
        cursor.position = cursor.position + 1;
        var end: u8 = ']';
        node.kind = .Array;
        if (token == '{') {
            end = '}';
            node.kind = .Object;
        }
        whitespace(data, cursor);
        if (peek(data, cursor) != end) {
            var previous: i64 = -1;
            while (true) {
                var child_key: Span = .{ .start = 0, .size = 0 };
                if (node.kind == .Object) {
                    child_key = parse_string(data, text, cursor);
                    whitespace(data, cursor);
                    expect(data, cursor, ':');
                }
                const child: i64 = parse_value(data, nodes, text, cursor, child_key, depth + 1);
                if (previous < 0) {
                    node.child = child;
                } else {
                    nodes[@intCast(previous)].next = child;
                }
                previous = child;
                whitespace(data, cursor);
                if (peek(data, cursor) == end) {
                    break;
                }
                expect(data, cursor, ',');
                whitespace(data, cursor);
            }
        }
        expect(data, cursor, end);
    }
    if (token == '"') {
        node.kind = .String;
        node.text = parse_string(data, text, cursor);
    }
    if (token == 'n') {
        keyword(data, cursor, "null");
    }
    if (token == 't') {
        keyword(data, cursor, "true");
        node.kind = .Bool;
        node.integer = 1;
    }
    if (token == 'f') {
        keyword(data, cursor, "false");
        node.kind = .Bool;
    }
    if ((token == '-') or digit(token)) {
        const number: Number = parse_number(data, cursor);
        node.kind = number.kind;
        node.integer = number.integer;
        node.real = number.real;
    }
    if ((node.kind == .Null) and (token != 'n')) {
        @panic("invalid benchmark data");
    }
    nodes[@intCast(index)] = node;
    return index;
}

fn equals(text: []const u8, span: Span, literal: []const u8) bool {
    if (span.size != @as(i64, @intCast(literal.len))) {
        return false;
    }
    var i: i64 = 0;
    while (i < span.size) {
        if (text[@intCast((span.start + i))] != literal[@intCast(i)]) {
            return false;
        }
        i = i + 1;
    }
    return true;
}

fn query(nodes: []const Node, text: []const u8, index: i64, depth: i64, stats: *Stats) void {
    if (depth > stats.depth) {
        stats.depth = depth;
    }
    const node: Node = nodes[@intCast(index)];
    var active: bool = false;
    var outdoor: bool = false;
    var price: i64 = 0;
    var label: Span = .{ .start = 0, .size = 0 };
    var child: i64 = node.child;
    while (child >= 0) {
        const entry: Node = nodes[@intCast(child)];
        if (node.kind == .Object) {
            stats.keys = stats.keys + 1;
            if ((entry.kind == .Bool) and equals(text, entry.key, "active")) {
                active = entry.integer == 1;
            }
            if (entry.kind == .String) {
                if (equals(text, entry.key, "tag")) {
                    outdoor = equals(text, entry.text, "outdoor");
                }
                if (equals(text, entry.key, "label")) {
                    label = entry.text;
                }
            }
            if ((entry.kind == .Float) and equals(text, entry.key, "price")) {
                price = @as(i64, @intFromFloat(((entry.real * 100.0) + 0.5)));
            }
            if ((entry.kind == .Int) and equals(text, entry.key, "stock")) {
                stats.stock = stats.stock + entry.integer;
            }
        }
        query(nodes, text, child, depth + 1, stats);
        child = entry.next;
    }
    if (active and outdoor) {
        if (stats.matches == 0) {
            stats.example = label;
        }
        stats.matches = stats.matches + 1;
        stats.cents = stats.cents + price;
    }
}

fn append_escaped(data: []u8, out: *Output, text: []const u8, span: Span) void {
    const hex: []const u8 = "0123456789abcdef";
    put(data, out, '"');
    var i: i64 = 0;
    while (i < span.size) {
        const byte: u8 = text[@intCast((span.start + i))];
        if (byte < 32) {
            put(data, out, '\\');
            append_text(data, out, "u00");
            put(data, out, hex[@intCast(@as(i64, @intCast((byte >> 4))))]);
            put(data, out, hex[@intCast(@as(i64, @intCast((byte & 15))))]);
        } else {
            if ((byte == '"') or (byte == '\\')) {
                put(data, out, '\\');
            }
            put(data, out, byte);
        }
        i = i + 1;
    }
    put(data, out, '"');
}

fn summarize(data: []u8, text: []const u8, stats: Stats) i64 {
    var out: Output = .{ .size = 0 };
    append_text(data, &out, "{");
    append_key(data, &out, "keys");
    append_int(data, &out, stats.keys);
    append_text(data, &out, ",");
    append_key(data, &out, "depth");
    append_int(data, &out, stats.depth);
    append_text(data, &out, ",");
    append_key(data, &out, "activeOutdoor");
    append_int(data, &out, stats.matches);
    append_text(data, &out, ",");
    append_key(data, &out, "outdoorCents");
    append_int(data, &out, stats.cents);
    append_text(data, &out, ",");
    append_key(data, &out, "totalStock");
    append_int(data, &out, stats.stock);
    append_text(data, &out, ",");
    append_key(data, &out, "example");
    append_escaped(data, &out, text, stats.example);
    put(data, &out, '}');
    return out.size;
}

fn hash_summary(data: []const u8, size: i64, hash: u64) u64 {
    var result: u64 = hash;
    var i: i64 = 0;
    while (i < size) {
        result = (result ^ @as(u64, @intCast(data[@intCast(i)]))) *% 1099511628211;
        i = i + 1;
    }
    return result;
}

pub fn main(init: std.process.Init.Minimal) !void {
    const records: i64 = 75000 + (@as(i64, @intCast(init.args.vector.len)) - 1);
    const input_data = std.heap.page_allocator.alloc(u8, @intCast(((records * 300) + 64))) catch @panic("out of memory");
    defer std.heap.page_allocator.free(input_data);
    @memset(input_data, 0);
    const nodes = std.heap.page_allocator.alloc(Node, @intCast(((records * 20) + 8))) catch @panic("out of memory");
    defer std.heap.page_allocator.free(nodes);
    @memset(nodes, .{});
    const text = std.heap.page_allocator.alloc(u8, @intCast(((records * 100) + 64))) catch @panic("out of memory");
    defer std.heap.page_allocator.free(text);
    @memset(text, 0);
    const output_data = std.heap.page_allocator.alloc(u8, @intCast(512)) catch @panic("out of memory");
    defer std.heap.page_allocator.free(output_data);
    @memset(output_data, 0);
    const bytes_in: i64 = generate(input_data, records);
    var hash: u64 = (@as(u64, @intCast(0xcbf29ce4)) << 32) | @as(u64, @intCast(0x84222325));
    var repeat: i64 = 0;
    var size: i64 = 0;
    while (repeat < 7) {
        var cursor: Cursor = .{ .position = 0, .end = bytes_in, .nodes = 0, .node_capacity = ((records * 20) + 8), .text_size = 0, .text_capacity = ((records * 100) + 64) };
        const root: i64 = parse_value(input_data, nodes, text, &cursor, .{ .start = 0, .size = 0 }, 0);
        whitespace(input_data, &cursor);
        if (cursor.position != bytes_in) {
            @panic("invalid benchmark data");
        }
        var stats: Stats = .{};
        query(nodes, text, root, 0, &stats);
        size = summarize(output_data, text, stats);
        hash = hash_summary(output_data, size, hash);
        repeat = repeat + 1;
    }
    var output_buffer: [64]u8 = undefined;
    const io = std.Io.Threaded.global_single_threaded.io();
    var output = std.Io.File.stdout().writerStreaming(io, &output_buffer);
    try output.interface.print("{d}\n", .{hash});
    try output.interface.print("{d}\n", .{size});
    try output.interface.flush();
}
