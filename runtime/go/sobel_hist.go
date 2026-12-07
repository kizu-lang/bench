package main

import (
	"fmt"
	"math"
)

func sobelAndHist(src []byte, dst []byte, hist []uint64, w int64, h int64) {
	for i := int64(0); i < 256; i++ {
		hist[i] = 0
	}
	for x := int64(0); x < w; x++ {
		dst[x] = 0
		dst[(h-1)*w+x] = 0
	}
	for y := int64(1); y < h-1; y++ {
		var rowUp int64 = (y - 1) * w
		var rowMid int64 = y * w
		var rowDn int64 = (y + 1) * w
		dst[rowMid] = 0
		dst[rowMid+w-1] = 0
		for x := int64(1); x < w-1; x++ {
			p00 := int32(src[rowUp+x-1])
			p01 := int32(src[rowUp+x])
			p02 := int32(src[rowUp+x+1])
			p10 := int32(src[rowMid+x-1])
			p12 := int32(src[rowMid+x+1])
			p20 := int32(src[rowDn+x-1])
			p21 := int32(src[rowDn+x])
			p22 := int32(src[rowDn+x+1])
			var gx int32 = -p00 + p02 - 2*p10 + 2*p12 - p20 + p22
			var gy int32 = -p00 - 2*p01 - p02 + p20 + 2*p21 + p22
			var sq float64 = float64((gx*gx + gy*gy))
			mag := int32(math.Sqrt(sq))
			if mag > 255 {
				mag = 255
			}
			dst[rowMid+x] = byte(mag)
		}
	}
	var total int64 = w * h
	for i := int64(0); i < total; i++ {
		hist[dst[i]]++
	}
}

func main() {
	var w int64 = 1024
	var h int64 = 1024
	var total int64 = w * h
	var iters int64 = 40
	a := make([]byte, total)
	b := make([]byte, total)
	hist := [256]uint64{0}
	var rng uint64 = 0xA0761D6478BD642F
	for i := int64(0); i < total; i++ {
		rng ^= rng << 13
		rng ^= rng >> 7
		rng ^= rng << 17
		a[i] = byte(((i*7 + i/w*13 + int64((rng & 31))) & 255))
	}
	var acc uint64
	for it := int64(0); it < iters; it++ {
		if it&1 == 0 {
			sobelAndHist(a, b, hist[:], w, h)
			a[it*997%total] ^= byte((it + 1))
		} else {
			sobelAndHist(b, a, hist[:], w, h)
			b[it*997%total] ^= byte((it + 1))
		}
		for bi := int64(0); bi < 256; bi++ {
			acc = acc*131 + hist[bi] + uint64(bi) ^ hist[bi]<<7
		}
	}
	fmt.Printf("%d\n", acc)

}
