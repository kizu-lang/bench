#[derive(Clone, Copy, Default)]
struct Span {
    start: i64,
    size: i64,
}

#[derive(Clone, Copy, Default)]
struct Slot {
    name: Span,
    hash: u64,
    minimum: i64,
    maximum: i64,
    total: i64,
    count: i64,
}

#[derive(Clone, Copy, Default)]
struct Reading {
    end: i64,
    value: i64,
}

fn next_random(state: u64) -> u64 {
    return ((state * 1664525) + 1013904223) & 4294967295;
}

fn fnv_offset() -> u64 {
    return ((0xcbf29ce4 as u64) << 32) | (0x84222325 as u64);
}

fn hash_byte(hash: u64, byte: u8) -> u64 {
    return (hash ^ (byte as u64)).wrapping_mul(1099511628211);
}

fn make_station_names(names: &mut [u8], stations: &mut [Span]) {
    let prefixes: &[u8] = b"NorthSouthEast_West_Lake_Mount";
    let suffixes: &[u8] = b"brookfieldhavenstonewoods";
    let mut station: i64 = 0;
    let mut offset: i64 = 0;
    while station < 300 {
        let prefix: i64 = (station % 6) * 5;
        let suffix: i64 = ((station / 6) % 5) * 5;
        let start: i64 = offset;
        let mut i: i64 = 0;
        while i < 5 {
            let byte: u8 = prefixes[(prefix + i) as usize];
            if byte != b'_' {
                names[offset as usize] = byte;
                offset = offset + 1;
            }
            i = i + 1;
        }
        names[offset as usize] = b' ';
        offset = offset + 1;
        i = 0;
        while i < 5 {
            names[offset as usize] = suffixes[(suffix + i) as usize];
            offset = offset + 1;
            i = i + 1;
        }
        names[offset as usize] = (65 + (station / 30)) as u8;
        offset = offset + 1;
        stations[station as usize] = Span {
            start: start,
            size: (offset - start),
        };
        station = station + 1;
    }
}

fn generate(data: &mut [u8], names: &[u8], stations: &[Span], lines: i64) -> i64 {
    let mut state: u64 = 1812433253;
    let mut offset: i64 = 0;
    let mut line: i64 = 0;
    while line < lines {
        state = next_random(state);
        let station: Span = stations[(((state >> 8) % 300) as i64) as usize];
        let mut i: i64 = 0;
        while i < station.size {
            data[offset as usize] = names[(station.start + i) as usize];
            offset = offset + 1;
            i = i + 1;
        }
        data[offset as usize] = b';';
        offset = offset + 1;
        state = next_random(state);
        let mut value: i64 = (((state >> 8) % 1999) as i64) - 999;
        if value < 0 {
            data[offset as usize] = b'-';
            offset = offset + 1;
            value = -value;
        }
        if value >= 100 {
            data[offset as usize] = (48 + (value / 100)) as u8;
            offset = offset + 1;
        }
        data[offset as usize] = (48 + ((value / 10) % 10)) as u8;
        data[(offset + 1) as usize] = b'.';
        data[(offset + 2) as usize] = (48 + (value % 10)) as u8;
        data[(offset + 3) as usize] = b'\n';
        offset = offset + 4;
        line = line + 1;
    }
    return offset;
}

fn same_name(data: &[u8], left: Span, right: Span) -> bool {
    if left.size != right.size {
        return false;
    }
    let mut i: i64 = 0;
    while i < left.size {
        if data[(left.start + i) as usize] != data[(right.start + i) as usize] {
            return false;
        }
        i = i + 1;
    }
    return true;
}

fn lookup(data: &[u8], slots: &[Slot], name: Span, hash: u64) -> i64 {
    let mut index: i64 = (hash & 1023) as i64;
    while slots[index as usize].count != 0 {
        if (slots[index as usize].hash == hash) && same_name(data, slots[index as usize].name, name)
        {
            return index;
        }
        index = (index + 1) & 1023;
    }
    return index;
}

fn parse_temperature(data: &[u8], start: i64) -> Reading {
    let mut index: i64 = start;
    let negative: bool = data[index as usize] == b'-';
    if negative {
        index = index + 1;
    }
    let mut whole: i64 = (data[index as usize] as i64) - 48;
    index = index + 1;
    if data[index as usize] != b'.' {
        whole = ((whole * 10) + (data[index as usize] as i64)) - 48;
        index = index + 1;
    }
    let mut value: i64 = ((whole * 10) + (data[(index + 1) as usize] as i64)) - 48;
    if negative {
        value = -value;
    }
    return Reading {
        end: (index + 3),
        value: value,
    };
}

fn aggregate(data: &[u8], length_bytes: i64, slots: &mut [Slot]) {
    let mut index: i64 = 0;
    while index < length_bytes {
        let start: i64 = index;
        let mut hash: u64 = fnv_offset();
        while data[index as usize] != b';' {
            hash = hash_byte(hash, data[index as usize]);
            index = index + 1;
        }
        let name: Span = Span {
            start: start,
            size: (index - start),
        };
        let reading: Reading = parse_temperature(data, index + 1);
        index = reading.end;
        let slot: i64 = lookup(data, slots, name, hash);
        let mut prior: Slot = slots[slot as usize];
        if prior.count == 0 {
            slots[slot as usize] = Slot {
                name: name,
                hash: hash,
                minimum: reading.value,
                maximum: reading.value,
                total: reading.value,
                count: 1,
            };
        } else {
            if reading.value < prior.minimum {
                prior.minimum = reading.value;
            }
            if reading.value > prior.maximum {
                prior.maximum = reading.value;
            }
            prior.total = prior.total + reading.value;
            prior.count = prior.count + 1;
            slots[slot as usize] = prior;
        }
    }
}

fn less_name(data: &[u8], left: Span, right: Span) -> bool {
    let mut i: i64 = 0;
    while (i < left.size) && (i < right.size) {
        let a: u8 = data[(left.start + i) as usize];
        let b: u8 = data[(right.start + i) as usize];
        if a != b {
            return a < b;
        }
        i = i + 1;
    }
    return left.size < right.size;
}

fn sort_stations(data: &[u8], slots: &[Slot], order: &mut [i64]) -> i64 {
    let mut index: i64 = 0;
    let mut size: i64 = 0;
    while index < 1024 {
        if slots[index as usize].count != 0 {
            let mut pos: i64 = size;
            while (pos > 0)
                && less_name(
                    data,
                    slots[index as usize].name,
                    slots[order[(pos - 1) as usize] as usize].name,
                )
            {
                order[pos as usize] = order[(pos - 1) as usize];
                pos = pos - 1;
            }
            order[pos as usize] = index;
            size = size + 1;
        }
        index = index + 1;
    }
    return size;
}

fn hash_temperature(hash: u64, value: i64) -> u64 {
    let mut current: u64 = hash;
    let mut magnitude: i64 = value;
    if magnitude < 0 {
        current = hash_byte(current, b'-');
        magnitude = -magnitude;
    }
    if magnitude >= 100 {
        current = hash_byte(current, (48 + (magnitude / 100)) as u8);
    }
    current = hash_byte(current, (48 + ((magnitude / 10) % 10)) as u8);
    current = hash_byte(current, b'.');
    return hash_byte(current, (48 + (magnitude % 10)) as u8);
}

fn render_summary(data: &[u8], slots: &[Slot], order: &[i64], size: i64) -> u64 {
    let mut hash: u64 = hash_byte(fnv_offset(), b'{');
    let mut i: i64 = 0;
    while i < size {
        if i != 0 {
            hash = hash_byte(hash, b',');
            hash = hash_byte(hash, b' ');
        }
        let row: Slot = slots[order[i as usize] as usize];
        let mut j: i64 = 0;
        while j < row.name.size {
            hash = hash_byte(hash, data[(row.name.start + j) as usize]);
            j = j + 1;
        }
        hash = hash_byte(hash, b'=');
        hash = hash_temperature(hash, row.minimum);
        hash = hash_byte(hash, b'/');
        let mut offset: i64 = row.count / 2;
        if row.total < 0 {
            offset = -offset;
        }
        hash = hash_temperature(hash, (row.total + offset) / row.count);
        hash = hash_byte(hash, b'/');
        hash = hash_temperature(hash, row.maximum);
        i = i + 1;
    }
    return hash_byte(hash, b'}');
}

fn main() {
    let lines: i64 = 1250000 + (std::env::args_os().count() as i64 - 1);
    let mut names = vec![u8::default(); (3900) as usize];
    let mut stations = vec![Span::default(); (300) as usize];
    let mut data = vec![u8::default(); (lines * 20) as usize];
    let mut slots = vec![Slot::default(); (1024) as usize];
    let mut order = vec![i64::default(); (300) as usize];
    make_station_names(&mut names, &mut stations);
    let size: i64 = generate(&mut data, &names, &stations, lines);
    let mut pass_index: i64 = 0;
    while pass_index < 7 {
        aggregate(&data, size, &mut slots);
        pass_index = pass_index + 1;
    }
    let station_count: i64 = sort_stations(&data, &slots, &mut order);
    println!("{}", render_summary(&data, &slots, &order, station_count));
}
