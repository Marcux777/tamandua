# Missing values: a value for them, and the mean and the median to choose one (docs/especificacao.md, M1 to M3). Pure.
import Base
import ./column.bend as C
import ./format.bend as F
import ./num.bend as N
import ./strs.bend as S
import ./table.bend as T
import ./value.bend as V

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

# a value with decimals makes an Int column Num (M1)
def typed(dtype: T.Dtype, v: V.Value, +rows: U32, cells: Array<U32>) -> Typed:
  match dtype v:
    case T.Int{} V.Num{_}:
      Typed{T.Num{}, C.recast(U32.to_nat(rows), 0, T.Num{}, Array.get(U32, cells, 0))}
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

# Neumaier's sum: `lost` gathers what each addition rounds away
type Sum is Type:
  Sum{cells: Array<U32>, sum: F32, lost: F32, n: U32}

def sum.lost(big: Bool, +a: F32, +b: F32, +s: F32) -> F32:
  match big:
    case True{}:
      ((a - s : F32) + b : F32)
    case False{}:
      ((b - s : F32) + a : F32)

def sum.add(+x: F32, s: Sum) -> Sum:
  match s:
    case Sum{cells, +sum, lost, n}:
      +t = (sum + x : F32)
      Sum{cells, t, (lost + sum.lost(F32.is_ge(F32.abs(sum), F32.abs(x)), sum, x, t) : F32), n}

# an integer above 2^24 would lose digits as one F32, and as two, its low 16 bits and the rest, it does not
def sum.value(missing: Bool, dtype: T.Dtype, +x: U32, scale: F32, s: Sum) -> Sum:
  match missing dtype:
    case True{} _:
      s
    case False{} T.Num{}:
      sum.add((N.of_bits(x) * scale : F32), s)
    case False{} _:
      +low = U32.and(x, 65535)
      sum.add(N.of_int(low), sum.add(N.of_int((x - low : U32)), s))

def sum.cell(+dtype: T.Dtype, scale: F32, sum: F32, lost: F32, n: U32, r: Array<U32> & U32) -> Sum:
  (cells, +x) = r
  +gone = T.Dtype.is_missing(dtype, x)
  sum.value(gone, dtype, x, scale, Sum{cells, sum, lost, (n + Bool.to_u32(Bool.not(gone)) : U32)})

def sum(k: Nat, +i: U32, +dtype: T.Dtype, +scale: F32, s: Sum) -> Sum:
  match k s:
    case 0n s:
      s
    case 1n+p Sum{cells, sum_, lost, n}:
      sum(p, U32.inc(i), dtype, scale, sum.cell(dtype, scale, sum_, lost, n, Array.get(U32, cells, i)))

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

# an infinite sum has nothing to be corrected, and what it lost is not a number
def sum.whole(fits: Bool, sum: F32, lost: F32) -> F32:
  match fits:
    case True{}:
      (sum + lost : F32)
    case False{}:
      sum

def mean.end(scale: F32, s: Sum) -> Stat:
  match s:
    case Sum{cells, _, _, 0}:
      Stat{cells, None{}}
    case Sum{cells, +sum, lost, n}:
      Stat{cells, number(N.to_bits(((sum.whole(finite(sum), sum, lost) / U32.to_f32(n) : F32) / scale : F32)))}

# A sum past every F32 is done again with each value divided by 2^32, more than there are rows: it only gets there again
# if an infinity is in the column.
def mean.again(fits: Bool, +rows: U32, +dtype: T.Dtype, s: Sum) -> Stat:
  match fits s:
    case True{} s:
      mean.end(1.0, s)
    case False{} Sum{cells, _, _, _}:
      +scale = (1.0 / 4294967296.0 : F32)
      mean.end(scale, sum(U32.to_nat(rows), 0, dtype, scale, Sum{cells, 0.0, 0.0, 0}))

def mean.first(rows: U32, dtype: T.Dtype, s: Sum) -> Stat:
  match s:
    case Sum{cells, +sum, +lost, n}:
      mean.again(finite((sum + lost : F32)), rows, dtype, Sum{cells, sum, lost, n})

def mean(+rows: U32, +dtype: T.Dtype, cells: Array<U32>) -> Stat:
  mean.first(rows, dtype, sum(U32.to_nat(rows), 0, dtype, 1.0, Sum{cells, 0.0, 0.0, 0}))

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
