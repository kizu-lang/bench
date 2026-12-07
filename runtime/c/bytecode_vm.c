#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

typedef enum {
    OP_NOP = 0,
    OP_LOAD_IMM,
    OP_MOV,
    OP_ADD,
    OP_SUB,
    OP_MUL,
    OP_DIV,
    OP_MOD,
    OP_XOR,
    OP_AND,
    OP_SHL,
    OP_SHR,
    OP_CMP_LT,
    OP_CMP_EQ,
    OP_JMP,
    OP_JMP_IF,
    OP_LOAD_ARR,
    OP_STORE_ARR,
    OP_CALL,
    OP_RET,
    OP_HALT
} Op;

typedef struct {
    Op op;
    int32_t a;
    int32_t b;
    int32_t c;
} Instr;

static int64_t run_vm(const Instr *code, int64_t *regs, int64_t *mem_buf, int64_t *call_pc) {
    int64_t pc = 0;
    int64_t sp = 0;
    int64_t steps = 0;
    for (;;) {
        Instr ins = code[pc++];
        steps++;
        switch (ins.op) {
            case OP_NOP:
                break;
            case OP_LOAD_IMM:
                regs[ins.a] = (int64_t)ins.b;
                break;
            case OP_MOV:
                regs[ins.a] = regs[ins.b];
                break;
            case OP_ADD:
                regs[ins.a] = (int64_t)((uint64_t)regs[ins.b] + (uint64_t)regs[ins.c]);
                break;
            case OP_SUB:
                regs[ins.a] = (int64_t)((uint64_t)regs[ins.b] - (uint64_t)regs[ins.c]);
                break;
            case OP_MUL:
                regs[ins.a] = (int64_t)((uint64_t)regs[ins.b] * (uint64_t)regs[ins.c]);
                break;
            case OP_DIV: {
                int64_t d = regs[ins.c];
                if (d != 0) regs[ins.a] = regs[ins.b] / d;
                break;
            }
            case OP_MOD: {
                int64_t d = regs[ins.c];
                if (d != 0) regs[ins.a] = regs[ins.b] % d;
                break;
            }
            case OP_XOR:
                regs[ins.a] = regs[ins.b] ^ regs[ins.c];
                break;
            case OP_AND:
                regs[ins.a] = regs[ins.b] & regs[ins.c];
                break;
            case OP_SHL:
                regs[ins.a] = (int64_t)((uint64_t)regs[ins.b] << (regs[ins.c] & 31));
                break;
            case OP_SHR:
                regs[ins.a] = regs[ins.b] >> (regs[ins.c] & 31);
                break;
            case OP_CMP_LT:
                regs[ins.a] = (regs[ins.b] < regs[ins.c]) ? 1 : 0;
                break;
            case OP_CMP_EQ:
                regs[ins.a] = (regs[ins.b] == regs[ins.c]) ? 1 : 0;
                break;
            case OP_JMP:
                pc = (int64_t)ins.a;
                break;
            case OP_JMP_IF:
                if (regs[ins.a] != 0) pc = (int64_t)ins.b;
                break;
            case OP_LOAD_ARR: {
                int64_t idx = regs[ins.b] & 4095;
                regs[ins.a] = mem_buf[idx];
                break;
            }
            case OP_STORE_ARR: {
                int64_t idx = regs[ins.a] & 4095;
                mem_buf[idx] = regs[ins.b];
                break;
            }
            case OP_CALL:
                call_pc[sp++] = pc;
                pc = (int64_t)ins.a;
                break;
            case OP_RET:
                pc = call_pc[--sp];
                break;
            case OP_HALT:
                return regs[0] ^ steps;
        }
    }
}

int main(void) {
    int32_t limit = 4000000;
    Instr code[35] = {
        { OP_LOAD_IMM, 0, 0, 0 },
        { OP_LOAD_IMM, 1, 0, 0 },
        { OP_LOAD_IMM, 2, limit, 0 },
        { OP_LOAD_IMM, 3, 1, 0 },
        { OP_LOAD_IMM, 4, 7, 0 },
        { OP_LOAD_IMM, 5, 13, 0 },
        { OP_LOAD_IMM, 6, 3, 0 },
        { OP_LOAD_IMM, 7, 4095, 0 },
        { OP_LOAD_IMM, 8, 1103515245, 0 },
        { OP_LOAD_IMM, 9, 12345, 0 },

        { OP_CALL, 20, 0, 0 },
        { OP_LOAD_ARR, 11, 10, 0 },
        { OP_ADD, 0, 0, 11 },
        { OP_XOR, 0, 0, 10 },
        { OP_ADD, 1, 1, 3 },
        { OP_CMP_LT, 12, 1, 2 },
        { OP_JMP_IF, 12, 10, 0 },
        { OP_NOP, 0, 0, 0 },
        { OP_MOV, 0, 0, 0 },
        { OP_HALT, 0, 0, 0 },

        { OP_MUL, 10, 1, 8 },
        { OP_ADD, 10, 10, 9 },
        { OP_SHR, 13, 10, 4 },
        { OP_XOR, 10, 10, 13 },
        { OP_SHL, 14, 10, 6 },
        { OP_ADD, 10, 10, 14 },
        { OP_AND, 15, 10, 7 },
        { OP_MOD, 13, 1, 5 },
        { OP_CMP_EQ, 14, 13, 3 },
        { OP_JMP_IF, 14, 32, 0 },
        { OP_SUB, 10, 10, 15 },
        { OP_JMP, 33, 0, 0 },
        { OP_DIV, 10, 10, 5 },
        { OP_STORE_ARR, 15, 10, 0 },
        { OP_RET, 0, 0, 0 }
    };
    int64_t regs[16] = {0};
    int64_t *mem_buf = (int64_t *)malloc(4096 * sizeof(int64_t));
    for (int64_t i = 0; i < 4096; i++) mem_buf[i] = i * 31 + 7;
    int64_t call_pc[64] = {0};
    int64_t res = run_vm(code, regs, mem_buf, call_pc);
    printf("%" PRId64 "\n", res);
    free(mem_buf);
    return 0;
}
