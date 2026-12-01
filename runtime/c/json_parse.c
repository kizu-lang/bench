#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#pragma STDC FP_CONTRACT OFF

typedef struct {
    const uint8_t *bytes;
    int64_t len;
} Literal;

#define LITERAL(text) ((Literal){(const uint8_t *)(text), sizeof(text) - 1})

typedef enum { JSON_NULL, JSON_BOOL, JSON_INT, JSON_FLOAT, JSON_STRING, JSON_ARRAY, JSON_OBJECT } Kind;

typedef struct {
    int64_t start;
    int64_t size;
} Span;

typedef struct {
    int64_t position;
    int64_t end;
    int64_t nodes;
    int64_t node_capacity;
    int64_t text_size;
    int64_t text_capacity;
} Cursor;

typedef struct {
    Kind kind;
    int64_t integer;
    double real;
} Number;

typedef struct {
    Kind kind;
    int64_t integer;
    double real;
    Span text;
    Span key;
    int64_t child;
    int64_t next;
} Node;

typedef struct {
    int64_t keys;
    int64_t depth;
    int64_t matches;
    int64_t cents;
    int64_t stock;
    Span example;
} Stats;

typedef struct {
    int64_t size;
} Output;

static uint64_t next_random(uint64_t state) {
    return ((state * 1664525) + 1013904223) & 4294967295;
}

static void put(uint8_t * data, Output * out, uint8_t byte) {
    data[out->size] = byte;
    out->size = out->size + 1;
}

static void append_text(uint8_t * data, Output * out, Literal literal) {
    int64_t i = 0;
    int64_t limit = literal.len;
    while (i < limit) {
        put(data, out, literal.bytes[i]);
        i = i + 1;
    }
}

static void append_key(uint8_t * data, Output * out, Literal key) {
    put(data, out, '"');
    append_text(data, out, key);
    put(data, out, '"');
    put(data, out, ':');
}

static void append_int(uint8_t * data, Output * out, int64_t value) {
    if (value >= 10) {
        append_int(data, out, value / 10);
    }
    put(data, out, (uint8_t)((48 + (value % 10))));
}

static int64_t generate(uint8_t * data, int64_t records) {
    Output out = (Output){.size = 0};
    uint64_t state = 2371611201;
    append_text(data, &out, LITERAL("{"));
    append_key(data, &out, LITERAL("catalog"));
    append_text(data, &out, LITERAL("["));
    int64_t i = 0;
    while (i < records) {
        if (i != 0) {
            append_text(data, &out, LITERAL(","));
            put(data, &out, '\n');
            append_text(data, &out, LITERAL(" "));
        }
        state = next_random(state);
        int64_t price = (int64_t)(((state >> 8) % 90000)) + 1000;
        state = next_random(state);
        int64_t stock = (int64_t)(((state >> 8) % 500));
        append_text(data, &out, LITERAL("{"));
        append_key(data, &out, LITERAL("sku"));
        append_int(data, &out, i + 1000);
        append_text(data, &out, LITERAL(","));
        append_key(data, &out, LITERAL("label"));
        put(data, &out, '"');
        append_text(data, &out, LITERAL("Caf"));
        put(data, &out, '\\');
        append_text(data, &out, LITERAL("u00e9 "));
        put(data, &out, '\\');
        put(data, &out, '"');
        append_text(data, &out, LITERAL("Series"));
        put(data, &out, '\\');
        put(data, &out, '"');
        append_text(data, &out, LITERAL(" "));
        put(data, &out, '\\');
        put(data, &out, '\\');
        append_text(data, &out, LITERAL(" warehouse"));
        put(data, &out, '\\');
        append_text(data, &out, LITERAL("nmodel "));
        append_int(data, &out, i % 1000);
        put(data, &out, '"');
        append_text(data, &out, LITERAL(","));
        append_key(data, &out, LITERAL("tag"));
        put(data, &out, '"');
        if ((stock % 3) == 0) {
            append_text(data, &out, LITERAL("outdoor"));
        } else {
            append_text(data, &out, LITERAL("indoor"));
        }
        put(data, &out, '"');
        append_text(data, &out, LITERAL(","));
        append_key(data, &out, LITERAL("active"));
        if ((stock % 5) == 0) {
            append_text(data, &out, LITERAL("false"));
        } else {
            append_text(data, &out, LITERAL("true"));
        }
        append_text(data, &out, LITERAL(","));
        append_key(data, &out, LITERAL("price"));
        append_int(data, &out, price / 100);
        put(data, &out, '.');
        put(data, &out, (uint8_t)((48 + ((price / 10) % 10))));
        put(data, &out, (uint8_t)((48 + (price % 10))));
        append_text(data, &out, LITERAL(","));
        append_key(data, &out, LITERAL("availability"));
        append_text(data, &out, LITERAL("{"));
        append_key(data, &out, LITERAL("stock"));
        append_int(data, &out, stock);
        append_text(data, &out, LITERAL(","));
        append_key(data, &out, LITERAL("bins"));
        append_text(data, &out, LITERAL("[1,3,-2]},"));
        append_key(data, &out, LITERAL("metrics"));
        append_text(data, &out, LITERAL("[1.25e-2,2E+1,null],"));
        append_key(data, &out, LITERAL("related"));
        append_text(data, &out, LITERAL("[]}"));
        i = i + 1;
    }
    append_text(data, &out, LITERAL("],"));
    append_key(data, &out, LITERAL("version"));
    append_text(data, &out, LITERAL("2,"));
    append_key(data, &out, LITERAL("meta"));
    append_text(data, &out, LITERAL("{}}"));
    return out.size;
}

static uint8_t peek(const uint8_t * data, const Cursor * cursor) {
    if (cursor->position == cursor->end) {
        return 0;
    }
    return data[cursor->position];
}

static uint8_t take(const uint8_t * data, Cursor * cursor) {
    if (cursor->position == cursor->end) {
        abort();
    }
    uint8_t byte = data[cursor->position];
    cursor->position = cursor->position + 1;
    return byte;
}

static void expect(const uint8_t * data, Cursor * cursor, uint8_t expected) {
    if (take(data, cursor) != expected) {
        abort();
    }
}

static void whitespace(const uint8_t * data, Cursor * cursor) {
    while (cursor->position < cursor->end) {
        uint8_t byte = data[cursor->position];
        if ((byte != ' ') && (byte != '\n') && (byte != '\r') && (byte != '\t')) {
            return;
        }
        cursor->position = cursor->position + 1;
    }
}

static void keyword(const uint8_t * data, Cursor * cursor, Literal literal) {
    int64_t i = 0;
    int64_t limit = literal.len;
    while (i < limit) {
        expect(data, cursor, literal.bytes[i]);
        i = i + 1;
    }
}

static bool digit(uint8_t byte) {
    return (byte >= '0') && (byte <= '9');
}

static int64_t hex_digit(uint8_t byte) {
    if (digit(byte)) {
        return (int64_t)(byte) - 48;
    }
    if ((byte >= 'a') && (byte <= 'f')) {
        return (int64_t)(byte) - 87;
    }
    if ((byte >= 'A') && (byte <= 'F')) {
        return (int64_t)(byte) - 55;
    }
    abort();
}

static int64_t hex_quad(const uint8_t * data, Cursor * cursor) {
    int64_t value = 0;
    int64_t i = 0;
    while (i < 4) {
        value = (value << 4) | hex_digit(take(data, cursor));
        i = i + 1;
    }
    return value;
}

static int64_t escape_scalar(const uint8_t * data, Cursor * cursor) {
    uint8_t byte = take(data, cursor);
    if ((byte == '"') || (byte == '\\') || (byte == '/')) {
        return (int64_t)(byte);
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
        abort();
    }
    int64_t value = hex_quad(data, cursor);
    if ((value >= 55296) && (value <= 56319)) {
        expect(data, cursor, '\\');
        expect(data, cursor, 'u');
        int64_t low = hex_quad(data, cursor);
        if ((low < 56320) || (low > 57343)) {
            abort();
        }
        return (65536 + ((value - 55296) << 10)) + (low - 56320);
    }
    if ((value >= 56320) && (value <= 57343)) {
        abort();
    }
    return value;
}

static int64_t utf8_scalar(const uint8_t * data, Cursor * cursor, uint8_t first) {
    int64_t length_bytes = 0;
    int64_t value = 0;
    int64_t minimum = 0;
    if ((first >= 194) && (first <= 223)) {
        length_bytes = 1;
        value = (int64_t)((first & 31));
        minimum = 128;
    } else {
        if ((first >= 224) && (first <= 239)) {
            length_bytes = 2;
            value = (int64_t)((first & 15));
            minimum = 2048;
        } else {
            if ((first < 240) || (first > 244)) {
                abort();
            }
            length_bytes = 3;
            value = (int64_t)((first & 7));
            minimum = 65536;
        }
    }
    int64_t i = 0;
    while (i < length_bytes) {
        uint8_t byte = take(data, cursor);
        if ((byte & 192) != 128) {
            abort();
        }
        value = (value << 6) | (int64_t)((byte & 63));
        i = i + 1;
    }
    if ((value < minimum) || (value > 1114111) || ((value >= 55296) && (value <= 57343))) {
        abort();
    }
    return value;
}

static void store_utf8(uint8_t * text, Cursor * cursor, int64_t scalar) {
    int64_t index = cursor->text_size;
    if ((index + 4) > cursor->text_capacity) {
        abort();
    }
    if (scalar < 128) {
        text[index] = (uint8_t)(scalar);
        cursor->text_size = index + 1;
        return;
    }
    if (scalar < 2048) {
        text[index] = (uint8_t)((192 | (scalar >> 6)));
        index = index + 1;
    } else {
        if (scalar < 65536) {
            text[index] = (uint8_t)((224 | (scalar >> 12)));
        } else {
            text[index] = (uint8_t)((240 | (scalar >> 18)));
            text[(index + 1)] = (uint8_t)((128 | ((scalar >> 12) & 63)));
            index = index + 1;
        }
        text[(index + 1)] = (uint8_t)((128 | ((scalar >> 6) & 63)));
        index = index + 2;
    }
    text[index] = (uint8_t)((128 | (scalar & 63)));
    cursor->text_size = index + 1;
}

static Span parse_string(const uint8_t * data, uint8_t * text, Cursor * cursor) {
    expect(data, cursor, '"');
    int64_t start = cursor->text_size;
    while (true) {
        uint8_t byte = take(data, cursor);
        if (byte == '"') {
            break;
        }
        if (byte < 32) {
            abort();
        }
        int64_t scalar = (int64_t)(byte);
        if (byte == '\\') {
            scalar = escape_scalar(data, cursor);
        } else {
            if (byte >= 128) {
                scalar = utf8_scalar(data, cursor, byte);
            }
        }
        store_utf8(text, cursor, scalar);
    }
    return (Span){.start = start, .size = (cursor->text_size - start)};
}

static double decimal_scale(double value, int64_t exponent) {
    double result = value;
    int64_t remaining = exponent;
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

static Number parse_number(const uint8_t * data, Cursor * cursor) {
    bool negative = peek(data, cursor) == '-';
    if (negative) {
        cursor->position = cursor->position + 1;
    }
    uint8_t first = peek(data, cursor);
    if (!digit(first)) {
        abort();
    }
    int64_t integer = 0;
    double real = 0.0;
    bool fits = true;
    int64_t last_digit = 7;
    if (negative) {
        last_digit = 8;
    }
    if (first == '0') {
        cursor->position = cursor->position + 1;
    } else {
        while (digit(peek(data, cursor))) {
            int64_t d = (int64_t)(take(data, cursor)) - 48;
            real = (real * 10.0) + (double)(d);
            if (fits) {
                if ((integer < (-922337203685477580)) || ((integer == (-922337203685477580)) && (d > last_digit))) {
                    fits = false;
                } else {
                    integer = (integer * 10) - d;
                }
            }
        }
    }
    bool is_float = false;
    if (peek(data, cursor) == '.') {
        is_float = true;
        cursor->position = cursor->position + 1;
        if (!digit(peek(data, cursor))) {
            abort();
        }
        double factor = 0.1;
        while (digit(peek(data, cursor))) {
            double d = (double)(((int64_t)(take(data, cursor)) - 48));
            real = real + (d * factor);
            factor = factor / 10.0;
        }
    }
    uint8_t marker = peek(data, cursor);
    if ((marker == 'e') || (marker == 'E')) {
        is_float = true;
        cursor->position = cursor->position + 1;
        uint8_t sign = peek(data, cursor);
        if ((sign == '-') || (sign == '+')) {
            cursor->position = cursor->position + 1;
        }
        if (!digit(peek(data, cursor))) {
            abort();
        }
        int64_t exponent = 0;
        while (digit(peek(data, cursor))) {
            int64_t d = (int64_t)(take(data, cursor)) - 48;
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
        if ((real > 1.7976931348623157e+308) || (real < (-1.7976931348623157e+308))) {
            abort();
        }
        return (Number){.kind = JSON_FLOAT, .integer = 0, .real = real};
    }
    if (!fits) {
        abort();
    }
    if (!negative) {
        integer = -integer;
    }
    return (Number){.kind = JSON_INT, .integer = integer, .real = 0.0};
}

static int64_t parse_value(const uint8_t * data, Node * nodes, uint8_t * text, Cursor * cursor, Span key, int64_t depth) {
    if ((depth > 128) || (cursor->nodes == cursor->node_capacity)) {
        abort();
    }
    whitespace(data, cursor);
    uint8_t token = peek(data, cursor);
    int64_t index = cursor->nodes;
    cursor->nodes = index + 1;
    Node node = (Node){.kind = JSON_NULL, .integer = 0, .real = 0.0, .text = (Span){.start = 0, .size = 0}, .key = key, .child = (-1), .next = (-1)};
    if ((token == '{') || (token == '[')) {
        cursor->position = cursor->position + 1;
        uint8_t end = ']';
        node.kind = JSON_ARRAY;
        if (token == '{') {
            end = '}';
            node.kind = JSON_OBJECT;
        }
        whitespace(data, cursor);
        if (peek(data, cursor) != end) {
            int64_t previous = -1;
            while (true) {
                Span child_key = (Span){.start = 0, .size = 0};
                if (node.kind == JSON_OBJECT) {
                    child_key = parse_string(data, text, cursor);
                    whitespace(data, cursor);
                    expect(data, cursor, ':');
                }
                int64_t child = parse_value(data, nodes, text, cursor, child_key, depth + 1);
                if (previous < 0) {
                    node.child = child;
                } else {
                    nodes[previous].next = child;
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
        node.kind = JSON_STRING;
        node.text = parse_string(data, text, cursor);
    }
    if (token == 'n') {
        keyword(data, cursor, LITERAL("null"));
    }
    if (token == 't') {
        keyword(data, cursor, LITERAL("true"));
        node.kind = JSON_BOOL;
        node.integer = 1;
    }
    if (token == 'f') {
        keyword(data, cursor, LITERAL("false"));
        node.kind = JSON_BOOL;
    }
    if ((token == '-') || digit(token)) {
        Number number = parse_number(data, cursor);
        node.kind = number.kind;
        node.integer = number.integer;
        node.real = number.real;
    }
    if ((node.kind == JSON_NULL) && (token != 'n')) {
        abort();
    }
    nodes[index] = node;
    return index;
}

static bool equals(const uint8_t * text, Span span, Literal literal) {
    if (span.size != literal.len) {
        return false;
    }
    int64_t i = 0;
    while (i < span.size) {
        if (text[(span.start + i)] != literal.bytes[i]) {
            return false;
        }
        i = i + 1;
    }
    return true;
}

static void query(const Node * nodes, const uint8_t * text, int64_t index, int64_t depth, Stats * stats) {
    if (depth > stats->depth) {
        stats->depth = depth;
    }
    Node node = nodes[index];
    bool active = false;
    bool outdoor = false;
    int64_t price = 0;
    Span label = (Span){.start = 0, .size = 0};
    int64_t child = node.child;
    while (child >= 0) {
        Node entry = nodes[child];
        if (node.kind == JSON_OBJECT) {
            stats->keys = stats->keys + 1;
            if ((entry.kind == JSON_BOOL) && equals(text, entry.key, LITERAL("active"))) {
                active = entry.integer == 1;
            }
            if (entry.kind == JSON_STRING) {
                if (equals(text, entry.key, LITERAL("tag"))) {
                    outdoor = equals(text, entry.text, LITERAL("outdoor"));
                }
                if (equals(text, entry.key, LITERAL("label"))) {
                    label = entry.text;
                }
            }
            if ((entry.kind == JSON_FLOAT) && equals(text, entry.key, LITERAL("price"))) {
                price = (int64_t)(((entry.real * 100.0) + 0.5));
            }
            if ((entry.kind == JSON_INT) && equals(text, entry.key, LITERAL("stock"))) {
                stats->stock = stats->stock + entry.integer;
            }
        }
        query(nodes, text, child, depth + 1, stats);
        child = entry.next;
    }
    if (active && outdoor) {
        if (stats->matches == 0) {
            stats->example = label;
        }
        stats->matches = stats->matches + 1;
        stats->cents = stats->cents + price;
    }
}

static void append_escaped(uint8_t * data, Output * out, const uint8_t * text, Span span) {
    const uint8_t hex[] = "0123456789abcdef";
    put(data, out, '"');
    int64_t i = 0;
    while (i < span.size) {
        uint8_t byte = text[(span.start + i)];
        if (byte < 32) {
            put(data, out, '\\');
            append_text(data, out, LITERAL("u00"));
            put(data, out, hex[(int64_t)((byte >> 4))]);
            put(data, out, hex[(int64_t)((byte & 15))]);
        } else {
            if ((byte == '"') || (byte == '\\')) {
                put(data, out, '\\');
            }
            put(data, out, byte);
        }
        i = i + 1;
    }
    put(data, out, '"');
}

static int64_t summarize(uint8_t * data, const uint8_t * text, Stats stats) {
    Output out = (Output){.size = 0};
    append_text(data, &out, LITERAL("{"));
    append_key(data, &out, LITERAL("keys"));
    append_int(data, &out, stats.keys);
    append_text(data, &out, LITERAL(","));
    append_key(data, &out, LITERAL("depth"));
    append_int(data, &out, stats.depth);
    append_text(data, &out, LITERAL(","));
    append_key(data, &out, LITERAL("activeOutdoor"));
    append_int(data, &out, stats.matches);
    append_text(data, &out, LITERAL(","));
    append_key(data, &out, LITERAL("outdoorCents"));
    append_int(data, &out, stats.cents);
    append_text(data, &out, LITERAL(","));
    append_key(data, &out, LITERAL("totalStock"));
    append_int(data, &out, stats.stock);
    append_text(data, &out, LITERAL(","));
    append_key(data, &out, LITERAL("example"));
    append_escaped(data, &out, text, stats.example);
    put(data, &out, '}');
    return out.size;
}

static uint64_t hash_summary(const uint8_t * data, int64_t size, uint64_t hash) {
    uint64_t result = hash;
    int64_t i = 0;
    while (i < size) {
        result = (result ^ (uint64_t)(data[i])) * 1099511628211;
        i = i + 1;
    }
    return result;
}

int main(int argc, char **argv) {
    int64_t records = 75000 + (argc - 1);
    uint8_t *input_data = calloc((size_t)(((records * 300) + 64)), sizeof(*input_data));
    if (input_data == NULL) abort();
    Node *nodes = calloc((size_t)(((records * 20) + 8)), sizeof(*nodes));
    if (nodes == NULL) abort();
    uint8_t *text = calloc((size_t)(((records * 100) + 64)), sizeof(*text));
    if (text == NULL) abort();
    uint8_t *output_data = calloc((size_t)(512), sizeof(*output_data));
    if (output_data == NULL) abort();
    int64_t bytes_in = generate(input_data, records);
    uint64_t hash = ((uint64_t)(0xcbf29ce4) << 32) | (uint64_t)(0x84222325);
    int64_t repeat = 0;
    int64_t size = 0;
    while (repeat < 7) {
        Cursor cursor = (Cursor){.position = 0, .end = bytes_in, .nodes = 0, .node_capacity = ((records * 20) + 8), .text_size = 0, .text_capacity = ((records * 100) + 64)};
        int64_t root = parse_value(input_data, nodes, text, &cursor, (Span){.start = 0, .size = 0}, 0);
        whitespace(input_data, &cursor);
        if (cursor.position != bytes_in) {
            abort();
        }
        Stats stats = (Stats){0};
        query(nodes, text, root, 0, &stats);
        size = summarize(output_data, text, stats);
        hash = hash_summary(output_data, size, hash);
        repeat = repeat + 1;
    }
    printf("%llu\n", (unsigned long long)(hash));
    printf("%lld\n", (long long)(size));
    free(output_data);
    free(text);
    free(nodes);
    free(input_data);
    return 0;
}
