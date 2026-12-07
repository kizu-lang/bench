package main

import "fmt"

func nextRng(state *uint64) uint64 {
	var x uint64 = *state
	x ^= x << 13
	x ^= x >> 7
	x ^= x << 17
	*state = x
	return x
}

func insertionSort(a []int64, lo int64, hi int64) {
	for i := int64(lo + 1); i <= hi; i++ {
		var key int64 = a[i]
		var j int64 = i - 1
		for j >= lo && a[j] > key {
			a[j+1] = a[j]
			j--
		}
		a[j+1] = key
	}
}

func siftDown(a []int64, base int64, start int64, count int64) {
	var root int64 = start
	for {
		var left int64 = root<<1 + 1
		if left >= count {
			break
		}
		var swapIdx int64 = root
		if a[base+swapIdx] < a[base+left] {
			swapIdx = left
		}
		var right int64 = left + 1
		if right < count && a[base+swapIdx] < a[base+right] {
			swapIdx = right
		}
		if swapIdx == root {
			return
		}
		var tmp int64 = a[base+root]
		a[base+root] = a[base+swapIdx]
		a[base+swapIdx] = tmp
		root = swapIdx
	}
}

func heapSort(a []int64, lo int64, hi int64) {
	var count int64 = hi - lo + 1
	for start := int64((count - 2) >> 1); start >= 0; start-- {
		siftDown(a, lo, start, count)
	}
	for end := int64(count - 1); end > 0; end-- {
		var tmp int64 = a[lo+end]
		a[lo+end] = a[lo]
		a[lo] = tmp
		siftDown(a, lo, 0, end)
	}
}

func median3(a []int64, lo int64, mid int64, hi int64) int64 {
	if a[mid] < a[lo] {
		var t int64 = a[lo]
		a[lo] = a[mid]
		a[mid] = t
	}
	if a[hi] < a[lo] {
		var t int64 = a[lo]
		a[lo] = a[hi]
		a[hi] = t
	}
	if a[hi] < a[mid] {
		var t int64 = a[mid]
		a[mid] = a[hi]
		a[hi] = t
	}
	return a[mid]
}

func introsort(a []int64, lo int64, hi int64, depth int64) {
	var l int64 = lo
	var r int64 = hi
	var d int64 = depth
	for r-l > 16 {
		if d == 0 {
			heapSort(a, l, r)
			return
		}
		d--
		var mid int64 = l + (r-l)>>1
		pivot := median3(a, l, mid, r)
		var i int64 = l
		var j int64 = r
		for {
			for a[i] < pivot {
				i++
			}
			for a[j] > pivot {
				j--
			}
			if i >= j {
				break
			}
			var t int64 = a[i]
			a[i] = a[j]
			a[j] = t
			i++
			j--
		}
		if j-l < r-j {
			introsort(a, l, j, d)
			l = j + 1
		} else {
			introsort(a, j+1, r, d)
			r = j
		}
	}
	if l < r {
		insertionSort(a, l, r)
	}
}

func lowerBound(a []int64, n int64, target int64) int64 {
	var lo int64
	var hi int64 = n
	for lo < hi {
		var mid int64 = lo + (hi-lo)>>1
		if a[mid] < target {
			lo = mid + 1
		} else {
			hi = mid
		}
	}
	return lo
}

func main() {
	var n int64 = 1000000
	var queries int64 = 2000000
	data := make([]int64, n)
	var rng uint64 = 0x6C62272E07BB0142
	for i := int64(0); i < n; i++ {
		rv := nextRng(&rng)
		var v int64
		if i&15 == 0 {
			v = int64((rv & 65535))
		} else {
			v = int64((rv >> 1)) - int64(0x2000000000000000)
		}
		data[i] = v
	}
	introsort(data, 0, n-1, 40)
	var sortedOk int64 = 1
	for i := int64(1); i < n; i++ {
		if data[i-1] > data[i] {
			sortedOk = 0
			break
		}
	}
	var sumIdx uint64
	for i := int64(0); i < queries; i++ {
		rv := nextRng(&rng)
		q := int64((rv >> 1)) - int64(0x2000000000000000)
		sumIdx += uint64(lowerBound(data, n, q))
	}
	fmt.Printf("%d\n%d\n%d\n%d\n%d\n", sortedOk, data[0], data[n/2], data[n-1], sumIdx)

}
