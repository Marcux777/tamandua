# From cells to text: one value, and the bytes of a whole CSV file (docs/especificacao.md, G1 and G2). Pure.
#
# Text is built from the end: each piece goes in front of the bytes already made, so nothing is ever appended.
import Base
import ./arr.bend as A
import ./strs.bend as S
import ./table.bend as T
import ./num.bend as N
import ./utf8.bend as U

# ---- one value ----

def Int.show.if(neg: Bool, +x: U32) -> String:
  match neg:
    case True{}:
      "-" ++ U32.show((0 - x : U32))
    case False{}:
      U32.show(x)

def Int.show(+x: U32) -> String:
  Int.show.if(U32.is_ge(x, 2147483648), x)

# always with a dot or an exponent, so that it is read back as Num
def Num.show.if(inf: Bool, neg: Bool, x: U32) -> String:
  match inf neg:
    case True{} False{}:
      "1e39"
    case True{} True{}:
      "-1e39"
    case False{} _:
      F32.show.dot(F32.show(N.of_bits(x)))

def Num.show(+x: U32) -> String:
  Num.show.if(U32.is_eq(U32.and(x, 2147483647), 2139095040), U32.is_ge(x, 2147483648), x)

# ---- quotes ----

def special(+c: U32) -> Bool:
  Bool.or(Bool.or(U32.is_eq(c, 44), U32.is_eq(c, 34)), Bool.or(U32.is_eq(c, 10), U32.is_eq(c, 13)))

def double(quote: Bool, c: U32, acc: List<&2, U32>) -> List<&2, U32>:
  match quote:
    case True{}:
      34 <> 34 <> acc
    case False{}:
      c <> acc

# the bytes last to first, and whether the field needs quotes
type Turned is Type:
  Turned{rev: List<&2, U32>, quoted: Bool}

def turn(bs: List<&2, U32>, t: Turned) -> Turned:
  match bs t:
    case Nil{} t:
      t
    case Con{+c, u} Turned{rev, quoted}:
      turn(u, Turned{c <> rev, Bool.or(quoted, special(c))})

# the bytes given last to first, in front of acc, quotes doubled
def unturn(rev: List<&2, U32>, acc: List<&2, U32>) -> List<&2, U32>:
  match rev:
    case Nil{}:
      acc
    case Con{+c, t}:
      unturn(t, double(U32.is_eq(c, 34), c, acc))

def field.turned(acc: List<&2, U32>, t: Turned) -> List<&2, U32>:
  match t:
    case Turned{rev, True{}}:
      34 <> unturn(rev, 34 <> acc)
    case Turned{rev, False{}}:
      unturn(rev, acc)

def field(bs: List<&2, U32>, acc: List<&2, U32>) -> List<&2, U32>:
  field.turned(acc, turn(bs, Turned{[], False{}}))

# ---- the header line ----

# An empty name is written as "": alone in its line it would be a blank line. One that begins with the first byte of
# the byte order mark goes in quotes too: opening the file, the mark would be taken for the file's own.
def name(bs: List<&2, U32>, acc: List<&2, U32>) -> List<&2, U32>:
  match bs:
    case Nil{}:
      34 <> 34 <> acc
    case Con{239, t}:
      field.turned(acc, turn(t, Turned{[239], True{}}))
    case bs:
      field(bs, acc)

def header.go(names: List<&2, String>, acc: List<&2, U32>) -> List<&2, U32>:
  match names:
    case Nil{}:
      acc
    case Con{n, t}:
      44 <> name(U.encode(n), header.go(t, acc))

def header(names: List<&2, String>) -> List<&2, U32>:
  match names:
    case Nil{}:
      [10]
    case Con{n, t}:
      name(U.encode(n), header.go(t, [10]))

# ---- the rows ----

type Sheet is Type:
  Sheet{cells: Array<U32>, strs: S.Strs, out: List<&2, U32>}

def ascii(s: String, acc: List<&2, U32>) -> List<&2, U32>:
  match s:
    case SNil{}:
      acc
    case SCon{Chr{c}, t}:
      c <> ascii(t, acc)

def cell.text(cells: Array<U32>, out: List<&2, U32>, r: S.Strs & List<&2, U32>) -> Sheet:
  (strs, bs) = r
  Sheet{cells, strs, field(bs, out)}

def cell(missing: Bool, dtype: T.Dtype, +x: U32, cells: Array<U32>, strs: S.Strs, out: List<&2, U32>) -> Sheet:
  match missing dtype:
    case True{} _:
      Sheet{cells, strs, out}
    case False{} T.Str{}:
      cell.text(cells, out, S.text(x, [], strs))
    case False{} T.Num{}:
      Sheet{cells, strs, ascii(Num.show(x), out)}
    case False{} _:
      Sheet{cells, strs, ascii(Int.show(x), out)}

def cell.at(+dtype: T.Dtype, strs: S.Strs, out: List<&2, U32>, r: Array<U32> & U32) -> Sheet:
  (cells, +x) = r
  cell(T.Dtype.is_missing(dtype, x), dtype, x, cells, strs, out)

# the fields of a row from the last to the first; i is one past the cell to write and `end` the byte that closes it
def row(rev: List<&2, T.Dtype>, +i: U32, end: U32, s: Sheet) -> Sheet:
  match rev s:
    case Nil{} s:
      s
    case Con{dtype, t} Sheet{cells, strs, out}:
      +j = (i - 1 : U32)
      row(t, j, 44, cell.at(dtype, strs, end <> out, Array.get(U32, cells, j)))

# n rows, the last one ending just before cell i
def rows(n: Nat, +rev: List<&2, T.Dtype>, +cols: U32, +i: U32, s: Sheet) -> Sheet:
  match n:
    case 0n:
      s
    case 1n+p:
      rows(p, rev, cols, (i - cols : U32), row(rev, i, 10, s))

# ---- from columns to rows ----

type Woven is Type:
  Woven{cells: Array<U32>, cols: List<&1, T.Col>, rev: List<&2, T.Dtype>}

# n cells of a column, from row k, to every `width`-th cell from i
def weave.col(n: Nat, +i: U32, +width: U32, +k: U32, to: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  match n r:
    case 0n Tuple{from, _}:
      (from, to)
    case 1n+p Tuple{from, x}:
      +j = U32.inc(k)
      weave.col(p, (i + width : U32), width, j, Array.set(U32, to, i, x), Array.get(U32, from, j))

def weave.put(name: String, +dtype: T.Dtype, cols: List<&1, T.Col>, rev: List<&2, T.Dtype>,
  r: Array<U32> & Array<U32>) -> Woven:
  (from, to) = r
  Woven{to, T.Col{name, dtype, from} <> cols, dtype <> rev}

# rows k .. k + n - 1 of every column; the columns come back reversed, and so do their types
def weave(cs: List<&1, T.Col>, +c: U32, +width: U32, +k: U32, +n: U32, w: Woven) -> Woven:
  match cs w:
    case Nil{} w:
      w
    case Con{T.Col{name, dtype, cells}, t} Woven{to, cols, rev}:
      weave(t, U32.inc(c), width, k, n, weave.put(name, dtype, cols, rev,
        weave.col(U32.to_nat(n), c, width, k, to, Array.get(U32, cells, k))))

# ---- the whole file, a piece at a time ----

# rows row .. count - 1 are still to write, `most` at a time
type Writer is Type:
  Writer{cols: List<&1, T.Col>, strs: S.Strs, width: U32, row: U32, count: U32, most: U32}

type Piece is Type:
  Piece{bytes: List<&2, U32>, writer: Writer}

# the names, and the columns back, last first
type Named is Type:
  Named{cols: List<&1, T.Col>, names: List<&2, String>, width: U32}

def named(cs: List<&1, T.Col>, n: Named) -> Named:
  match cs n:
    case Nil{} n:
      n
    case Con{T.Col{+name, dtype, cells}, t} Named{cols, names, width}:
      named(t, Named{T.Col{name, dtype, cells} <> cols, name <> names, U32.inc(width)})

# a piece has up to 4096 rows and, unless the rows are wider than that, 2^22 cells
def piece_rows(+width: U32) -> U32:
  U32.max(1, U32.min(4096, U32.div(4194304, U32.max(width, 1))))

def open.named(rows: U32, strs: S.Strs, n: Named) -> Piece:
  match n:
    case Named{cols, names, +width}:
      Piece{header(List.reverse(&2, String, names)),
        Writer{List.reverse(&1, T.Col, cols), strs, width, 0, rows, piece_rows(width)}}

# the header line
def open(t: T.Table) -> Piece:
  match t:
    case T.Table{rows, cols, strs}:
      open.named(rows, strs, named(cols, Named{[], [], 0}))

def next.sheet(cols: List<&1, T.Col>, width: U32, row: U32, count: U32, most: U32, s: Sheet) -> Piece:
  match s:
    case Sheet{cells, strs, out}:
      Piece{out, Writer{cols, strs, width, row, count, most}}

def next.woven(+n: U32, strs: S.Strs, +width: U32, row: U32, count: U32, most: U32, w: Woven) -> Piece:
  match w:
    case Woven{cells, cols, rev}:
      next.sheet(List.reverse(&1, T.Col, cols), width, (row + n : U32), count, most,
        rows(U32.to_nat(n), rev, width, (n * width : U32), Sheet{cells, strs, []}))

def next.take(+n: U32, w: Writer) -> Piece:
  match w:
    case Writer{cols, strs, +width, +row, count, most}:
      next.woven(n, strs, width, row, count, most,
        weave(cols, 0, width, row, n, Woven{Array.new(U32, A.depth((n * width : U32)), 0), [], []}))

# the next rows
def next(w: Writer) -> Piece:
  match w:
    case Writer{cols, strs, width, +row, +count, +most}:
      next.take(U32.min(most, (count - row : U32)), Writer{cols, strs, width, row, count, most})

# the table, back
def close(w: Writer) -> T.Table:
  match w:
    case Writer{cols, strs, width, row, count, most}:
      T.Table{count, cols, strs}
