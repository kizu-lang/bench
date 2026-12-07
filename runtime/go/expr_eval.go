package main

import "fmt"

type ExprErr int32

const (
	errOk ExprErr = iota
	errSyntax
	errDivzero
)

type TokKind int32

const (
	tokInt TokKind = iota
	tokVar
	tokPlus
	tokMinus
	tokStar
	tokSlash
	tokPercent
	tokEq
	tokNe
	tokLt
	tokLe
	tokGt
	tokGe
	tokAnd
	tokOr
	tokBang
	tokQuestion
	tokColon
	tokLparen
	tokRparen
	tokEof
)

type NodeKind int32

const (
	nodeLit NodeKind = iota
	nodeVar
	nodeUnaryNeg
	nodeUnaryNot
	nodeBinAdd
	nodeBinSub
	nodeBinMul
	nodeBinDiv
	nodeBinMod
	nodeBinEq
	nodeBinNe
	nodeBinLt
	nodeBinLe
	nodeBinGt
	nodeBinGe
	nodeBinAnd
	nodeBinOr
	nodeTernary
)

type Token struct {
	kind TokKind
	val  int64
}

type AstNode struct {
	kind NodeKind
	val  int64
	a    int32
	b    int32
	c    int32
}

type Parser struct {
	pos int64
}

func tokPush(tokens []Token, tb *int64, tok Token) {
	if *tb == 128 {
		panic("scratch capacity exceeded")
	}
	tokens[*tb] = tok
	*tb++
}

func nodePush(nodes []AstNode, nb *int64, node AstNode) int32 {
	if *nb == 128 {
		panic("scratch capacity exceeded")
	}
	idx := int32(*nb)
	nodes[*nb] = node
	*nb++
	return idx
}

func tokenize(src string, n int64, tokens []Token, tb *int64) ExprErr {
	var i int64
	for i < n {
		var ch byte = src[i]
		if ch == ' ' || ch == '\t' || ch == '\n' {
			i++
			continue
		}
		if ch >= '0' && ch <= '9' {
			var v int64
			for i < n && src[i] >= '0' && src[i] <= '9' {
				v = v*10 + int64((src[i] - '0'))
				i++
			}
			tokPush(tokens, tb, Token{tokInt, v})
			continue
		}
		if ch >= 'a' && ch <= 'h' {
			tokPush(tokens, tb, Token{tokVar, int64((ch - 'a'))})
			i++
			continue
		}
		if ch == '+' {
			tokPush(tokens, tb, Token{tokPlus, 0})
			i++
		} else if ch == '-' {
			tokPush(tokens, tb, Token{tokMinus, 0})
			i++
		} else if ch == '*' {
			tokPush(tokens, tb, Token{tokStar, 0})
			i++
		} else if ch == '/' {
			tokPush(tokens, tb, Token{tokSlash, 0})
			i++
		} else if ch == '%' {
			tokPush(tokens, tb, Token{tokPercent, 0})
			i++
		} else if ch == '(' {
			tokPush(tokens, tb, Token{tokLparen, 0})
			i++
		} else if ch == ')' {
			tokPush(tokens, tb, Token{tokRparen, 0})
			i++
		} else if ch == '?' {
			tokPush(tokens, tb, Token{tokQuestion, 0})
			i++
		} else if ch == ':' {
			tokPush(tokens, tb, Token{tokColon, 0})
			i++
		} else if ch == '=' && i+1 < n && src[i+1] == '=' {
			tokPush(tokens, tb, Token{tokEq, 0})
			i += 2
		} else if ch == '!' {
			if i+1 < n && src[i+1] == '=' {
				tokPush(tokens, tb, Token{tokNe, 0})
				i += 2
			} else {
				tokPush(tokens, tb, Token{tokBang, 0})
				i++
			}
		} else if ch == '<' {
			if i+1 < n && src[i+1] == '=' {
				tokPush(tokens, tb, Token{tokLe, 0})
				i += 2
			} else {
				tokPush(tokens, tb, Token{tokLt, 0})
				i++
			}
		} else if ch == '>' {
			if i+1 < n && src[i+1] == '=' {
				tokPush(tokens, tb, Token{tokGe, 0})
				i += 2
			} else {
				tokPush(tokens, tb, Token{tokGt, 0})
				i++
			}
		} else if ch == '&' && i+1 < n && src[i+1] == '&' {
			tokPush(tokens, tb, Token{tokAnd, 0})
			i += 2
		} else if ch == '|' && i+1 < n && src[i+1] == '|' {
			tokPush(tokens, tb, Token{tokOr, 0})
			i += 2
		} else {
			return errSyntax
		}
	}
	tokPush(tokens, tb, Token{tokEof, 0})
	return errOk
}

func parseTernary(toks []Token, p *Parser, nodes []AstNode, nb *int64, out *int32) ExprErr {
	var cond int32
	e := parseOr(toks, p, nodes, nb, &cond)
	if e != errOk {
		return e
	}
	if toks[p.pos].kind == tokQuestion {
		p.pos++
		var tv int32
		var fv int32
		e = parseTernary(toks, p, nodes, nb, &tv)
		if e != errOk {
			return e
		}
		if toks[p.pos].kind != tokColon {
			return errSyntax
		}
		p.pos++
		e = parseTernary(toks, p, nodes, nb, &fv)
		if e != errOk {
			return e
		}
		*out = nodePush(nodes, nb, AstNode{nodeTernary, 0, cond, tv, fv})
		return errOk
	}
	*out = cond
	return errOk
}

func parseOr(toks []Token, p *Parser, nodes []AstNode, nb *int64, out *int32) ExprErr {
	var left int32
	e := parseAnd(toks, p, nodes, nb, &left)
	if e != errOk {
		return e
	}
	for toks[p.pos].kind == tokOr {
		p.pos++
		var right int32
		e = parseAnd(toks, p, nodes, nb, &right)
		if e != errOk {
			return e
		}
		left = nodePush(nodes, nb, AstNode{nodeBinOr, 0, left, right, 0})
	}
	*out = left
	return errOk
}

func parseAnd(toks []Token, p *Parser, nodes []AstNode, nb *int64, out *int32) ExprErr {
	var left int32
	e := parseEq(toks, p, nodes, nb, &left)
	if e != errOk {
		return e
	}
	for toks[p.pos].kind == tokAnd {
		p.pos++
		var right int32
		e = parseEq(toks, p, nodes, nb, &right)
		if e != errOk {
			return e
		}
		left = nodePush(nodes, nb, AstNode{nodeBinAnd, 0, left, right, 0})
	}
	*out = left
	return errOk
}

func parseEq(toks []Token, p *Parser, nodes []AstNode, nb *int64, out *int32) ExprErr {
	var left int32
	e := parseCmp(toks, p, nodes, nb, &left)
	if e != errOk {
		return e
	}
	for toks[p.pos].kind == tokEq || toks[p.pos].kind == tokNe {
		var k TokKind = toks[p.pos].kind
		p.pos++
		var right int32
		e = parseCmp(toks, p, nodes, nb, &right)
		if e != errOk {
			return e
		}
		var nk NodeKind
		if k == tokEq {
			nk = nodeBinEq
		} else {
			nk = nodeBinNe
		}
		left = nodePush(nodes, nb, AstNode{nk, 0, left, right, 0})
	}
	*out = left
	return errOk
}

func parseCmp(toks []Token, p *Parser, nodes []AstNode, nb *int64, out *int32) ExprErr {
	var left int32
	e := parseAdd(toks, p, nodes, nb, &left)
	if e != errOk {
		return e
	}
	for {
		var k TokKind = toks[p.pos].kind
		if k == tokLt || k == tokLe || k == tokGt || k == tokGe {
			p.pos++
			var right int32
			e = parseAdd(toks, p, nodes, nb, &right)
			if e != errOk {
				return e
			}
			var nk NodeKind
			if k == tokLt {
				nk = nodeBinLt
			} else if k == tokLe {
				nk = nodeBinLe
			} else if k == tokGt {
				nk = nodeBinGt
			} else {
				nk = nodeBinGe
			}
			left = nodePush(nodes, nb, AstNode{nk, 0, left, right, 0})
		} else {
			break
		}
	}
	*out = left
	return errOk
}

func parseAdd(toks []Token, p *Parser, nodes []AstNode, nb *int64, out *int32) ExprErr {
	var left int32
	e := parseMul(toks, p, nodes, nb, &left)
	if e != errOk {
		return e
	}
	for toks[p.pos].kind == tokPlus || toks[p.pos].kind == tokMinus {
		var k TokKind = toks[p.pos].kind
		p.pos++
		var right int32
		e = parseMul(toks, p, nodes, nb, &right)
		if e != errOk {
			return e
		}
		var nk NodeKind
		if k == tokPlus {
			nk = nodeBinAdd
		} else {
			nk = nodeBinSub
		}
		left = nodePush(nodes, nb, AstNode{nk, 0, left, right, 0})
	}
	*out = left
	return errOk
}

func parseMul(toks []Token, p *Parser, nodes []AstNode, nb *int64, out *int32) ExprErr {
	var left int32
	e := parseUnary(toks, p, nodes, nb, &left)
	if e != errOk {
		return e
	}
	for toks[p.pos].kind == tokStar || toks[p.pos].kind == tokSlash || toks[p.pos].kind == tokPercent {
		var k TokKind = toks[p.pos].kind
		p.pos++
		var right int32
		e = parseUnary(toks, p, nodes, nb, &right)
		if e != errOk {
			return e
		}
		var nk NodeKind
		if k == tokStar {
			nk = nodeBinMul
		} else if k == tokSlash {
			nk = nodeBinDiv
		} else {
			nk = nodeBinMod
		}
		left = nodePush(nodes, nb, AstNode{nk, 0, left, right, 0})
	}
	*out = left
	return errOk
}

func parseUnary(toks []Token, p *Parser, nodes []AstNode, nb *int64, out *int32) ExprErr {
	var k TokKind = toks[p.pos].kind
	if k == tokMinus {
		p.pos++
		var sub int32
		e := parseUnary(toks, p, nodes, nb, &sub)
		if e != errOk {
			return e
		}
		*out = nodePush(nodes, nb, AstNode{nodeUnaryNeg, 0, sub, 0, 0})
		return errOk
	}
	if k == tokBang {
		p.pos++
		var sub int32
		e := parseUnary(toks, p, nodes, nb, &sub)
		if e != errOk {
			return e
		}
		*out = nodePush(nodes, nb, AstNode{nodeUnaryNot, 0, sub, 0, 0})
		return errOk
	}
	return parsePrimary(toks, p, nodes, nb, out)
}

func parsePrimary(toks []Token, p *Parser, nodes []AstNode, nb *int64, out *int32) ExprErr {
	var tok Token = toks[p.pos]
	if tok.kind == tokInt {
		p.pos++
		*out = nodePush(nodes, nb, AstNode{nodeLit, tok.val, 0, 0, 0})
		return errOk
	}
	if tok.kind == tokVar {
		p.pos++
		*out = nodePush(nodes, nb, AstNode{nodeVar, tok.val, 0, 0, 0})
		return errOk
	}
	if tok.kind == tokLparen {
		p.pos++
		var inner int32
		e := parseTernary(toks, p, nodes, nb, &inner)
		if e != errOk {
			return e
		}
		if toks[p.pos].kind != tokRparen {
			return errSyntax
		}
		p.pos++
		*out = inner
		return errOk
	}
	return errSyntax
}

func evalNode(nodes []AstNode, idx int32, vars []int64, out *int64) ExprErr {
	var node AstNode = nodes[idx]
	var lv int64
	var rv int64
	var cv int64
	var e ExprErr
	switch node.kind {
	case nodeLit:
		*out = node.val
		return errOk
	case nodeVar:
		*out = vars[node.val]
		return errOk
	case nodeUnaryNeg:
		e = evalNode(nodes, node.a, vars, &lv)
		if e != errOk {
			return e
		}
		*out = -lv
		return errOk
	case nodeUnaryNot:
		e = evalNode(nodes, node.a, vars, &lv)
		if e != errOk {
			return e
		}
		if lv == 0 {
			*out = 1
		} else {
			*out = 0
		}
		return errOk
	case nodeBinAdd:
		e = evalNode(nodes, node.a, vars, &lv)
		if e != errOk {
			return e
		}
		e = evalNode(nodes, node.b, vars, &rv)
		if e != errOk {
			return e
		}
		*out = int64((uint64(lv) + uint64(rv)))
		return errOk
	case nodeBinSub:
		e = evalNode(nodes, node.a, vars, &lv)
		if e != errOk {
			return e
		}
		e = evalNode(nodes, node.b, vars, &rv)
		if e != errOk {
			return e
		}
		*out = int64((uint64(lv) - uint64(rv)))
		return errOk
	case nodeBinMul:
		e = evalNode(nodes, node.a, vars, &lv)
		if e != errOk {
			return e
		}
		e = evalNode(nodes, node.b, vars, &rv)
		if e != errOk {
			return e
		}
		*out = int64((uint64(lv) * uint64(rv)))
		return errOk
	case nodeBinDiv:
		e = evalNode(nodes, node.a, vars, &lv)
		if e != errOk {
			return e
		}
		e = evalNode(nodes, node.b, vars, &rv)
		if e != errOk {
			return e
		}
		if rv == 0 {
			return errDivzero
		}
		*out = lv / rv
		return errOk
	case nodeBinMod:
		e = evalNode(nodes, node.a, vars, &lv)
		if e != errOk {
			return e
		}
		e = evalNode(nodes, node.b, vars, &rv)
		if e != errOk {
			return e
		}
		if rv == 0 {
			return errDivzero
		}
		*out = lv % rv
		return errOk
	case nodeBinEq:
		e = evalNode(nodes, node.a, vars, &lv)
		if e != errOk {
			return e
		}
		e = evalNode(nodes, node.b, vars, &rv)
		if e != errOk {
			return e
		}
		if lv == rv {
			*out = 1
		} else {
			*out = 0
		}
		return errOk
	case nodeBinNe:
		e = evalNode(nodes, node.a, vars, &lv)
		if e != errOk {
			return e
		}
		e = evalNode(nodes, node.b, vars, &rv)
		if e != errOk {
			return e
		}
		if lv != rv {
			*out = 1
		} else {
			*out = 0
		}
		return errOk
	case nodeBinLt:
		e = evalNode(nodes, node.a, vars, &lv)
		if e != errOk {
			return e
		}
		e = evalNode(nodes, node.b, vars, &rv)
		if e != errOk {
			return e
		}
		if lv < rv {
			*out = 1
		} else {
			*out = 0
		}
		return errOk
	case nodeBinLe:
		e = evalNode(nodes, node.a, vars, &lv)
		if e != errOk {
			return e
		}
		e = evalNode(nodes, node.b, vars, &rv)
		if e != errOk {
			return e
		}
		if lv <= rv {
			*out = 1
		} else {
			*out = 0
		}
		return errOk
	case nodeBinGt:
		e = evalNode(nodes, node.a, vars, &lv)
		if e != errOk {
			return e
		}
		e = evalNode(nodes, node.b, vars, &rv)
		if e != errOk {
			return e
		}
		if lv > rv {
			*out = 1
		} else {
			*out = 0
		}
		return errOk
	case nodeBinGe:
		e = evalNode(nodes, node.a, vars, &lv)
		if e != errOk {
			return e
		}
		e = evalNode(nodes, node.b, vars, &rv)
		if e != errOk {
			return e
		}
		if lv >= rv {
			*out = 1
		} else {
			*out = 0
		}
		return errOk
	case nodeBinAnd:
		e = evalNode(nodes, node.a, vars, &lv)
		if e != errOk {
			return e
		}
		if lv == 0 {
			*out = 0
			return errOk
		}
		e = evalNode(nodes, node.b, vars, &rv)
		if e != errOk {
			return e
		}
		if rv != 0 {
			*out = 1
		} else {
			*out = 0
		}
		return errOk
	case nodeBinOr:
		e = evalNode(nodes, node.a, vars, &lv)
		if e != errOk {
			return e
		}
		if lv != 0 {
			*out = 1
			return errOk
		}
		e = evalNode(nodes, node.b, vars, &rv)
		if e != errOk {
			return e
		}
		if rv != 0 {
			*out = 1
		} else {
			*out = 0
		}
		return errOk
	case nodeTernary:
		e = evalNode(nodes, node.a, vars, &cv)
		if e != errOk {
			return e
		}
		var child int32
		if cv != 0 {
			child = node.b
		} else {
			child = node.c
		}
		return evalNode(nodes, child, vars, out)
	}
	return errSyntax
}

func compileAndEval(tokens []Token, nodes []AstNode, src string, slen int64, vars []int64, out *int64) ExprErr {
	var tokCount int64
	e := tokenize(src, slen, tokens, &tokCount)
	if e != errOk {
		return e
	}
	var nodeCount int64
	parser := Parser{0}
	var root int32
	e = parseTernary(tokens, &parser, nodes, &nodeCount, &root)
	if e != errOk {
		return e
	}
	if tokens[parser.pos].kind != tokEof {
		return errSyntax
	}
	return evalNode(nodes, root, vars, out)
}

func main() {
	exprs := [16]string{"(a + b * 3 - c) * (d + 7) / (e + 1) + (f % 17) - g + h * 2",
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
		"(a % 5 == 0) ? (b * c + d) : ((b % 3 == 1) ? (e * f - g) : (h * a + b - c))"}
	elens := [16]int64{0}
	for i := int32(0); i < 16; i++ {
		elens[i] = int64(len(exprs[i]))
	}
	var rounds int64 = 18000
	tokenStore := make([]Token, 2048)
	nodeStore := make([]AstNode, 2048)
	vars := [8]int64{0}
	var acc int64
	var errCnt int64
	for round_ := int64(0); round_ < rounds; round_++ {
		for k := int64(0); k < 8; k++ {
			vars[k] = ((round_+1)*(k+3)*17+k*7)%101 + 1
		}
		for ei := int64(0); ei < 16; ei++ {
			var offset int64 = ei * 128
			tokens := tokenStore[offset : offset+128]
			nodes := nodeStore[offset : offset+128]
			var res int64
			if compileAndEval(tokens, nodes, exprs[ei], elens[ei], vars[:], &res) != errOk {
				errCnt++
				continue
			}
			acc ^= int64((uint64(res) + uint64((round_*31 + ei))))
		}
	}
	fmt.Printf("%d\n%d\n", acc, errCnt)

}
