# Columns as arrays for a model, and arrays back as columns (docs/especificacao.md, A1 to A4). Pure.
import Base
import ./arr.bend as A
import ./num.bend as N
import ./strs.bend as S
import ./table.bend as T

# ---- columns out ----

def f32.of(missing: Bool, dtype: T.Dtype, x: U32) -> F32:
  match missing dtype:
    case True{} _:
      N.of_bits(T.Dtype.missing(T.Num{}))
    case False{} T.Num{}:
      N.of_bits(x)
    case False{} _:
      N.of_int(x)

# n cells go to places at, at + width, ...
def lay(n: Nat, +i: U32, +at: U32, +width: U32, +dtype: T.Dtype, to: Array<F32>, r: Array<U32> & U32)
  -> Array<U32> & Array<F32>:
  match n r:
    case 0n Tuple{cells, _}:
      (cells, to)
    case 1n+p Tuple{cells, +x}:
      +j = U32.inc(i)
      lay(p, j, (at + width : U32), width, dtype,
        Array.set(F32, to, at, f32.of(T.Dtype.is_missing(dtype, x), dtype, x)), Array.get(U32, cells, j))

type Laid is Type:
  Laid{cols: List<&1, T.Col>, to: Array<F32>}
  Stuck{why: String}

def lay.put(before: List<&1, T.Col>, name: String, dtype: T.Dtype, after: List<&1, T.Col>,
  r: Array<U32> & Array<F32>) -> Laid:
  (cells, to) = r
  Laid{T.unfocus(before, [T.Col{name, dtype, cells}], after), to}

def lay.col(name: String, +rows: U32, +at: U32, +width: U32, to: Array<F32>, f: T.Around) -> Laid:
  match f:
    case T.Around{_, Some{T.Col{found, T.Str{}, _}}, _}:
      Stuck{"column " ++ T.quoted(found) ++ " is text; encode or one_hot makes it a number"}
    case T.Around{before, Some{T.Col{found, +dtype, cells}}, after}:
      lay.put(before, found, dtype, after,
        lay(U32.to_nat(rows), 0, at, width, dtype, to, Array.get(U32, cells, 0)))
    case T.Around{_, None{}, _}:
      Stuck{T.absent(name)}

def lay.cols(names: List<&2, String>, +at: U32, +rows: U32, +width: U32, l: Laid) -> Laid:
  match names l:
    case Con{+name, t} Laid{cols, to}:
      lay.cols(t, U32.inc(at), rows, width, lay.col(name, rows, at, width, to, T.focus(name, cols)))
    case _ l:
      l

def Out() -> Type:
  T.Table & Array<F32>

def matrix.end(op: String, rows: U32, strs: S.Strs, l: Laid) -> T.Res(Out()):
  match l:
    case Laid{cols, to}:
      Done{(T.Table{rows, cols, strs}, to)}
    case Stuck{why}:
      T.refuse(Out(), op ++ ": " ++ why)

# Check before multiplying. An exact power of two needs no spare level (A2).
def fits(rows: U32, +width: U32) -> Bool:
  Bool.and(U32.is_ne(width, 0), U32.is_le(rows, U32.div(2147483648, U32.max(width, 1))))

def depth(n: U32) -> Nat:
  match n:
    case 0:
      0n
    case 1:
      0n
    case n:
      A.depth((n - 1 : U32))

def matrix.fits(fits: Bool, op: String, names: List<&2, String>, +rows: U32, +width: U32, cols: List<&1, T.Col>,
  strs: S.Strs) -> T.Res(Out()):
  match fits:
    case True{}:
      matrix.end(op, rows, strs, lay.cols(names, 0, rows, width,
        Laid{cols, Array.new(F32, depth((rows * width : U32)), 0.0)}))
    case False{}:
      T.refuse(Out(), op ++ ": too many numbers for one array, which holds up to 2^31")

def out(op: String, names: List<&2, String>, +width: U32, t: T.Table) -> T.Res(Out()):
  match t:
    case T.Table{+rows, cols, strs}:
      matrix.fits(fits(rows, width), op, names, rows, width, cols, strs)

# the named columns, row after row
def matrix.if(none: Bool, names: List<&2, String>, width: U32, t: T.Table) -> T.Res(Out()):
  match none:
    case True{}:
      T.refuse(Out(), "matrix: no columns asked")
    case False{}:
      out("matrix", names, width, t)

def matrix(+names: List<&2, String>, t: T.Table) -> T.Res(Out()):
  +width = U32.from_nat(List.length(&2, String, names))
  matrix.if(U32.is_eq(width, 0), names, width, t)

def floats(name: String, t: T.Table) -> T.Res(Out()):
  out("floats", [name], 1, t)

def Ints() -> Type:
  T.Table & Array<U32>

def same(n: Nat, +i: U32, to: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  match n r:
    case 0n Tuple{cells, _}:
      (cells, to)
    case 1n+p Tuple{cells, x}:
      +j = U32.inc(i)
      same(p, j, Array.set(U32, to, i, x), Array.get(U32, cells, j))

def ints.end(rows: U32, before: List<&1, T.Col>, name: String, after: List<&1, T.Col>, strs: S.Strs,
  r: Array<U32> & Array<U32>) -> T.Res(Ints()):
  (cells, to) = r
  Done{(T.Table{rows, T.unfocus(before, [T.Col{name, T.Int{}, cells}], after), strs}, to)}

def ints.in(name: String, +rows: U32, strs: S.Strs, f: T.Around) -> T.Res(Ints()):
  match f:
    case T.Around{before, Some{T.Col{found, T.Int{}, cells}}, after}:
      ints.end(rows, before, found, after, strs,
        same(U32.to_nat(rows), 0, Array.new(U32, depth(rows), 0), Array.get(U32, cells, 0)))
    case T.Around{_, Some{T.Col{found, dtype, _}}, _}:
      T.refuse(Ints(), "ints: column " ++ T.quoted(found) ++ " is " ++ T.Dtype.show(dtype) ++ ", not Int")
    case T.Around{_, None{}, _}:
      T.refuse(Ints(), "ints: " ++ T.absent(name))

def ints(+name: String, t: T.Table) -> T.Res(Ints()):
  match t:
    case T.Table{rows, cols, strs}:
      ints.in(name, rows, strs, T.focus(name, cols))

# ---- arrays in ----

def bits(x: F32) -> U32:
  N.to_bits(x)

# Array.size requires a regular Bend array (A4). The native runtime itself rejects malformed trees.
# a column owns an array with room for its rows: one that came with less is not what the caller says it is
def put.cells(same: Bool, fits: Bool, op: String, name: String, dtype: T.Dtype, cells: Array<U32>, t: T.Table) -> T.Res(T.Table):
  match same fits:
    case True{} True{}:
      Done{T.put(name, dtype, cells, t)}
    case True{} False{}:
      T.refuse(T.Table, op ++ ": column " ++ T.quoted(name) ++ ": the array has too few cells")
    case False{} _:
      T.refuse(T.Table, op ++ ": column " ++ T.quoted(name) ++ ": the number of values is not the number of rows")

def put.sized(op: String, name: String, dtype: T.Dtype, +n: U32, t: T.Table, r: Array<U32> & U32) -> T.Res(T.Table):
  match t r:
    case T.Table{+rows, cols, strs} Tuple{cells, +room}:
      put.cells(U32.is_eq(n, rows), U32.is_ge(room, n), op, name, dtype, cells, T.Table{rows, cols, strs})

def put_ints(name: String, n: U32, xs: Array<U32>, t: T.Table) -> T.Res(T.Table):
  put.sized("put_ints", name, T.Int{}, n, t, Array.size(U32, xs))

def put_floats(name: String, n: U32, xs: Array<F32>, t: T.Table) -> T.Res(T.Table):
  put.sized("put_floats", name, T.Num{}, n, t, Array.size(U32, Array.map(~F32, ~U32, ~bits, xs)))
