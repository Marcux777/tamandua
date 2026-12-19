# A value written by the caller: read as a field of a CSV would be (docs/especificacao.md, V1 and V2). Pure.
import Base
import ./arr.bend as A
import ./field.bend as F
import ./num.bend as N
import ./strs.bend as S
import ./table.bend as T
import ./utf8.bend as U

# the cell is the integer, or the bits of the F32 for Num and for a Big integer that does not fit in Int
type Value is Data:
  Missing{}
  Int{cell: U32}
  Num{cell: U32}
  Big{cell: U32}
  Str{}

def of.field(f: F.Field) -> Value:
  match f:
    case F.Field{_, 0, _}:
      Missing{}
    case F.Field{_, 1, acc}:
      Int{F.Acc.int_cell(acc)}
    case F.Field{_, 2, acc}:
      Num{F.Acc.num_cell(acc)}
    case F.Field{_, 8, acc}:
      Big{F.Acc.num_cell(acc)}
    case F.Field{_, _, _}:
      Str{}

# the bytes of a text, in an array
type Bytes is Type:
  Bytes{cells: Array<U32>, len: U32}

# encoded twice, to count and to keep: a List<&2, U32> is never used twice (utf8.bend)
def bytes(+s: String) -> Bytes:
  +len = U32.from_nat(List.length(&2, U32, U.encode(s)))
  Bytes{A.fill(U.encode(s), 0, Array.new(U32, A.depth(len), 0)), len}

def of.bytes(b: Bytes) -> Value:
  match b:
    case Bytes{cells, len}:
      of.field(F.read(False{}, 46, cells, 0, len))

def of(s: String) -> Value:
  of.bytes(bytes(s))

# ---- in the dictionary ----

def id.end(r: S.Interned) -> S.Strs & U32:
  match r:
    case S.Interned{_, strs, id}:
      (strs, id)

def id.bytes(strs: S.Strs, b: Bytes) -> S.Strs & U32:
  match b:
    case Bytes{cells, +len}:
      id.end(S.intern(cells, 0, len, S.reserve(1, len, strs)))

# the number of a text, a new one if the table does not have it
def id(s: String, strs: S.Strs) -> S.Strs & U32:
  id.bytes(strs, bytes(s))

# ---- as a cell of a column ----

type Cell is Type:
  Cell{strs: S.Strs, cell: U32}
  Misfit{why: String}

def no_value(written: String) -> String:
  T.quoted(written) ++ " stands for a missing value, not for a value"

def no_number(written: String) -> String:
  T.quoted(written) ++ " is not a number, as the column is"

def no_int(written: String) -> String:
  T.quoted(written) ++ " does not fit in a column of type Int"

def cell.id(r: S.Strs & U32) -> Cell:
  (strs, id) = r
  Cell{strs, id}

# the value in the type of a column, or why it has no place there
def cell.of(v: Value, dtype: T.Dtype, written: String, strs: S.Strs) -> Cell:
  match v dtype:
    case Missing{} _:
      Misfit{no_value(written)}
    case _ T.Str{}:
      cell.id(id(written, strs))
    case Int{x} T.Int{}:
      Cell{strs, x}
    case Int{x} _:
      Cell{strs, N.to_bits(N.of_int(x))}
    case Num{x} T.Num{}:
      Cell{strs, x}
    case Big{x} T.Num{}:
      Cell{strs, x}
    case Str{} _:
      Misfit{no_number(written)}
    case _ _:
      Misfit{no_int(written)}

def cell(dtype: T.Dtype, +written: String, strs: S.Strs) -> Cell:
  cell.of(of(written), dtype, written, strs)
