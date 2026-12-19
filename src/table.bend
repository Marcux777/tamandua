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

# ---- what can go wrong ----

# Base's Result, which IO.try and IO.pass open; the code is EINVAL
def Res(-A: Type) -> Type:
  Result<&1, &1, U32 & String, A>

def refuse(-A: Type, why: String) -> Res(A):
  Fail{(22, why)}

def quoted(name: String) -> String:
  "\"" ++ name ++ "\""

def absent(name: String) -> String:
  "no column " ++ quoted(name)

# ---- one column by name ----

# The columns around the one looked for, so that it can change in its place; `before` is last first
type Around is Type:
  Around{before: List<&1, Col>, hit: Maybe<&1, Col>, after: List<&1, Col>}

def focus.put(hit: Bool, c: Col, f: Around) -> Around:
  match hit f:
    case True{} Around{before, _, after}:
      Around{before, Some{c}, after}
    case False{} Around{before, None{}, after}:
      Around{c <> before, None{}, after}
    case False{} Around{before, Some{h}, after}:
      Around{before, Some{h}, c <> after}

def focus.go(cols: List<&1, Col>, +name: String, f: Around) -> Around:
  match cols f:
    case Nil{} Around{before, hit, after}:
      Around{before, hit, List.reverse(&1, Col, after)}
    case Con{Col{+n, dtype, cells}, t} f:
      focus.go(t, name, focus.put(String.eq(n, name), Col{n, dtype, cells}, f))

def focus(name: String, cols: List<&1, Col>) -> Around:
  focus.go(cols, name, Around{[], None{}, []})

# the columns again, with `mid` in the place of the one found
def unfocus(before: List<&1, Col>, mid: List<&1, Col>, after: List<&1, Col>) -> List<&1, Col>:
  List.reverse.go(&1, Col, before, List.append(&1, Col, mid, after))

# ---- choosing columns ----

type Picked is Type:
  Picked{rest: List<&1, Col>, taken: List<&1, Col>}
  Missed{why: String}

def missed(op: String, name: String, taken: Around) -> Picked:
  match taken:
    case Around{_, Some{_}, _}:
      Missed{op ++ ": column " ++ quoted(name) ++ " asked twice"}
    case Around{_, None{}, _}:
      Missed{op ++ ": " ++ absent(name)}

def pick.step(op: String, +name: String, taken: List<&1, Col>, f: Around) -> Picked:
  match f:
    case Around{before, Some{c}, after}:
      Picked{unfocus(before, [], after), c <> taken}
    case Around{before, None{}, after}:
      missed(op, name, focus(name, taken))

# takes the named columns out, the last one first
def pick(+op: String, names: List<&2, String>, p: Picked) -> Picked:
  match names p:
    case _ Missed{why}:
      Missed{why}
    case Nil{} p:
      p
    case Con{+name, t} Picked{rest, taken}:
      pick(op, t, pick.step(op, name, taken, focus(name, rest)))

def select.end(rows: U32, strs: S.Strs, p: Picked) -> Res(Table):
  match p:
    case Picked{_, Nil{}}:
      refuse(Table, "select: no columns asked")
    case Picked{_, taken}:
      Done{Table{rows, List.reverse(&1, Col, taken), strs}}
    case Missed{why}:
      refuse(Table, why)

# the named columns, in the order asked
def select(names: List<&2, String>, t: Table) -> Res(Table):
  match t:
    case Table{rows, cols, strs}:
      select.end(rows, strs, pick("select", names, Picked{cols, []}))

def drop.end(rows: U32, strs: S.Strs, p: Picked) -> Res(Table):
  match p:
    case Picked{_, Nil{}}:
      refuse(Table, "drop: no columns asked")
    case Picked{Nil{}, _}:
      refuse(Table, "drop: no column would be left")
    case Picked{rest, _}:
      Done{Table{rows, rest, strs}}
    case Missed{why}:
      refuse(Table, why)

# all but the named columns
def drop(names: List<&2, String>, t: Table) -> Res(Table):
  match t:
    case Table{rows, cols, strs}:
      drop.end(rows, strs, pick("drop", names, Picked{cols, []}))

# ---- names ----

type Named is Type:
  Named{cols: List<&1, Col>, names: List<&2, String>}

def names.go(cs: List<&1, Col>, n: Named) -> Named:
  match cs n:
    case Nil{} Named{cols, names}:
      Named{List.reverse(&1, Col, cols), List.reverse(&2, String, names)}
    case Con{Col{+name, dtype, cells}, t} Named{cols, names}:
      names.go(t, Named{Col{name, dtype, cells} <> cols, name <> names})

def names.end(rows: U32, strs: S.Strs, n: Named) -> Table & List<&2, String>:
  match n:
    case Named{cols, names}:
      (Table{rows, cols, strs}, names)

def names(t: Table) -> Table & List<&2, String>:
  match t:
    case Table{rows, cols, strs}:
      names.end(rows, strs, names.go(cols, Named{[], []}))

# ---- a new column ----

# in the place of the one with the same name, or at the end (S4)
def put.at(c: Col, f: Around) -> List<&1, Col>:
  match f:
    case Around{before, _, after}:
      unfocus(before, [c], after)

def put(+name: String, dtype: Dtype, cells: Array<U32>, t: Table) -> Table:
  match t:
    case Table{rows, cols, strs}:
      Table{rows, put.at(Col{name, dtype, cells}, focus(name, cols)), strs}

# ---- names stay distinct (S4) ----

def name_le(a: String, b: String) -> Bool:
  String.is_le(a, b)

# in order, two equal names are side by side
def repeated(names: List<&2, String>, +last: String, found: Bool) -> Maybe<&2, String>:
  match names found:
    case _ True{}:
      Some{last}
    case Nil{} False{}:
      None{}
    case Con{+n, t} False{}:
      repeated(t, n, String.eq(n, last))

def repeated.first(names: List<&2, String>) -> Maybe<&2, String>:
  match names:
    case Nil{}:
      None{}
    case Con{n, t}:
      repeated(t, n, False{})

def checked.end(op: String, t: Table, twice: Maybe<&2, String>) -> Res(Table):
  match twice:
    case None{}:
      Done{t}
    case Some{name}:
      refuse(Table, op ++ ": two columns would be called " ++ quoted(name))

def checked.names(op: String, r: Table & List<&2, String>) -> Res(Table):
  (t, ns) = r
  checked.end(op, t, repeated.first(List.sort(~String, ~name_le, ns)))

# the table, if its names are distinct
def checked(op: String, t: Table) -> Res(Table):
  checked.names(op, names(t))
