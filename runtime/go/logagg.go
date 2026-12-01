package main

import (
	"fmt"
	"os"
)

type Span struct {
	start int64
	size  int64
}

type Slot struct {
	name    Span
	hash    uint64
	minimum int64
	maximum int64
	total   int64
	count   int64
}

type Reading struct {
	end   int64
	value int64
}

func next_random(state uint64) uint64 {
	return ((state * 1664525) + 1013904223) & 4294967295
}

func fnv_offset() uint64 {
	return (uint64(0xcbf29ce4) << 32) | uint64(0x84222325)
}

func hash_byte(hash uint64, byte byte) uint64 {
	return (hash ^ uint64(byte)) * 1099511628211
}

func make_station_names(names []byte, stations []Span) {
	var prefixes string = "NorthSouthEast_West_Lake_Mount"
	var suffixes string = "brookfieldhavenstonewoods"
	var station int64 = 0
	var offset int64 = 0
	for station < 300 {
		var prefix int64 = (station % 6) * 5
		var suffix int64 = ((station / 6) % 5) * 5
		var start int64 = offset
		var i int64 = 0
		for i < 5 {
			var byte byte = prefixes[(prefix + i)]
			if byte != '_' {
				names[offset] = byte
				offset = offset + 1
			}
			i = i + 1
		}
		names[offset] = ' '
		offset = offset + 1
		i = 0
		for i < 5 {
			names[offset] = suffixes[(suffix + i)]
			offset = offset + 1
			i = i + 1
		}
		names[offset] = byte((65 + (station / 30)))
		offset = offset + 1
		stations[station] = Span{start, (offset - start)}
		station = station + 1
	}
}

func generate(data []byte, names []byte, stations []Span, lines int64) int64 {
	var state uint64 = 1812433253
	var offset int64 = 0
	var line int64 = 0
	for line < lines {
		state = next_random(state)
		var station Span = stations[int64(((state >> 8) % 300))]
		var i int64 = 0
		for i < station.size {
			data[offset] = names[(station.start + i)]
			offset = offset + 1
			i = i + 1
		}
		data[offset] = ';'
		offset = offset + 1
		state = next_random(state)
		var value int64 = int64(((state >> 8) % 1999)) - 999
		if value < 0 {
			data[offset] = '-'
			offset = offset + 1
			value = -value
		}
		if value >= 100 {
			data[offset] = byte((48 + (value / 100)))
			offset = offset + 1
		}
		data[offset] = byte((48 + ((value / 10) % 10)))
		data[(offset + 1)] = '.'
		data[(offset + 2)] = byte((48 + (value % 10)))
		data[(offset + 3)] = '\n'
		offset = offset + 4
		line = line + 1
	}
	return offset
}

func same_name(data []byte, left Span, right Span) bool {
	if left.size != right.size {
		return false
	}
	var i int64 = 0
	for i < left.size {
		if data[(left.start+i)] != data[(right.start+i)] {
			return false
		}
		i = i + 1
	}
	return true
}

func lookup(data []byte, slots []Slot, name Span, hash uint64) int64 {
	var index int64 = int64((hash & 1023))
	for slots[index].count != 0 {
		if (slots[index].hash == hash) && same_name(data, slots[index].name, name) {
			return index
		}
		index = (index + 1) & 1023
	}
	return index
}

func parse_temperature(data []byte, start int64) Reading {
	var index int64 = start
	var negative bool = data[index] == '-'
	if negative {
		index = index + 1
	}
	var whole int64 = int64(data[index]) - 48
	index = index + 1
	if data[index] != '.' {
		whole = ((whole * 10) + int64(data[index])) - 48
		index = index + 1
	}
	var value int64 = ((whole * 10) + int64(data[(index+1)])) - 48
	if negative {
		value = -value
	}
	return Reading{(index + 3), value}
}

func aggregate(data []byte, length_bytes int64, slots []Slot) {
	var index int64 = 0
	for index < length_bytes {
		var start int64 = index
		var hash uint64 = fnv_offset()
		for data[index] != ';' {
			hash = hash_byte(hash, data[index])
			index = index + 1
		}
		var name Span = Span{start, (index - start)}
		var reading Reading = parse_temperature(data, index+1)
		index = reading.end
		var slot int64 = lookup(data, slots, name, hash)
		var prior Slot = slots[slot]
		if prior.count == 0 {
			slots[slot] = Slot{name, hash, reading.value, reading.value, reading.value, 1}
		} else {
			if reading.value < prior.minimum {
				prior.minimum = reading.value
			}
			if reading.value > prior.maximum {
				prior.maximum = reading.value
			}
			prior.total = prior.total + reading.value
			prior.count = prior.count + 1
			slots[slot] = prior
		}
	}
}

func less_name(data []byte, left Span, right Span) bool {
	var i int64 = 0
	for (i < left.size) && (i < right.size) {
		var a byte = data[(left.start + i)]
		var b byte = data[(right.start + i)]
		if a != b {
			return a < b
		}
		i = i + 1
	}
	return left.size < right.size
}

func sort_stations(data []byte, slots []Slot, order []int64) int64 {
	var index int64 = 0
	var size int64 = 0
	for index < 1024 {
		if slots[index].count != 0 {
			var pos int64 = size
			for (pos > 0) && less_name(data, slots[index].name, slots[order[(pos-1)]].name) {
				order[pos] = order[(pos - 1)]
				pos = pos - 1
			}
			order[pos] = index
			size = size + 1
		}
		index = index + 1
	}
	return size
}

func hash_temperature(hash uint64, value int64) uint64 {
	var current uint64 = hash
	var magnitude int64 = value
	if magnitude < 0 {
		current = hash_byte(current, '-')
		magnitude = -magnitude
	}
	if magnitude >= 100 {
		current = hash_byte(current, byte((48 + (magnitude / 100))))
	}
	current = hash_byte(current, byte((48 + ((magnitude / 10) % 10))))
	current = hash_byte(current, '.')
	return hash_byte(current, byte((48 + (magnitude % 10))))
}

func render_summary(data []byte, slots []Slot, order []int64, size int64) uint64 {
	var hash uint64 = hash_byte(fnv_offset(), '{')
	var i int64 = 0
	for i < size {
		if i != 0 {
			hash = hash_byte(hash, ',')
			hash = hash_byte(hash, ' ')
		}
		var row Slot = slots[order[i]]
		var j int64 = 0
		for j < row.name.size {
			hash = hash_byte(hash, data[(row.name.start+j)])
			j = j + 1
		}
		hash = hash_byte(hash, '=')
		hash = hash_temperature(hash, row.minimum)
		hash = hash_byte(hash, '/')
		var offset int64 = row.count / 2
		if row.total < 0 {
			offset = -offset
		}
		hash = hash_temperature(hash, (row.total+offset)/row.count)
		hash = hash_byte(hash, '/')
		hash = hash_temperature(hash, row.maximum)
		i = i + 1
	}
	return hash_byte(hash, '}')
}

func main() {
	var lines int64 = 1250000 + int64(len(os.Args)-1)
	names := make([]byte, 3900)
	stations := make([]Span, 300)
	data := make([]byte, (lines * 20))
	slots := make([]Slot, 1024)
	order := make([]int64, 300)
	make_station_names(names, stations)
	var size int64 = generate(data, names, stations, lines)
	var pass_index int64 = 0
	for pass_index < 7 {
		aggregate(data, size, slots)
		pass_index = pass_index + 1
	}
	var station_count int64 = sort_stations(data, slots, order)
	fmt.Println(render_summary(data, slots, order, station_count))
}
