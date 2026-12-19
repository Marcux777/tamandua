# Fields become the cells of a column, whose type grows with the evidence (docs/especificacao.md, T1 to T4). Pure.
#
# A column takes its fields of a chunk in one loop made for the type it has so far. The loop stops at a field that does
# not fit; the cells above are converted if nothing was lost (missing -> any, Int -> Num) and it goes on. Otherwise the
# original text is gone and `again` asks for a second reading of the file, which starts from the final evidence.
import Base
import ./arr.bend as A
import ./field.bend as F
import ./num.bend as N
import ./strs.bend as S
import ./table.bend as T

# a column being read: `mark` is its evidence (the bits of field.bend)
type Build is Type:
  Build{mark: U32, cells: Array<U32>, room: U32}

def new(mark: U32) -> Build:
  Build{mark, Array.new(U32, 4n, 0), 16}

# ---- a column changes type ----

def int_bits(neg: Bool, +x: U32) -> U32:
  match neg:
    case True{}:
      N.to_bits(F32.neg(U32.to_f32((0 - x : U32))))
    case False{}:
      N.to_bits(U32.to_f32(x))

# a cell of an Unset or Int column, in type `to`
def recast.cell(missing: Bool, to: T.Dtype, +x: U32) -> U32:
  match missing to:
    case True{} to:
      T.Dtype.missing(to)
    case False{} T.Num{}:
      int_bits(U32.is_ge(x, 2147483648), x)
    case False{} _:
      x

def recast(n: Nat, +i: U32, +to: T.Dtype, r: Array<U32> & U32) -> Array<U32>:
  match n r:
    case 0n Tuple{cells, _}:
      cells
    case 1n+p Tuple{cells, +x}:
      +j = U32.inc(i)
      recast(p, j, to, Array.get(U32, Array.set(U32, cells, i, recast.cell(U32.is_eq(x, 2147483648), to, x)), j))

type Settled is Type:
  Settled{cells: Array<U32>, again: Bool}

# the first k cells, from one type to another
def settle(from: T.Dtype, to: T.Dtype, +k: U32, cells: Array<U32>, again: Bool) -> Settled:
  match from to:
    case T.Unset{} T.Unset{}:
      Settled{cells, again}
    case T.Unset{} to:
      Settled{recast(U32.to_nat(k), 0, to, Array.get(U32, cells, 0)), again}
    case T.Int{} T.Num{}:
      Settled{recast(U32.to_nat(k), 0, T.Num{}, Array.get(U32, cells, 0)), again}
    case T.Int{} T.Int{}:
      Settled{cells, again}
    case T.Num{} T.Num{}:
      Settled{cells, again}
    case T.Str{} T.Str{}:
      Settled{cells, again}
    case _ _:
      Settled{cells, True{}}

# ---- the loops ----

# Field i of `buf` and `at` (lex.bend) becomes cell k. `going` falls when a field brings new evidence: then `mark` has
# it and the field is still to be read.
type Run is Type:
  Run{buf: Array<U32>, at: Array<U32>, cells: Array<U32>, k: U32, mark: U32, going: Bool}

type Span is Type:
  Span{at: Array<U32>, from: U32, to: U32}

def span.to(from: U32, r: Array<U32> & U32) -> Span:
  (at, to) = r
  Span{at, from, to}

def span.from(+i: U32, r: Array<U32> & U32) -> Span:
  (at, from) = r
  span.to(from, Array.get(U32, at, U32.inc(i)))

def span(+i: U32, at: Array<U32>) -> Span:
  span.from(i, Array.get(U32, at, i))

def num.cell(missing: Bool, dtype: T.Dtype, a: F.Acc) -> U32:
  match missing dtype:
    case True{} dtype:
      T.Dtype.missing(dtype)
    case False{} T.Num{}:
      F.Acc.num_cell(a)
    case False{} _:
      F.Acc.int_cell(a)

def num.put(same: Bool, +now: U32, missing: Bool, dtype: T.Dtype, a: F.Acc, buf: Array<U32>, at: Array<U32>,
  cells: Array<U32>, +k: U32) -> Run:
  match same:
    case True{}:
      Run{buf, at, Array.set(U32, cells, k, num.cell(missing, dtype, a)), U32.inc(k), now, True{}}
    case False{}:
      Run{buf, at, cells, k, now, False{}}

def num.field(+mark: U32, dtype: T.Dtype, at: Array<U32>, cells: Array<U32>, k: U32, f: F.Field) -> Run:
  match f:
    case F.Field{buf, +bits, acc}:
      +now = U32.or(mark, bits)
      num.put(U32.is_eq(now, mark), now, U32.is_eq(bits, 0), dtype, acc, buf, at, cells, k)

def num.span(mark: U32, dtype: T.Dtype, buf: Array<U32>, cells: Array<U32>, k: U32, s: Span) -> Run:
  match s:
    case Span{at, +from, to}:
      num.field(mark, dtype, at, cells, k, F.read(False{}, buf, from, (to - from : U32)))

# n fields, one every `want`, of a column that is not text
def nums(n: Nat, +i: U32, +want: U32, +dtype: T.Dtype, r: Run) -> Run:
  match n r:
    case 1n+p Run{buf, at, cells, k, mark, True{}}:
      nums(p, (i + want : U32), want, dtype, num.span(mark, dtype, buf, cells, k, span(i, at)))
    case _ r:
      r

# the same for a column of text, with the dictionary
type Texts is Type:
  Texts{run: Run, strs: S.Strs}

def text.store(at: Array<U32>, cells: Array<U32>, +k: U32, mark: U32, r: S.Interned) -> Texts:
  match r:
    case S.Interned{buf, strs, id}:
      Texts{Run{buf, at, Array.set(U32, cells, k, id), U32.inc(k), mark, True{}}, strs}

def text.put(same: Bool, missing: Bool, +now: U32, +from: U32, +len: U32, buf: Array<U32>, at: Array<U32>,
  cells: Array<U32>, +k: U32, strs: S.Strs) -> Texts:
  match same missing:
    case True{} True{}:
      Texts{Run{buf, at, Array.set(U32, cells, k, 4294967295), U32.inc(k), now, True{}}, strs}
    case True{} False{}:
      text.store(at, cells, k, now, S.intern(buf, from, len, strs))
    case False{} _:
      Texts{Run{buf, at, cells, k, now, False{}}, strs}

def text.field(+mark: U32, from: U32, len: U32, at: Array<U32>, cells: Array<U32>, k: U32, strs: S.Strs, f: F.Field)
  -> Texts:
  match f:
    case F.Field{buf, +bits, _}:
      +now = U32.or(mark, bits)
      text.put(U32.is_eq(now, mark), U32.is_eq(bits, 0), now, from, len, buf, at, cells, k, strs)

def text.span(+mark: U32, buf: Array<U32>, cells: Array<U32>, k: U32, strs: S.Strs, s: Span) -> Texts:
  match s:
    case Span{at, +from, to}:
      +len = (to - from : U32)
      text.field(mark, from, len, at, cells, k, strs, F.read(U32.is_ne(U32.and(mark, 4), 0), buf, from, len))

def texts(n: Nat, +i: U32, +want: U32, t: Texts) -> Texts:
  match n t:
    case 1n+p Texts{Run{buf, at, cells, k, mark, True{}}, strs}:
      texts(p, (i + want : U32), want, text.span(mark, buf, cells, k, strs, span(i, at)))
    case _ t:
      t

# ---- a column takes its part of a chunk ----

type Work is Type:
  Work{texts: Texts, again: Bool}

def work.settled(buf: Array<U32>, at: Array<U32>, k: U32, mark: U32, strs: S.Strs, s: Settled) -> Work:
  match s:
    case Settled{cells, again}:
      Work{Texts{Run{buf, at, cells, k, mark, True{}}, strs}, again}

def work.settle(from: T.Dtype, again: Bool, t: Texts) -> Work:
  match t:
    case Texts{Run{buf, at, cells, +k, +mark, _}, strs}:
      work.settled(buf, at, k, mark, strs, settle(from, T.Dtype.of(mark), k, cells, again))

def work.loop(dtype: T.Dtype, +n: Nat, +i: U32, +want: U32, strs: S.Strs, r: Run) -> Texts:
  match dtype:
    case T.Str{}:
      texts(n, i, want, Texts{r, strs})
    case +dtype:
      Texts{nums(n, i, want, dtype, r), strs}

# from row k to row `to`; the fields of the chunk begin at row `from`. Each stop adds a bit of evidence and there are
# four, so five rounds always get to the end.
def work(rounds: Nat, +c: U32, +want: U32, +from: U32, +to: U32, w: Work) -> Work:
  match rounds w:
    case 0n w:
      w
    case 1n+p Work{Texts{Run{buf, at, cells, +k, +mark, going}, strs}, again}:
      +dtype = T.Dtype.of(mark)
      work(p, c, want, from, to, work.settle(dtype, again, work.loop(dtype, U32.to_nat((to - k : U32)),
        (c + ((k - from : U32) * want : U32) : U32), want, strs, Run{buf, at, cells, k, mark, going})))

# what the columns share while they take a chunk, and the ones that are ready, last first
type Shared is Type:
  Shared{buf: Array<U32>, at: Array<U32>, strs: S.Strs, again: Bool, done: List<&1, Build>}

def take.end(room: U32, done: List<&1, Build>, w: Work) -> Shared:
  match w:
    case Work{Texts{Run{buf, at, cells, _, mark, _}, strs}, again}:
      Shared{buf, at, strs, again, Build{mark, cells, room} <> done}

def take.grown(+c: U32, +want: U32, +from: U32, +to: U32, mark: U32, buf: Array<U32>, at: Array<U32>, strs: S.Strs,
  again: Bool, done: List<&1, Build>, g: A.Grown) -> Shared:
  match g:
    case A.Grown{cells, room}:
      take.end(room, done, work(5n, c, want, from, to,
        Work{Texts{Run{buf, at, cells, from, mark, True{}}, strs}, again}))

# rows from .. to - 1, whose fields are in the shared arrays, into every column
def take(bs: List<&1, Build>, +c: U32, +want: U32, +from: U32, +to: U32, s: Shared) -> Shared:
  match bs s:
    case Nil{} s:
      s
    case Con{Build{mark, cells, room}, t} Shared{buf, at, strs, again, done}:
      take(t, U32.inc(c), want, from, to,
        take.grown(c, want, from, to, mark, buf, at, strs, again, done, A.grow(U32.inc(to), from, cells, room)))

# ---- the finished columns ----

# a column without any value is Num, all missing (T2)
def col(name: String, dtype: T.Dtype, +rows: U32, cells: Array<U32>) -> T.Col:
  match dtype:
    case T.Unset{}:
      T.Col{name, T.Num{}, recast(U32.to_nat(rows), 0, T.Num{}, Array.get(U32, cells, 0))}
    case dtype:
      T.Col{name, dtype, cells}

def cols(names: List<&2, String>, bs: List<&1, Build>, +rows: U32) -> List<&1, T.Col>:
  match names bs:
    case Con{name, t} Con{Build{+mark, cells, room}, u}:
      col(name, T.Dtype.of(mark), rows, cells) <> cols(t, u, rows)
    case _ _:
      []

def marks(bs: List<&1, Build>) -> List<&2, U32>:
  match bs:
    case Nil{}:
      []
    case Con{Build{mark, cells, room}, t}:
      mark <> marks(t)
