#include "bytecode_vm.h"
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
    if (!mem_buf) return 1;
    for (int64_t i = 0; i < 4096; i++) mem_buf[i] = i * 31 + 7;
    uint64_t call_pc[64] = {0};
    int64_t res = jot_bytecode_vm(100000000, code, regs, mem_buf, call_pc);
    printf("%" PRId64 "\n", res);
    free(mem_buf);
    return 0;
}
