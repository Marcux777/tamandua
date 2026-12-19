# What a table looks like: a line for each column (docs/especificacao.md, S2). Pure.
import Base
import ./format.bend as F
import ./strs.bend as S
import ./table.bend as T
import ./utf8.bend as U

def pad(n: Nat, s: String) -> String:
  match n s:
    case 0n s:
      s
    case 1n+p SNil{}:
      SCon{Chr{32}, pad(p, "")}
    case 1n+p SCon{c, t}:
      SCon{c, pad(p, t)}

def widest(cs: List<&2, String>, w: Nat) -> Nat:
  match cs:
    case Nil{}:
      w
    case Con{n, t}:
      widest(t, Nat.max(w, String.length(n)))

def missing.count(n: Nat, +dtype: T.Dtype, +i: U32, +m: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  match n r:
    case 0n Tuple{cells, _}:
      (cells, m)
    case 1n+p Tuple{cells, +x}:
      +j = U32.inc(i)
      missing.count(p, dtype, j, (m + Bool.to_u32(T.Dtype.is_missing(dtype, x)) : U32), Array.get(U32, cells, j))

type View is Type:
  View{cells: Array<U32>, strs: S.Strs, text: String}

def view.clip(long: Bool, +s: String) -> String:
  match long:
    case True{}:
      String.take(s, 23n) ++ "…"
    case False{}:
      s

# a line end inside a text would break the line of the column
def flat.char(control: Bool, c: U32) -> Char:
  match control:
    case True{}:
      Chr{32}
    case False{}:
      Chr{c}

def flat(s: String) -> String:
  match s:
    case SNil{}:
      SNil{}
    case SCon{Chr{+c}, t}:
      SCon{flat.char(U32.is_lt(c, 32), c), flat(t)}

def view.text(+s: String) -> String:
  view.clip(Nat.is_gt(String.length(s), 24n), flat(s))

def view.str(cells: Array<U32>, r: S.Strs & List<&2, U32>) -> View:
  (strs, bs) = r
  View{cells, strs, "\"" ++ view.text(U.Dec.text(U.decode(bs))) ++ "\""}

def view.cell(missing: Bool, dtype: T.Dtype, +x: U32, cells: Array<U32>, strs: S.Strs) -> View:
  match missing dtype:
    case True{} _:
      View{cells, strs, "null"}
    case False{} T.Str{}:
      view.str(cells, S.text(x, [], strs))
    case False{} T.Num{}:
      View{cells, strs, F.Num.show(x)}
    case False{} _:
      View{cells, strs, F.Int.show(x)}

def view.at(+dtype: T.Dtype, strs: S.Strs, r: Array<U32> & U32) -> View:
  (cells, +x) = r
  view.cell(T.Dtype.is_missing(dtype, x), dtype, x, cells, strs)

def view.join(after: String, v: View) -> View:
  match v:
    case View{cells, strs, text}:
      View{cells, strs, "  " ++ text ++ after}

# the first n values
def view.values(n: Nat, +dtype: T.Dtype, v: View) -> View:
  match n v:
    case 0n v:
      v
    case 1n+p View{cells, strs, after}:
      +q = p
      view.values(q, dtype, view.join(after, view.at(dtype, strs, Array.get(U32, cells, U32.from_nat(q)))))

# the columns done so far, last first, and the lines of text, last first
type Page is Type:
  Page{cols: List<&1, T.Col>, strs: S.Strs, lines: List<&2, String>}

def page.put(+name: String, +dtype: T.Dtype, +w: Nat, +m: U32, cols: List<&1, T.Col>, lines: List<&2, String>,
  v: View) -> Page:
  match v:
    case View{cells, strs, text}:
      Page{T.Col{name, dtype, cells} <> cols, strs,
        (pad(w, flat(name)) ++ "  " ++ T.Dtype.show(dtype) ++ "  " ++ U32.show(m) ++ " missing " ++ text) <> lines}

def page.col(name: String, +dtype: T.Dtype, +w: Nat, +shown: Nat, cols: List<&1, T.Col>, strs: S.Strs,
  lines: List<&2, String>, r: Array<U32> & U32) -> Page:
  (cells, +m) = r
  page.put(name, dtype, w, m, cols, lines, view.values(shown, dtype, View{cells, strs, ""}))

def page(cs: List<&1, T.Col>, +rows: U32, +w: Nat, +shown: Nat, g: Page) -> Page:
  match cs g:
    case Nil{} g:
      g
    case Con{T.Col{name, +dtype, cells}, t} Page{cols, strs, lines}:
      page(t, rows, w, shown, page.col(name, dtype, w, shown, cols, strs, lines,
        missing.count(U32.to_nat(rows), dtype, 0, 0, Array.get(U32, cells, 0))))

def show.end(+rows: U32, +count: U32, g: Page) -> T.Table & String:
  match g:
    case Page{cols, strs, lines}:
      (T.Table{rows, List.reverse(&1, T.Col, cols), strs},
        String.join((U32.show(rows) ++ " rows, " ++ U32.show(count) ++ " columns") <> List.reverse(&2, String, lines),
          "\n"))

type Named is Type:
  Named{cols: List<&1, T.Col>, names: List<&2, String>, count: U32}

def list_names(cs: List<&1, T.Col>, k: Named) -> Named:
  match cs k:
    case Nil{} k:
      k
    case Con{T.Col{+name, dtype, cells}, t} Named{cols, names, count}:
      list_names(t, Named{T.Col{name, dtype, cells} <> cols, name <> names, U32.inc(count)})

def show.named(+rows: U32, strs: S.Strs, k: Named) -> T.Table & String:
  match k:
    case Named{cols, names, +count}:
      show.end(rows, count, page(List.reverse(&1, T.Col, cols), rows, widest(names, 0n),
        Nat.min(U32.to_nat(rows), 5n), Page{[], strs, []}))

def show(t: T.Table) -> T.Table & String:
  match t:
    case T.Table{rows, cols, strs}:
      show.named(rows, strs, list_names(cols, Named{[], [], 0}))
