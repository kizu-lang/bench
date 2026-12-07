package main

import "fmt"

type IntTable struct {
	keys       []uint64
	vals       []uint64
	states     []byte
	capacity   int64
	length     int64
	tombstones int64
}

type StrTable struct {
	offs     []int32
	lens     []int32
	hashes   []uint64
	vals     []uint64
	states   []byte
	capacity int64
	length   int64
}

func nextRng(state *uint64) uint64 {
	var x uint64 = *state
	x ^= x << 13
	x ^= x >> 7
	x ^= x << 17
	*state = x
	return x
}

func hashU64(k uint64) uint64 {
	var x uint64 = k
	x = (x ^ x>>30) * 0xBF58476D1CE4E5B9
	x = (x ^ x>>27) * 0x94D049BB133111EB
	return x ^ x>>31
}

func intTableNew(capacity int64) IntTable {
	var t IntTable
	t.keys = make([]uint64, capacity)
	t.vals = make([]uint64, capacity)
	t.states = make([]byte, capacity)
	t.capacity = capacity
	t.length = 0
	t.tombstones = 0
	return t
}

func intTableRehash(t *IntTable, newCap int64) {
	nt := intTableNew(newCap)
	mask := uint64((newCap - 1))
	for i := int64(0); i < t.capacity; i++ {
		if t.states[i] == 1 {
			var k uint64 = t.keys[i]
			idx := int64((hashU64(k) & mask))
			for nt.states[idx] == 1 {
				idx = (idx + 1) & (newCap - 1)
			}
			nt.keys[idx] = k
			nt.vals[idx] = t.vals[i]
			nt.states[idx] = 1
			nt.length++
		}
	}

	*t = nt
}

func intTablePut(t *IntTable, key uint64, val uint64) {
	if (t.length+t.tombstones+1)*10 >= t.capacity*7 {
		var nextCap int64
		if t.length*10 >= t.capacity*5 {
			nextCap = t.capacity * 2
		} else {
			nextCap = t.capacity
		}
		intTableRehash(t, nextCap)
	}
	var mask int64 = t.capacity - 1
	idx := int64((hashU64(key) & uint64(mask)))
	var firstTomb int64 = -1
	for {
		var s byte = t.states[idx]
		if s == 0 {
			var dst int64
			if firstTomb >= 0 {
				dst = firstTomb
			} else {
				dst = idx
			}
			if firstTomb >= 0 {
				t.tombstones--
			}
			t.keys[dst] = key
			t.vals[dst] = val
			t.states[dst] = 1
			t.length++
			return
		}
		if s == 1 && t.keys[idx] == key {
			t.vals[idx] = val
			return
		}
		if s == 2 && firstTomb < 0 {
			firstTomb = idx
		}
		idx = (idx + 1) & mask
	}
}

func intTableGet(t *IntTable, key uint64) uint64 {
	var mask int64 = t.capacity - 1
	idx := int64((hashU64(key) & uint64(mask)))
	for {
		var s byte = t.states[idx]
		if s == 0 {
			return 0
		}
		if s == 1 && t.keys[idx] == key {
			return t.vals[idx]
		}
		idx = (idx + 1) & mask
	}
}

func intTableDel(t *IntTable, key uint64) bool {
	var mask int64 = t.capacity - 1
	idx := int64((hashU64(key) & uint64(mask)))
	for {
		var s byte = t.states[idx]
		if s == 0 {
			return false
		}
		if s == 1 && t.keys[idx] == key {
			t.states[idx] = 2
			t.length--
			t.tombstones++
			return true
		}
		idx = (idx + 1) & mask
	}
}

func hashBytes(pool []byte, off int32, length int32) uint64 {
	var h uint64 = 14695981039346656037
	for i := int64(0); i < int64(length); i++ {
		h = (h ^ uint64(pool[int64(off)+i])) * 1099511628211
	}
	return h
}

func bytesEq(pool []byte, off1 int32, len1 int32, off2 int32, len2 int32) bool {
	if len1 != len2 {
		return false
	}
	for i := int64(0); i < int64(len1); i++ {
		if pool[int64(off1)+i] != pool[int64(off2)+i] {
			return false
		}
	}
	return true
}

func strTableNew(capacity int64) StrTable {
	var t StrTable
	t.offs = make([]int32, capacity)
	t.lens = make([]int32, capacity)
	t.hashes = make([]uint64, capacity)
	t.vals = make([]uint64, capacity)
	t.states = make([]byte, capacity)
	t.capacity = capacity
	t.length = 0
	return t
}

func strTablePut(t *StrTable, pool []byte, off int32, length int32, val uint64) {
	h := hashBytes(pool, off, length)
	var mask int64 = t.capacity - 1
	idx := int64((h & uint64(mask)))
	for {
		var s byte = t.states[idx]
		if s == 0 {
			t.offs[idx] = off
			t.lens[idx] = length
			t.hashes[idx] = h
			t.vals[idx] = val
			t.states[idx] = 1
			t.length++
			return
		}
		if t.hashes[idx] == h && bytesEq(pool, t.offs[idx], t.lens[idx], off, length) {
			t.vals[idx] = val
			return
		}
		idx = (idx + 1) & mask
	}
}

func strTableGet(t *StrTable, pool []byte, off int32, length int32) uint64 {
	h := hashBytes(pool, off, length)
	var mask int64 = t.capacity - 1
	idx := int64((h & uint64(mask)))
	for {
		var s byte = t.states[idx]
		if s == 0 {
			return 0
		}
		if t.hashes[idx] == h && bytesEq(pool, t.offs[idx], t.lens[idx], off, length) {
			return t.vals[idx]
		}
		idx = (idx + 1) & mask
	}
}

func main() {
	it := intTableNew(1024)
	var rng uint64 = 0x517CC1B727220A95
	var sum uint64
	var delCount int64
	for i := int64(0); i < 250000; i++ {
		k := nextRng(&rng) & 131071
		intTablePut(&it, k, uint64((i+1))*31)
	}
	for i := int64(0); i < 2400000; i++ {
		rv := nextRng(&rng)
		var op uint64 = rv & 7
		var k uint64 = rv >> 3 & 131071
		if op < 4 {
			sum += intTableGet(&it, k)
		} else if op < 6 {
			intTablePut(&it, k, uint64(i)^rv)
		} else {
			if intTableDel(&it, k) {
				delCount++
			}
		}
	}
	var numKeys int64 = 65536
	pool := make([]byte, numKeys*24)
	ko := make([]int32, numKeys)
	kl := make([]int32, numKeys)
	var poolLen int32
	for i := int64(0); i < numKeys; i++ {
		rv := nextRng(&rng)
		klen := int32((8 + rv>>4&15))
		ko[i] = poolLen
		kl[i] = klen
		for j := int32(0); j < klen; j++ {
			c := byte((97 + (rv>>uint64((j&31))+uint64((i+int64(j))))%26))
			pool[poolLen] = c
			poolLen++
		}
	}
	st := strTableNew(131072)
	for i := int64(0); i < numKeys; i++ {
		strTablePut(&st, pool, ko[i], kl[i], uint64(i)*17+3)
	}
	for i := int64(0); i < 1500000; i++ {
		idx := int64((nextRng(&rng) & 65535))
		sum += strTableGet(&st, pool, ko[idx], kl[idx])
	}
	fmt.Printf("%d\n%d\n%d\n%d\n", it.length, delCount, st.length, sum)

}
