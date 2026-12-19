# The integers under a limit written as a decimal (docs/especificacao.md, F4). Pure.
#
# The limit comes from its digits, not from an F32: the F32 nearest to 17.9999999 is 18, and 18 > 17.9999999. What is
# written here is known to be a number (C6).
import Base
import ./num.bend as N

# ---- where the integer part ends ----

# digits before the point
def before(s: String, n: U32) -> U32:
  match s:
    case SCon{'-', t}:
      before(t, n)
    case SCon{'.', _}:
      n
    case SCon{'e', _}:
      n
    case SCon{'E', _}:
      n
    case SCon{_, t}:
      before(t, U32.inc(n))
    case SNil{}:
      n

type Exp is Data:
  Exp{neg: Bool, x: U32}

# A large exponent can cancel a long string of digits on the other side of the point.
def exp.digits(s: String, x: U32) -> U32:
  match s:
    case SCon{Chr{c}, t}:
      exp.digits(t, N.exponent(x, (c - 48 : U32)))
    case SNil{}:
      x

def exp.sign(s: String) -> Exp:
  match s:
    case SCon{'-', t}:
      Exp{True{}, exp.digits(t, 0)}
    case SCon{'+', t}:
      Exp{False{}, exp.digits(t, 0)}
    case s:
      Exp{False{}, exp.digits(s, 0)}

def exp(s: String) -> Exp:
  match s:
    case SCon{'e', t}:
      exp.sign(t)
    case SCon{'E', t}:
      exp.sign(t)
    case SCon{_, t}:
      exp(t)
    case SNil{}:
      Exp{False{}, 0}

# how many digits make the integer part, with the point where the exponent puts it
def places(+n: U32, e: Exp) -> U32:
  match e:
    case Exp{False{}, x}:
      (n + U32.min(x, (4294967295 - n : U32)) : U32)
    case Exp{True{}, x}:
      (n - U32.min(n, x) : U32)

# ---- the integer part ----

# `whole` stops growing at 2^31 or a little after; `rest`: is there anything but zeros after it?
type Parts is Data:
  Parts{whole: U32, rest: Bool}

def push.if(full: Bool, m: U32, d: U32) -> U32:
  match full:
    case True{}:
      2147483648
    case False{}:
      ((m * 10 : U32) + d : U32)

def push(+m: U32, d: U32) -> U32:
  push.if(U32.is_gt(m, 214748364), m, d)

def zeros(n: Nat, m: U32) -> U32:
  match n:
    case 0n:
      m
    case 1n+p:
      zeros(p, push(m, 0))

def grown(here: Bool, m: U32, d: U32) -> U32:
  match here:
    case True{}:
      push(m, d)
    case False{}:
      m

# k digits are still to come; those that were not written are zeros, and ten of them pass 2^31
def parts(s: String, +k: U32, m: U32, rest: Bool) -> Parts:
  match s:
    case SCon{'-', t}:
      parts(t, k, m, rest)
    case SCon{'.', t}:
      parts(t, k, m, rest)
    case SCon{'e', _}:
      Parts{zeros(U32.to_nat(U32.min(k, 10)), m), rest}
    case SCon{'E', _}:
      Parts{zeros(U32.to_nat(U32.min(k, 10)), m), rest}
    case SCon{Chr{+c}, t}:
      +here = U32.is_gt(k, 0)
      parts(t, (k - Bool.to_u32(here) : U32), grown(here, m, (c - 48 : U32)),
        Bool.or(rest, Bool.and(Bool.not(here), U32.is_ne(c, 48))))
    case SNil{}:
      Parts{zeros(U32.to_nat(U32.min(k, 10)), m), rest}

# ---- the greatest integer under the limit ----

# integers in two's complement, in their order as U32; no integer has the key 0, which is of the missing marker
def key(x: U32) -> U32:
  U32.xor(x, 2147483648)

def negative(s: String) -> Bool:
  match s:
    case SCon{'-', _}:
      True{}
    case _:
      False{}

def top.up(past: Bool, whole: U32, less: U32) -> U32:
  match past:
    case True{}:
      4294967295
    case False{}:
      ((2147483648 + whole : U32) - less : U32)

# `less` is 1 if the limit itself has to be left out
def top(neg: Bool, +whole: U32, rest: U32, +less: U32) -> U32:
  match neg:
    case True{}:
      (2147483648 - U32.min(((whole + rest : U32) + less : U32), 2147483648) : U32)
    case False{}:
      top.up(U32.is_ge(whole, 2147483648), whole, less)

# an integer i is under the limit, or equal to it when not strict, if key(i) is at most this
def under.parts(strict: Bool, neg: Bool, p: Parts) -> U32:
  match p:
    case Parts{whole, +rest}:
      top(neg, whole, Bool.to_u32(rest), Bool.to_u32(Bool.and(strict, Bool.not(rest))))

def under(strict: Bool, +written: String) -> U32:
  under.parts(strict, negative(written),
    parts(written, places(before(written, 0), exp(written)), 0, False{}))
