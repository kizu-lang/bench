#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

typedef struct {
    int64_t start;
    int64_t size;
} Span;

typedef struct {
    Span name;
    uint64_t hash;
    int64_t minimum;
    int64_t maximum;
    int64_t total;
    int64_t count;
} Slot;

typedef struct {
    int64_t end;
    int64_t value;
} Reading;

static uint64_t next_random(uint64_t state) {
    return ((state * 1664525) + 1013904223) & 4294967295;
}

static uint64_t fnv_offset(void) {
    return ((uint64_t)(0xcbf29ce4) << 32) | (uint64_t)(0x84222325);
}

static uint64_t hash_byte(uint64_t hash, uint8_t byte) {
    return (hash ^ (uint64_t)(byte)) * 1099511628211;
}

static void make_station_names(uint8_t * names, Span * stations) {
    const char * prefixes = "NorthSouthEast_West_Lake_Mount";
    const char * suffixes = "brookfieldhavenstonewoods";
    int64_t station = 0;
    int64_t offset = 0;
    while (station < 300) {
        int64_t prefix = (station % 6) * 5;
        int64_t suffix = ((station / 6) % 5) * 5;
        int64_t start = offset;
        int64_t i = 0;
        while (i < 5) {
            uint8_t byte = prefixes[(prefix + i)];
            if (byte != '_') {
                names[offset] = byte;
                offset = offset + 1;
            }
            i = i + 1;
        }
        names[offset] = ' ';
        offset = offset + 1;
        i = 0;
        while (i < 5) {
            names[offset] = suffixes[(suffix + i)];
            offset = offset + 1;
            i = i + 1;
        }
        names[offset] = (uint8_t)((65 + (station / 30)));
        offset = offset + 1;
        stations[station] = (Span){.start = start, .size = (offset - start)};
        station = station + 1;
    }
}

static int64_t generate(uint8_t * data, const uint8_t * names, const Span * stations, int64_t lines) {
    uint64_t state = 1812433253;
    int64_t offset = 0;
    int64_t line = 0;
    while (line < lines) {
        state = next_random(state);
        Span station = stations[(int64_t)(((state >> 8) % 300))];
        int64_t i = 0;
        while (i < station.size) {
            data[offset] = names[(station.start + i)];
            offset = offset + 1;
            i = i + 1;
        }
        data[offset] = ';';
        offset = offset + 1;
        state = next_random(state);
        int64_t value = (int64_t)(((state >> 8) % 1999)) - 999;
        if (value < 0) {
            data[offset] = '-';
            offset = offset + 1;
            value = -value;
        }
        if (value >= 100) {
            data[offset] = (uint8_t)((48 + (value / 100)));
            offset = offset + 1;
        }
        data[offset] = (uint8_t)((48 + ((value / 10) % 10)));
        data[(offset + 1)] = '.';
        data[(offset + 2)] = (uint8_t)((48 + (value % 10)));
        data[(offset + 3)] = '\n';
        offset = offset + 4;
        line = line + 1;
    }
    return offset;
}

static bool same_name(const uint8_t * data, Span left, Span right) {
    if (left.size != right.size) {
        return false;
    }
    int64_t i = 0;
    while (i < left.size) {
        if (data[(left.start + i)] != data[(right.start + i)]) {
            return false;
        }
        i = i + 1;
    }
    return true;
}

static int64_t lookup(const uint8_t * data, const Slot * slots, Span name, uint64_t hash) {
    int64_t index = (int64_t)((hash & 1023));
    while (slots[index].count != 0) {
        if ((slots[index].hash == hash) && same_name(data, slots[index].name, name)) {
            return index;
        }
        index = (index + 1) & 1023;
    }
    return index;
}

static Reading parse_temperature(const uint8_t * data, int64_t start) {
    int64_t index = start;
    bool negative = data[index] == '-';
    if (negative) {
        index = index + 1;
    }
    int64_t whole = (int64_t)(data[index]) - 48;
    index = index + 1;
    if (data[index] != '.') {
        whole = ((whole * 10) + (int64_t)(data[index])) - 48;
        index = index + 1;
    }
    int64_t value = ((whole * 10) + (int64_t)(data[(index + 1)])) - 48;
    if (negative) {
        value = -value;
    }
    return (Reading){.end = (index + 3), .value = value};
}

static void aggregate(const uint8_t * data, int64_t length_bytes, Slot * slots) {
    int64_t index = 0;
    while (index < length_bytes) {
        int64_t start = index;
        uint64_t hash = fnv_offset();
        while (data[index] != ';') {
            hash = hash_byte(hash, data[index]);
            index = index + 1;
        }
        Span name = (Span){.start = start, .size = (index - start)};
        Reading reading = parse_temperature(data, index + 1);
        index = reading.end;
        int64_t slot = lookup(data, slots, name, hash);
        Slot prior = slots[slot];
        if (prior.count == 0) {
            slots[slot] = (Slot){.name = name, .hash = hash, .minimum = reading.value, .maximum = reading.value, .total = reading.value, .count = 1};
        } else {
            if (reading.value < prior.minimum) {
                prior.minimum = reading.value;
            }
            if (reading.value > prior.maximum) {
                prior.maximum = reading.value;
            }
            prior.total = prior.total + reading.value;
            prior.count = prior.count + 1;
            slots[slot] = prior;
        }
    }
}

static bool less_name(const uint8_t * data, Span left, Span right) {
    int64_t i = 0;
    while ((i < left.size) && (i < right.size)) {
        uint8_t a = data[(left.start + i)];
        uint8_t b = data[(right.start + i)];
        if (a != b) {
            return a < b;
        }
        i = i + 1;
    }
    return left.size < right.size;
}

static int64_t sort_stations(const uint8_t * data, const Slot * slots, int64_t * order) {
    int64_t index = 0;
    int64_t size = 0;
    while (index < 1024) {
        if (slots[index].count != 0) {
            int64_t pos = size;
            while ((pos > 0) && less_name(data, slots[index].name, slots[order[(pos - 1)]].name)) {
                order[pos] = order[(pos - 1)];
                pos = pos - 1;
            }
            order[pos] = index;
            size = size + 1;
        }
        index = index + 1;
    }
    return size;
}

static uint64_t hash_temperature(uint64_t hash, int64_t value) {
    uint64_t current = hash;
    int64_t magnitude = value;
    if (magnitude < 0) {
        current = hash_byte(current, '-');
        magnitude = -magnitude;
    }
    if (magnitude >= 100) {
        current = hash_byte(current, (uint8_t)((48 + (magnitude / 100))));
    }
    current = hash_byte(current, (uint8_t)((48 + ((magnitude / 10) % 10))));
    current = hash_byte(current, '.');
    return hash_byte(current, (uint8_t)((48 + (magnitude % 10))));
}

static uint64_t render_summary(const uint8_t * data, const Slot * slots, const int64_t * order, int64_t size) {
    uint64_t hash = hash_byte(fnv_offset(), '{');
    int64_t i = 0;
    while (i < size) {
        if (i != 0) {
            hash = hash_byte(hash, ',');
            hash = hash_byte(hash, ' ');
        }
        Slot row = slots[order[i]];
        int64_t j = 0;
        while (j < row.name.size) {
            hash = hash_byte(hash, data[(row.name.start + j)]);
            j = j + 1;
        }
        hash = hash_byte(hash, '=');
        hash = hash_temperature(hash, row.minimum);
        hash = hash_byte(hash, '/');
        int64_t offset = row.count / 2;
        if (row.total < 0) {
            offset = -offset;
        }
        hash = hash_temperature(hash, (row.total + offset) / row.count);
        hash = hash_byte(hash, '/');
        hash = hash_temperature(hash, row.maximum);
        i = i + 1;
    }
    return hash_byte(hash, '}');
}

int main(int argc, char **argv) {
    int64_t lines = 1250000 + (argc - 1);
    uint8_t *names = calloc((size_t)(3900), sizeof(*names));
    if (names == NULL) abort();
    Span *stations = calloc((size_t)(300), sizeof(*stations));
    if (stations == NULL) abort();
    uint8_t *data = calloc((size_t)((lines * 20)), sizeof(*data));
    if (data == NULL) abort();
    Slot *slots = calloc((size_t)(1024), sizeof(*slots));
    if (slots == NULL) abort();
    int64_t *order = calloc((size_t)(300), sizeof(*order));
    if (order == NULL) abort();
    make_station_names(names, stations);
    int64_t size = generate(data, names, stations, lines);
    int64_t pass_index = 0;
    while (pass_index < 7) {
        aggregate(data, size, slots);
        pass_index = pass_index + 1;
    }
    int64_t station_count = sort_stations(data, slots, order);
    printf("%llu\n", (unsigned long long)(render_summary(data, slots, order, station_count)));
    free(order);
    free(slots);
    free(data);
    free(stations);
    free(names);
    return 0;
}
