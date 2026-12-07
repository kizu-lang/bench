const std = @import("std");
const allocator = std.heap.c_allocator;
extern "c" fn printf([*:0]const u8, ...) c_int;
fn allocate(comptime T: type, n: usize) []T {
    return allocator.alloc(T, n) catch @panic("allocation failed");
}

const ExprErr = enum(i32) {
    ok,
    syntax,
    divzero,
};

const TokKind = enum(i32) {
    int,
    variable,
    plus,
    minus,
    star,
    slash,
    percent,
    eq,
    ne,
    lt,
    le,
    gt,
    ge,
    logical_and,
    logical_or,
    bang,
    question,
    colon,
    lparen,
    rparen,
    eof,
};

const NodeKind = enum(i32) {
    lit,
    variable,
    unary_neg,
    unary_not,
    bin_add,
    bin_sub,
    bin_mul,
    bin_div,
    bin_mod,
    bin_eq,
    bin_ne,
    bin_lt,
    bin_le,
    bin_gt,
    bin_ge,
    bin_and,
    bin_or,
    ternary,
};

const Token = struct { kind: TokKind, val: i64 };

const AstNode = struct { kind: NodeKind, val: i64, a: i32, b: i32, c: i32 };

const Parser = struct { pos: i64 };

fn tok_push(tokens: []Token, tb: *i64, tok: Token) void {
    if (tb.* == 128) {
        @panic("scratch capacity exceeded");
    }
    tokens[@intCast(tb.*)] = tok;
    tb.* += 1;
}

fn node_push(nodes: []AstNode, nb: *i64, node: AstNode) i32 {
    if (nb.* == 128) {
        @panic("scratch capacity exceeded");
    }
    const idx: i32 = @as(i32, @truncate(nb.*));
    nodes[@intCast(nb.*)] = node;
    nb.* += 1;
    return idx;
}

fn tokenize(src: []const u8, n: i64, tokens: []Token, tb: *i64) ExprErr {
    var i: i64 = 0;
    while (i < n) {
        const ch: u8 = src[@intCast(i)];
        if (ch == ' ' or ch == '\t' or ch == '\n') {
            i += 1;
            continue;
        }
        if (ch >= '0' and ch <= '9') {
            var v: i64 = 0;
            while (i < n and src[@intCast(i)] >= '0' and src[@intCast(i)] <= '9') {
                v = v * 10 + @as(i64, @intCast((src[@intCast(i)] - '0')));
                i += 1;
            }
            tok_push(tokens, tb, .{ .kind = TokKind.int, .val = v });
            continue;
        }
        if (ch >= 'a' and ch <= 'h') {
            tok_push(tokens, tb, .{ .kind = TokKind.variable, .val = @as(i64, @intCast((ch - 'a'))) });
            i += 1;
            continue;
        }
        if (ch == '+') {
            tok_push(tokens, tb, .{ .kind = TokKind.plus, .val = 0 });
            i += 1;
        } else if (ch == '-') {
            tok_push(tokens, tb, .{ .kind = TokKind.minus, .val = 0 });
            i += 1;
        } else if (ch == '*') {
            tok_push(tokens, tb, .{ .kind = TokKind.star, .val = 0 });
            i += 1;
        } else if (ch == '/') {
            tok_push(tokens, tb, .{ .kind = TokKind.slash, .val = 0 });
            i += 1;
        } else if (ch == '%') {
            tok_push(tokens, tb, .{ .kind = TokKind.percent, .val = 0 });
            i += 1;
        } else if (ch == '(') {
            tok_push(tokens, tb, .{ .kind = TokKind.lparen, .val = 0 });
            i += 1;
        } else if (ch == ')') {
            tok_push(tokens, tb, .{ .kind = TokKind.rparen, .val = 0 });
            i += 1;
        } else if (ch == '?') {
            tok_push(tokens, tb, .{ .kind = TokKind.question, .val = 0 });
            i += 1;
        } else if (ch == ':') {
            tok_push(tokens, tb, .{ .kind = TokKind.colon, .val = 0 });
            i += 1;
        } else if (ch == '=' and i + 1 < n and src[@intCast(i + 1)] == '=') {
            tok_push(tokens, tb, .{ .kind = TokKind.eq, .val = 0 });
            i += 2;
        } else if (ch == '!') {
            if (i + 1 < n and src[@intCast(i + 1)] == '=') {
                tok_push(tokens, tb, .{ .kind = TokKind.ne, .val = 0 });
                i += 2;
            } else {
                tok_push(tokens, tb, .{ .kind = TokKind.bang, .val = 0 });
                i += 1;
            }
        } else if (ch == '<') {
            if (i + 1 < n and src[@intCast(i + 1)] == '=') {
                tok_push(tokens, tb, .{ .kind = TokKind.le, .val = 0 });
                i += 2;
            } else {
                tok_push(tokens, tb, .{ .kind = TokKind.lt, .val = 0 });
                i += 1;
            }
        } else if (ch == '>') {
            if (i + 1 < n and src[@intCast(i + 1)] == '=') {
                tok_push(tokens, tb, .{ .kind = TokKind.ge, .val = 0 });
                i += 2;
            } else {
                tok_push(tokens, tb, .{ .kind = TokKind.gt, .val = 0 });
                i += 1;
            }
        } else if (ch == '&' and i + 1 < n and src[@intCast(i + 1)] == '&') {
            tok_push(tokens, tb, .{ .kind = TokKind.logical_and, .val = 0 });
            i += 2;
        } else if (ch == '|' and i + 1 < n and src[@intCast(i + 1)] == '|') {
            tok_push(tokens, tb, .{ .kind = TokKind.logical_or, .val = 0 });
            i += 2;
        } else {
            return ExprErr.syntax;
        }
    }
    tok_push(tokens, tb, .{ .kind = TokKind.eof, .val = 0 });
    return ExprErr.ok;
}

fn parse_ternary(toks: []const Token, p: *Parser, nodes: []AstNode, nb: *i64, out: *i32) ExprErr {
    var cond: i32 = 0;
    var e: ExprErr = parse_or(toks, p, nodes, nb, &cond);
    if (e != ExprErr.ok) {
        return e;
    }
    if (toks[@intCast(p.pos)].kind == TokKind.question) {
        p.pos += 1;
        var tv: i32 = 0;
        var fv: i32 = 0;
        e = parse_ternary(toks, p, nodes, nb, &tv);
        if (e != ExprErr.ok) {
            return e;
        }
        if (toks[@intCast(p.pos)].kind != TokKind.colon) {
            return ExprErr.syntax;
        }
        p.pos += 1;
        e = parse_ternary(toks, p, nodes, nb, &fv);
        if (e != ExprErr.ok) {
            return e;
        }
        out.* = node_push(nodes, nb, .{ .kind = NodeKind.ternary, .val = 0, .a = cond, .b = tv, .c = fv });
        return ExprErr.ok;
    }
    out.* = cond;
    return ExprErr.ok;
}

fn parse_or(toks: []const Token, p: *Parser, nodes: []AstNode, nb: *i64, out: *i32) ExprErr {
    var left: i32 = 0;
    var e: ExprErr = parse_and(toks, p, nodes, nb, &left);
    if (e != ExprErr.ok) {
        return e;
    }
    while (toks[@intCast(p.pos)].kind == TokKind.logical_or) {
        p.pos += 1;
        var right: i32 = 0;
        e = parse_and(toks, p, nodes, nb, &right);
        if (e != ExprErr.ok) {
            return e;
        }
        left = node_push(nodes, nb, .{ .kind = NodeKind.bin_or, .val = 0, .a = left, .b = right, .c = 0 });
    }
    out.* = left;
    return ExprErr.ok;
}

fn parse_and(toks: []const Token, p: *Parser, nodes: []AstNode, nb: *i64, out: *i32) ExprErr {
    var left: i32 = 0;
    var e: ExprErr = parse_eq(toks, p, nodes, nb, &left);
    if (e != ExprErr.ok) {
        return e;
    }
    while (toks[@intCast(p.pos)].kind == TokKind.logical_and) {
        p.pos += 1;
        var right: i32 = 0;
        e = parse_eq(toks, p, nodes, nb, &right);
        if (e != ExprErr.ok) {
            return e;
        }
        left = node_push(nodes, nb, .{ .kind = NodeKind.bin_and, .val = 0, .a = left, .b = right, .c = 0 });
    }
    out.* = left;
    return ExprErr.ok;
}

fn parse_eq(toks: []const Token, p: *Parser, nodes: []AstNode, nb: *i64, out: *i32) ExprErr {
    var left: i32 = 0;
    var e: ExprErr = parse_cmp(toks, p, nodes, nb, &left);
    if (e != ExprErr.ok) {
        return e;
    }
    while (toks[@intCast(p.pos)].kind == TokKind.eq or toks[@intCast(p.pos)].kind == TokKind.ne) {
        const k: TokKind = toks[@intCast(p.pos)].kind;
        p.pos += 1;
        var right: i32 = 0;
        e = parse_cmp(toks, p, nodes, nb, &right);
        if (e != ExprErr.ok) {
            return e;
        }
        const nk: NodeKind = if (k == TokKind.eq) NodeKind.bin_eq else NodeKind.bin_ne;
        left = node_push(nodes, nb, .{ .kind = nk, .val = 0, .a = left, .b = right, .c = 0 });
    }
    out.* = left;
    return ExprErr.ok;
}

fn parse_cmp(toks: []const Token, p: *Parser, nodes: []AstNode, nb: *i64, out: *i32) ExprErr {
    var left: i32 = 0;
    var e: ExprErr = parse_add(toks, p, nodes, nb, &left);
    if (e != ExprErr.ok) {
        return e;
    }
    while (true) {
        const k: TokKind = toks[@intCast(p.pos)].kind;
        if (k == TokKind.lt or k == TokKind.le or k == TokKind.gt or k == TokKind.ge) {
            p.pos += 1;
            var right: i32 = 0;
            e = parse_add(toks, p, nodes, nb, &right);
            if (e != ExprErr.ok) {
                return e;
            }
            var nk: NodeKind = undefined;
            if (k == TokKind.lt) {
                nk = NodeKind.bin_lt;
            } else if (k == TokKind.le) {
                nk = NodeKind.bin_le;
            } else if (k == TokKind.gt) {
                nk = NodeKind.bin_gt;
            } else {
                nk = NodeKind.bin_ge;
            }
            left = node_push(nodes, nb, .{ .kind = nk, .val = 0, .a = left, .b = right, .c = 0 });
        } else {
            break;
        }
    }
    out.* = left;
    return ExprErr.ok;
}

fn parse_add(toks: []const Token, p: *Parser, nodes: []AstNode, nb: *i64, out: *i32) ExprErr {
    var left: i32 = 0;
    var e: ExprErr = parse_mul(toks, p, nodes, nb, &left);
    if (e != ExprErr.ok) {
        return e;
    }
    while (toks[@intCast(p.pos)].kind == TokKind.plus or toks[@intCast(p.pos)].kind == TokKind.minus) {
        const k: TokKind = toks[@intCast(p.pos)].kind;
        p.pos += 1;
        var right: i32 = 0;
        e = parse_mul(toks, p, nodes, nb, &right);
        if (e != ExprErr.ok) {
            return e;
        }
        const nk: NodeKind = if (k == TokKind.plus) NodeKind.bin_add else NodeKind.bin_sub;
        left = node_push(nodes, nb, .{ .kind = nk, .val = 0, .a = left, .b = right, .c = 0 });
    }
    out.* = left;
    return ExprErr.ok;
}

fn parse_mul(toks: []const Token, p: *Parser, nodes: []AstNode, nb: *i64, out: *i32) ExprErr {
    var left: i32 = 0;
    var e: ExprErr = parse_unary(toks, p, nodes, nb, &left);
    if (e != ExprErr.ok) {
        return e;
    }
    while (toks[@intCast(p.pos)].kind == TokKind.star or toks[@intCast(p.pos)].kind == TokKind.slash or toks[@intCast(p.pos)].kind == TokKind.percent) {
        const k: TokKind = toks[@intCast(p.pos)].kind;
        p.pos += 1;
        var right: i32 = 0;
        e = parse_unary(toks, p, nodes, nb, &right);
        if (e != ExprErr.ok) {
            return e;
        }
        var nk: NodeKind = undefined;
        if (k == TokKind.star) {
            nk = NodeKind.bin_mul;
        } else if (k == TokKind.slash) {
            nk = NodeKind.bin_div;
        } else {
            nk = NodeKind.bin_mod;
        }
        left = node_push(nodes, nb, .{ .kind = nk, .val = 0, .a = left, .b = right, .c = 0 });
    }
    out.* = left;
    return ExprErr.ok;
}

fn parse_unary(toks: []const Token, p: *Parser, nodes: []AstNode, nb: *i64, out: *i32) ExprErr {
    const k: TokKind = toks[@intCast(p.pos)].kind;
    if (k == TokKind.minus) {
        p.pos += 1;
        var sub: i32 = 0;
        const e: ExprErr = parse_unary(toks, p, nodes, nb, &sub);
        if (e != ExprErr.ok) {
            return e;
        }
        out.* = node_push(nodes, nb, .{ .kind = NodeKind.unary_neg, .val = 0, .a = sub, .b = 0, .c = 0 });
        return ExprErr.ok;
    }
    if (k == TokKind.bang) {
        p.pos += 1;
        var sub: i32 = 0;
        const e: ExprErr = parse_unary(toks, p, nodes, nb, &sub);
        if (e != ExprErr.ok) {
            return e;
        }
        out.* = node_push(nodes, nb, .{ .kind = NodeKind.unary_not, .val = 0, .a = sub, .b = 0, .c = 0 });
        return ExprErr.ok;
    }
    return parse_primary(toks, p, nodes, nb, out);
}

fn parse_primary(toks: []const Token, p: *Parser, nodes: []AstNode, nb: *i64, out: *i32) ExprErr {
    const tok: Token = toks[@intCast(p.pos)];
    if (tok.kind == TokKind.int) {
        p.pos += 1;
        out.* = node_push(nodes, nb, .{ .kind = NodeKind.lit, .val = tok.val, .a = 0, .b = 0, .c = 0 });
        return ExprErr.ok;
    }
    if (tok.kind == TokKind.variable) {
        p.pos += 1;
        out.* = node_push(nodes, nb, .{ .kind = NodeKind.variable, .val = tok.val, .a = 0, .b = 0, .c = 0 });
        return ExprErr.ok;
    }
    if (tok.kind == TokKind.lparen) {
        p.pos += 1;
        var inner: i32 = 0;
        const e: ExprErr = parse_ternary(toks, p, nodes, nb, &inner);
        if (e != ExprErr.ok) {
            return e;
        }
        if (toks[@intCast(p.pos)].kind != TokKind.rparen) {
            return ExprErr.syntax;
        }
        p.pos += 1;
        out.* = inner;
        return ExprErr.ok;
    }
    return ExprErr.syntax;
}

fn eval_node(nodes: []const AstNode, idx: i32, vars: []const i64, out: *i64) ExprErr {
    const node: AstNode = nodes[@intCast(idx)];
    var lv: i64 = 0;
    var rv: i64 = 0;
    var cv: i64 = 0;
    var e: ExprErr = undefined;
    switch (node.kind) {
        NodeKind.lit => {
            out.* = node.val;
            return ExprErr.ok;
        },
        NodeKind.variable => {
            out.* = vars[@intCast(node.val)];
            return ExprErr.ok;
        },
        NodeKind.unary_neg => {
            e = eval_node(nodes, node.a, vars, &lv);
            if (e != ExprErr.ok) {
                return e;
            }
            out.* = -lv;
            return ExprErr.ok;
        },
        NodeKind.unary_not => {
            e = eval_node(nodes, node.a, vars, &lv);
            if (e != ExprErr.ok) {
                return e;
            }
            out.* = if (lv == 0) 1 else 0;
            return ExprErr.ok;
        },
        NodeKind.bin_add => {
            e = eval_node(nodes, node.a, vars, &lv);
            if (e != ExprErr.ok) {
                return e;
            }
            e = eval_node(nodes, node.b, vars, &rv);
            if (e != ExprErr.ok) {
                return e;
            }
            out.* = @as(i64, @bitCast((@as(u64, @bitCast(lv)) +% @as(u64, @bitCast(rv)))));
            return ExprErr.ok;
        },
        NodeKind.bin_sub => {
            e = eval_node(nodes, node.a, vars, &lv);
            if (e != ExprErr.ok) {
                return e;
            }
            e = eval_node(nodes, node.b, vars, &rv);
            if (e != ExprErr.ok) {
                return e;
            }
            out.* = @as(i64, @bitCast((@as(u64, @bitCast(lv)) -% @as(u64, @bitCast(rv)))));
            return ExprErr.ok;
        },
        NodeKind.bin_mul => {
            e = eval_node(nodes, node.a, vars, &lv);
            if (e != ExprErr.ok) {
                return e;
            }
            e = eval_node(nodes, node.b, vars, &rv);
            if (e != ExprErr.ok) {
                return e;
            }
            out.* = @as(i64, @bitCast((@as(u64, @bitCast(lv)) *% @as(u64, @bitCast(rv)))));
            return ExprErr.ok;
        },
        NodeKind.bin_div => {
            e = eval_node(nodes, node.a, vars, &lv);
            if (e != ExprErr.ok) {
                return e;
            }
            e = eval_node(nodes, node.b, vars, &rv);
            if (e != ExprErr.ok) {
                return e;
            }
            if (rv == 0) {
                return ExprErr.divzero;
            }
            out.* = @divTrunc(lv, rv);
            return ExprErr.ok;
        },
        NodeKind.bin_mod => {
            e = eval_node(nodes, node.a, vars, &lv);
            if (e != ExprErr.ok) {
                return e;
            }
            e = eval_node(nodes, node.b, vars, &rv);
            if (e != ExprErr.ok) {
                return e;
            }
            if (rv == 0) {
                return ExprErr.divzero;
            }
            out.* = @rem(lv, rv);
            return ExprErr.ok;
        },
        NodeKind.bin_eq => {
            e = eval_node(nodes, node.a, vars, &lv);
            if (e != ExprErr.ok) {
                return e;
            }
            e = eval_node(nodes, node.b, vars, &rv);
            if (e != ExprErr.ok) {
                return e;
            }
            out.* = if (lv == rv) 1 else 0;
            return ExprErr.ok;
        },
        NodeKind.bin_ne => {
            e = eval_node(nodes, node.a, vars, &lv);
            if (e != ExprErr.ok) {
                return e;
            }
            e = eval_node(nodes, node.b, vars, &rv);
            if (e != ExprErr.ok) {
                return e;
            }
            out.* = if (lv != rv) 1 else 0;
            return ExprErr.ok;
        },
        NodeKind.bin_lt => {
            e = eval_node(nodes, node.a, vars, &lv);
            if (e != ExprErr.ok) {
                return e;
            }
            e = eval_node(nodes, node.b, vars, &rv);
            if (e != ExprErr.ok) {
                return e;
            }
            out.* = if (lv < rv) 1 else 0;
            return ExprErr.ok;
        },
        NodeKind.bin_le => {
            e = eval_node(nodes, node.a, vars, &lv);
            if (e != ExprErr.ok) {
                return e;
            }
            e = eval_node(nodes, node.b, vars, &rv);
            if (e != ExprErr.ok) {
                return e;
            }
            out.* = if (lv <= rv) 1 else 0;
            return ExprErr.ok;
        },
        NodeKind.bin_gt => {
            e = eval_node(nodes, node.a, vars, &lv);
            if (e != ExprErr.ok) {
                return e;
            }
            e = eval_node(nodes, node.b, vars, &rv);
            if (e != ExprErr.ok) {
                return e;
            }
            out.* = if (lv > rv) 1 else 0;
            return ExprErr.ok;
        },
        NodeKind.bin_ge => {
            e = eval_node(nodes, node.a, vars, &lv);
            if (e != ExprErr.ok) {
                return e;
            }
            e = eval_node(nodes, node.b, vars, &rv);
            if (e != ExprErr.ok) {
                return e;
            }
            out.* = if (lv >= rv) 1 else 0;
            return ExprErr.ok;
        },
        NodeKind.bin_and => {
            e = eval_node(nodes, node.a, vars, &lv);
            if (e != ExprErr.ok) {
                return e;
            }
            if (lv == 0) {
                out.* = 0;
                return ExprErr.ok;
            }
            e = eval_node(nodes, node.b, vars, &rv);
            if (e != ExprErr.ok) {
                return e;
            }
            out.* = if (rv != 0) 1 else 0;
            return ExprErr.ok;
        },
        NodeKind.bin_or => {
            e = eval_node(nodes, node.a, vars, &lv);
            if (e != ExprErr.ok) {
                return e;
            }
            if (lv != 0) {
                out.* = 1;
                return ExprErr.ok;
            }
            e = eval_node(nodes, node.b, vars, &rv);
            if (e != ExprErr.ok) {
                return e;
            }
            out.* = if (rv != 0) 1 else 0;
            return ExprErr.ok;
        },
        NodeKind.ternary => {
            e = eval_node(nodes, node.a, vars, &cv);
            if (e != ExprErr.ok) {
                return e;
            }
            const child: i32 = if (cv != 0) node.b else node.c;
            return eval_node(nodes, child, vars, out);
        },
    }
    return ExprErr.syntax;
}

fn compile_and_eval(tokens: []Token, nodes: []AstNode, src: []const u8, slen: i64, vars: []const i64, out: *i64) ExprErr {
    var tok_count: i64 = 0;
    var e: ExprErr = tokenize(src, slen, tokens, &tok_count);
    if (e != ExprErr.ok) {
        return e;
    }
    var node_count: i64 = 0;
    var parser: Parser = .{ .pos = 0 };
    var root: i32 = 0;
    e = parse_ternary(tokens, &parser, nodes, &node_count, &root);
    if (e != ExprErr.ok) {
        return e;
    }
    if (tokens[@intCast(parser.pos)].kind != TokKind.eof) {
        return ExprErr.syntax;
    }
    return eval_node(nodes, root, vars, out);
}

pub fn main() void {
    const exprs: [16][]const u8 = [_][]const u8{
        "(a + b * 3 - c) * (d + 7) / (e + 1) + (f % 17) - g + h * 2",
        "((a < b) && (c >= d)) ? (a * c + b * d - e) : ((f + g) * h / (a + 3))",
        "!(a == b) || (c != d && e < f) ? (g * 11 - h * 5 + (a + b) * 3) : (d - c)",
        "((a * b + c * d) % 97) * ((e + f + g + h) / 3) - (-a + -b) * 2",
        "(a + (b * (c - (d + (e * (f - g)))))) + h * (a + 1)",
        "a > 5 ? (b > 3 ? a * b + c : b * c - d) : (e <= f ? g + h * 2 : h - g)",
        "((a + 17) * (b + 23) - (c + 31) * (d + 37)) / ((e % 7) + 1) + f * g",
        "(a == 0 || b == 0) ? 42 : ((c * d + e * f) / (g + h + 1) + a % 13)",
        "((a + b) * (c + d) + (e + f) * (g + h)) - ((a - c) * (b - d))",
        "-(a + b * 2) + -(c - d * 3) + (e * f) % (g + 5) + (h > 4 ? 100 : 200)",
        "(a * 3 + b * 5 + c * 7 + d * 11) / (e - e) + f",
        "((a + b) * c + d",
        "(a <= b && b <= c) || (d >= e && e >= f) ? (a + b + c + d + e + f + g + h) : (a * 2 - h)",
        "(((a + 1) * (b + 2)) / (c + 3) + ((d + 4) * (e + 5)) / (f + 6)) * (g - h + 9)",
        "a + b - c + d - e + f - g + h + (a * b - c * d + e * f - g * h)",
        "(a % 5 == 0) ? (b * c + d) : ((b % 3 == 1) ? (e * f - g) : (h * a + b - c))",
    };
    var elens: [16]i64 = @splat(0);
    {
        var i: i32 = 0;
        while (i < 16) : (i += 1) {
            elens[@intCast(i)] = @as(i64, @intCast(exprs[@intCast(i)].len));
        }
    }
    const rounds: i64 = 18000;
    const token_store = allocate(Token, 2048);
    defer allocator.free(token_store);
    const node_store = allocate(AstNode, 2048);
    defer allocator.free(node_store);
    var vars: [8]i64 = @splat(0);
    var acc: i64 = 0;
    var err_cnt: i64 = 0;
    {
        var round: i64 = 0;
        while (round < rounds) : (round += 1) {
            {
                var k: i64 = 0;
                while (k < 8) : (k += 1) {
                    vars[@intCast(k)] = @rem(((round + 1) * (k + 3) * 17 + k * 7), 101) + 1;
                }
            }
            {
                var ei: i64 = 0;
                while (ei < 16) : (ei += 1) {
                    const offset: i64 = ei * 128;
                    const tokens = token_store[@as(usize, @intCast(offset)) .. @as(usize, @intCast(offset)) + 128];
                    const nodes = node_store[@as(usize, @intCast(offset)) .. @as(usize, @intCast(offset)) + 128];
                    var res: i64 = 0;
                    if (compile_and_eval(tokens, nodes, exprs[@intCast(ei)], elens[@intCast(ei)], &vars, &res) != ExprErr.ok) {
                        err_cnt += 1;
                        continue;
                    }
                    acc ^= @as(i64, @bitCast((@as(u64, @bitCast(res)) +% @as(u64, @bitCast((round * 31 + ei))))));
                }
            }
        }
    }
    _ = printf("%lld\n%lld\n", acc, err_cnt);
}
