# Exact magnitudes for decimal conversion and means (C7, M2), in units of 2^-150.
# Least significant word first. A 16-bit word times a U32 plus carry fits Bend's 48-bit Nat.
import Base

type Words is Data:
  WEnd{}
  Word{x: U32, rest: Words}

def word(x: U32, rest: Words) -> Words:
  match x rest:
    case 0 WEnd{}:
      WEnd{}
    case x rest:
      Word{x, rest}

def of(+x: U32) -> Words:
  word(U32.and(x, 65535), word(U32.shrn(x, 16n), WEnd{}))

def mul(a: Words, +k: Nat, carry: Nat) -> Words:
  match a:
    case WEnd{}:
      of(U32.from_nat(carry))
    case Word{x, rest}:
      +t = Nat.add(Nat.mul(U32.to_nat(x), k), carry)
      Word{U32.from_nat(Nat.mod(t, 65536n)), mul(rest, k, Nat.div(t, 65536n))}

def pad(n: Nat, a: Words) -> Words:
  match n:
    case 0n:
      a
    case 1n+p:
      word(0, pad(p, a))

def shift(a: Words, +bits: U32) -> Words:
  pad(U32.to_nat(U32.shrn(bits, 4n)), mul(a, U32.to_nat(U32.shln(1, U32.to_nat(U32.and(bits, 15)))), 0n))

type Division is Data:
  Division{q: Words, rem: Nat}

def step(x: U32, +k: Nat, r: Division) -> Division:
  match r:
    case Division{q, rem}:
      +t = Nat.add(Nat.mul(rem, 65536n), U32.to_nat(x))
      Division{word(U32.from_nat(Nat.div(t, k)), q), Nat.mod(t, k)}

def divide(a: Words, +k: Nat) -> Division:
  match a:
    case WEnd{}:
      Division{WEnd{}, 0n}
    case Word{x, rest}:
      step(x, k, divide(rest, k))

# Keep 24 bits and a guard bit. A nonzero tail breaks a midpoint tie upwards.
def pack(over: Bool, shift_: U32, +q: U32, sticky: Bool) -> U32:
  match over:
    case True{}:
      2139095040
    case False{}:
      +up = Bool.and(U32.is_ne(U32.and(q, 1), 0), Bool.or(sticky, U32.is_ne(U32.and(q, 2), 0)))
      (U32.shln(shift_, 23n) + U32.shr(q) + Bool.to_u32(up) : U32)

def narrow(n: Nat, big: Bool, +q: Nat, +bits: U32, sticky: Bool) -> U32:
  match n big:
    case 1n+p True{}:
      +h = Nat.div(q, 2n)
      narrow(p, Nat.is_ge(h, 33554432n), h, U32.inc(bits), Bool.or(sticky, Nat.is_ne(Nat.mod(q, 2n), 0n)))
    case _ _:
      pack(U32.is_ge(bits, 254), bits, U32.from_nat(q), sticky)

def top(+q: Nat, bits: U32, sticky: Bool) -> U32:
  narrow(23n, Nat.is_ge(q, 33554432n), q, bits, sticky)

# Drop a whole word only when at least 33 bits remain.
def rounded(a: Words, +bits: U32, sticky: Bool) -> U32:
  match a:
    case WEnd{}:
      0
    case Word{x, WEnd{}}:
      top(U32.to_nat(x), bits, sticky)
    case Word{x, Word{y, WEnd{}}}:
      top(U32.to_nat((x + U32.shln(y, 16n) : U32)), bits, sticky)
    case Word{x, Word{y, Word{z, WEnd{}}}}:
      top(Nat.add(U32.to_nat((x + U32.shln(y, 16n) : U32)), Nat.mul(U32.to_nat(z), Nat.mul(65536n, 65536n))), bits, sticky)
    case Word{x, rest}:
      rounded(rest, (bits + 16 : U32), Bool.or(sticky, U32.is_ne(x, 0)))

def quotient(r: Division, sticky: Bool) -> U32:
  match r:
    case Division{q, rem}:
      rounded(q, 0, Bool.or(sticky, Nat.is_ne(rem, 0n)))

# Add a significand at its binary place. For a mean there are fewer than 2^31
# terms of magnitude below 2^278 in these units, so at most 20 words per sign.
def add(a: Words, b: Words, carry: U32) -> Words:
  match a b:
    case WEnd{} b:
      mul(b, 1n, U32.to_nat(carry))
    case a WEnd{}:
      mul(a, 1n, U32.to_nat(carry))
    case Word{x, xs} Word{y, ys}:
      +t = (x + y + carry : U32)
      Word{U32.and(t, 65535), add(xs, ys, U32.shrn(t, 16n))}

def less(a: Words, b: Words, lower: Bool) -> Bool:
  match a b:
    case WEnd{} WEnd{}:
      lower
    case WEnd{} _:
      True{}
    case _ WEnd{}:
      False{}
    case Word{+x, xs} Word{+y, ys}:
      less(xs, ys, Bool.or(U32.is_lt(x, y), Bool.and(U32.is_eq(x, y), lower)))

# a >= b. Add one radix before subtracting so the high bit signals no borrow.
def sub(a: Words, b: Words, borrow: U32) -> Words:
  match a b:
    case WEnd{} _:
      WEnd{}
    case Word{x, xs} WEnd{}:
      +t = (65536 + x - borrow : U32)
      word(U32.and(t, 65535), sub(xs, WEnd{}, Bool.to_u32(U32.is_lt(t, 65536))))
    case Word{x, xs} Word{y, ys}:
      +t = (65536 + x - y - borrow : U32)
      word(U32.and(t, 65535), sub(xs, ys, Bool.to_u32(U32.is_lt(t, 65536))))

def mean(negative: Bool, pos: Words, neg: Words, n: U32) -> U32:
  match negative:
    case True{}:
      U32.or(2147483648, quotient(divide(sub(neg, pos, 0), U32.to_nat(n)), False{}))
    case False{}:
      quotient(divide(sub(pos, neg, 0), U32.to_nat(n)), False{})
