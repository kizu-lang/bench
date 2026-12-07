#include <inttypes.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef enum {
    ERR_OK = 0,
    ERR_SYNTAX = 1,
    ERR_DIVZERO = 2
} ExprErr;

typedef enum {
    TOK_INT, TOK_VAR,
    TOK_PLUS, TOK_MINUS, TOK_STAR, TOK_SLASH, TOK_PERCENT,
    TOK_EQ, TOK_NE, TOK_LT, TOK_LE, TOK_GT, TOK_GE,
    TOK_AND, TOK_OR, TOK_BANG,
    TOK_QUESTION, TOK_COLON, TOK_LPAREN, TOK_RPAREN, TOK_EOF
} TokKind;

typedef struct {
    TokKind kind;
    int64_t val;
} Token;

typedef enum {
    NODE_LIT, NODE_VAR,
    NODE_UNARY_NEG, NODE_UNARY_NOT,
    NODE_BIN_ADD, NODE_BIN_SUB, NODE_BIN_MUL, NODE_BIN_DIV, NODE_BIN_MOD,
    NODE_BIN_EQ, NODE_BIN_NE, NODE_BIN_LT, NODE_BIN_LE, NODE_BIN_GT, NODE_BIN_GE,
    NODE_BIN_AND, NODE_BIN_OR,
    NODE_TERNARY
} NodeKind;

typedef struct {
    NodeKind kind;
    int64_t val;
    int32_t a, b, c;
} AstNode;

typedef struct {
    uint8_t *base;
    size_t cap;
    size_t off;
} ScratchArena;

static void *arena_alloc(ScratchArena *a, size_t bytes, size_t align) {
    size_t p = (a->off + (align - 1)) & ~(align - 1);
    if (p + bytes > a->cap) { abort(); }
    a->off = p + bytes;
    return a->base + p;
}

typedef struct {
    Token *data;
    int64_t len;
    int64_t cap;
} TokBuf;

typedef struct {
    AstNode *data;
    int64_t len;
    int64_t cap;
} NodeBuf;

static void tok_push(ScratchArena *a, TokBuf *tb, Token t) {
    if (tb->len == tb->cap) {
        int64_t ncap = tb->cap * 2;
        Token *nd = (Token *)arena_alloc(a, (size_t)ncap * sizeof(Token), 8);
        memcpy(nd, tb->data, (size_t)tb->len * sizeof(Token));
        tb->data = nd;
        tb->cap = ncap;
    }
    tb->data[tb->len++] = t;
}

static int32_t node_push(ScratchArena *a, NodeBuf *nb, AstNode n) {
    if (nb->len == nb->cap) {
        int64_t ncap = nb->cap * 2;
        AstNode *nd = (AstNode *)arena_alloc(a, (size_t)ncap * sizeof(AstNode), 8);
        memcpy(nd, nb->data, (size_t)nb->len * sizeof(AstNode));
        nb->data = nd;
        nb->cap = ncap;
    }
    int32_t idx = (int32_t)nb->len;
    nb->data[nb->len++] = n;
    return idx;
}

static ExprErr tokenize(ScratchArena *a, const char *src, int64_t n, TokBuf *out) {
    int64_t i = 0;
    while (i < n) {
        uint8_t ch = (uint8_t)src[i];
        if (ch == ' ' || ch == '\t' || ch == '\n') { i++; continue; }
        if (ch >= '0' && ch <= '9') {
            int64_t v = 0;
            while (i < n && src[i] >= '0' && src[i] <= '9') {
                v = v * 10 + (int64_t)(src[i] - '0');
                i++;
            }
            tok_push(a, out, (Token){ TOK_INT, v });
            continue;
        }
        if (ch >= 'a' && ch <= 'h') {
            tok_push(a, out, (Token){ TOK_VAR, (int64_t)(ch - 'a') });
            i++;
            continue;
        }
        if (ch == '+') { tok_push(a, out, (Token){ TOK_PLUS, 0 }); i++; }
        else if (ch == '-') { tok_push(a, out, (Token){ TOK_MINUS, 0 }); i++; }
        else if (ch == '*') { tok_push(a, out, (Token){ TOK_STAR, 0 }); i++; }
        else if (ch == '/') { tok_push(a, out, (Token){ TOK_SLASH, 0 }); i++; }
        else if (ch == '%') { tok_push(a, out, (Token){ TOK_PERCENT, 0 }); i++; }
        else if (ch == '(') { tok_push(a, out, (Token){ TOK_LPAREN, 0 }); i++; }
        else if (ch == ')') { tok_push(a, out, (Token){ TOK_RPAREN, 0 }); i++; }
        else if (ch == '?') { tok_push(a, out, (Token){ TOK_QUESTION, 0 }); i++; }
        else if (ch == ':') { tok_push(a, out, (Token){ TOK_COLON, 0 }); i++; }
        else if (ch == '=' && i + 1 < n && src[i + 1] == '=') { tok_push(a, out, (Token){ TOK_EQ, 0 }); i += 2; }
        else if (ch == '!') {
            if (i + 1 < n && src[i + 1] == '=') { tok_push(a, out, (Token){ TOK_NE, 0 }); i += 2; }
            else { tok_push(a, out, (Token){ TOK_BANG, 0 }); i++; }
        } else if (ch == '<') {
            if (i + 1 < n && src[i + 1] == '=') { tok_push(a, out, (Token){ TOK_LE, 0 }); i += 2; }
            else { tok_push(a, out, (Token){ TOK_LT, 0 }); i++; }
        } else if (ch == '>') {
            if (i + 1 < n && src[i + 1] == '=') { tok_push(a, out, (Token){ TOK_GE, 0 }); i += 2; }
            else { tok_push(a, out, (Token){ TOK_GT, 0 }); i++; }
        } else if (ch == '&' && i + 1 < n && src[i + 1] == '&') { tok_push(a, out, (Token){ TOK_AND, 0 }); i += 2; }
        else if (ch == '|' && i + 1 < n && src[i + 1] == '|') { tok_push(a, out, (Token){ TOK_OR, 0 }); i += 2; }
        else return ERR_SYNTAX;
    }
    tok_push(a, out, (Token){ TOK_EOF, 0 });
    return ERR_OK;
}

typedef struct { int64_t pos; } Parser;

static ExprErr parse_ternary(ScratchArena *a, const Token *toks, Parser *p, NodeBuf *nodes, int32_t *out);
static ExprErr parse_or(ScratchArena *a, const Token *toks, Parser *p, NodeBuf *nodes, int32_t *out);
static ExprErr parse_and(ScratchArena *a, const Token *toks, Parser *p, NodeBuf *nodes, int32_t *out);
static ExprErr parse_eq(ScratchArena *a, const Token *toks, Parser *p, NodeBuf *nodes, int32_t *out);
static ExprErr parse_cmp(ScratchArena *a, const Token *toks, Parser *p, NodeBuf *nodes, int32_t *out);
static ExprErr parse_add(ScratchArena *a, const Token *toks, Parser *p, NodeBuf *nodes, int32_t *out);
static ExprErr parse_mul(ScratchArena *a, const Token *toks, Parser *p, NodeBuf *nodes, int32_t *out);
static ExprErr parse_unary(ScratchArena *a, const Token *toks, Parser *p, NodeBuf *nodes, int32_t *out);
static ExprErr parse_primary(ScratchArena *a, const Token *toks, Parser *p, NodeBuf *nodes, int32_t *out);

static ExprErr parse_ternary(ScratchArena *a, const Token *toks, Parser *p, NodeBuf *nodes, int32_t *out) {
    int32_t cond = 0;
    ExprErr e = parse_or(a, toks, p, nodes, &cond);
    if (e != ERR_OK) return e;
    if (toks[p->pos].kind == TOK_QUESTION) {
        p->pos++;
        int32_t tv = 0, fv = 0;
        e = parse_ternary(a, toks, p, nodes, &tv);
        if (e != ERR_OK) return e;
        if (toks[p->pos].kind != TOK_COLON) return ERR_SYNTAX;
        p->pos++;
        e = parse_ternary(a, toks, p, nodes, &fv);
        if (e != ERR_OK) return e;
        *out = node_push(a, nodes, (AstNode){ NODE_TERNARY, 0, cond, tv, fv });
        return ERR_OK;
    }
    *out = cond;
    return ERR_OK;
}

static ExprErr parse_or(ScratchArena *a, const Token *toks, Parser *p, NodeBuf *nodes, int32_t *out) {
    int32_t left = 0;
    ExprErr e = parse_and(a, toks, p, nodes, &left);
    if (e != ERR_OK) return e;
    while (toks[p->pos].kind == TOK_OR) {
        p->pos++;
        int32_t right = 0;
        e = parse_and(a, toks, p, nodes, &right);
        if (e != ERR_OK) return e;
        left = node_push(a, nodes, (AstNode){ NODE_BIN_OR, 0, left, right, 0 });
    }
    *out = left;
    return ERR_OK;
}

static ExprErr parse_and(ScratchArena *a, const Token *toks, Parser *p, NodeBuf *nodes, int32_t *out) {
    int32_t left = 0;
    ExprErr e = parse_eq(a, toks, p, nodes, &left);
    if (e != ERR_OK) return e;
    while (toks[p->pos].kind == TOK_AND) {
        p->pos++;
        int32_t right = 0;
        e = parse_eq(a, toks, p, nodes, &right);
        if (e != ERR_OK) return e;
        left = node_push(a, nodes, (AstNode){ NODE_BIN_AND, 0, left, right, 0 });
    }
    *out = left;
    return ERR_OK;
}

static ExprErr parse_eq(ScratchArena *a, const Token *toks, Parser *p, NodeBuf *nodes, int32_t *out) {
    int32_t left = 0;
    ExprErr e = parse_cmp(a, toks, p, nodes, &left);
    if (e != ERR_OK) return e;
    while (toks[p->pos].kind == TOK_EQ || toks[p->pos].kind == TOK_NE) {
        TokKind k = toks[p->pos++].kind;
        int32_t right = 0;
        e = parse_cmp(a, toks, p, nodes, &right);
        if (e != ERR_OK) return e;
        left = node_push(a, nodes, (AstNode){ k == TOK_EQ ? NODE_BIN_EQ : NODE_BIN_NE, 0, left, right, 0 });
    }
    *out = left;
    return ERR_OK;
}

static ExprErr parse_cmp(ScratchArena *a, const Token *toks, Parser *p, NodeBuf *nodes, int32_t *out) {
    int32_t left = 0;
    ExprErr e = parse_add(a, toks, p, nodes, &left);
    if (e != ERR_OK) return e;
    for (;;) {
        TokKind k = toks[p->pos].kind;
        if (k == TOK_LT || k == TOK_LE || k == TOK_GT || k == TOK_GE) {
            p->pos++;
            int32_t right = 0;
            e = parse_add(a, toks, p, nodes, &right);
            if (e != ERR_OK) return e;
            NodeKind nk = (k == TOK_LT) ? NODE_BIN_LT : (k == TOK_LE) ? NODE_BIN_LE : (k == TOK_GT) ? NODE_BIN_GT : NODE_BIN_GE;
            left = node_push(a, nodes, (AstNode){ nk, 0, left, right, 0 });
        } else break;
    }
    *out = left;
    return ERR_OK;
}

static ExprErr parse_add(ScratchArena *a, const Token *toks, Parser *p, NodeBuf *nodes, int32_t *out) {
    int32_t left = 0;
    ExprErr e = parse_mul(a, toks, p, nodes, &left);
    if (e != ERR_OK) return e;
    while (toks[p->pos].kind == TOK_PLUS || toks[p->pos].kind == TOK_MINUS) {
        TokKind k = toks[p->pos++].kind;
        int32_t right = 0;
        e = parse_mul(a, toks, p, nodes, &right);
        if (e != ERR_OK) return e;
        left = node_push(a, nodes, (AstNode){ k == TOK_PLUS ? NODE_BIN_ADD : NODE_BIN_SUB, 0, left, right, 0 });
    }
    *out = left;
    return ERR_OK;
}

static ExprErr parse_mul(ScratchArena *a, const Token *toks, Parser *p, NodeBuf *nodes, int32_t *out) {
    int32_t left = 0;
    ExprErr e = parse_unary(a, toks, p, nodes, &left);
    if (e != ERR_OK) return e;
    while (toks[p->pos].kind == TOK_STAR || toks[p->pos].kind == TOK_SLASH || toks[p->pos].kind == TOK_PERCENT) {
        TokKind k = toks[p->pos++].kind;
        int32_t right = 0;
        e = parse_unary(a, toks, p, nodes, &right);
        if (e != ERR_OK) return e;
        NodeKind nk = (k == TOK_STAR) ? NODE_BIN_MUL : (k == TOK_SLASH) ? NODE_BIN_DIV : NODE_BIN_MOD;
        left = node_push(a, nodes, (AstNode){ nk, 0, left, right, 0 });
    }
    *out = left;
    return ERR_OK;
}

static ExprErr parse_unary(ScratchArena *a, const Token *toks, Parser *p, NodeBuf *nodes, int32_t *out) {
    TokKind k = toks[p->pos].kind;
    if (k == TOK_MINUS) {
        p->pos++;
        int32_t sub = 0;
        ExprErr e = parse_unary(a, toks, p, nodes, &sub);
        if (e != ERR_OK) return e;
        *out = node_push(a, nodes, (AstNode){ NODE_UNARY_NEG, 0, sub, 0, 0 });
        return ERR_OK;
    }
    if (k == TOK_BANG) {
        p->pos++;
        int32_t sub = 0;
        ExprErr e = parse_unary(a, toks, p, nodes, &sub);
        if (e != ERR_OK) return e;
        *out = node_push(a, nodes, (AstNode){ NODE_UNARY_NOT, 0, sub, 0, 0 });
        return ERR_OK;
    }
    return parse_primary(a, toks, p, nodes, out);
}

static ExprErr parse_primary(ScratchArena *a, const Token *toks, Parser *p, NodeBuf *nodes, int32_t *out) {
    Token tok = toks[p->pos];
    if (tok.kind == TOK_INT) {
        p->pos++;
        *out = node_push(a, nodes, (AstNode){ NODE_LIT, tok.val, 0, 0, 0 });
        return ERR_OK;
    }
    if (tok.kind == TOK_VAR) {
        p->pos++;
        *out = node_push(a, nodes, (AstNode){ NODE_VAR, tok.val, 0, 0, 0 });
        return ERR_OK;
    }
    if (tok.kind == TOK_LPAREN) {
        p->pos++;
        int32_t inner = 0;
        ExprErr e = parse_ternary(a, toks, p, nodes, &inner);
        if (e != ERR_OK) return e;
        if (toks[p->pos].kind != TOK_RPAREN) return ERR_SYNTAX;
        p->pos++;
        *out = inner;
        return ERR_OK;
    }
    return ERR_SYNTAX;
}

static ExprErr eval_node(const AstNode *nodes, int32_t idx, const int64_t *vars, int64_t *out) {
    AstNode node = nodes[idx];
    int64_t lv = 0, rv = 0, cv = 0;
    ExprErr e;
    switch (node.kind) {
        case NODE_LIT: *out = node.val; return ERR_OK;
        case NODE_VAR: *out = vars[node.val]; return ERR_OK;
        case NODE_UNARY_NEG:
            e = eval_node(nodes, node.a, vars, &lv); if (e) return e;
            *out = -lv; return ERR_OK;
        case NODE_UNARY_NOT:
            e = eval_node(nodes, node.a, vars, &lv); if (e) return e;
            *out = (lv == 0) ? 1 : 0; return ERR_OK;
        case NODE_BIN_ADD:
            e = eval_node(nodes, node.a, vars, &lv); if (e) return e;
            e = eval_node(nodes, node.b, vars, &rv); if (e) return e;
            *out = (int64_t)((uint64_t)lv + (uint64_t)rv); return ERR_OK;
        case NODE_BIN_SUB:
            e = eval_node(nodes, node.a, vars, &lv); if (e) return e;
            e = eval_node(nodes, node.b, vars, &rv); if (e) return e;
            *out = (int64_t)((uint64_t)lv - (uint64_t)rv); return ERR_OK;
        case NODE_BIN_MUL:
            e = eval_node(nodes, node.a, vars, &lv); if (e) return e;
            e = eval_node(nodes, node.b, vars, &rv); if (e) return e;
            *out = (int64_t)((uint64_t)lv * (uint64_t)rv); return ERR_OK;
        case NODE_BIN_DIV:
            e = eval_node(nodes, node.a, vars, &lv); if (e) return e;
            e = eval_node(nodes, node.b, vars, &rv); if (e) return e;
            if (rv == 0) return ERR_DIVZERO;
            *out = lv / rv; return ERR_OK;
        case NODE_BIN_MOD:
            e = eval_node(nodes, node.a, vars, &lv); if (e) return e;
            e = eval_node(nodes, node.b, vars, &rv); if (e) return e;
            if (rv == 0) return ERR_DIVZERO;
            *out = lv % rv; return ERR_OK;
        case NODE_BIN_EQ:
            e = eval_node(nodes, node.a, vars, &lv); if (e) return e;
            e = eval_node(nodes, node.b, vars, &rv); if (e) return e;
            *out = (lv == rv) ? 1 : 0; return ERR_OK;
        case NODE_BIN_NE:
            e = eval_node(nodes, node.a, vars, &lv); if (e) return e;
            e = eval_node(nodes, node.b, vars, &rv); if (e) return e;
            *out = (lv != rv) ? 1 : 0; return ERR_OK;
        case NODE_BIN_LT:
            e = eval_node(nodes, node.a, vars, &lv); if (e) return e;
            e = eval_node(nodes, node.b, vars, &rv); if (e) return e;
            *out = (lv < rv) ? 1 : 0; return ERR_OK;
        case NODE_BIN_LE:
            e = eval_node(nodes, node.a, vars, &lv); if (e) return e;
            e = eval_node(nodes, node.b, vars, &rv); if (e) return e;
            *out = (lv <= rv) ? 1 : 0; return ERR_OK;
        case NODE_BIN_GT:
            e = eval_node(nodes, node.a, vars, &lv); if (e) return e;
            e = eval_node(nodes, node.b, vars, &rv); if (e) return e;
            *out = (lv > rv) ? 1 : 0; return ERR_OK;
        case NODE_BIN_GE:
            e = eval_node(nodes, node.a, vars, &lv); if (e) return e;
            e = eval_node(nodes, node.b, vars, &rv); if (e) return e;
            *out = (lv >= rv) ? 1 : 0; return ERR_OK;
        case NODE_BIN_AND:
            e = eval_node(nodes, node.a, vars, &lv); if (e) return e;
            if (lv == 0) { *out = 0; return ERR_OK; }
            e = eval_node(nodes, node.b, vars, &rv); if (e) return e;
            *out = (rv != 0) ? 1 : 0; return ERR_OK;
        case NODE_BIN_OR:
            e = eval_node(nodes, node.a, vars, &lv); if (e) return e;
            if (lv != 0) { *out = 1; return ERR_OK; }
            e = eval_node(nodes, node.b, vars, &rv); if (e) return e;
            *out = (rv != 0) ? 1 : 0; return ERR_OK;
        case NODE_TERNARY:
            e = eval_node(nodes, node.a, vars, &cv); if (e) return e;
            return eval_node(nodes, cv != 0 ? node.b : node.c, vars, out);
    }
    return ERR_SYNTAX;
}

static ExprErr compile_and_eval(ScratchArena *a, const char *src, int64_t slen, const int64_t *vars, int64_t *out) {
    TokBuf toks = { (Token *)arena_alloc(a, 128 * sizeof(Token), 8), 0, 128 };
    ExprErr e = tokenize(a, src, slen, &toks);
    if (e != ERR_OK) return e;
    NodeBuf nodes = { (AstNode *)arena_alloc(a, 128 * sizeof(AstNode), 8), 0, 128 };
    Parser parser = { 0 };
    int32_t root = 0;
    e = parse_ternary(a, toks.data, &parser, &nodes, &root);
    if (e != ERR_OK) return e;
    if (toks.data[parser.pos].kind != TOK_EOF) return ERR_SYNTAX;
    return eval_node(nodes.data, root, vars, out);
}

int main(void) {
    static const char *exprs[16] = {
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
        "(a % 5 == 0) ? (b * c + d) : ((b % 3 == 1) ? (e * f - g) : (h * a + b - c))"
    };
    int64_t elens[16];
    for (int i = 0; i < 16; i++) elens[i] = (int64_t)strlen(exprs[i]);

    const int64_t rounds = 18000;
    ScratchArena scratch = { (uint8_t *)malloc(1024 * 1024), 1024 * 1024, 0 };
    int64_t vars[8];
    int64_t acc = 0;
    int64_t err_cnt = 0;
    for (int64_t round = 0; round < rounds; round++) {
        for (int64_t k = 0; k < 8; k++) {
            vars[k] = ((round + 1) * (k + 3) * 17 + k * 7) % 101 + 1;
        }
        scratch.off = 0;
        for (int64_t ei = 0; ei < 16; ei++) {
            int64_t res = 0;
            if (compile_and_eval(&scratch, exprs[ei], elens[ei], vars, &res) != ERR_OK) {
                err_cnt++;
                continue;
            }
            acc ^= (int64_t)((uint64_t)res + (uint64_t)(round * 31 + ei));
        }
    }
    printf("%" PRId64 "\n%" PRId64 "\n", acc, err_cnt);
    free(scratch.base);
    return 0;
}
