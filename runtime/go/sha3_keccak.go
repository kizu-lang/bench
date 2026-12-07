package main

import "fmt"

func rol64(x uint64, n uint64) uint64 {
	return x<<n | x>>(64-n)
}

func keccakF1600(st []uint64, rc []uint64) {
	var a00 uint64 = st[0]
	var a01 uint64 = st[1]
	var a02 uint64 = st[2]
	var a03 uint64 = st[3]
	var a04 uint64 = st[4]
	var a05 uint64 = st[5]
	var a06 uint64 = st[6]
	var a07 uint64 = st[7]
	var a08 uint64 = st[8]
	var a09 uint64 = st[9]
	var a10 uint64 = st[10]
	var a11 uint64 = st[11]
	var a12 uint64 = st[12]
	var a13 uint64 = st[13]
	var a14 uint64 = st[14]
	var a15 uint64 = st[15]
	var a16 uint64 = st[16]
	var a17 uint64 = st[17]
	var a18 uint64 = st[18]
	var a19 uint64 = st[19]
	var a20 uint64 = st[20]
	var a21 uint64 = st[21]
	var a22 uint64 = st[22]
	var a23 uint64 = st[23]
	var a24 uint64 = st[24]
	for round_ := int64(0); round_ < 24; round_++ {
		var c0 uint64 = a00 ^ a05 ^ a10 ^ a15 ^ a20
		var c1 uint64 = a01 ^ a06 ^ a11 ^ a16 ^ a21
		var c2 uint64 = a02 ^ a07 ^ a12 ^ a17 ^ a22
		var c3 uint64 = a03 ^ a08 ^ a13 ^ a18 ^ a23
		var c4 uint64 = a04 ^ a09 ^ a14 ^ a19 ^ a24
		var d0 uint64 = c4 ^ rol64(c1, 1)
		var d1 uint64 = c0 ^ rol64(c2, 1)
		var d2 uint64 = c1 ^ rol64(c3, 1)
		var d3 uint64 = c2 ^ rol64(c4, 1)
		var d4 uint64 = c3 ^ rol64(c0, 1)
		var b00 uint64 = a00 ^ d0
		b10 := rol64(a01^d1, 1)
		b20 := rol64(a02^d2, 62)
		b05 := rol64(a03^d3, 28)
		b15 := rol64(a04^d4, 27)
		b16 := rol64(a05^d0, 36)
		b01 := rol64(a06^d1, 44)
		b11 := rol64(a07^d2, 6)
		b21 := rol64(a08^d3, 55)
		b06 := rol64(a09^d4, 20)
		b07 := rol64(a10^d0, 3)
		b17 := rol64(a11^d1, 10)
		b02 := rol64(a12^d2, 43)
		b12 := rol64(a13^d3, 25)
		b22 := rol64(a14^d4, 39)
		b23 := rol64(a15^d0, 41)
		b08 := rol64(a16^d1, 45)
		b18 := rol64(a17^d2, 15)
		b03 := rol64(a18^d3, 21)
		b13 := rol64(a19^d4, 8)
		b14 := rol64(a20^d0, 18)
		b24 := rol64(a21^d1, 2)
		b09 := rol64(a22^d2, 61)
		b19 := rol64(a23^d3, 56)
		b04 := rol64(a24^d4, 14)
		a00 = b00 ^ ^b01&b02 ^ rc[round_]
		a01 = b01 ^ ^b02&b03
		a02 = b02 ^ ^b03&b04
		a03 = b03 ^ ^b04&b00
		a04 = b04 ^ ^b00&b01
		a05 = b05 ^ ^b06&b07
		a06 = b06 ^ ^b07&b08
		a07 = b07 ^ ^b08&b09
		a08 = b08 ^ ^b09&b05
		a09 = b09 ^ ^b05&b06
		a10 = b10 ^ ^b11&b12
		a11 = b11 ^ ^b12&b13
		a12 = b12 ^ ^b13&b14
		a13 = b13 ^ ^b14&b10
		a14 = b14 ^ ^b10&b11
		a15 = b15 ^ ^b16&b17
		a16 = b16 ^ ^b17&b18
		a17 = b17 ^ ^b18&b19
		a18 = b18 ^ ^b19&b15
		a19 = b19 ^ ^b15&b16
		a20 = b20 ^ ^b21&b22
		a21 = b21 ^ ^b22&b23
		a22 = b22 ^ ^b23&b24
		a23 = b23 ^ ^b24&b20
		a24 = b24 ^ ^b20&b21
	}
	st[0] = a00
	st[1] = a01
	st[2] = a02
	st[3] = a03
	st[4] = a04
	st[5] = a05
	st[6] = a06
	st[7] = a07
	st[8] = a08
	st[9] = a09
	st[10] = a10
	st[11] = a11
	st[12] = a12
	st[13] = a13
	st[14] = a14
	st[15] = a15
	st[16] = a16
	st[17] = a17
	st[18] = a18
	st[19] = a19
	st[20] = a20
	st[21] = a21
	st[22] = a22
	st[23] = a23
	st[24] = a24
}

func loadU64Le(buf []byte, off int64) uint64 {
	return uint64(buf[off]) | uint64(buf[off+1])<<8 | uint64(buf[off+2])<<16 | uint64(buf[off+3])<<24 | uint64(buf[off+4])<<32 | uint64(buf[off+5])<<40 | uint64(buf[off+6])<<48 | uint64(buf[off+7])<<56
}

func sha3256Hash(buf []byte, n int64, rounds int64, rc []uint64, st []uint64) {
	for i := int64(0); i < 25; i++ {
		st[i] = 0
	}
	for r := int64(0); r < rounds; r++ {
		for off := int64(0); off+136 <= n; off += 136 {
			for w := int64(0); w < 17; w++ {
				st[w] ^= loadU64Le(buf, off+w*8)
			}
			keccakF1600(st, rc)
		}
	}
	st[0] ^= 0x06
	st[16] ^= 0x8000000000000000
	keccakF1600(st, rc)
}

func main() {
	rc := [24]uint64{0x0000000000000001,
		0x0000000000008082,
		0x800000000000808A,
		0x8000000080008000,
		0x000000000000808B,
		0x0000000080000001,
		0x8000000080008081,
		0x8000000000008009,
		0x000000000000008A,
		0x0000000000000088,
		0x0000000080008009,
		0x000000008000000A,
		0x000000008000808B,
		0x800000000000008B,
		0x8000000000008089,
		0x8000000000008003,
		0x8000000000008002,
		0x8000000000000080,
		0x000000000000800A,
		0x800000008000000A,
		0x8000000080008081,
		0x8000000000008080,
		0x0000000080000001,
		0x8000000080008008}
	var bufLen int64 = 136 * 2048
	var rounds int64 = 200
	buf := make([]byte, bufLen)
	var st [25]uint64
	var x uint64 = 0x243F6A8885A308D3
	for i := int64(0); i < bufLen; i++ {
		x ^= x << 13
		x ^= x >> 7
		x ^= x << 17
		buf[i] = byte((x & 255))
	}
	sha3256Hash(buf, bufLen, rounds, rc[:], st[:])
	fmt.Printf("%d\n%d\n%d\n%d\n", st[0], st[1], st[2], st[3])

}
