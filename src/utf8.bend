# Bytes and String, for names and for what is printed. Pure. Data stays in bytes everywhere else.
#
# Here and elsewhere a List<&2, U32> is never used twice (`+`): one such use anywhere makes every list of bytes count
# its references, and reading a file took 0.19 s instead of 0.11 because of two of them.
import Base

def encode.char(a: Bool, b: Bool, d: Bool, +c: U32, t: List<&2, U32>) -> List<&2, U32>:
  match a b d:
    case True{} _ _:
      c <> t
    case False{} True{} _:
      U32.or(192, U32.shrn(c, 6n)) <> U32.or(128, U32.and(c, 63)) <> t
    case False{} False{} True{}:
      U32.or(224, U32.shrn(c, 12n)) <> U32.or(128, U32.and(U32.shrn(c, 6n), 63)) <> U32.or(128, U32.and(c, 63)) <> t
    case False{} False{} False{}:
      U32.or(240, U32.shrn(c, 18n)) <> U32.or(128, U32.and(U32.shrn(c, 12n), 63))
        <> U32.or(128, U32.and(U32.shrn(c, 6n), 63)) <> U32.or(128, U32.and(c, 63)) <> t

def encode(s: String) -> List<&2, U32>:
  match s:
    case SNil{}:
      Nil{}
    case SCon{Chr{+c}, t}:
      encode.char(U32.is_lt(c, 128), U32.is_lt(c, 2048), U32.is_lt(c, 65536), c, encode(t))

# Decoding walks the bytes from the last to the first: v holds the payload of the continuation bytes seen since the
# last character, 6 * n bits of it. `good` falls at anything that is not UTF-8.
type Dec is Type:
  Dec{text: String, v: U32, n: Nat, good: Bool}

# the least character that takes n continuation bytes
def least(n: Nat) -> U32:
  match n:
    case 1n:
      128
    case 2n:
      2048
    case _:
      65536

# a character of Unicode: not a surrogate, and not past U+10FFFF
def scalar(+code: U32) -> Bool:
  Bool.and(U32.is_le(code, 1114111), U32.is_ne(U32.shrn(code, 11n), 27))

# a first byte is n + 1 ones, a zero and 6 - n bits of payload
def decode.first(+c: U32, +v: U32, +n: Nat, text: String, good: Bool) -> Dec:
  +code = U32.or(v, U32.shln(U32.and(c, U32.shrn(63, n)), Nat.mul(n, 6n)))
  Dec{SCon{Chr{code}, text}, 0, 0n, Bool.and(good, Bool.and(Bool.and(Nat.is_ge(n, 1n), Nat.is_le(n, 3n)),
    Bool.and(U32.is_eq(U32.shrn(c, Nat.sub(6n, n)), (U32.shln(4, n) - 2 : U32)),
      Bool.and(scalar(code), U32.is_ge(code, least(n))))))}

def decode.step(low: Bool, cont: Bool, +c: U32, d: Dec) -> Dec:
  match low cont d:
    case True{} _ Dec{text, v, n, good}:
      Dec{SCon{Chr{c}, text}, 0, 0n, Bool.and(good, Nat.is_eq(n, 0n))}
    case False{} True{} Dec{text, v, +n, good}:
      Dec{text, U32.or(v, U32.shln(U32.and(c, 63), Nat.mul(n, 6n))), Nat.add(n, 1n), good}
    case False{} False{} Dec{text, v, n, good}:
      decode.first(c, v, n, text, good)

def decode.go(rev: List<&2, U32>, d: Dec) -> Dec:
  match rev d:
    case Nil{} Dec{text, v, +n, good}:
      Dec{text, v, n, Bool.and(good, Nat.is_eq(n, 0n))}
    case Con{+c, t} d:
      decode.go(t, decode.step(U32.is_lt(c, 128), U32.is_lt(c, 192), c, d))

# the String of these bytes, and whether they are UTF-8
def decode(bs: List<&2, U32>) -> Dec:
  decode.go(List.reverse(&2, U32, bs), Dec{"", 0, 0n, True{}})

def Dec.text(d: Dec) -> String:
  match d:
    case Dec{text, v, n, good}:
      text
