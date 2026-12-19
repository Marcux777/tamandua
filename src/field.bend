# What the bytes of a field say: a missing value, a number and which one, or text (docs/especificacao.md, C5 and C6).
# Pure. A field is read where the lexer left it, cells base .. base + len - 1 of an array.
import Base
import ./num.bend as N

# ---- the grammar of numbers ----

type Cls is Data:
  Dig{}
  Dot{}
  Minus{}
  Plus{}
  Ee{}
  Oth{}

def Cls.rare(dot: Bool, minus: Bool, plus: Bool, e: Bool) -> Cls:
  match dot minus plus e:
    case True{} _ _ _:
      Dot{}
    case False{} True{} _ _:
      Minus{}
    case False{} False{} True{} _:
      Plus{}
    case False{} False{} False{} True{}:
      Ee{}
    case False{} False{} False{} False{}:
      Oth{}

def Cls.pick(dig: Bool, +dec: U32, +c: U32) -> Cls:
  match dig:
    case True{}:
      Dig{}
    case False{}:
      Cls.rare(U32.is_eq(c, dec), U32.is_eq(c, 45), U32.is_eq(c, 43), U32.is_eq(U32.or(c, 32), 101))

# `dec` is the decimal point
def Cls.of(+dec: U32, +c: U32) -> Cls:
  Cls.pick(U32.is_lt((c - 48 : U32), 10), dec, c)

# Where the bytes read so far stand in -?digits[.digits][e[+-]digits] (C6)
type Num is Data:
  NStart{}
  NNeg{}
  NZero{}  # the integer 0: another digit makes it text (T3)
  NInt{}
  NDot{}   # a dot with no digit yet
  NFrac{}
  NExp{}
  NSign{}
  NPow{}
  NBad{}

def Num.next(n: Num, k: Cls, zero: Bool) -> Num:
  match n k zero:
    case NStart{} Dig{} True{}:
      NZero{}
    case NStart{} Dig{} False{}:
      NInt{}
    case NStart{} Minus{} _:
      NNeg{}
    case NStart{} Dot{} _:
      NDot{}
    case NNeg{} Dig{} True{}:
      NZero{}
    case NNeg{} Dig{} False{}:
      NInt{}
    case NNeg{} Dot{} _:
      NDot{}
    case NZero{} Dot{} _:
      NFrac{}
    case NZero{} Ee{} _:
      NExp{}
    case NInt{} Dig{} _:
      NInt{}
    case NInt{} Dot{} _:
      NFrac{}
    case NInt{} Ee{} _:
      NExp{}
    case NDot{} Dig{} _:
      NFrac{}
    case NFrac{} Dig{} _:
      NFrac{}
    case NFrac{} Ee{} _:
      NExp{}
    case NExp{} Dig{} _:
      NPow{}
    case NExp{} Minus{} _:
      NSign{}
    case NExp{} Plus{} _:
      NSign{}
    case NSign{} Dig{} _:
      NPow{}
    case NPow{} Dig{} _:
      NPow{}
    case _ _ _:
      NBad{}

# The value is (m + fractional tail) * 10^(up + x - down), with x negative if xneg.
type Acc is Data:
  Acc{n: Num, m: U32, up: U32, down: U32, x: U32, neg: Bool, xneg: Bool, tail: N.Tail}

def Acc.new() -> Acc:
  Acc{NStart{}, 0, 0, 0, 0, False{}, False{}, N.Short{}}

# a digit, by the state it leads to; `room` says that m can take one more
def Acc.digit(n: Num, room: Bool, +d: U32, a: Acc) -> Acc:
  match n room a:
    case NInt{} True{} Acc{n, m, up, down, x, neg, xneg, tail}:
      Acc{n, ((m * 10 : U32) + d : U32), up, down, x, neg, xneg, tail}
    case NInt{} False{} Acc{n, +m, up, down, x, neg, xneg, tail}:
      Acc{n, m, (up + 1 : U32), down, x, neg, xneg, N.append(m, d, tail)}
    case NFrac{} True{} Acc{n, m, up, down, x, neg, xneg, tail}:
      Acc{n, ((m * 10 : U32) + d : U32), up, (down + 1 : U32), x, neg, xneg, tail}
    case NFrac{} False{} Acc{n, +m, up, down, x, neg, xneg, tail}:
      Acc{n, m, up, down, x, neg, xneg, N.append(m, d, tail)}
    case NPow{} _ Acc{n, m, up, down, x, neg, xneg, tail}:
      Acc{n, m, up, down, N.exponent(x, d), neg, xneg, tail}
    case _ _ a:
      a

def Acc.minus(n: Num, a: Acc) -> Acc:
  match n a:
    case NNeg{} Acc{n, m, up, down, x, neg, xneg, tail}:
      Acc{n, m, up, down, x, True{}, xneg, tail}
    case NSign{} Acc{n, m, up, down, x, neg, xneg, tail}:
      Acc{n, m, up, down, x, neg, True{}, tail}
    case _ a:
      a

def Acc.more(k: Cls, +n: Num, +room: Bool, +c: U32, a: Acc) -> Acc:
  match k:
    case Dig{}:
      Acc.digit(n, room, (c - 48 : U32), a)
    case Minus{}:
      Acc.minus(n, a)
    case _:
      a

def Acc.push(+k: Cls, +c: U32, a: Acc) -> Acc:
  match a:
    case Acc{n, +m, up, down, x, neg, xneg, tail}:
      +n2 = Num.next(n, k, U32.is_eq(c, 48))
      Acc.more(k, n2, U32.is_lt(m, 429496729), c, Acc{n2, m, up, down, x, neg, xneg, tail})

# ---- reading it ----

type Read is Type:
  Read{bytes: Array<U32>, acc: Acc}

def number(n: Nat, +dec: U32, +i: U32, a: Acc, r: Array<U32> & U32) -> Read:
  match n a r:
    case _ Acc{NBad{}, m, up, down, x, neg, xneg, tail} Tuple{bytes, _}:
      Read{bytes, Acc{NBad{}, m, up, down, x, neg, xneg, tail}}
    case 0n a Tuple{bytes, _}:
      Read{bytes, a}
    case 1n+p a Tuple{bytes, +c}:
      +j = U32.inc(i)
      number(p, dec, j, Acc.push(Cls.of(dec, c), c, a), Array.get(U32, bytes, j))

# The first bytes packed in a U32, enough to tell the markers, all of 2 to 4 bytes: NA, N/A, NaN, nan, null, NULL, None
def key(n: Nat, +i: U32, +k: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  match n r:
    case 0n Tuple{bytes, _}:
      (bytes, k)
    case 1n+p Tuple{bytes, c}:
      +j = U32.inc(i)
      key(p, j, U32.or(U32.shln(k, 8n), c), Array.get(U32, bytes, j))

def marker(+len: U32, +k: U32) -> Bool:
  Bool.or(Bool.or(
    Bool.and(U32.is_eq(len, 2), U32.is_eq(k, 20033)),
    Bool.and(U32.is_eq(len, 3), Bool.or(U32.is_eq(k, 5123905), Bool.or(U32.is_eq(k, 5136718), U32.is_eq(k, 7233902))))),
    Bool.and(U32.is_eq(len, 4), Bool.or(U32.is_eq(k, 1853189228),
      Bool.or(U32.is_eq(k, 1314212940), U32.is_eq(k, 1315925605)))))

# ---- the evidence ----

# What a field says about its column, as bits that add up with `or`: 0 missing, 1 an integer, 2 a number with a dot or
# an exponent, 4 text, 8 an integer that does not fit in Int. `Dtype.of` in table.bend turns the sum into a type.
type Field is Type:
  Field{bytes: Array<U32>, bits: U32, acc: Acc}

def text.bits(missing: Bool) -> U32:
  match missing:
    case True{}:
      0
    case False{}:
      4

def text.end(+len: U32, r: Array<U32> & U32) -> Field:
  (bytes, k) = r
  Field{bytes, text.bits(marker(len, k)), Acc.new()}

# not a number: a marker, if its first byte is n or N, or text
def text.go(maybe: Bool, +base: U32, +len: U32, r: Array<U32> & U32) -> Field:
  match maybe r:
    case True{} r:
      text.end(len, key(U32.to_nat(len), base, 0, r))
    case False{} Tuple{bytes, _}:
      Field{bytes, 4, Acc.new()}

def text.first(+base: U32, +len: U32, r: Array<U32> & U32) -> Field:
  (bytes, +c) = r
  text.go(Bool.and(U32.is_le(len, 4), U32.is_eq(U32.or(c, 32), 110)), base, len, (bytes, c))

def text(bytes: Array<U32>, +base: U32, +len: U32) -> Field:
  text.first(base, len, Array.get(U32, bytes, base))

def int.bits(fits: Bool) -> U32:
  match fits:
    case True{}:
      1
    case False{}:
      8

def judge(+base: U32, +len: U32, r: Read) -> Field:
  match r:
    case Read{bytes, Acc{NZero{}, m, up, down, x, neg, xneg, tail}}:
      Field{bytes, 1, Acc{NZero{}, m, up, down, x, neg, xneg, tail}}
    case Read{bytes, Acc{NInt{}, +m, +up, down, x, neg, xneg, tail}}:
      Field{bytes, int.bits(Bool.and(U32.is_eq(up, 0), U32.is_lt(m, 2147483648))),
        Acc{NInt{}, m, up, down, x, neg, xneg, tail}}
    case Read{bytes, Acc{NFrac{}, m, up, down, x, neg, xneg, tail}}:
      Field{bytes, 2, Acc{NFrac{}, m, up, down, x, neg, xneg, tail}}
    case Read{bytes, Acc{NPow{}, m, up, down, x, neg, xneg, tail}}:
      Field{bytes, 2, Acc{NPow{}, m, up, down, x, neg, xneg, tail}}
    case Read{bytes, _}:
      text(bytes, base, len)

# `known` says that the column is text already, so a number in it does not matter
def read.go(empty: Bool, known: Bool, +dec: U32, bytes: Array<U32>, +base: U32, +len: U32) -> Field:
  match empty known:
    case True{} _:
      Field{bytes, 0, Acc.new()}
    case False{} True{}:
      text(bytes, base, len)
    case False{} False{}:
      judge(base, len, number(U32.to_nat(len), dec, base, Acc.new(), Array.get(U32, bytes, base)))

def read(known: Bool, +dec: U32, bytes: Array<U32>, +base: U32, +len: U32) -> Field:
  read.go(U32.is_eq(len, 0), known, dec, bytes, base, len)

# ---- its value ----

def Acc.minus_if(neg: Bool, m: U32) -> U32:
  match neg:
    case True{}:
      (0 - m : U32)
    case False{}:
      m

# the cell of an Int column, for a field of evidence 1
def Acc.int_cell(a: Acc) -> U32:
  match a:
    case Acc{n, m, up, down, x, neg, xneg, tail}:
      Acc.minus_if(neg, m)

def Acc.num(xneg: Bool, m: U32, up: U32, down: U32, x: U32, tail: N.Tail) -> F32:
  match xneg:
    case True{}:
      N.decimal(m, U32.to_nat(up), Nat.add(U32.to_nat(down), U32.to_nat(x)), tail)
    case False{}:
      N.decimal(m, Nat.add(U32.to_nat(up), U32.to_nat(x)), U32.to_nat(down), tail)

# the cell of a Num column, for a field of evidence 1, 2 or 8
def Acc.num_cell(a: Acc) -> U32:
  match a:
    case Acc{n, m, up, down, x, neg, xneg, tail}:
      N.to_bits(N.signed(neg, Acc.num(xneg, m, up, down, x, tail)))
