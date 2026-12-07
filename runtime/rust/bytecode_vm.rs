#[derive(Clone, Copy, PartialEq)]
#[repr(i32)]
enum Op {
    Nop,
    LoadImm,
    Mov,
    Add,
    Sub,
    Mul,
    Div,
    Mod,
    Xor,
    And,
    Shl,
    Shr,
    CmpLt,
    CmpEq,
    Jmp,
    JmpIf,
    LoadArr,
    StoreArr,
    Call,
    Ret,
    Halt,
}

#[derive(Clone, Copy)]
struct Instr {
    op: Op,
    a: i32,
    b: i32,
    c: i32,
}

fn run_vm(code: &[Instr], regs: &mut [i64], mem_buf: &mut [i64], call_pc: &mut [i64]) -> i64 {
    let mut pc: i64 = 0;
    let mut sp: i64 = 0;
    let mut steps: i64 = 0;
    loop {
        let ins: Instr = code[({
            let old = pc;
            pc += 1;
            old
        } as usize)];
        steps += 1;
        match ins.op {
            Op::Nop => {}
            Op::LoadImm => {
                regs[ins.a as usize] = ins.b as i64;
            }
            Op::Mov => {
                regs[ins.a as usize] = regs[ins.b as usize];
            }
            Op::Add => {
                regs[ins.a as usize] = regs[ins.b as usize].wrapping_add(regs[ins.c as usize]);
            }
            Op::Sub => {
                regs[ins.a as usize] = regs[ins.b as usize].wrapping_sub(regs[ins.c as usize]);
            }
            Op::Mul => {
                regs[ins.a as usize] = regs[ins.b as usize].wrapping_mul(regs[ins.c as usize]);
            }
            Op::Div => {
                let d: i64 = regs[ins.c as usize];
                if d != 0 {
                    regs[ins.a as usize] = regs[ins.b as usize] / d;
                }
            }
            Op::Mod => {
                let d: i64 = regs[ins.c as usize];
                if d != 0 {
                    regs[ins.a as usize] = regs[ins.b as usize] % d;
                }
            }
            Op::Xor => {
                regs[ins.a as usize] = regs[ins.b as usize] ^ regs[ins.c as usize];
            }
            Op::And => {
                regs[ins.a as usize] = regs[ins.b as usize] & regs[ins.c as usize];
            }
            Op::Shl => {
                regs[ins.a as usize] = regs[ins.b as usize] << (regs[ins.c as usize] & 31);
            }
            Op::Shr => {
                regs[ins.a as usize] = regs[ins.b as usize] >> (regs[ins.c as usize] & 31);
            }
            Op::CmpLt => {
                regs[ins.a as usize] = if regs[ins.b as usize] < regs[ins.c as usize] {
                    1
                } else {
                    0
                };
            }
            Op::CmpEq => {
                regs[ins.a as usize] = if regs[ins.b as usize] == regs[ins.c as usize] {
                    1
                } else {
                    0
                };
            }
            Op::Jmp => {
                pc = ins.a as i64;
            }
            Op::JmpIf => {
                if regs[ins.a as usize] != 0 {
                    pc = ins.b as i64;
                }
            }
            Op::LoadArr => {
                let idx: i64 = regs[ins.b as usize] & 4095;
                regs[ins.a as usize] = mem_buf[idx as usize];
            }
            Op::StoreArr => {
                let idx: i64 = regs[ins.a as usize] & 4095;
                mem_buf[idx as usize] = regs[ins.b as usize];
            }
            Op::Call => {
                call_pc[sp as usize] = pc;
                sp += 1;
                pc = ins.a as i64;
            }
            Op::Ret => {
                sp -= 1;
                pc = call_pc[sp as usize];
            }
            Op::Halt => {
                return regs[0] ^ steps;
            }
        }
    }
}

fn main() {
    let limit: i32 = 4000000;
    let code: [Instr; 35] = [
        Instr {
            op: Op::LoadImm,
            a: 0,
            b: 0,
            c: 0,
        },
        Instr {
            op: Op::LoadImm,
            a: 1,
            b: 0,
            c: 0,
        },
        Instr {
            op: Op::LoadImm,
            a: 2,
            b: limit,
            c: 0,
        },
        Instr {
            op: Op::LoadImm,
            a: 3,
            b: 1,
            c: 0,
        },
        Instr {
            op: Op::LoadImm,
            a: 4,
            b: 7,
            c: 0,
        },
        Instr {
            op: Op::LoadImm,
            a: 5,
            b: 13,
            c: 0,
        },
        Instr {
            op: Op::LoadImm,
            a: 6,
            b: 3,
            c: 0,
        },
        Instr {
            op: Op::LoadImm,
            a: 7,
            b: 4095,
            c: 0,
        },
        Instr {
            op: Op::LoadImm,
            a: 8,
            b: 1103515245,
            c: 0,
        },
        Instr {
            op: Op::LoadImm,
            a: 9,
            b: 12345,
            c: 0,
        },
        Instr {
            op: Op::Call,
            a: 20,
            b: 0,
            c: 0,
        },
        Instr {
            op: Op::LoadArr,
            a: 11,
            b: 10,
            c: 0,
        },
        Instr {
            op: Op::Add,
            a: 0,
            b: 0,
            c: 11,
        },
        Instr {
            op: Op::Xor,
            a: 0,
            b: 0,
            c: 10,
        },
        Instr {
            op: Op::Add,
            a: 1,
            b: 1,
            c: 3,
        },
        Instr {
            op: Op::CmpLt,
            a: 12,
            b: 1,
            c: 2,
        },
        Instr {
            op: Op::JmpIf,
            a: 12,
            b: 10,
            c: 0,
        },
        Instr {
            op: Op::Nop,
            a: 0,
            b: 0,
            c: 0,
        },
        Instr {
            op: Op::Mov,
            a: 0,
            b: 0,
            c: 0,
        },
        Instr {
            op: Op::Halt,
            a: 0,
            b: 0,
            c: 0,
        },
        Instr {
            op: Op::Mul,
            a: 10,
            b: 1,
            c: 8,
        },
        Instr {
            op: Op::Add,
            a: 10,
            b: 10,
            c: 9,
        },
        Instr {
            op: Op::Shr,
            a: 13,
            b: 10,
            c: 4,
        },
        Instr {
            op: Op::Xor,
            a: 10,
            b: 10,
            c: 13,
        },
        Instr {
            op: Op::Shl,
            a: 14,
            b: 10,
            c: 6,
        },
        Instr {
            op: Op::Add,
            a: 10,
            b: 10,
            c: 14,
        },
        Instr {
            op: Op::And,
            a: 15,
            b: 10,
            c: 7,
        },
        Instr {
            op: Op::Mod,
            a: 13,
            b: 1,
            c: 5,
        },
        Instr {
            op: Op::CmpEq,
            a: 14,
            b: 13,
            c: 3,
        },
        Instr {
            op: Op::JmpIf,
            a: 14,
            b: 32,
            c: 0,
        },
        Instr {
            op: Op::Sub,
            a: 10,
            b: 10,
            c: 15,
        },
        Instr {
            op: Op::Jmp,
            a: 33,
            b: 0,
            c: 0,
        },
        Instr {
            op: Op::Div,
            a: 10,
            b: 10,
            c: 5,
        },
        Instr {
            op: Op::StoreArr,
            a: 15,
            b: 10,
            c: 0,
        },
        Instr {
            op: Op::Ret,
            a: 0,
            b: 0,
            c: 0,
        },
    ];
    let mut regs: [i64; 16] = [0; 16];
    let mut mem_buf = vec![0; 4096];
    for i in 0..4096 {
        mem_buf[i as usize] = i * 31 + 7;
    }
    let mut call_pc: [i64; 64] = [0; 64];
    let res: i64 = run_vm(&code, &mut regs, &mut mem_buf, &mut call_pc);
    print!("{}\n", res);
}
