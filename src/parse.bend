# From the bytes of a CSV file to a table, a chunk at a time. Pure: src/file.bend brings the bytes.
#
#   start --feed--> Heading --feed--> Body --finish--> Good | Bad | Again
#
# Each chunk is split into fields (lex.bend) and then every column takes its own (column.bend). A first error stops the
# reading (Failed). `Again` means that a column of numbers turned out to be text: read the file once more from
# restart(marks), which knows the final types.
import Base
import ./column.bend as C
import ./err.bend as E
import ./lex.bend as L
import ./strs.bend as S
import ./style.bend as Y
import ./table.bend as T
import ./utf8.bend as U

type Reader is Type:
  Heading{store: L.Store, marks: List<&2, U32>}
  Body{names: List<&2, String>, want: U32, rows: U32, store: L.Store, strs: S.Strs, cols: List<&1, C.Build>,
    again: Bool}
  Failed{err: E.Err}

# `marks` is the evidence of each column in a first reading, or nothing
def restart(marks: List<&2, U32>) -> Reader:
  Heading{L.Store{L.new(), 16, 16}, marks}

def start() -> Reader:
  restart([])

# ---- the header ----

type Names is Type:
  Names{all: List<&2, String>, good: Bool}

# a name that is not UTF-8 would not survive as a String, so it is an error (C1)
def names.put(n: Names, d: U.Dec) -> Names:
  match n d:
    case Names{all, good} U.Dec{text, _, _, fine}:
      Names{text <> all, Bool.and(good, fine)}

# the texts of a dictionary from number n down to 0; r holds number n
def names.go(n: Nat, k: Names, r: S.Strs & List<&2, U32>) -> Names:
  match n r:
    case 0n Tuple{_, bs}:
      names.put(k, U.decode(bs))
    case 1n+p Tuple{strs, bs}:
      +q = p
      names.go(q, names.put(k, U.decode(bs)), S.text(U32.from_nat(q), [], strs))

# the fields of the header go to a dictionary of their own, where a repeated one gets an old number
type Titles is Type:
  Titles{buf: Array<U32>, at: Array<U32>, strs: S.Strs, fresh: Bool}

def title.end(fresh: Bool, +i: U32, at: Array<U32>, r: S.Interned) -> Titles:
  match r:
    case S.Interned{buf, strs, id}:
      Titles{buf, at, strs, Bool.and(fresh, U32.is_eq(id, i))}

def title.span(fresh: Bool, i: U32, buf: Array<U32>, strs: S.Strs, s: C.Span) -> Titles:
  match s:
    case C.Span{at, +from, to}:
      title.end(fresh, i, at, S.intern(buf, from, (to - from : U32), strs))

def titles(n: Nat, +i: U32, t: Titles) -> Titles:
  match n t:
    case 0n t:
      t
    case 1n+p Titles{buf, at, strs, fresh}:
      titles(p, U32.inc(i), title.span(fresh, i, buf, strs, C.span(i, at)))

# n columns, with what is known of them
def builds(n: Nat, marks: List<&2, U32>) -> List<&1, C.Build>:
  match n marks:
    case 0n _:
      []
    case 1n+p Nil{}:
      C.new(0) <> builds(p, [])
    case 1n+p Con{m, t}:
      C.new(m) <> builds(p, t)

def body.named(start: U32, +want: U32, store: L.Store, marks: List<&2, U32>, n: Names) -> Reader:
  match n:
    case Names{all, True{}}:
      Body{all, want, 0, store, S.new(), builds(U32.to_nat(want), marks), False{}}
    case Names{_, False{}}:
      Failed{E.Err{start, E.NotUtf8{}}}

def body.titled(+want: U32, top: U32, row: U32, +line: U32, start: U32, broom: U32, aroom: U32, marks: List<&2, U32>,
  t: Titles) -> Reader:
  match t:
    case Titles{buf, at, strs, True{}}:
      +last = (want - 1 : U32)
      body.named(start, want, L.Store{L.rest(L.Fields{buf, at, top, want, row, line, line, L.Begin{}, []}), broom, aroom},
        marks, names.go(U32.to_nat(last), Names{[], True{}}, S.text(last, [], strs)))
    case Titles{_, _, _, False{}}:
      Failed{E.Err{start, E.SameName{}}}

# after a split: an error, the whole header (the split is dead without an error), or not yet
def heading(marks: List<&2, U32>, s: L.Store) -> Reader:
  match s:
    case L.Store{L.Fields{buf, at, top, count, row, line, start, mode, Con{err, _}}, broom, aroom}:
      Failed{err}
    case L.Store{L.Fields{buf, at, +top, +count, row, line, start, L.Dead{}, Nil{}}, broom, aroom}:
      body.titled(count, top, row, line, start, broom, aroom, marks,
        titles(U32.to_nat(count), 0, Titles{buf, at, S.reserve(count, top, S.new()), True{}}))
    case s:
      Heading{s, marks}

# ---- the rows ----

def body.taken(names: List<&2, String>, want: U32, rows: U32, top: U32, count: U32, row: U32, line: U32, start: U32,
  mode: L.Mode, broom: U32, aroom: U32, s: C.Shared) -> Reader:
  match s:
    case C.Shared{buf, at, strs, again, done}:
      Body{names, want, rows, L.Store{L.rest(L.Fields{buf, at, top, count, row, line, start, mode, []}), broom, aroom},
        strs, List.reverse(&1, C.Build, done), again}

# The complete rows go to the columns. The dictionary gets room for all of their fields first.
def body.take(+dec: U32, names: List<&2, String>, +want: U32, +rows: U32, s: L.Store, strs: S.Strs,
  cols: List<&1, C.Build>, again: Bool) -> Reader:
  match s:
    case L.Store{L.Fields{buf, at, +top, count, +row, line, start, mode, errs}, broom, aroom}:
      +to = (rows + U32.div(row, want) : U32)
      body.taken(names, want, to, top, count, row, line, start, mode, broom, aroom,
        C.take(cols, dec, 0, want, rows, to, C.Shared{buf, at, S.reserve(U32.min(row, top), top, strs), again, []}))

# 2^31 is what an array of this library holds (C9)
def small(+used: U32, +n: U32) -> Bool:
  U32.is_lt(used, (2147483640 - n : U32))

def body.small(small: Bool, dec: U32, names: List<&2, String>, want: U32, rows: U32, s: L.Store, strs: S.Strs,
  cols: List<&1, C.Build>, again: Bool) -> Reader:
  match small:
    case True{}:
      body.take(dec, names, want, rows, s, strs, cols, again)
    case False{}:
      Failed{E.Err{0, E.TooBig{}}}

# after a split
def body(dec: U32, names: List<&2, String>, want: U32, +rows: U32, s: L.Store, strs: S.Strs,
  cols: List<&1, C.Build>, again: Bool) -> Reader:
  match s strs:
    case L.Store{L.Fields{buf, at, top, count, row, line, start, mode, Con{err, _}}, broom, aroom} _:
      Failed{err}
    case L.Store{L.Fields{buf, at, +top, count, +row, line, start, mode, Nil{}}, broom, aroom}
      S.Strs{bytes, meta, table, +texts, +stop, room, mask}:
      body.small(Bool.and(small(rows, row), Bool.and(small(stop, top), U32.is_lt(texts, 1000000000))), dec, names, want,
        rows, L.Store{L.Fields{buf, at, top, count, row, line, start, mode, []}, broom, aroom},
        S.Strs{bytes, meta, table, texts, stop, room, mask}, cols, again)

# ---- the next bytes ----

type Cut is Type:
  Cut{bs: List<&2, U32>, store: L.Store}

def cut.end(broom: U32, aroom: U32, s: L.Split) -> Cut:
  match s:
    case L.Split{bs, fields}:
      Cut{bs, L.Store{fields, broom, aroom}}

def cut.go(+sep: U32, +n: U32, +want: U32, bs: List<&2, U32>, s: L.Store) -> Cut:
  match s:
    case L.Store{fields, broom, aroom}:
      cut.end(broom, aroom, L.split(U32.to_nat(n), sep, want, L.Split{bs, fields}))

# a row of 2^31 bytes or more does not fit
def cut.fits(fits: Bool, sep: U32, +n: U32, +want: U32, bs: List<&2, U32>, s: L.Store) -> Cut:
  match fits s:
    case True{} s:
      cut.go(sep, n, want, bs, L.reserve(n, s))
    case False{} L.Store{fields, broom, aroom}:
      Cut{[], L.Store{L.fail(E.TooBig{}, 0, fields), broom, aroom}}

def cut(sep: U32, +n: U32, want: U32, bs: List<&2, U32>, s: L.Store) -> Cut:
  match s:
    case L.Store{L.Fields{buf, at, +top, count, row, line, start, mode, errs}, broom, aroom}:
      cut.fits(small(top, n), sep, n, want, bs,
        L.Store{L.Fields{buf, at, top, count, row, line, start, mode, errs}, broom, aroom})

def feed.cut(dec: U32, names: List<&2, String>, want: U32, rows: U32, strs: S.Strs, cols: List<&1, C.Build>,
  again: Bool, c: Cut) -> Reader:
  match c:
    case Cut{_, store}:
      body(dec, names, want, rows, store, strs, cols, again)

def feed.body(y: Y.Style, +n: U32, bs: List<&2, U32>, rd: Reader) -> Reader:
  match y rd:
    case Y.Style{sep, dec} Body{names, +want, rows, store, strs, cols, again}:
      feed.cut(dec, names, want, rows, strs, cols, again, cut(sep, n, want, bs, store))
    case _ rd:
      rd

# the header may end inside the chunk, and the rows begin there
def feed.head(y: Y.Style, +n: U32, marks: List<&2, U32>, c: Cut) -> Reader:
  match c:
    case Cut{bs, store}:
      feed.body(y, n, bs, heading(marks, store))

# the next bytes of the file, at most n of them
def feed(y: Y.Style, +n: U32, bs: List<&2, U32>, rd: Reader) -> Reader:
  match y rd:
    case Y.Style{+sep, dec} Heading{store, marks}:
      feed.head(Y.Style{sep, dec}, n, marks, cut(sep, n, 0, bs, store))
    case y rd:
      feed.body(y, n, bs, rd)

# a byte order mark opens the file (C1)
def skip_bom(bs: List<&2, U32>) -> List<&2, U32>:
  match bs:
    case Con{239, Con{187, Con{191, t}}}:
      t
    case bs:
      bs

# ---- the end of the file ----

type Out is Type:
  Good{table: T.Table}
  Again{marks: List<&2, U32>}
  Bad{err: E.Err}

def out(rd: Reader) -> Out:
  match rd:
    case Body{names, want, rows, store, strs, cols, True{}}:
      Again{C.marks(cols)}
    case Body{names, want, +rows, store, strs, cols, False{}}:
      Good{T.Table{rows, C.cols(names, cols, rows), strs}}
    case Failed{err}:
      Bad{err}
    case Heading{_, _}:
      Bad{E.Err{0, E.NoHeader{}}}

def finish(y: Y.Style, rd: Reader) -> Out:
  match y rd:
    case Y.Style{sep, _} Heading{L.Store{fields, broom, aroom}, marks}:
      out(heading(marks, L.Store{L.finish(sep, 0, fields), broom, aroom}))
    case Y.Style{sep, dec} Body{names, +want, rows, L.Store{fields, broom, aroom}, strs, cols, again}:
      out(body(dec, names, want, rows, L.Store{L.finish(sep, want, fields), broom, aroom}, strs, cols, again))
    case _ rd:
      out(rd)
