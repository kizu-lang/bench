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

func fillInput(buf []byte, n int64, seed uint64) {
	const dict = "GET /api/v2/records?status=active&limit=100 HTTP/1.1; Host: service.internal; Content-Type: application/json; {id:123456,user:alice_smith,role:admin,score:98765,tags:[systems,compiler,perf,memory],ok:true}; "
	dlen := int64(len(dict))
	var rng uint64 = seed
	var i int64
	for i < n {
		r := nextRng(&rng)
		var choice uint64 = r & 7
		if choice < 5 {
			off := int64((r >> 3 % uint64(dlen)))
			run := int64((r>>16&31 + 8))
			for j := int64(0); j < run && i < n; j++ {
				buf[i] = dict[(off+j)%dlen]
				i++
			}
		} else if choice < 7 && i >= 256 {
			dist := int64((r>>3&4095 + 1))
			var actualDist int64
			if dist > i {
				actualDist = i
			} else {
				actualDist = dist
			}
			run := int64((r>>20&63 + 6))
			for j := int64(0); j < run && i < n; j++ {
				buf[i] = buf[i-actualDist]
				i++
			}
		} else {
			buf[i] = byte((32 + r>>8%95))
			i++
		}
	}
}

func hash3(b0 byte, b1 byte, b2 byte) int64 {
	var v uint32 = uint32(b0)<<16 | uint32(b1)<<8 | uint32(b2)
	return int64((v * 2654435761 >> 20 & 4095))
}

func lz77Compress(src []byte, n int64, dst []byte, head []int32, prev []int32) int64 {
	for i := int64(0); i < 4096; i++ {
		head[i] = -1
	}
	for i := int64(0); i < 32768; i++ {
		prev[i] = -1
	}
	var pos int64
	var outPos int64
	for pos < n {
		var flagPos int64 = outPos
		outPos++
		var flags byte
		for bit := int64(0); bit < 8 && pos < n; bit++ {
			var bestLen int64
			var bestDist int64
			if pos+3 <= n {
				h := hash3(src[pos], src[pos+1], src[pos+2])
				cand := int64(head[h])
				prev[pos&32767] = head[h]
				head[h] = int32(pos)
				var chain int64
				var maxLen int64 = n - pos
				if maxLen > 258 {
					maxLen = 258
				}
				for cand >= 0 && chain < 16 {
					var dist int64 = pos - cand
					if dist <= 0 || dist > 32768 {
						break
					}
					if src[cand+bestLen] == src[pos+bestLen] {
						var mlen int64
						for mlen < maxLen && src[cand+mlen] == src[pos+mlen] {
							mlen++
						}
						if mlen >= 3 && mlen > bestLen {
							bestLen = mlen
							bestDist = dist
							if bestLen == maxLen {
								break
							}
						}
					}
					nextCand := int64(prev[cand&32767])
					if nextCand >= cand {
						break
					}
					cand = nextCand
					chain++
				}
			}
			if bestLen >= 3 {
				flags |= byte((1 << bit))
				dst[outPos] = byte((bestLen - 3))
				var d int64 = bestDist - 1
				dst[outPos+1] = byte((d & 255))
				dst[outPos+2] = byte((d >> 8 & 255))
				outPos += 3
				for step := int64(1); step < bestLen; step++ {
					var p int64 = pos + step
					if p+3 <= n {
						h2 := hash3(src[p], src[p+1], src[p+2])
						prev[p&32767] = head[h2]
						head[h2] = int32(p)
					}
				}
				pos += bestLen
			} else {
				dst[outPos] = src[pos]
				pos++
				outPos++
			}
		}
		dst[flagPos] = flags
	}
	return outPos
}

func lz77Decompress(src []byte, srcLen int64, dst []byte, expectedLen int64) int64 {
	var inPos int64
	var outPos int64
	for inPos < srcLen && outPos < expectedLen {
		var flags byte = src[inPos]
		inPos++
		for bit := int64(0); bit < 8 && inPos < srcLen && outPos < expectedLen; bit++ {
			if uint32(flags>>bit)&1 != 0 {
				mlen := int64(src[inPos]) + 3
				dist := (int64(src[inPos+1]) | int64(src[inPos+2])<<8) + 1
				inPos += 3
				var copySrc int64 = outPos - dist
				for j := int64(0); j < mlen; j++ {
					dst[outPos] = dst[copySrc+j]
					outPos++
				}
			} else {
				dst[outPos] = src[inPos]
				inPos++
				outPos++
			}
		}
	}
	return outPos
}

func fnv1a(buf []byte, n int64) uint64 {
	var h uint64 = 14695981039346656037
	for i := int64(0); i < n; i++ {
		h ^= uint64(buf[i])
		h *= 1099511628211
	}
	return h
}

func main() {
	var n int64 = 2 * 1024 * 1024
	var rounds int64 = 8
	src := make([]byte, n)
	comp := make([]byte, n+n/4+64)
	dec := make([]byte, n)
	head := make([]int32, 4096)
	prev := make([]int32, 32768)
	var totalComp int64
	var checksum uint64
	var mismatch int64
	for round_ := int64(0); round_ < rounds; round_++ {
		fillInput(src, n, 0x9E3779B97F4A7C15^uint64((round_+1))*0xBF58476D1CE4E5B9)
		clen := lz77Compress(src, n, comp, head, prev)
		dlen := lz77Decompress(comp, clen, dec, n)
		if dlen != n {
			mismatch++
		}
		for i := int64(0); i < n; i++ {
			if src[i] != dec[i] {
				mismatch++
				break
			}
		}
		totalComp += clen
		checksum ^= fnv1a(comp, clen) ^ fnv1a(dec, dlen)
	}
	fmt.Printf("%d\n%d\n%d\n", totalComp, mismatch, checksum)

}
