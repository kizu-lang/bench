#[derive(Clone, Copy, Default, PartialEq, Eq)]
enum Kind {
    #[default]
    Null,
    Bool,
    Int,
    Float,
    String,
    Array,
    Object,
}

#[derive(Clone, Copy, Default)]
struct Span {
    start: i64,
    size: i64,
}

#[derive(Clone, Copy, Default)]
struct Cursor {
    position: i64,
    end: i64,
    nodes: i64,
    node_capacity: i64,
    text_size: i64,
    text_capacity: i64,
}

#[derive(Clone, Copy, Default)]
struct Number {
    kind: Kind,
    integer: i64,
    real: f64,
}

#[derive(Clone, Copy, Default)]
struct Node {
    kind: Kind,
    integer: i64,
    real: f64,
    text: Span,
    key: Span,
    child: i64,
    next: i64,
}

#[derive(Clone, Copy, Default)]
struct Stats {
    keys: i64,
    depth: i64,
    matches: i64,
    cents: i64,
    stock: i64,
    example: Span,
}

#[derive(Clone, Copy, Default)]
struct Output {
    size: i64,
}

fn next_random(state: u64) -> u64 {
    return ((state * 1664525) + 1013904223) & 4294967295;
}

fn put(data: &mut [u8], out: &mut Output, byte: u8) {
    data[out.size as usize] = byte;
    out.size = out.size + 1;
}

fn append_text(data: &mut [u8], out: &mut Output, literal: &[u8]) {
    let mut i: i64 = 0;
    let limit: i64 = literal.len() as i64;
    while i < limit {
        put(data, out, literal[i as usize]);
        i = i + 1;
    }
}

fn append_key(data: &mut [u8], out: &mut Output, key: &[u8]) {
    put(data, out, b'"');
    append_text(data, out, key);
    put(data, out, b'"');
    put(data, out, b':');
}

fn append_int(data: &mut [u8], out: &mut Output, value: i64) {
    if value >= 10 {
        append_int(data, out, value / 10);
    }
    put(data, out, (48 + (value % 10)) as u8);
}

fn generate(data: &mut [u8], records: i64) -> i64 {
    let mut out: Output = Output { size: 0 };
    let mut state: u64 = 2371611201;
    append_text(data, &mut out, b"{");
    append_key(data, &mut out, b"catalog");
    append_text(data, &mut out, b"[");
    let mut i: i64 = 0;
    while i < records {
        if i != 0 {
            append_text(data, &mut out, b",");
            put(data, &mut out, b'\n');
            append_text(data, &mut out, b" ");
        }
        state = next_random(state);
        let price: i64 = (((state >> 8) % 90000) as i64) + 1000;
        state = next_random(state);
        let stock: i64 = ((state >> 8) % 500) as i64;
        append_text(data, &mut out, b"{");
        append_key(data, &mut out, b"sku");
        append_int(data, &mut out, i + 1000);
        append_text(data, &mut out, b",");
        append_key(data, &mut out, b"label");
        put(data, &mut out, b'"');
        append_text(data, &mut out, b"Caf");
        put(data, &mut out, b'\\');
        append_text(data, &mut out, b"u00e9 ");
        put(data, &mut out, b'\\');
        put(data, &mut out, b'"');
        append_text(data, &mut out, b"Series");
        put(data, &mut out, b'\\');
        put(data, &mut out, b'"');
        append_text(data, &mut out, b" ");
        put(data, &mut out, b'\\');
        put(data, &mut out, b'\\');
        append_text(data, &mut out, b" warehouse");
        put(data, &mut out, b'\\');
        append_text(data, &mut out, b"nmodel ");
        append_int(data, &mut out, i % 1000);
        put(data, &mut out, b'"');
        append_text(data, &mut out, b",");
        append_key(data, &mut out, b"tag");
        put(data, &mut out, b'"');
        if (stock % 3) == 0 {
            append_text(data, &mut out, b"outdoor");
        } else {
            append_text(data, &mut out, b"indoor");
        }
        put(data, &mut out, b'"');
        append_text(data, &mut out, b",");
        append_key(data, &mut out, b"active");
        if (stock % 5) == 0 {
            append_text(data, &mut out, b"false");
        } else {
            append_text(data, &mut out, b"true");
        }
        append_text(data, &mut out, b",");
        append_key(data, &mut out, b"price");
        append_int(data, &mut out, price / 100);
        put(data, &mut out, b'.');
        put(data, &mut out, (48 + ((price / 10) % 10)) as u8);
        put(data, &mut out, (48 + (price % 10)) as u8);
        append_text(data, &mut out, b",");
        append_key(data, &mut out, b"availability");
        append_text(data, &mut out, b"{");
        append_key(data, &mut out, b"stock");
        append_int(data, &mut out, stock);
        append_text(data, &mut out, b",");
        append_key(data, &mut out, b"bins");
        append_text(data, &mut out, b"[1,3,-2]},");
        append_key(data, &mut out, b"metrics");
        append_text(data, &mut out, b"[1.25e-2,2E+1,null],");
        append_key(data, &mut out, b"related");
        append_text(data, &mut out, b"[]}");
        i = i + 1;
    }
    append_text(data, &mut out, b"],");
    append_key(data, &mut out, b"version");
    append_text(data, &mut out, b"2,");
    append_key(data, &mut out, b"meta");
    append_text(data, &mut out, b"{}}");
    return out.size;
}

fn peek(data: &[u8], cursor: &Cursor) -> u8 {
    if cursor.position == cursor.end {
        return 0;
    }
    return data[cursor.position as usize];
}

fn take(data: &[u8], cursor: &mut Cursor) -> u8 {
    if cursor.position == cursor.end {
        panic!("invalid benchmark data");
    }
    let byte: u8 = data[cursor.position as usize];
    cursor.position = cursor.position + 1;
    return byte;
}

fn expect(data: &[u8], cursor: &mut Cursor, expected: u8) {
    if take(data, cursor) != expected {
        panic!("invalid benchmark data");
    }
}

fn whitespace(data: &[u8], cursor: &mut Cursor) {
    while cursor.position < cursor.end {
        let byte: u8 = data[cursor.position as usize];
        if (byte != b' ') && (byte != b'\n') && (byte != b'\r') && (byte != b'\t') {
            return;
        }
        cursor.position = cursor.position + 1;
    }
}

fn keyword(data: &[u8], cursor: &mut Cursor, literal: &[u8]) {
    let mut i: i64 = 0;
    let limit: i64 = literal.len() as i64;
    while i < limit {
        expect(data, cursor, literal[i as usize]);
        i = i + 1;
    }
}

fn digit(byte: u8) -> bool {
    return (byte >= b'0') && (byte <= b'9');
}

fn hex_digit(byte: u8) -> i64 {
    if digit(byte) {
        return (byte as i64) - 48;
    }
    if (byte >= b'a') && (byte <= b'f') {
        return (byte as i64) - 87;
    }
    if (byte >= b'A') && (byte <= b'F') {
        return (byte as i64) - 55;
    }
    panic!("invalid benchmark data");
}

fn hex_quad(data: &[u8], cursor: &mut Cursor) -> i64 {
    let mut value: i64 = 0;
    let mut i: i64 = 0;
    while i < 4 {
        value = (value << 4) | hex_digit(take(data, cursor));
        i = i + 1;
    }
    return value;
}

fn escape_scalar(data: &[u8], cursor: &mut Cursor) -> i64 {
    let byte: u8 = take(data, cursor);
    if (byte == b'"') || (byte == b'\\') || (byte == b'/') {
        return byte as i64;
    }
    if byte == b'b' {
        return 8;
    }
    if byte == b'f' {
        return 12;
    }
    if byte == b'n' {
        return 10;
    }
    if byte == b'r' {
        return 13;
    }
    if byte == b't' {
        return 9;
    }
    if byte != b'u' {
        panic!("invalid benchmark data");
    }
    let value: i64 = hex_quad(data, cursor);
    if (value >= 55296) && (value <= 56319) {
        expect(data, cursor, b'\\');
        expect(data, cursor, b'u');
        let low: i64 = hex_quad(data, cursor);
        if (low < 56320) || (low > 57343) {
            panic!("invalid benchmark data");
        }
        return (65536 + ((value - 55296) << 10)) + (low - 56320);
    }
    if (value >= 56320) && (value <= 57343) {
        panic!("invalid benchmark data");
    }
    return value;
}

fn utf8_scalar(data: &[u8], cursor: &mut Cursor, first: u8) -> i64 {
    let length_bytes: i64;
    let mut value: i64;
    let minimum: i64;
    if (first >= 194) && (first <= 223) {
        length_bytes = 1;
        value = (first & 31) as i64;
        minimum = 128;
    } else {
        if (first >= 224) && (first <= 239) {
            length_bytes = 2;
            value = (first & 15) as i64;
            minimum = 2048;
        } else {
            if (first < 240) || (first > 244) {
                panic!("invalid benchmark data");
            }
            length_bytes = 3;
            value = (first & 7) as i64;
            minimum = 65536;
        }
    }
    let mut i: i64 = 0;
    while i < length_bytes {
        let byte: u8 = take(data, cursor);
        if (byte & 192) != 128 {
            panic!("invalid benchmark data");
        }
        value = (value << 6) | ((byte & 63) as i64);
        i = i + 1;
    }
    if (value < minimum) || (value > 1114111) || ((value >= 55296) && (value <= 57343)) {
        panic!("invalid benchmark data");
    }
    return value;
}

fn store_utf8(text: &mut [u8], cursor: &mut Cursor, scalar: i64) {
    let mut index: i64 = cursor.text_size;
    if (index + 4) > cursor.text_capacity {
        panic!("invalid benchmark data");
    }
    if scalar < 128 {
        text[index as usize] = scalar as u8;
        cursor.text_size = index + 1;
        return;
    }
    if scalar < 2048 {
        text[index as usize] = (192 | (scalar >> 6)) as u8;
        index = index + 1;
    } else {
        if scalar < 65536 {
            text[index as usize] = (224 | (scalar >> 12)) as u8;
        } else {
            text[index as usize] = (240 | (scalar >> 18)) as u8;
            text[(index + 1) as usize] = (128 | ((scalar >> 12) & 63)) as u8;
            index = index + 1;
        }
        text[(index + 1) as usize] = (128 | ((scalar >> 6) & 63)) as u8;
        index = index + 2;
    }
    text[index as usize] = (128 | (scalar & 63)) as u8;
    cursor.text_size = index + 1;
}

fn parse_string(data: &[u8], text: &mut [u8], cursor: &mut Cursor) -> Span {
    expect(data, cursor, b'"');
    let start: i64 = cursor.text_size;
    loop {
        let byte: u8 = take(data, cursor);
        if byte == b'"' {
            break;
        }
        if byte < 32 {
            panic!("invalid benchmark data");
        }
        let mut scalar: i64 = byte as i64;
        if byte == b'\\' {
            scalar = escape_scalar(data, cursor);
        } else {
            if byte >= 128 {
                scalar = utf8_scalar(data, cursor, byte);
            }
        }
        store_utf8(text, cursor, scalar);
    }
    return Span {
        start: start,
        size: (cursor.text_size - start),
    };
}

fn decimal_scale(value: f64, exponent: i64) -> f64 {
    let mut result: f64 = value;
    let mut remaining: i64 = exponent;
    while remaining > 0 {
        result = result * 10.0;
        remaining = remaining - 1;
    }
    while remaining < 0 {
        result = result / 10.0;
        remaining = remaining + 1;
    }
    return result;
}

fn parse_number(data: &[u8], cursor: &mut Cursor) -> Number {
    let negative: bool = peek(data, cursor) == b'-';
    if negative {
        cursor.position = cursor.position + 1;
    }
    let first: u8 = peek(data, cursor);
    if !digit(first) {
        panic!("invalid benchmark data");
    }
    let mut integer: i64 = 0;
    let mut real: f64 = 0.0;
    let mut fits: bool = true;
    let mut last_digit: i64 = 7;
    if negative {
        last_digit = 8;
    }
    if first == b'0' {
        cursor.position = cursor.position + 1;
    } else {
        while digit(peek(data, cursor)) {
            let d: i64 = (take(data, cursor) as i64) - 48;
            real = (real * 10.0) + (d as f64);
            if fits {
                if (integer < (-922337203685477580))
                    || ((integer == (-922337203685477580)) && (d > last_digit))
                {
                    fits = false;
                } else {
                    integer = (integer * 10) - d;
                }
            }
        }
    }
    let mut is_float: bool = false;
    if peek(data, cursor) == b'.' {
        is_float = true;
        cursor.position = cursor.position + 1;
        if !digit(peek(data, cursor)) {
            panic!("invalid benchmark data");
        }
        let mut factor: f64 = 0.1;
        while digit(peek(data, cursor)) {
            let d: f64 = ((take(data, cursor) as i64) - 48) as f64;
            real = real + (d * factor);
            factor = factor / 10.0;
        }
    }
    let marker: u8 = peek(data, cursor);
    if (marker == b'e') || (marker == b'E') {
        is_float = true;
        cursor.position = cursor.position + 1;
        let sign: u8 = peek(data, cursor);
        if (sign == b'-') || (sign == b'+') {
            cursor.position = cursor.position + 1;
        }
        if !digit(peek(data, cursor)) {
            panic!("invalid benchmark data");
        }
        let mut exponent: i64 = 0;
        while digit(peek(data, cursor)) {
            let d: i64 = (take(data, cursor) as i64) - 48;
            if exponent < 1000 {
                exponent = (exponent * 10) + d;
            }
        }
        if sign == b'-' {
            exponent = -exponent;
        }
        if real != 0.0 {
            real = decimal_scale(real, exponent);
        }
    }
    if is_float {
        if negative {
            real = -real;
        }
        if (real > 1.7976931348623157e+308) || (real < (-1.7976931348623157e+308)) {
            panic!("invalid benchmark data");
        }
        return Number {
            kind: Kind::Float,
            integer: 0,
            real: real,
        };
    }
    if !fits {
        panic!("invalid benchmark data");
    }
    if !negative {
        integer = -integer;
    }
    return Number {
        kind: Kind::Int,
        integer: integer,
        real: 0.0,
    };
}

fn parse_value(
    data: &[u8],
    nodes: &mut [Node],
    text: &mut [u8],
    cursor: &mut Cursor,
    key: Span,
    depth: i64,
) -> i64 {
    if (depth > 128) || (cursor.nodes == cursor.node_capacity) {
        panic!("invalid benchmark data");
    }
    whitespace(data, cursor);
    let token: u8 = peek(data, cursor);
    let index: i64 = cursor.nodes;
    cursor.nodes = index + 1;
    let mut node: Node = Node {
        kind: Kind::Null,
        integer: 0,
        real: 0.0,
        text: Span { start: 0, size: 0 },
        key: key,
        child: (-1),
        next: (-1),
    };
    if (token == b'{') || (token == b'[') {
        cursor.position = cursor.position + 1;
        let mut end: u8 = b']';
        node.kind = Kind::Array;
        if token == b'{' {
            end = b'}';
            node.kind = Kind::Object;
        }
        whitespace(data, cursor);
        if peek(data, cursor) != end {
            let mut previous: i64 = -1;
            loop {
                let mut child_key: Span = Span { start: 0, size: 0 };
                if node.kind == Kind::Object {
                    child_key = parse_string(data, text, cursor);
                    whitespace(data, cursor);
                    expect(data, cursor, b':');
                }
                let child: i64 = parse_value(data, nodes, text, cursor, child_key, depth + 1);
                if previous < 0 {
                    node.child = child;
                } else {
                    nodes[previous as usize].next = child;
                }
                previous = child;
                whitespace(data, cursor);
                if peek(data, cursor) == end {
                    break;
                }
                expect(data, cursor, b',');
                whitespace(data, cursor);
            }
        }
        expect(data, cursor, end);
    }
    if token == b'"' {
        node.kind = Kind::String;
        node.text = parse_string(data, text, cursor);
    }
    if token == b'n' {
        keyword(data, cursor, b"null");
    }
    if token == b't' {
        keyword(data, cursor, b"true");
        node.kind = Kind::Bool;
        node.integer = 1;
    }
    if token == b'f' {
        keyword(data, cursor, b"false");
        node.kind = Kind::Bool;
    }
    if (token == b'-') || digit(token) {
        let number: Number = parse_number(data, cursor);
        node.kind = number.kind;
        node.integer = number.integer;
        node.real = number.real;
    }
    if (node.kind == Kind::Null) && (token != b'n') {
        panic!("invalid benchmark data");
    }
    nodes[index as usize] = node;
    return index;
}

fn equals(text: &[u8], span: Span, literal: &[u8]) -> bool {
    if span.size != literal.len() as i64 {
        return false;
    }
    let mut i: i64 = 0;
    while i < span.size {
        if text[(span.start + i) as usize] != literal[i as usize] {
            return false;
        }
        i = i + 1;
    }
    return true;
}

fn query(nodes: &[Node], text: &[u8], index: i64, depth: i64, stats: &mut Stats) {
    if depth > stats.depth {
        stats.depth = depth;
    }
    let node: Node = nodes[index as usize];
    let mut active: bool = false;
    let mut outdoor: bool = false;
    let mut price: i64 = 0;
    let mut label: Span = Span { start: 0, size: 0 };
    let mut child: i64 = node.child;
    while child >= 0 {
        let entry: Node = nodes[child as usize];
        if node.kind == Kind::Object {
            stats.keys = stats.keys + 1;
            if (entry.kind == Kind::Bool) && equals(text, entry.key, b"active") {
                active = entry.integer == 1;
            }
            if entry.kind == Kind::String {
                if equals(text, entry.key, b"tag") {
                    outdoor = equals(text, entry.text, b"outdoor");
                }
                if equals(text, entry.key, b"label") {
                    label = entry.text;
                }
            }
            if (entry.kind == Kind::Float) && equals(text, entry.key, b"price") {
                price = ((entry.real * 100.0) + 0.5) as i64;
            }
            if (entry.kind == Kind::Int) && equals(text, entry.key, b"stock") {
                stats.stock = stats.stock + entry.integer;
            }
        }
        query(nodes, text, child, depth + 1, stats);
        child = entry.next;
    }
    if active && outdoor {
        if stats.matches == 0 {
            stats.example = label;
        }
        stats.matches = stats.matches + 1;
        stats.cents = stats.cents + price;
    }
}

fn append_escaped(data: &mut [u8], out: &mut Output, text: &[u8], span: Span) {
    let hex: &[u8] = b"0123456789abcdef";
    put(data, out, b'"');
    let mut i: i64 = 0;
    while i < span.size {
        let byte: u8 = text[(span.start + i) as usize];
        if byte < 32 {
            put(data, out, b'\\');
            append_text(data, out, b"u00");
            put(data, out, hex[((byte >> 4) as i64) as usize]);
            put(data, out, hex[((byte & 15) as i64) as usize]);
        } else {
            if (byte == b'"') || (byte == b'\\') {
                put(data, out, b'\\');
            }
            put(data, out, byte);
        }
        i = i + 1;
    }
    put(data, out, b'"');
}

fn summarize(data: &mut [u8], text: &[u8], stats: Stats) -> i64 {
    let mut out: Output = Output { size: 0 };
    append_text(data, &mut out, b"{");
    append_key(data, &mut out, b"keys");
    append_int(data, &mut out, stats.keys);
    append_text(data, &mut out, b",");
    append_key(data, &mut out, b"depth");
    append_int(data, &mut out, stats.depth);
    append_text(data, &mut out, b",");
    append_key(data, &mut out, b"activeOutdoor");
    append_int(data, &mut out, stats.matches);
    append_text(data, &mut out, b",");
    append_key(data, &mut out, b"outdoorCents");
    append_int(data, &mut out, stats.cents);
    append_text(data, &mut out, b",");
    append_key(data, &mut out, b"totalStock");
    append_int(data, &mut out, stats.stock);
    append_text(data, &mut out, b",");
    append_key(data, &mut out, b"example");
    append_escaped(data, &mut out, text, stats.example);
    put(data, &mut out, b'}');
    return out.size;
}

fn hash_summary(data: &[u8], size: i64, hash: u64) -> u64 {
    let mut result: u64 = hash;
    let mut i: i64 = 0;
    while i < size {
        result = (result ^ (data[i as usize] as u64)).wrapping_mul(1099511628211);
        i = i + 1;
    }
    return result;
}

fn main() {
    let records: i64 = 75000 + (std::env::args_os().count() as i64 - 1);
    let mut input_data = vec![u8::default(); ((records * 300) + 64) as usize];
    let mut nodes = vec![Node::default(); ((records * 20) + 8) as usize];
    let mut text = vec![u8::default(); ((records * 100) + 64) as usize];
    let mut output_data = vec![u8::default(); (512) as usize];
    let bytes_in: i64 = generate(&mut input_data, records);
    let mut hash: u64 = ((0xcbf29ce4 as u64) << 32) | (0x84222325 as u64);
    let mut repeat: i64 = 0;
    let mut size: i64 = 0;
    while repeat < 7 {
        let mut cursor: Cursor = Cursor {
            position: 0,
            end: bytes_in,
            nodes: 0,
            node_capacity: ((records * 20) + 8),
            text_size: 0,
            text_capacity: ((records * 100) + 64),
        };
        let root: i64 = parse_value(
            &input_data,
            &mut nodes,
            &mut text,
            &mut cursor,
            Span { start: 0, size: 0 },
            0,
        );
        whitespace(&input_data, &mut cursor);
        if cursor.position != bytes_in {
            panic!("invalid benchmark data");
        }
        let mut stats: Stats = Stats::default();
        query(&nodes, &text, root, 0, &mut stats);
        size = summarize(&mut output_data, &text, stats);
        hash = hash_summary(&output_data, size, hash);
        repeat = repeat + 1;
    }
    println!("{}", hash);
    println!("{}", size);
}
