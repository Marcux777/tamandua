# The F32 nearest to a decimal m * 10^(up - down) (docs/especificacao.md, C7).
import Base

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

# ---- far exponents: a few roundings ----

def far.go(fuel: Nat, many: Bool, up: Bool, +k: U32, x: F32) -> F32:
  match fuel many up:
    case 1n+p True{} True{}:
      far.go(p, U32.is_gt((k - 10 : U32), 10), True{}, (k - 10 : U32), (x * 10000000000.0 : F32))
    case 1n+p True{} False{}:
      far.go(p, U32.is_gt((k - 10 : U32), 10), False{}, (k - 10 : U32), (x / 10000000000.0 : F32))
    case _ _ True{}:
      (x * pow10(U32.to_nat(k), 1.0) : F32)
    case _ _ False{}:
      (x / pow10(U32.to_nat(k), 1.0) : F32)

def far(up: Bool, m: U32, +k: U32) -> F32:
  far.go(10n, U32.is_gt(k, 10), up, k, U32.to_f32(m))

# ---- the choice ----

def pick(exact: Bool, near: Bool, up: Bool, +m: U32, +k: U32) -> F32:
  match exact near up:
    case True{} _ up:
      short(up, m, k)
    case False{} True{} True{}:
      tall(m, k)
    case False{} True{} False{}:
      long(m, k)
    case False{} False{} up:
      far(up, m, k)

def near(up: Bool, +k: U32) -> Bool:
  match up:
    case True{}:
      U32.is_le(k, 6)
    case False{}:
      U32.is_le(k, 15)

def direct(+up: Bool, +m: U32, +k: U32) -> F32:
  pick(Bool.or(U32.is_eq(k, 0), Bool.and(U32.is_le(m, 16777216), U32.is_le(k, 10))), near(up, k), up, m, k)

# m / 10^k with the zeros that end m cancelled, so that 595047070e-16 is as near as 59504707e-15
def trim(fuel: Nat, zero: Bool, +m: U32, +k: U32) -> F32:
  match fuel zero:
    case 1n+p True{}:
      +n = U32.div(m, 10)
      trim(p, U32.is_eq(U32.mod(n, 10), 0), n, (k - 1 : U32))
    case _ _:
      direct(False{}, m, k)

def trim.if(far: Bool, +m: U32, +k: U32) -> F32:
  match far:
    case True{}:
      trim(9n, U32.is_eq(U32.mod(m, 10), 0), m, k)
    case False{}:
      direct(False{}, m, k)

# zero first: 0e99 is 0, not the 0 * inf of the far path
def decimal.down(+m: U32, +k: U32) -> F32:
  trim.if(U32.is_gt(k, 15), m, k)

def decimal.go(zero: Bool, up_ge: Bool, +m: U32, +up: U32, +down: U32) -> F32:
  match zero up_ge:
    case True{} _:
      0.0
    case False{} True{}:
      direct(True{}, m, U32.min((up - down : U32), 99))
    case False{} False{}:
      decimal.down(m, U32.min((down - up : U32), 99))

def decimal(+m: U32, +up: U32, +down: U32) -> F32:
  decimal.go(U32.is_eq(m, 0), U32.is_ge(up, down), m, up, down)

def signed(neg: Bool, x: F32) -> F32:
  match neg:
    case True{}:
      F32.neg(x)
    case False{}:
      x

# F32 and its 32 bits: a column keeps every type in one kind of array
def to_bits(x: F32) -> U32:
  match x:
    case F32{w}:
      U32{w}

def of_bits(x: U32) -> F32:
  match x:
    case U32{w}:
      F32{w}

# the F32 of an integer in two's complement
def of_int.if(neg: Bool, +x: U32) -> F32:
  match neg:
    case True{}:
      F32.neg(U32.to_f32((0 - x : U32)))
    case False{}:
      U32.to_f32(x)

def of_int(+x: U32) -> F32:
  of_int.if(U32.is_ge(x, 2147483648), x)
