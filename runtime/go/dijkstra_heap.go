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

func heapPush(hd []uint64, hn []int32, size *int64, d uint64, node int32) {
	var i int64 = *size
	*size++
	for i > 0 {
		var p int64 = (i - 1) >> 1
		if hd[p] <= d {
			break
		}
		hd[i] = hd[p]
		hn[i] = hn[p]
		i = p
	}
	hd[i] = d
	hn[i] = node
}

func heapPop(hd []uint64, hn []int32, size *int64, outD *uint64, outN *int32) {
	*outD = hd[0]
	*outN = hn[0]
	*size--

	var sz int64 = *size
	var lastD uint64 = hd[sz]
	var lastN int32 = hn[sz]
	var i int64
	for {
		var l int64 = i<<1 + 1
		if l >= sz {
			break
		}
		var best int64 = l
		var r int64 = l + 1
		if r < sz && hd[r] < hd[l] {
			best = r
		}
		if lastD <= hd[best] {
			break
		}
		hd[i] = hd[best]
		hn[i] = hn[best]
		i = best
	}
	hd[i] = lastD
	hn[i] = lastN
}

func runDijkstra(n int64, rowPtr []int32, colIdx []int32, weight []uint32, dist []uint64, hd []uint64, hn []int32, src int64) uint64 {
	var inf uint64 = 0x3FFFFFFFFFFFFFFF
	for i := int64(0); i < n; i++ {
		dist[i] = inf
	}
	dist[src] = 0
	var hsize int64
	heapPush(hd, hn, &hsize, 0, int32(src))
	for hsize > 0 {
		var du uint64
		var nodeId int32
		heapPop(hd, hn, &hsize, &du, &nodeId)
		u := int64(nodeId)
		if du != dist[u] {
			continue
		}
		e0 := int64(rowPtr[u])
		e1 := int64(rowPtr[u+1])
		for e := int64(e0); e < e1; e++ {
			v := int64(colIdx[e])
			var nd uint64 = du + uint64(weight[e])
			if nd < dist[v] {
				dist[v] = nd
				heapPush(hd, hn, &hsize, nd, int32(v))
			}
		}
	}
	var sum uint64
	var xh uint64
	for i := int64(0); i < n; i++ {
		var d uint64 = dist[i]
		if d < inf {
			sum += d
			xh ^= d * uint64((i + 1))
		}
	}
	return sum ^ xh
}

func main() {
	var n int64 = 120000
	var deg int64 = 8
	var m int64 = n * deg
	rowPtr := make([]int32, n+1)
	colIdx := make([]int32, m)
	weight := make([]uint32, m)
	dist := make([]uint64, n)
	hd := make([]uint64, m+16)
	hn := make([]int32, m+16)
	var rng uint64 = 0xD1B54A32D192ED03
	for u := int64(0); u < n; u++ {
		rowPtr[u] = int32((u * deg))
		for k := int64(0); k < deg; k++ {
			rv := nextRng(&rng)
			var target int64
			if k == 0 {
				target = (u + 1) % n
			} else if k == 1 {
				target = (u + 97) % n
			} else {
				target = int64((rv % uint64(n)))
			}
			var w uint32 = uint32((rv>>24&1023 + 1))
			colIdx[u*deg+k] = int32(target)
			weight[u*deg+k] = w
		}
	}
	rowPtr[n] = int32(m)
	var acc uint64
	sources := [5]int64{0,
		17321,
		51203,
		88811,
		115007}
	for s := int64(0); s < 5; s++ {
		acc ^= runDijkstra(n, rowPtr, colIdx, weight, dist, hd, hn, sources[s])
	}
	fmt.Printf("%d\n", acc)

}
