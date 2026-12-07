package main

import "fmt"

type Op int32

const (
	opNop Op = iota
	opLoadImm
	opMov
	opAdd
	opSub
	opMul
	opDiv
	opMod
	opXor
	opAnd
	opShl
	opShr
	opCmpLt
	opCmpEq
	opJmp
	opJmpIf
	opLoadArr
	opStoreArr
	opCall
	opRet
	opHalt
)

type Instr struct {
	op Op
	a  int32
	b  int32
	c  int32
}

func runVm(code []Instr, regs []int64, memBuf []int64, callPc []int64) int64 {
	var pc int64
	var sp int64
	var steps int64
	for {
		var ins Instr = code[pc]
		pc++
		steps++
		switch ins.op {
		case opNop:

		case opLoadImm:
			regs[ins.a] = int64(ins.b)

		case opMov:
			regs[ins.a] = regs[ins.b]

		case opAdd:
			regs[ins.a] = regs[ins.b] + regs[ins.c]

		case opSub:
			regs[ins.a] = regs[ins.b] - regs[ins.c]

		case opMul:
			regs[ins.a] = regs[ins.b] * regs[ins.c]

		case opDiv:
			var d int64 = regs[ins.c]
			if d != 0 {
				regs[ins.a] = regs[ins.b] / d
			}

		case opMod:
			var d int64 = regs[ins.c]
			if d != 0 {
				regs[ins.a] = regs[ins.b] % d
			}

		case opXor:
			regs[ins.a] = regs[ins.b] ^ regs[ins.c]

		case opAnd:
			regs[ins.a] = regs[ins.b] & regs[ins.c]

		case opShl:
			regs[ins.a] = regs[ins.b] << (regs[ins.c] & 31)

		case opShr:
			regs[ins.a] = regs[ins.b] >> (regs[ins.c] & 31)

		case opCmpLt:
			if regs[ins.b] < regs[ins.c] {
				regs[ins.a] = 1
			} else {
				regs[ins.a] = 0
			}

		case opCmpEq:
			if regs[ins.b] == regs[ins.c] {
				regs[ins.a] = 1
			} else {
				regs[ins.a] = 0
			}

		case opJmp:
			pc = int64(ins.a)

		case opJmpIf:
			if regs[ins.a] != 0 {
				pc = int64(ins.b)
			}

		case opLoadArr:
			var idx int64 = regs[ins.b] & 4095
			regs[ins.a] = memBuf[idx]

		case opStoreArr:
			var idx int64 = regs[ins.a] & 4095
			memBuf[idx] = regs[ins.b]

		case opCall:
			callPc[sp] = pc
			sp++
			pc = int64(ins.a)

		case opRet:
			sp--

			pc = callPc[sp]

		case opHalt:
			return regs[0] ^ steps
		}
	}
}

func main() {
	var limit int32 = 4000000
	code := [35]Instr{
		{opLoadImm, 0, 0, 0},
		{opLoadImm, 1, 0, 0},
		{opLoadImm, 2, limit, 0},
		{opLoadImm, 3, 1, 0},
		{opLoadImm, 4, 7, 0},
		{opLoadImm, 5, 13, 0},
		{opLoadImm, 6, 3, 0},
		{opLoadImm, 7, 4095, 0},
		{opLoadImm, 8, 1103515245, 0},
		{opLoadImm, 9, 12345, 0},
		{opCall, 20, 0, 0},
		{opLoadArr, 11, 10, 0},
		{opAdd, 0, 0, 11},
		{opXor, 0, 0, 10},
		{opAdd, 1, 1, 3},
		{opCmpLt, 12, 1, 2},
		{opJmpIf, 12, 10, 0},
		{opNop, 0, 0, 0},
		{opMov, 0, 0, 0},
		{opHalt, 0, 0, 0},
		{opMul, 10, 1, 8},
		{opAdd, 10, 10, 9},
		{opShr, 13, 10, 4},
		{opXor, 10, 10, 13},
		{opShl, 14, 10, 6},
		{opAdd, 10, 10, 14},
		{opAnd, 15, 10, 7},
		{opMod, 13, 1, 5},
		{opCmpEq, 14, 13, 3},
		{opJmpIf, 14, 32, 0},
		{opSub, 10, 10, 15},
		{opJmp, 33, 0, 0},
		{opDiv, 10, 10, 5},
		{opStoreArr, 15, 10, 0},
		{opRet, 0, 0, 0}}
	regs := [16]int64{0}
	memBuf := make([]int64, 4096)
	for i := int64(0); i < 4096; i++ {
		memBuf[i] = i*31 + 7
	}
	callPc := [64]int64{0}
	res := runVm(code[:], regs[:], memBuf, callPc[:])
	fmt.Printf("%d\n", res)

}
