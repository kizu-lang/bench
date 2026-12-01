package main

import (
	"fmt"
	"os"
)

type Kind uint8

const (
	kindNull Kind = iota
	kindBool
	kindInt
	kindFloat
	kindString
	kindArray
	kindObject
)

type Span struct {
	start int64
	size  int64
}

type Cursor struct {
	position      int64
	end           int64
	nodes         int64
	node_capacity int64
	text_size     int64
	text_capacity int64
}

type Number struct {
	kind    Kind
	integer int64
	real    float64
}

type Node struct {
	kind    Kind
	integer int64
	real    float64
	text    Span
	key     Span
	child   int64
	next    int64
}

type Stats struct {
	keys    int64
	depth   int64
	matches int64
	cents   int64
	stock   int64
	example Span
}

type Output struct {
	size int64
}

func next_random(state uint64) uint64 {
	return ((state * 1664525) + 1013904223) & 4294967295
}

func put(data []byte, out *Output, byte byte) {
	data[out.size] = byte
	out.size = out.size + 1
}

func append_text(data []byte, out *Output, literal string) {
	var i int64 = 0
	var limit int64 = int64(len(literal))
	for i < limit {
		put(data, out, literal[i])
		i = i + 1
	}
}

func append_key(data []byte, out *Output, key string) {
	put(data, out, '"')
	append_text(data, out, key)
	put(data, out, '"')
	put(data, out, ':')
}

func append_int(data []byte, out *Output, value int64) {
	if value >= 10 {
		append_int(data, out, value/10)
	}
	put(data, out, byte((48 + (value % 10))))
}

func generate(data []byte, records int64) int64 {
	var out Output = Output{0}
	var state uint64 = 2371611201
	append_text(data, &out, "{")
	append_key(data, &out, "catalog")
	append_text(data, &out, "[")
	var i int64 = 0
	for i < records {
		if i != 0 {
			append_text(data, &out, ",")
			put(data, &out, '\n')
			append_text(data, &out, " ")
		}
		state = next_random(state)
		var price int64 = int64(((state >> 8) % 90000)) + 1000
		state = next_random(state)
		var stock int64 = int64(((state >> 8) % 500))
		append_text(data, &out, "{")
		append_key(data, &out, "sku")
		append_int(data, &out, i+1000)
		append_text(data, &out, ",")
		append_key(data, &out, "label")
		put(data, &out, '"')
		append_text(data, &out, "Caf")
		put(data, &out, '\\')
		append_text(data, &out, "u00e9 ")
		put(data, &out, '\\')
		put(data, &out, '"')
		append_text(data, &out, "Series")
		put(data, &out, '\\')
		put(data, &out, '"')
		append_text(data, &out, " ")
		put(data, &out, '\\')
		put(data, &out, '\\')
		append_text(data, &out, " warehouse")
		put(data, &out, '\\')
		append_text(data, &out, "nmodel ")
		append_int(data, &out, i%1000)
		put(data, &out, '"')
		append_text(data, &out, ",")
		append_key(data, &out, "tag")
		put(data, &out, '"')
		if (stock % 3) == 0 {
			append_text(data, &out, "outdoor")
		} else {
			append_text(data, &out, "indoor")
		}
		put(data, &out, '"')
		append_text(data, &out, ",")
		append_key(data, &out, "active")
		if (stock % 5) == 0 {
			append_text(data, &out, "false")
		} else {
			append_text(data, &out, "true")
		}
		append_text(data, &out, ",")
		append_key(data, &out, "price")
		append_int(data, &out, price/100)
		put(data, &out, '.')
		put(data, &out, byte((48 + ((price / 10) % 10))))
		put(data, &out, byte((48 + (price % 10))))
		append_text(data, &out, ",")
		append_key(data, &out, "availability")
		append_text(data, &out, "{")
		append_key(data, &out, "stock")
		append_int(data, &out, stock)
		append_text(data, &out, ",")
		append_key(data, &out, "bins")
		append_text(data, &out, "[1,3,-2]},")
		append_key(data, &out, "metrics")
		append_text(data, &out, "[1.25e-2,2E+1,null],")
		append_key(data, &out, "related")
		append_text(data, &out, "[]}")
		i = i + 1
	}
	append_text(data, &out, "],")
	append_key(data, &out, "version")
	append_text(data, &out, "2,")
	append_key(data, &out, "meta")
	append_text(data, &out, "{}}")
	return out.size
}

func peek(data []byte, cursor *Cursor) byte {
	if cursor.position == cursor.end {
		return 0
	}
	return data[cursor.position]
}

func take(data []byte, cursor *Cursor) byte {
	if cursor.position == cursor.end {
		panic("invalid benchmark data")
	}
	var byte byte = data[cursor.position]
	cursor.position = cursor.position + 1
	return byte
}

func expect(data []byte, cursor *Cursor, expected byte) {
	if take(data, cursor) != expected {
		panic("invalid benchmark data")
	}
}

func whitespace(data []byte, cursor *Cursor) {
	for cursor.position < cursor.end {
		var byte byte = data[cursor.position]
		if (byte != ' ') && (byte != '\n') && (byte != '\r') && (byte != '\t') {
			return
		}
		cursor.position = cursor.position + 1
	}
}

func keyword(data []byte, cursor *Cursor, literal string) {
	var i int64 = 0
	var limit int64 = int64(len(literal))
	for i < limit {
		expect(data, cursor, literal[i])
		i = i + 1
	}
}

func digit(byte byte) bool {
	return (byte >= '0') && (byte <= '9')
}

func hex_digit(byte byte) int64 {
	if digit(byte) {
		return int64(byte) - 48
	}
	if (byte >= 'a') && (byte <= 'f') {
		return int64(byte) - 87
	}
	if (byte >= 'A') && (byte <= 'F') {
		return int64(byte) - 55
	}
	panic("invalid benchmark data")
}

func hex_quad(data []byte, cursor *Cursor) int64 {
	var value int64 = 0
	var i int64 = 0
	for i < 4 {
		value = (value << 4) | hex_digit(take(data, cursor))
		i = i + 1
	}
	return value
}

func escape_scalar(data []byte, cursor *Cursor) int64 {
	var byte byte = take(data, cursor)
	if (byte == '"') || (byte == '\\') || (byte == '/') {
		return int64(byte)
	}
	if byte == 'b' {
		return 8
	}
	if byte == 'f' {
		return 12
	}
	if byte == 'n' {
		return 10
	}
	if byte == 'r' {
		return 13
	}
	if byte == 't' {
		return 9
	}
	if byte != 'u' {
		panic("invalid benchmark data")
	}
	var value int64 = hex_quad(data, cursor)
	if (value >= 55296) && (value <= 56319) {
		expect(data, cursor, '\\')
		expect(data, cursor, 'u')
		var low int64 = hex_quad(data, cursor)
		if (low < 56320) || (low > 57343) {
			panic("invalid benchmark data")
		}
		return (65536 + ((value - 55296) << 10)) + (low - 56320)
	}
	if (value >= 56320) && (value <= 57343) {
		panic("invalid benchmark data")
	}
	return value
}

func utf8_scalar(data []byte, cursor *Cursor, first byte) int64 {
	var length_bytes int64 = 0
	var value int64 = 0
	var minimum int64 = 0
	if (first >= 194) && (first <= 223) {
		length_bytes = 1
		value = int64((first & 31))
		minimum = 128
	} else {
		if (first >= 224) && (first <= 239) {
			length_bytes = 2
			value = int64((first & 15))
			minimum = 2048
		} else {
			if (first < 240) || (first > 244) {
				panic("invalid benchmark data")
			}
			length_bytes = 3
			value = int64((first & 7))
			minimum = 65536
		}
	}
	var i int64 = 0
	for i < length_bytes {
		var byte byte = take(data, cursor)
		if (byte & 192) != 128 {
			panic("invalid benchmark data")
		}
		value = (value << 6) | int64((byte & 63))
		i = i + 1
	}
	if (value < minimum) || (value > 1114111) || ((value >= 55296) && (value <= 57343)) {
		panic("invalid benchmark data")
	}
	return value
}

func store_utf8(text []byte, cursor *Cursor, scalar int64) {
	var index int64 = cursor.text_size
	if (index + 4) > cursor.text_capacity {
		panic("invalid benchmark data")
	}
	if scalar < 128 {
		text[index] = byte(scalar)
		cursor.text_size = index + 1
		return
	}
	if scalar < 2048 {
		text[index] = byte((192 | (scalar >> 6)))
		index = index + 1
	} else {
		if scalar < 65536 {
			text[index] = byte((224 | (scalar >> 12)))
		} else {
			text[index] = byte((240 | (scalar >> 18)))
			text[(index + 1)] = byte((128 | ((scalar >> 12) & 63)))
			index = index + 1
		}
		text[(index + 1)] = byte((128 | ((scalar >> 6) & 63)))
		index = index + 2
	}
	text[index] = byte((128 | (scalar & 63)))
	cursor.text_size = index + 1
}

func parse_string(data []byte, text []byte, cursor *Cursor) Span {
	expect(data, cursor, '"')
	var start int64 = cursor.text_size
	for {
		var byte byte = take(data, cursor)
		if byte == '"' {
			break
		}
		if byte < 32 {
			panic("invalid benchmark data")
		}
		var scalar int64 = int64(byte)
		if byte == '\\' {
			scalar = escape_scalar(data, cursor)
		} else {
			if byte >= 128 {
				scalar = utf8_scalar(data, cursor, byte)
			}
		}
		store_utf8(text, cursor, scalar)
	}
	return Span{start, (cursor.text_size - start)}
}

func decimal_scale(value float64, exponent int64) float64 {
	var result float64 = value
	var remaining int64 = exponent
	for remaining > 0 {
		result = float64(result * 10.0)
		remaining = remaining - 1
	}
	for remaining < 0 {
		result = result / 10.0
		remaining = remaining + 1
	}
	return result
}

func parse_number(data []byte, cursor *Cursor) Number {
	var negative bool = peek(data, cursor) == '-'
	if negative {
		cursor.position = cursor.position + 1
	}
	var first byte = peek(data, cursor)
	if !digit(first) {
		panic("invalid benchmark data")
	}
	var integer int64 = 0
	var real float64 = float64(0.0)
	var fits bool = true
	var last_digit int64 = 7
	if negative {
		last_digit = 8
	}
	if first == '0' {
		cursor.position = cursor.position + 1
	} else {
		for digit(peek(data, cursor)) {
			var d int64 = int64(take(data, cursor)) - 48
			real = float64(real*10.0) + float64(d)
			if fits {
				if (integer < (-922337203685477580)) || ((integer == (-922337203685477580)) && (d > last_digit)) {
					fits = false
				} else {
					integer = (integer * 10) - d
				}
			}
		}
	}
	var is_float bool = false
	if peek(data, cursor) == '.' {
		is_float = true
		cursor.position = cursor.position + 1
		if !digit(peek(data, cursor)) {
			panic("invalid benchmark data")
		}
		var factor float64 = float64(0.1)
		for digit(peek(data, cursor)) {
			var d float64 = float64((int64(take(data, cursor)) - 48))
			real = real + float64(d*factor)
			factor = factor / 10.0
		}
	}
	var marker byte = peek(data, cursor)
	if (marker == 'e') || (marker == 'E') {
		is_float = true
		cursor.position = cursor.position + 1
		var sign byte = peek(data, cursor)
		if (sign == '-') || (sign == '+') {
			cursor.position = cursor.position + 1
		}
		if !digit(peek(data, cursor)) {
			panic("invalid benchmark data")
		}
		var exponent int64 = 0
		for digit(peek(data, cursor)) {
			var d int64 = int64(take(data, cursor)) - 48
			if exponent < 1000 {
				exponent = (exponent * 10) + d
			}
		}
		if sign == '-' {
			exponent = -exponent
		}
		if real != 0.0 {
			real = decimal_scale(real, exponent)
		}
	}
	if is_float {
		if negative {
			real = -real
		}
		if (real > 1.7976931348623157e+308) || (real < (-1.7976931348623157e+308)) {
			panic("invalid benchmark data")
		}
		return Number{kindFloat, 0, real}
	}
	if !fits {
		panic("invalid benchmark data")
	}
	if !negative {
		integer = -integer
	}
	return Number{kindInt, integer, 0.0}
}

func parse_value(data []byte, nodes []Node, text []byte, cursor *Cursor, key Span, depth int64) int64 {
	if (depth > 128) || (cursor.nodes == cursor.node_capacity) {
		panic("invalid benchmark data")
	}
	whitespace(data, cursor)
	var token byte = peek(data, cursor)
	var index int64 = cursor.nodes
	cursor.nodes = index + 1
	var node Node = Node{kindNull, 0, 0.0, Span{0, 0}, key, (-1), (-1)}
	if (token == '{') || (token == '[') {
		cursor.position = cursor.position + 1
		var end byte = ']'
		node.kind = kindArray
		if token == '{' {
			end = '}'
			node.kind = kindObject
		}
		whitespace(data, cursor)
		if peek(data, cursor) != end {
			var previous int64 = -1
			for {
				var child_key Span = Span{0, 0}
				if node.kind == kindObject {
					child_key = parse_string(data, text, cursor)
					whitespace(data, cursor)
					expect(data, cursor, ':')
				}
				var child int64 = parse_value(data, nodes, text, cursor, child_key, depth+1)
				if previous < 0 {
					node.child = child
				} else {
					nodes[previous].next = child
				}
				previous = child
				whitespace(data, cursor)
				if peek(data, cursor) == end {
					break
				}
				expect(data, cursor, ',')
				whitespace(data, cursor)
			}
		}
		expect(data, cursor, end)
	}
	if token == '"' {
		node.kind = kindString
		node.text = parse_string(data, text, cursor)
	}
	if token == 'n' {
		keyword(data, cursor, "null")
	}
	if token == 't' {
		keyword(data, cursor, "true")
		node.kind = kindBool
		node.integer = 1
	}
	if token == 'f' {
		keyword(data, cursor, "false")
		node.kind = kindBool
	}
	if (token == '-') || digit(token) {
		var number Number = parse_number(data, cursor)
		node.kind = number.kind
		node.integer = number.integer
		node.real = number.real
	}
	if (node.kind == kindNull) && (token != 'n') {
		panic("invalid benchmark data")
	}
	nodes[index] = node
	return index
}

func equals(text []byte, span Span, literal string) bool {
	if span.size != int64(len(literal)) {
		return false
	}
	var i int64 = 0
	for i < span.size {
		if text[(span.start+i)] != literal[i] {
			return false
		}
		i = i + 1
	}
	return true
}

func query(nodes []Node, text []byte, index int64, depth int64, stats *Stats) {
	if depth > stats.depth {
		stats.depth = depth
	}
	var node Node = nodes[index]
	var active bool = false
	var outdoor bool = false
	var price int64 = 0
	var label Span = Span{0, 0}
	var child int64 = node.child
	for child >= 0 {
		var entry Node = nodes[child]
		if node.kind == kindObject {
			stats.keys = stats.keys + 1
			if (entry.kind == kindBool) && equals(text, entry.key, "active") {
				active = entry.integer == 1
			}
			if entry.kind == kindString {
				if equals(text, entry.key, "tag") {
					outdoor = equals(text, entry.text, "outdoor")
				}
				if equals(text, entry.key, "label") {
					label = entry.text
				}
			}
			if (entry.kind == kindFloat) && equals(text, entry.key, "price") {
				price = int64((float64(entry.real*100.0) + 0.5))
			}
			if (entry.kind == kindInt) && equals(text, entry.key, "stock") {
				stats.stock = stats.stock + entry.integer
			}
		}
		query(nodes, text, child, depth+1, stats)
		child = entry.next
	}
	if active && outdoor {
		if stats.matches == 0 {
			stats.example = label
		}
		stats.matches = stats.matches + 1
		stats.cents = stats.cents + price
	}
}

func append_escaped(data []byte, out *Output, text []byte, span Span) {
	var hex string = "0123456789abcdef"
	put(data, out, '"')
	var i int64 = 0
	for i < span.size {
		var byte byte = text[(span.start + i)]
		if byte < 32 {
			put(data, out, '\\')
			append_text(data, out, "u00")
			put(data, out, hex[int64((byte>>4))])
			put(data, out, hex[int64((byte&15))])
		} else {
			if (byte == '"') || (byte == '\\') {
				put(data, out, '\\')
			}
			put(data, out, byte)
		}
		i = i + 1
	}
	put(data, out, '"')
}

func summarize(data []byte, text []byte, stats Stats) int64 {
	var out Output = Output{0}
	append_text(data, &out, "{")
	append_key(data, &out, "keys")
	append_int(data, &out, stats.keys)
	append_text(data, &out, ",")
	append_key(data, &out, "depth")
	append_int(data, &out, stats.depth)
	append_text(data, &out, ",")
	append_key(data, &out, "activeOutdoor")
	append_int(data, &out, stats.matches)
	append_text(data, &out, ",")
	append_key(data, &out, "outdoorCents")
	append_int(data, &out, stats.cents)
	append_text(data, &out, ",")
	append_key(data, &out, "totalStock")
	append_int(data, &out, stats.stock)
	append_text(data, &out, ",")
	append_key(data, &out, "example")
	append_escaped(data, &out, text, stats.example)
	put(data, &out, '}')
	return out.size
}

func hash_summary(data []byte, size int64, hash uint64) uint64 {
	var result uint64 = hash
	var i int64 = 0
	for i < size {
		result = (result ^ uint64(data[i])) * 1099511628211
		i = i + 1
	}
	return result
}

func main() {
	var records int64 = 75000 + int64(len(os.Args)-1)
	input_data := make([]byte, ((records * 300) + 64))
	nodes := make([]Node, ((records * 20) + 8))
	text := make([]byte, ((records * 100) + 64))
	output_data := make([]byte, 512)
	var bytes_in int64 = generate(input_data, records)
	var hash uint64 = (uint64(0xcbf29ce4) << 32) | uint64(0x84222325)
	var repeat int64 = 0
	var size int64 = 0
	for repeat < 7 {
		var cursor Cursor = Cursor{0, bytes_in, 0, ((records * 20) + 8), 0, ((records * 100) + 64)}
		var root int64 = parse_value(input_data, nodes, text, &cursor, Span{0, 0}, 0)
		whitespace(input_data, &cursor)
		if cursor.position != bytes_in {
			panic("invalid benchmark data")
		}
		var stats Stats = Stats{}
		query(nodes, text, root, 0, &stats)
		size = summarize(output_data, text, stats)
		hash = hash_summary(output_data, size, hash)
		repeat = repeat + 1
	}
	fmt.Println(hash)
	fmt.Println(size)
}
