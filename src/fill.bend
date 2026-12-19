# Missing values: a value for them, and the mean and the median to choose one (docs/especificacao.md, M1 to M3). Pure.
import Base
import ./column.bend as C
import ./format.bend as F
import ./num.bend as N
import ./strs.bend as S
import ./table.bend as T
import ./value.bend as V
import ./wide.bend as W

# ---- fill ----

def fill.cell(missing: Bool, +with: U32, x: U32) -> U32:
  match missing:
    case True{}:
      with
    case False{}:
      x

def fill.cells(n: Nat, +i: U32, +dtype: T.Dtype, +with: U32, r: Array<U32> & U32) -> Array<U32>:
  match n r:
    case 0n Tuple{cells, _}:
      cells
    case 1n+p Tuple{cells, +x}:
      +j = U32.inc(i)
      fill.cells(p, j, dtype, with,
        Array.get(U32, Array.set(U32, cells, i, fill.cell(T.Dtype.is_missing(dtype, x), with, x)), j))

# the column in the type it will have
type Typed is Type:
  Typed{dtype: T.Dtype, cells: Array<U32>}
  Complete{cells: Array<U32>}

# Only promote when a decimal is actually inserted. Stop looking at the first missing cell.
def promote(n: Nat, +i: U32, +rows: U32, r: Array<U32> & U32) -> Typed:
  match n r:
    case 0n Tuple{cells, _}:
      Complete{cells}
    case _ Tuple{cells, 2147483648}:
      Typed{T.Num{}, C.recast(U32.to_nat(rows), 0, T.Num{}, Array.get(U32, cells, 0))}
    case 1n+p Tuple{cells, _}:
      +j = U32.inc(i)
      promote(p, j, rows, Array.get(U32, cells, j))

# The value has already been parsed as Num, even if there is nothing to fill.
def typed(dtype: T.Dtype, v: V.Value, +rows: U32, cells: Array<U32>) -> Typed:
  match dtype v:
    case T.Int{} V.Num{_}:
      promote(U32.to_nat(rows), 0, rows, Array.get(U32, cells, 0))
    case dtype _:
      Typed{dtype, cells}

def fill.end(name: String, +rows: U32, +dtype: T.Dtype, cells: Array<U32>, before: List<&1, T.Col>,
  after: List<&1, T.Col>, c: V.Cell) -> T.Res(T.Table):
  match c:
    case V.Cell{strs, with}:
      Done{T.Table{rows, T.unfocus(before, [T.Col{name, dtype,
        fill.cells(U32.to_nat(rows), 0, dtype, with, Array.get(U32, cells, 0))}], after), strs}}
    case V.Misfit{why}:
      T.refuse(T.Table, "fill: column " ++ T.quoted(name) ++ ": " ++ why)

def fill.typed(name: String, written: String, rows: U32, strs: S.Strs, before: List<&1, T.Col>,
  after: List<&1, T.Col>, r: Typed) -> T.Res(T.Table):
  match r:
    case Complete{cells}:
      Done{T.Table{rows, T.unfocus(before, [T.Col{name, T.Int{}, cells}], after), strs}}
    case Typed{+dtype, cells}:
      fill.end(name, rows, dtype, cells, before, after, V.cell(dtype, written, strs))

def fill.in(name: String, +written: String, +rows: U32, strs: S.Strs, f: T.Around) -> T.Res(T.Table):
  match f:
    case T.Around{before, Some{T.Col{found, dtype, cells}}, after}:
      fill.typed(found, written, rows, strs, before, after, typed(dtype, V.of(written), rows, cells))
    case T.Around{_, None{}, _}:
      T.refuse(T.Table, "fill: " ++ T.absent(name))

# the value in the place of every missing one
def fill(+name: String, written: String, t: T.Table) -> T.Res(T.Table):
  match t:
    case T.Table{rows, cols, strs}:
      fill.in(name, written, rows, strs, T.focus(name, cols))

# ---- the mean ----

# Accumulate each sign separately in units of 2^-150. A subnormal fraction
# weighs two units per bit of its significand, a normal one weighs 2^exponent.
type Sum is Type:
  Sum{pos: W.Words, neg: W.Words, n: U32, infinities: U32}

def magnitude(dtype: T.Dtype, negative: Bool, +x: U32, +e: U32) -> W.Words:
  match dtype negative e:
    case T.Num{} _ 0:
      W.shift(W.of(U32.and(x, 8388607)), 1)
    case T.Num{} _ power:
      W.shift(W.of(U32.or(8388608, U32.and(x, 8388607))), power)
    case _ True{} _:
      W.shift(W.of((0 - x : U32)), 150)
    case _ False{} _:
      W.shift(W.of(x), 150)

def sum.add(infinite: Bool, negative: Bool, v: W.Words, s: Sum) -> Sum:
  match infinite negative s:
    case True{} sign Sum{pos, neg, n, flags}:
      Sum{pos, neg, U32.inc(n), U32.or(flags, U32.inc(Bool.to_u32(sign)))}
    case False{} True{} Sum{pos, neg, n, flags}:
      Sum{pos, W.add(neg, v, 0), U32.inc(n), flags}
    case False{} False{} Sum{pos, neg, n, flags}:
      Sum{W.add(pos, v, 0), neg, U32.inc(n), flags}

def sum.infinite(dtype: T.Dtype, e: U32) -> Bool:
  match dtype:
    case T.Num{}:
      U32.is_eq(e, 255)
    case _:
      False{}

def sum.value(missing: Bool, +dtype: T.Dtype, +x: U32, s: Sum) -> Sum:
  match missing:
    case True{}:
      s
    case False{}:
      +neg = U32.is_ge(x, 2147483648)
      +e = U32.and(U32.shrn(x, 23n), 255)
      sum.add(sum.infinite(dtype, e), neg, magnitude(dtype, neg, x, e), s)

# a statistic, written, and the cells back
type Stat is Type:
  Stat{cells: Array<U32>, written: Maybe<&2, String>}

# infinities of both signs have no mean, and the result is not a number
def number.if(missing: Bool, x: U32) -> Maybe<&2, String>:
  match missing:
    case True{}:
      None{}
    case False{}:
      Some{F.Num.show(x)}

def number(+x: U32) -> Maybe<&2, String>:
  number.if(T.Dtype.is_missing(T.Num{}, x), x)

def finite(x: F32) -> Bool:
  F32.is_lt(F32.abs(x), N.of_bits(2139095040))

def mean.end(cells: Array<U32>, s: Sum) -> Stat:
  match s:
    case Sum{_, _, 0, _}:
      Stat{cells, None{}}
    case Sum{_, _, _, 3}:
      Stat{cells, None{}}
    case Sum{_, _, _, 1}:
      Stat{cells, number(2139095040)}
    case Sum{_, _, _, 2}:
      Stat{cells, number(4286578688)}
    case Sum{+pos, +neg, n, _}:
      Stat{cells, number(W.mean(W.less(pos, neg, False{}), pos, neg, n))}

def sum(k: Nat, +i: U32, +dtype: T.Dtype, s: Sum, r: Array<U32> & U32) -> Stat:
  match k r:
    case 0n Tuple{cells, _}:
      mean.end(cells, s)
    case 1n+p Tuple{cells, +x}:
      +j = U32.inc(i)
      sum(p, j, dtype, sum.value(T.Dtype.is_missing(dtype, x), dtype, x, s), Array.get(U32, cells, j))

def mean(rows: U32, dtype: T.Dtype, cells: Array<U32>) -> Stat:
  sum(U32.to_nat(rows), 0, dtype, Sum{W.WEnd{}, W.WEnd{}, 0, 0}, Array.get(U32, cells, 0))

# ---- the median ----

# The cells in their order as U32: integers with the sign turned, and an F32 with all bits turned if it is negative
def rank.num(neg: Bool, +x: U32) -> U32:
  match neg:
    case True{}:
      U32.not(x)
    case False{}:
      U32.or(x, 2147483648)

def rank(dtype: T.Dtype, +x: U32) -> U32:
  match dtype:
    case T.Num{}:
      rank.num(U32.is_ge(x, 2147483648), x)
    case _:
      U32.xor(x, 2147483648)

def unrank.num(neg: Bool, +x: U32) -> U32:
  match neg:
    case True{}:
      U32.not(x)
    case False{}:
      U32.and(x, 2147483647)

def unrank(dtype: T.Dtype, +x: U32) -> U32:
  match dtype:
    case T.Num{}:
      unrank.num(U32.is_lt(x, 2147483648), x)
    case _:
      U32.xor(x, 2147483648)

# how many values have a rank of at most `top`
def count(n: Nat, +i: U32, +dtype: T.Dtype, +top: U32, +k: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  match n r:
    case 0n Tuple{cells, _}:
      (cells, k)
    case 1n+p Tuple{cells, +x}:
      +j = U32.inc(i)
      count(p, j, dtype, top,
        (k + Bool.to_u32(Bool.and(Bool.not(T.Dtype.is_missing(dtype, x)), U32.is_le(rank(dtype, x), top))) : U32),
        Array.get(U32, cells, j))

# The rank of the value at place `at`, from 0, found bit by bit from the top: a bit is 1 when the values under it, all
# of them with the bits already found and a 0 there, do not reach the place. 32 walks, and no sorting.
def nth.bit(+at: U32, +found: U32, +bit: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (cells, k) = r
  (cells, (found + Bool.to_u32(U32.is_le(k, at)) * bit : U32))

def nth(b: Nat, +rows: U32, +dtype: T.Dtype, +at: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  match b r:
    case 0n r:
      r
    case 1n+p Tuple{cells, +found}:
      +q = p
      +bit = U32.shln(1, q)
      nth(q, rows, dtype, at, nth.bit(at, found, bit,
        count(U32.to_nat(rows), 0, dtype, (found + (bit - 1 : U32) : U32), 0, Array.get(U32, cells, 0))))

# the integer halfway between two, written: exact, with a half if there is one
def half.int(odd: Bool, neg: Bool, +m: U32) -> String:
  match odd neg:
    case False{} _:
      F.Int.show(m)
    case True{} False{}:
      F.Int.show(m) ++ ".5"
    case True{} True{}:
      "-" ++ U32.show((0 - U32.inc(m) : U32)) ++ ".5"

# half of the sum, or the sum of the halves if it is past every F32: each way rounds only once where it is used
def middle.if(fits: Bool, +a: F32, +b: F32) -> F32:
  match fits:
    case True{}:
      ((a + b : F32) * 0.5 : F32)
    case False{}:
      ((a * 0.5 : F32) + (b * 0.5 : F32) : F32)

def middle(+a: F32, +b: F32) -> F32:
  middle.if(finite((a + b : F32)), a, b)

def halfway(dtype: T.Dtype, +a: U32, +b: U32) -> Maybe<&2, String>:
  match dtype:
    case T.Num{}:
      number(N.to_bits(middle(N.of_bits(unrank(T.Num{}, a)), N.of_bits(unrank(T.Num{}, b)))))
    case _:
      +gap = (b - a : U32)
      +m = U32.xor((a + U32.shrn(gap, 1n) : U32), 2147483648)
      Some{half.int(U32.is_eq(U32.and(gap, 1), 1), U32.is_ge(m, 2147483648), m)}

def median.two(+dtype: T.Dtype, a: U32, r: Array<U32> & U32) -> Stat:
  (cells, b) = r
  Stat{cells, halfway(dtype, a, b)}

def median.one(+rows: U32, +dtype: T.Dtype, +n: U32, r: Array<U32> & U32) -> Stat:
  (cells, a) = r
  median.two(dtype, a, nth(32n, rows, dtype, U32.shrn(n, 1n), (cells, 0)))

def median.go(+rows: U32, +dtype: T.Dtype, r: Array<U32> & U32) -> Stat:
  match r:
    case Tuple{cells, 0}:
      Stat{cells, None{}}
    case Tuple{cells, +n}:
      median.one(rows, dtype, n, nth(32n, rows, dtype, U32.shrn((n - 1 : U32), 1n), (cells, 0)))

# ---- a statistic of a column ----

type Which is Data:
  Mean{}
  Median{}

def Which.show(w: Which) -> String:
  match w:
    case Mean{}:
      "mean"
    case Median{}:
      "median"

def stat.of(w: Which, +rows: U32, +dtype: T.Dtype, cells: Array<U32>) -> Stat:
  match w:
    case Mean{}:
      mean(rows, dtype, cells)
    case Median{}:
      median.go(rows, dtype, count(U32.to_nat(rows), 0, dtype, 4294967295, 0, Array.get(U32, cells, 0)))

def stat.end(+w: Which, name: String, dtype: T.Dtype, rows: U32, strs: S.Strs, before: List<&1, T.Col>,
  after: List<&1, T.Col>, s: Stat) -> T.Res(T.Table & String):
  match s:
    case Stat{cells, Some{written}}:
      Done{(T.Table{rows, T.unfocus(before, [T.Col{name, dtype, cells}], after), strs}, written)}
    case Stat{_, None{}}:
      T.refuse(T.Table & String, Which.show(w) ++ ": column " ++ T.quoted(name) ++ " has no " ++ Which.show(w)
        ++ ": no values, or infinities of both signs")

def stat.in(+w: Which, name: String, +rows: U32, strs: S.Strs, f: T.Around) -> T.Res(T.Table & String):
  match f:
    case T.Around{_, Some{T.Col{found, T.Str{}, _}}, _}:
      T.refuse(T.Table & String, Which.show(w) ++ ": column " ++ T.quoted(found) ++ " is text")
    case T.Around{before, Some{T.Col{found, +dtype, cells}}, after}:
      stat.end(w, found, dtype, rows, strs, before, after, stat.of(w, rows, dtype, cells))
    case T.Around{_, None{}, _}:
      T.refuse(T.Table & String, Which.show(w) ++ ": " ++ T.absent(name))

def stat(w: Which, +name: String, t: T.Table) -> T.Res(T.Table & String):
  match t:
    case T.Table{rows, cols, strs}:
      stat.in(w, name, rows, strs, T.focus(name, cols))
