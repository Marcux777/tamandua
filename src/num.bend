# The F32 nearest to a decimal m * 10^(up - down) (docs/especificacao.md, C7).
import Base
import ./wide.bend as W

# Keep every exponent that can cancel a decimal point in a field of less than 2^31 bytes.
# Saturate before multiplication, leaving over 350 places beyond either F32 boundary.
def exponent(x: U32, d: U32) -> U32:
  ((U32.min(x, 214748400) * 10 : U32) + d : U32)

# 10^k, exact in F32 up to k = 10
def pow10(k: Nat, acc: F32) -> F32:
  match k:
    case 0n:
      acc
    case 1n+p:
      pow10(p, (acc * 10.0 : F32))

def pow5(k: Nat, acc: Nat) -> Nat:
  match k:
    case 0n:
      acc
    case 1n+p:
      pow5(p, Nat.mul(acc, 5n))

# ---- one rounding: both operands are exact ----

def short(up: Bool, +m: U32, +k: U32) -> F32:
  match up:
    case True{}:
      (U32.to_f32(m) * pow10(U32.to_nat(k), 1.0) : F32)
    case False{}:
      (U32.to_f32(m) / pow10(U32.to_nat(k), 1.0) : F32)

# ---- m / 10^k by long division ----

# q is the quotient so far and r the rest. Each round adds 13 bits to q and s undoes them. With q >= 2^25 there are at
# least two bits past the 24 that F32 keeps, so a nonzero rest folded into the last one makes the final rounding right.
# The divisor is 5^k, under 2^35 for k <= 15, so r * 2^13 stays under the 2^48 a native Nat holds; the 2^k left is an
# exact division.
def Div.odd(+q: Nat, rest: Bool, even: Bool) -> Nat:
  match rest even:
    case True{} True{}:
      Nat.add(q, 1n)
    case _ _:
      q

def Div.end(+q: Nat, r: Nat) -> Nat:
  Div.odd(q, Nat.is_gt(r, 0n), Nat.is_eq(Nat.mod(q, 2n), 0n))

# back under 2^32 for U32.to_f32, keeping the lost bits in the last one
def Div.fit(fuel: Nat, big: Bool, +q: Nat, s: F32) -> F32:
  match fuel big:
    case 1n+p True{}:
      +h = Div.end(Nat.div(q, 2n), Nat.mod(q, 2n))
      Div.fit(p, Nat.is_gt(h, 4294967295n), h, (s * 2.0 : F32))
    case _ _:
      (U32.to_f32(U32.from_nat(q)) * s : F32)

def Div.go(fuel: Nat, small: Bool, +q: Nat, +r: Nat, +d: Nat, s: F32) -> F32:
  match fuel small:
    case 1n+p True{}:
      +t = Nat.mul(r, 8192n)
      +q2 = Nat.add(Nat.mul(q, 8192n), Nat.div(t, d))
      Div.go(p, Nat.is_lt(q2, 33554432n), q2, Nat.mod(t, d), d, (s * 0.0001220703125 : F32))
    case _ _:
      +e = Div.end(q, r)
      Div.fit(16n, Nat.is_gt(e, 4294967295n), e, s)

def long(+m: U32, +k: U32) -> F32:
  +d = pow5(U32.to_nat(k), 1n)
  +n = U32.to_nat(m)
  +q = Nat.div(n, d)
  (Div.go(6n, Nat.is_lt(q, 33554432n), q, Nat.mod(n, d), d, 1.0) / U32.to_f32(U32.shln(1, U32.to_nat(k))) : F32)

# ---- m * 10^k with k <= 6: m * 5^k is under 2^46, and the 2^k left is an exact product ----

def tall(+m: U32, +k: U32) -> F32:
  +q = Nat.mul(U32.to_nat(m), pow5(U32.to_nat(k), 1n))
  Div.fit(16n, Nat.is_gt(q, 4294967295n), q, U32.to_f32(U32.shln(1, U32.to_nat(k))))

# ---- extra digits and extreme exponents ----
# Every positive F32 rounding boundary is an odd integer < 2^25 times 2^e, e >= -150.
# Even the longest such decimal has at most 113 significant digits (25 log10(2) + 150 log10(5)).
# Beyond that, a nonzero digit can only break a tie. Leading zeros never use the tail.
type Tail is Data:
  Short{}
  Extra{digits: W.Words, count: U32, sticky: Bool}

def append(m: U32, +d: U32, t: Tail) -> Tail:
  match t:
    case Short{}:
      Extra{W.mul(W.of(m), 10n, U32.to_nat(d)), 1, False{}}
    case Extra{a, 114, sticky}:
      Extra{a, 114, Bool.or(sticky, U32.is_ne(d, 0))}
    case Extra{a, n, sticky}:
      Extra{W.mul(a, 10n, U32.to_nat(d)), U32.inc(n), sticky}

def ten(n: Nat) -> Nat:
  match n:
    case 0n:
      1n
    case 1n+p:
      Nat.mul(10n, ten(p))

# Division in chunks of nine decimal places keeps each divisor below 2^30.
def down(n: Nat, +left: U32, sticky: Bool, r: W.Division) -> U32:
  match n r:
    case 0n r:
      W.quotient(r, sticky)
    case 1n+p W.Division{q, rem}:
      +k = U32.min(left, 9)
      down(p, (left - k : U32), Bool.or(sticky, Nat.is_ne(rem, 0n)), W.divide(q, ten(U32.to_nat(k))))

def up(n: Nat, a: W.Words) -> W.Words:
  match n:
    case 0n:
      a
    case 1n+p:
      up(p, W.mul(a, 10n, 0n))

def scale(positive: Bool, +u: Nat, +d: Nat, a: W.Words, sticky: Bool) -> U32:
  match positive:
    case True{}:
      W.rounded(up(Nat.sub(u, d), a), 0, sticky)
    case False{}:
      +k = U32.from_nat(Nat.sub(d, u))
      down(U32.to_nat(U32.div((k + 8 : U32), 9)), k, sticky, W.Division{a, 0n})

def wide(+u: Nat, d: Nat, a: W.Words, n: U32, sticky: Bool) -> U32:
  +places = Nat.add(d, U32.to_nat(n))
  scale(Nat.is_ge(u, places), u, places, W.shift(a, 150), sticky)

# F32 and its 32 bits: a column keeps every type in one kind of array
def to_bits(x: F32) -> U32:
  match x:
    case F32{w}:
      U32{w}

def of_bits(x: U32) -> F32:
  match x:
    case U32{w}:
      F32{w}

def simple(exact: Bool, positive: Bool, m: U32, k: U32) -> F32:
  match exact positive:
    case True{} pos:
      short(pos, m, k)
    case False{} True{}:
      tall(m, k)
    case False{} False{}:
      long(m, k)

def choose(near: Bool, +positive: Bool, +m: U32, +k: U32) -> U32:
  match near positive:
    case True{} pos:
      to_bits(simple(Bool.or(U32.is_eq(k, 0), Bool.and(U32.is_le(m, 16777216), U32.is_le(k, 10))), pos, m, k))
    case False{} True{}:
      wide(U32.to_nat(k), 0n, W.of(m), 0, False{})
    case False{} False{}:
      wide(0n, U32.to_nat(k), W.of(m), 0, False{})

def fast(positive: Bool, +u: U32, +d: U32, +m: U32) -> U32:
  match positive:
    case True{}:
      choose(U32.is_le(u, 6), True{}, m, u)
    case False{}:
      choose(U32.is_le(d, 15), False{}, m, d)

# The leading integer m has at most ten digits, so these bounds apply before counting extra digits.
def convert(large: Bool, tiny: Bool, +u: Nat, +d: Nat, +m: U32, t: Tail) -> U32:
  match large tiny t:
    case True{} _ _:
      2139095040
    case _ True{} _:
      0
    case _ _ Extra{a, n, sticky}:
      wide(u, d, a, n, sticky)
    case _ _ Short{}:
      fast(Nat.is_ge(u, d), U32.from_nat(Nat.sub(u, d)), U32.from_nat(Nat.sub(d, u)), m)

def decimal(m: U32, +u: Nat, +d: Nat, t: Tail) -> F32:
  match m:
    case 0:
      0.0
    case m:
      of_bits(convert(Nat.is_gt(u, Nat.add(d, 38n)), Nat.is_gt(d, Nat.add(u, 55n)), u, d, m, t))

def signed(neg: Bool, x: F32) -> F32:
  match neg:
    case True{}:
      F32.neg(x)
    case False{}:
      x

# the F32 of an integer in two's complement
def of_int.if(neg: Bool, +x: U32) -> F32:
  match neg:
    case True{}:
      F32.neg(U32.to_f32((0 - x : U32)))
    case False{}:
      U32.to_f32(x)

def of_int(+x: U32) -> F32:
  of_int.if(U32.is_ge(x, 2147483648), x)
