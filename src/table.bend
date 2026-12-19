# The table: named, typed columns of the same length and one dictionary for all their texts. Pure.
#
# A column keeps its cells in one flat array of U32, whatever its type: the integer, the bits of the F32, or the number
# of the text in the dictionary. A missing value is a cell too (docs/especificacao.md, Tipos de coluna).
import Base
import ./strs.bend as S

type Dtype is Data:
  Unset{}  # only missing values so far; a finished table has no such column
  Int{}
  Num{}
  Str{}

type Col is Type:
  Col{name: String, dtype: Dtype, cells: Array<U32>}

type Table is Type:
  Table{rows: U32, cols: List<&1, Col>, strs: S.Strs}

# ---- types ----

# the type that fits the evidence of a whole column: the bits of Acc.bits in lex.bend (T2, T3)
def Dtype.pick(text: Bool, dot: Bool, big: Bool, int: Bool) -> Dtype:
  match text dot big int:
    case True{} _ _ _:
      Str{}
    case False{} True{} _ _:
      Num{}
    case False{} False{} True{} _:
      Str{}
    case False{} False{} False{} True{}:
      Int{}
    case False{} False{} False{} False{}:
      Unset{}

def Dtype.of(+bits: U32) -> Dtype:
  Dtype.pick(U32.is_ne(U32.and(bits, 4), 0), U32.is_ne(U32.and(bits, 2), 0), U32.is_ne(U32.and(bits, 8), 0),
    U32.is_ne(U32.and(bits, 1), 0))

def Dtype.missing(k: Dtype) -> U32:
  match k:
    case Num{}:
      2143289344
    case Str{}:
      4294967295
    case _:
      2147483648

# any NaN is a missing Num, not only the one the reader writes
def Dtype.is_missing(k: Dtype, +x: U32) -> Bool:
  match k:
    case Num{}:
      U32.is_gt(U32.and(x, 2147483647), 2139095040)
    case k:
      U32.is_eq(x, Dtype.missing(k))

def Dtype.show(k: Dtype) -> String:
  match k:
    case Unset{}:
      "?"
    case Int{}:
      "Int"
    case Num{}:
      "Num"
    case Str{}:
      "Str"

# ---- columns by name ----

type Pulled is Type:
  Pulled{rest: List<&1, Col>, hit: Maybe<&1, Col>}

def pull.put(hit: Bool, c: Col, p: Pulled) -> Pulled:
  match hit p:
    case True{} Pulled{rest, _}:
      Pulled{rest, Some{c}}
    case False{} Pulled{rest, hit}:
      Pulled{c <> rest, hit}

# takes the column out, keeping the others in order
def pull(+name: String, cols: List<&1, Col>) -> Pulled:
  match cols:
    case Nil{}:
      Pulled{[], None{}}
    case Con{Col{+n, dtype, cells}, t}:
      pull.put(String.eq(n, name), Col{n, dtype, cells}, pull(name, t))

def select.why(+name: String, p: Pulled) -> String:
  match p:
    case Pulled{_, Some{_}}:
      "select: column \"" ++ name ++ "\" asked twice"
    case Pulled{_, None{}}:
      "select: no column \"" ++ name ++ "\""

type Picked is Type:
  Picked{rest: List<&1, Col>, taken: List<&1, Col>}
  Missed{why: String}

def select.step(+name: String, taken: List<&1, Col>, p: Pulled) -> Picked:
  match p:
    case Pulled{rest, Some{c}}:
      Picked{rest, c <> taken}
    case Pulled{rest, None{}}:
      Missed{select.why(name, pull(name, taken))}

def select.go(names: List<&2, String>, p: Picked) -> Picked:
  match names p:
    case _ Missed{why}:
      Missed{why}
    case Nil{} p:
      p
    case Con{+name, t} Picked{rest, taken}:
      select.go(t, select.step(name, taken, pull(name, rest)))

def select.end(rows: U32, strs: S.Strs, p: Picked) -> Result<&1, &1, U32 & String, Table>:
  match p:
    case Picked{_, Nil{}}:
      Fail{(22, "select: no columns asked")}
    case Picked{_, taken}:
      Done{Table{rows, List.reverse(&1, Col, taken), strs}}
    case Missed{why}:
      Fail{(22, why)}

# the named columns, in the order asked
def select(names: List<&2, String>, t: Table) -> Result<&1, &1, U32 & String, Table>:
  match t:
    case Table{rows, cols, strs}:
      select.end(rows, strs, select.go(names, Picked{cols, []}))
