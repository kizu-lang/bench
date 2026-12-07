#[derive(Clone, Copy, PartialEq)]
#[repr(i32)]
enum ExprErr {
    Syntax,
    DivZero,
}

#[derive(Clone, Copy, PartialEq, Default)]
#[repr(i32)]
enum TokKind {
    #[default]
    Int,
    Var,
    Plus,
    Minus,
    Star,
    Slash,
    Percent,
    Eq,
    Ne,
    Lt,
    Le,
    Gt,
    Ge,
    And,
    Or,
    Bang,
    Question,
    Colon,
    LParen,
    RParen,
    Eof,
}

#[derive(Clone, Copy, PartialEq, Default)]
#[repr(i32)]
enum NodeKind {
    #[default]
    Lit,
    Var,
    UnaryNeg,
    UnaryNot,
    BinAdd,
    BinSub,
    BinMul,
    BinDiv,
    BinMod,
    BinEq,
    BinNe,
    BinLt,
    BinLe,
    BinGt,
    BinGe,
    BinAnd,
    BinOr,
    Ternary,
}

#[derive(Clone, Copy, Default)]
struct Token {
    kind: TokKind,
    val: i64,
}

#[derive(Clone, Copy, Default)]
struct AstNode {
    kind: NodeKind,
    val: i64,
    a: i32,
    b: i32,
    c: i32,
}

struct Parser {
    pos: i64,
}

fn node_push(nodes: &mut [AstNode], nb: &mut i64, node: AstNode) -> i32 {
    if *nb == 128 {
        panic!("scratch capacity exceeded");
    }
    let idx: i32 = *nb as i32;
    nodes[*nb as usize] = node;
    *nb += 1;
    idx
}

fn tokenize(src: &[u8], tokens: &mut [Token]) -> Result<usize, ExprErr> {
    use TokKind::*;

    let mut len = 0;
    let mut i = 0;
    while i < src.len() {
        let ch = src[i];
        let mut val = 0;
        let next = src.get(i + 1).copied();
        i += 1;
        let kind = match ch {
            b' ' | b'\t' | b'\n' => continue,
            b'0'..=b'9' => {
                val = i64::from(ch - b'0');
                while i < src.len() && src[i].is_ascii_digit() {
                    val = val * 10 + i64::from(src[i] - b'0');
                    i += 1;
                }
                Int
            }
            b'a'..=b'h' => {
                val = i64::from(ch - b'a');
                Var
            }
            b'+' => Plus,
            b'-' => Minus,
            b'*' => Star,
            b'/' => Slash,
            b'%' => Percent,
            b'(' => LParen,
            b')' => RParen,
            b'?' => Question,
            b':' => Colon,
            b'=' if next == Some(b'=') => {
                i += 1;
                Eq
            }
            b'!' if next == Some(b'=') => {
                i += 1;
                Ne
            }
            b'<' if next == Some(b'=') => {
                i += 1;
                Le
            }
            b'>' if next == Some(b'=') => {
                i += 1;
                Ge
            }
            b'&' if next == Some(b'&') => {
                i += 1;
                And
            }
            b'|' if next == Some(b'|') => {
                i += 1;
                Or
            }
            b'!' => Bang,
            b'<' => Lt,
            b'>' => Gt,
            _ => return Err(ExprErr::Syntax),
        };
        tokens[len] = Token { kind, val };
        len += 1;
    }
    tokens[len] = Token { kind: Eof, val: 0 };
    Ok(len + 1)
}

fn parse_ternary(
    toks: &[Token],
    p: &mut Parser,
    nodes: &mut [AstNode],
    nb: &mut i64,
) -> Result<i32, ExprErr> {
    let cond = parse_or(toks, p, nodes, nb)?;
    if toks[p.pos as usize].kind == TokKind::Question {
        p.pos += 1;

        let tv = parse_ternary(toks, p, nodes, nb)?;
        if toks[p.pos as usize].kind != TokKind::Colon {
            return Err(ExprErr::Syntax);
        }
        p.pos += 1;
        let fv = parse_ternary(toks, p, nodes, nb)?;
        return Ok(node_push(
            nodes,
            nb,
            AstNode {
                kind: NodeKind::Ternary,
                val: 0,
                a: cond,
                b: tv,
                c: fv,
            },
        ));
    }
    Ok(cond)
}

fn parse_or(
    toks: &[Token],
    p: &mut Parser,
    nodes: &mut [AstNode],
    nb: &mut i64,
) -> Result<i32, ExprErr> {
    let mut left = parse_and(toks, p, nodes, nb)?;
    while toks[p.pos as usize].kind == TokKind::Or {
        p.pos += 1;

        let right = parse_and(toks, p, nodes, nb)?;
        left = node_push(
            nodes,
            nb,
            AstNode {
                kind: NodeKind::BinOr,
                val: 0,
                a: left,
                b: right,
                c: 0,
            },
        );
    }
    Ok(left)
}

fn parse_and(
    toks: &[Token],
    p: &mut Parser,
    nodes: &mut [AstNode],
    nb: &mut i64,
) -> Result<i32, ExprErr> {
    let mut left = parse_eq(toks, p, nodes, nb)?;
    while toks[p.pos as usize].kind == TokKind::And {
        p.pos += 1;

        let right = parse_eq(toks, p, nodes, nb)?;
        left = node_push(
            nodes,
            nb,
            AstNode {
                kind: NodeKind::BinAnd,
                val: 0,
                a: left,
                b: right,
                c: 0,
            },
        );
    }
    Ok(left)
}

fn parse_eq(
    toks: &[Token],
    p: &mut Parser,
    nodes: &mut [AstNode],
    nb: &mut i64,
) -> Result<i32, ExprErr> {
    let mut left = parse_cmp(toks, p, nodes, nb)?;
    while toks[p.pos as usize].kind == TokKind::Eq || toks[p.pos as usize].kind == TokKind::Ne {
        let k: TokKind = toks[p.pos as usize].kind;
        p.pos += 1;

        let right = parse_cmp(toks, p, nodes, nb)?;
        let nk: NodeKind = if k == TokKind::Eq {
            NodeKind::BinEq
        } else {
            NodeKind::BinNe
        };
        left = node_push(
            nodes,
            nb,
            AstNode {
                kind: nk,
                val: 0,
                a: left,
                b: right,
                c: 0,
            },
        );
    }
    Ok(left)
}

fn parse_cmp(
    toks: &[Token],
    p: &mut Parser,
    nodes: &mut [AstNode],
    nb: &mut i64,
) -> Result<i32, ExprErr> {
    let mut left = parse_add(toks, p, nodes, nb)?;
    loop {
        let k: TokKind = toks[p.pos as usize].kind;
        if k == TokKind::Lt || k == TokKind::Le || k == TokKind::Gt || k == TokKind::Ge {
            p.pos += 1;

            let right = parse_add(toks, p, nodes, nb)?;
            let nk: NodeKind;
            if k == TokKind::Lt {
                nk = NodeKind::BinLt;
            } else if k == TokKind::Le {
                nk = NodeKind::BinLe;
            } else if k == TokKind::Gt {
                nk = NodeKind::BinGt;
            } else {
                nk = NodeKind::BinGe;
            }
            left = node_push(
                nodes,
                nb,
                AstNode {
                    kind: nk,
                    val: 0,
                    a: left,
                    b: right,
                    c: 0,
                },
            );
        } else {
            break;
        }
    }
    Ok(left)
}

fn parse_add(
    toks: &[Token],
    p: &mut Parser,
    nodes: &mut [AstNode],
    nb: &mut i64,
) -> Result<i32, ExprErr> {
    let mut left = parse_mul(toks, p, nodes, nb)?;
    while toks[p.pos as usize].kind == TokKind::Plus || toks[p.pos as usize].kind == TokKind::Minus
    {
        let k: TokKind = toks[p.pos as usize].kind;
        p.pos += 1;

        let right = parse_mul(toks, p, nodes, nb)?;
        let nk: NodeKind = if k == TokKind::Plus {
            NodeKind::BinAdd
        } else {
            NodeKind::BinSub
        };
        left = node_push(
            nodes,
            nb,
            AstNode {
                kind: nk,
                val: 0,
                a: left,
                b: right,
                c: 0,
            },
        );
    }
    Ok(left)
}

fn parse_mul(
    toks: &[Token],
    p: &mut Parser,
    nodes: &mut [AstNode],
    nb: &mut i64,
) -> Result<i32, ExprErr> {
    let mut left = parse_unary(toks, p, nodes, nb)?;
    while toks[p.pos as usize].kind == TokKind::Star
        || toks[p.pos as usize].kind == TokKind::Slash
        || toks[p.pos as usize].kind == TokKind::Percent
    {
        let k: TokKind = toks[p.pos as usize].kind;
        p.pos += 1;

        let right = parse_unary(toks, p, nodes, nb)?;
        let nk: NodeKind;
        if k == TokKind::Star {
            nk = NodeKind::BinMul;
        } else if k == TokKind::Slash {
            nk = NodeKind::BinDiv;
        } else {
            nk = NodeKind::BinMod;
        }
        left = node_push(
            nodes,
            nb,
            AstNode {
                kind: nk,
                val: 0,
                a: left,
                b: right,
                c: 0,
            },
        );
    }
    Ok(left)
}

fn parse_unary(
    toks: &[Token],
    p: &mut Parser,
    nodes: &mut [AstNode],
    nb: &mut i64,
) -> Result<i32, ExprErr> {
    let k: TokKind = toks[p.pos as usize].kind;
    if k == TokKind::Minus {
        p.pos += 1;

        let sub = parse_unary(toks, p, nodes, nb)?;
        return Ok(node_push(
            nodes,
            nb,
            AstNode {
                kind: NodeKind::UnaryNeg,
                val: 0,
                a: sub,
                b: 0,
                c: 0,
            },
        ));
    }
    if k == TokKind::Bang {
        p.pos += 1;

        let sub = parse_unary(toks, p, nodes, nb)?;
        return Ok(node_push(
            nodes,
            nb,
            AstNode {
                kind: NodeKind::UnaryNot,
                val: 0,
                a: sub,
                b: 0,
                c: 0,
            },
        ));
    }
    parse_primary(toks, p, nodes, nb)
}

fn parse_primary(
    toks: &[Token],
    p: &mut Parser,
    nodes: &mut [AstNode],
    nb: &mut i64,
) -> Result<i32, ExprErr> {
    let tok: Token = toks[p.pos as usize];
    if tok.kind == TokKind::Int {
        p.pos += 1;
        return Ok(node_push(
            nodes,
            nb,
            AstNode {
                kind: NodeKind::Lit,
                val: tok.val,
                a: 0,
                b: 0,
                c: 0,
            },
        ));
    }
    if tok.kind == TokKind::Var {
        p.pos += 1;
        return Ok(node_push(
            nodes,
            nb,
            AstNode {
                kind: NodeKind::Var,
                val: tok.val,
                a: 0,
                b: 0,
                c: 0,
            },
        ));
    }
    if tok.kind == TokKind::LParen {
        p.pos += 1;

        let inner = parse_ternary(toks, p, nodes, nb)?;
        if toks[p.pos as usize].kind != TokKind::RParen {
            return Err(ExprErr::Syntax);
        }
        p.pos += 1;
        return Ok(inner);
    }
    Err(ExprErr::Syntax)
}

fn eval_node(nodes: &[AstNode], idx: i32, vars: &[i64]) -> Result<i64, ExprErr> {
    let node: AstNode = nodes[idx as usize];

    match node.kind {
        NodeKind::Lit => Ok(node.val),
        NodeKind::Var => Ok(vars[node.val as usize]),
        NodeKind::UnaryNeg => {
            let lv = eval_node(nodes, node.a, vars)?;
            Ok(-lv)
        }
        NodeKind::UnaryNot => {
            let lv = eval_node(nodes, node.a, vars)?;
            Ok(if lv == 0 { 1 } else { 0 })
        }
        NodeKind::BinAdd => {
            let lv = eval_node(nodes, node.a, vars)?;
            let rv = eval_node(nodes, node.b, vars)?;
            Ok((lv as u64).wrapping_add(rv as u64) as i64)
        }
        NodeKind::BinSub => {
            let lv = eval_node(nodes, node.a, vars)?;
            let rv = eval_node(nodes, node.b, vars)?;
            Ok((lv as u64).wrapping_sub(rv as u64) as i64)
        }
        NodeKind::BinMul => {
            let lv = eval_node(nodes, node.a, vars)?;
            let rv = eval_node(nodes, node.b, vars)?;
            Ok((lv as u64).wrapping_mul(rv as u64) as i64)
        }
        NodeKind::BinDiv => {
            let lv = eval_node(nodes, node.a, vars)?;
            let rv = eval_node(nodes, node.b, vars)?;
            if rv == 0 {
                return Err(ExprErr::DivZero);
            }
            Ok(lv / rv)
        }
        NodeKind::BinMod => {
            let lv = eval_node(nodes, node.a, vars)?;
            let rv = eval_node(nodes, node.b, vars)?;
            if rv == 0 {
                return Err(ExprErr::DivZero);
            }
            Ok(lv % rv)
        }
        NodeKind::BinEq => {
            let lv = eval_node(nodes, node.a, vars)?;
            let rv = eval_node(nodes, node.b, vars)?;
            Ok(if lv == rv { 1 } else { 0 })
        }
        NodeKind::BinNe => {
            let lv = eval_node(nodes, node.a, vars)?;
            let rv = eval_node(nodes, node.b, vars)?;
            Ok(if lv != rv { 1 } else { 0 })
        }
        NodeKind::BinLt => {
            let lv = eval_node(nodes, node.a, vars)?;
            let rv = eval_node(nodes, node.b, vars)?;
            Ok(if lv < rv { 1 } else { 0 })
        }
        NodeKind::BinLe => {
            let lv = eval_node(nodes, node.a, vars)?;
            let rv = eval_node(nodes, node.b, vars)?;
            Ok(if lv <= rv { 1 } else { 0 })
        }
        NodeKind::BinGt => {
            let lv = eval_node(nodes, node.a, vars)?;
            let rv = eval_node(nodes, node.b, vars)?;
            Ok(if lv > rv { 1 } else { 0 })
        }
        NodeKind::BinGe => {
            let lv = eval_node(nodes, node.a, vars)?;
            let rv = eval_node(nodes, node.b, vars)?;
            Ok(if lv >= rv { 1 } else { 0 })
        }
        NodeKind::BinAnd => {
            let lv = eval_node(nodes, node.a, vars)?;
            if lv == 0 {
                return Ok(0);
            }
            let rv = eval_node(nodes, node.b, vars)?;
            Ok(if rv != 0 { 1 } else { 0 })
        }
        NodeKind::BinOr => {
            let lv = eval_node(nodes, node.a, vars)?;
            if lv != 0 {
                return Ok(1);
            }
            let rv = eval_node(nodes, node.b, vars)?;
            Ok(if rv != 0 { 1 } else { 0 })
        }
        NodeKind::Ternary => {
            let cv = eval_node(nodes, node.a, vars)?;
            let child: i32 = if cv != 0 { node.b } else { node.c };
            eval_node(nodes, child, vars)
        }
    }
}

fn compile_and_eval(
    tokens: &mut [Token],
    nodes: &mut [AstNode],
    src: &[u8],
    vars: &[i64],
) -> Result<i64, ExprErr> {
    let count = tokenize(src, tokens)?;
    let tokens = &tokens[..count];
    let mut node_count = 0;
    let mut parser = Parser { pos: 0 };
    let root = parse_ternary(tokens, &mut parser, nodes, &mut node_count)?;
    if tokens[parser.pos as usize].kind != TokKind::Eof {
        return Err(ExprErr::Syntax);
    }
    eval_node(nodes, root, vars)
}

fn main() {
    let exprs: [&[u8]; 16] = [
        b"(a + b * 3 - c) * (d + 7) / (e + 1) + (f % 17) - g + h * 2",
        b"((a < b) && (c >= d)) ? (a * c + b * d - e) : ((f + g) * h / (a + 3))",
        b"!(a == b) || (c != d && e < f) ? (g * 11 - h * 5 + (a + b) * 3) : (d - c)",
        b"((a * b + c * d) % 97) * ((e + f + g + h) / 3) - (-a + -b) * 2",
        b"(a + (b * (c - (d + (e * (f - g)))))) + h * (a + 1)",
        b"a > 5 ? (b > 3 ? a * b + c : b * c - d) : (e <= f ? g + h * 2 : h - g)",
        b"((a + 17) * (b + 23) - (c + 31) * (d + 37)) / ((e % 7) + 1) + f * g",
        b"(a == 0 || b == 0) ? 42 : ((c * d + e * f) / (g + h + 1) + a % 13)",
        b"((a + b) * (c + d) + (e + f) * (g + h)) - ((a - c) * (b - d))",
        b"-(a + b * 2) + -(c - d * 3) + (e * f) % (g + 5) + (h > 4 ? 100 : 200)",
        b"(a * 3 + b * 5 + c * 7 + d * 11) / (e - e) + f",
        b"((a + b) * c + d",
        b"(a <= b && b <= c) || (d >= e && e >= f) ? (a + b + c + d + e + f + g + h) : (a * 2 - h)",
        b"(((a + 1) * (b + 2)) / (c + 3) + ((d + 4) * (e + 5)) / (f + 6)) * (g - h + 9)",
        b"a + b - c + d - e + f - g + h + (a * b - c * d + e * f - g * h)",
        b"(a % 5 == 0) ? (b * c + d) : ((b % 3 == 1) ? (e * f - g) : (h * a + b - c))",
    ];
    let rounds: i64 = 18000;
    let mut token_store = vec![Token::default(); 2048];
    let mut node_store = vec![AstNode::default(); 2048];
    let mut vars: [i64; 8] = [0; 8];
    let mut acc: i64 = 0;
    let mut err_cnt: i64 = 0;
    for round in 0..rounds {
        for k in 0..8 {
            vars[k as usize] = ((round + 1) * (k + 3) * 17 + k * 7) % 101 + 1;
        }
        for ei in 0..16 {
            let offset: i64 = ei * 128;
            let tokens = &mut token_store[offset as usize..offset as usize + 128];
            let nodes = &mut node_store[offset as usize..offset as usize + 128];
            match compile_and_eval(tokens, nodes, exprs[ei as usize], &vars) {
                Ok(res) => acc ^= (res as u64).wrapping_add((round * 31 + ei) as u64) as i64,
                Err(_) => err_cnt += 1,
            }
        }
    }
    print!("{}\n{}\n", acc, err_cnt);
}
