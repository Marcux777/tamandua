# Texts as categories, and categories as numbers (docs/especificacao.md, K1 to K5). Pure.
#
# A column of text holds numbers of the dictionary, which the whole table shares. A list of categories gives each text
# a place that does not depend on the file, so the same list serves the training table and the test table.
import Base
import ./arr.bend as A
import ./format.bend as F
import ./strs.bend as S
import ./table.bend as T
import ./utf8.bend as U
import ./value.bend as V

# ---- a column of text, by name ----

# the column taken out of the table, or why not
type Open is Type:
  Opened{before: List<&1, T.Col>, name: String, dtype: T.Dtype, cells: Array<U32>, after: List<&1, T.Col>}
  Shut{why: String}

def not_text(op: String, name: String, dtype: T.Dtype) -> Open:
  match dtype:
    case T.Int{}:
      Shut{op ++ ": column " ++ T.quoted(name) ++ " is Int; as_text makes it text"}
    case _:
      Shut{op ++ ": column " ++ T.quoted(name) ++ " is Num, not text; as_text makes it text if it has no values"}

def open.in(op: String, name: String, f: T.Around) -> Open:
  match f:
    case T.Around{before, Some{T.Col{found, T.Str{}, cells}}, after}:
      Opened{before, found, T.Str{}, cells, after}
    case T.Around{_, Some{T.Col{found, dtype, _}}, _}:
      not_text(op, found, dtype)
    case T.Around{_, None{}, _}:
      Shut{op ++ ": " ++ T.absent(name)}

def open(op: String, +name: String, cols: List<&1, T.Col>) -> Open:
  open.in(op, name, T.focus(name, cols))

# ---- how often each text appears ----

type Tally is Type:
  Tally{cells: Array<U32>, times: Array<U32>}

def tally.add(id: U32, r: Array<U32> & U32) -> Array<U32>:
  (times, n) = r
  Array.set(U32, times, id, U32.inc(n))

def tally.cell(missing: Bool, +x: U32, times: Array<U32>) -> Array<U32>:
  match missing:
    case True{}:
      times
    case False{}:
      tally.add(x, Array.get(U32, times, x))

def tally(n: Nat, +i: U32, times: Array<U32>, r: Array<U32> & U32) -> Tally:
  match n r:
    case 0n Tuple{cells, _}:
      Tally{cells, times}
    case 1n+p Tuple{cells, +x}:
      +j = U32.inc(i)
      tally(p, j, tally.cell(T.Dtype.is_missing(T.Str{}, x), x, times), Array.get(U32, cells, j))

# the texts that appear, with their times
type Found is Data:
  Seen{text: String, times: U32}

type Walk is Type:
  Walk{strs: S.Strs, found: List<&2, Found>, good: Bool}

def walk.text(times: U32, found: List<&2, Found>, strs: S.Strs, d: U.Dec) -> Walk:
  match d:
    case U.Dec{text, _, _, good}:
      Walk{strs, Seen{text, times} <> found, good}

def walk.take(times: U32, found: List<&2, Found>, r: S.Strs & List<&2, U32>) -> Walk:
  (strs, bs) = r
  walk.text(times, found, strs, U.decode(bs))

type Step is Type:
  Step{times: Array<U32>, walk: Walk}

def walk.id(+id: U32, w: Walk, r: Array<U32> & U32) -> Step:
  match w r:
    case w Tuple{times, 0}:
      Step{times, w}
    case Walk{strs, found, _} Tuple{times, n}:
      Step{times, walk.take(n, found, S.text(id, [], strs))}

# every text of the dictionary that appears in the column; stops at one that is not UTF-8
def walk(n: Nat, +id: U32, s: Step) -> Walk:
  match n s:
    case 1n+p Step{times, Walk{strs, found, True{}}}:
      walk(p, U32.inc(id), walk.id(id, Walk{strs, found, True{}}, Array.get(U32, times, id)))
    case _ Step{_, w}:
      w

# the column back in its table, and what was found in it
type Survey is Type:
  Survey{table: T.Table, found: List<&2, Found>, good: Bool}

def survey.walked(rows: U32, before: List<&1, T.Col>, c: T.Col, after: List<&1, T.Col>, w: Walk) -> Survey:
  match w:
    case Walk{strs, found, good}:
      Survey{T.Table{rows, T.unfocus(before, [c], after), strs}, found, good}

def survey.tallied(rows: U32, +count: U32, strs: S.Strs, before: List<&1, T.Col>, name: String, dtype: T.Dtype,
  after: List<&1, T.Col>, t: Tally) -> Survey:
  match t:
    case Tally{cells, times}:
      survey.walked(rows, before, T.Col{name, dtype, cells}, after,
        walk(U32.to_nat(count), 0, Step{times, Walk{strs, [], True{}}}))

def survey(+rows: U32, strs: S.Strs, before: List<&1, T.Col>, name: String, dtype: T.Dtype, cells: Array<U32>,
  after: List<&1, T.Col>) -> Survey:
  match strs:
    case S.Strs{bytes, meta, table, +count, top, room, mask}:
      survey.tallied(rows, count, S.Strs{bytes, meta, table, count, top, room, mask}, before, name, dtype, after,
        tally(U32.to_nat(rows), 0, Array.new(U32, A.depth(count), 0), Array.get(U32, cells, 0)))

def bad_utf8(op: String, name: String) -> String:
  op ++ ": a text of column " ++ T.quoted(name) ++ " is not UTF-8"

# ---- the distinct texts ----

def texts(fs: List<&2, Found>) -> List<&2, String>:
  match fs:
    case Nil{}:
      []
    case Con{Seen{text, _}, t}:
      text <> texts(t)

def at_most(a: String, b: String) -> Bool:
  String.is_le(a, b)

def categories.end(name: String, s: Survey) -> T.Res(T.Table & List<&2, String>):
  match s:
    case Survey{table, found, True{}}:
      Done{(table, List.sort(~String, ~at_most, texts(found)))}
    case Survey{_, _, False{}}:
      T.refuse(T.Table & List<&2, String>, bad_utf8("categories", name))

def categories.in(rows: U32, strs: S.Strs, o: Open) -> T.Res(T.Table & List<&2, String>):
  match o:
    case Opened{before, +name, dtype, cells, after}:
      categories.end(name, survey(rows, strs, before, name, dtype, cells, after))
    case Shut{why}:
      T.refuse(T.Table & List<&2, String>, why)

# the distinct texts of a column, in order
def categories(name: String, t: T.Table) -> T.Res(T.Table & List<&2, String>):
  match t:
    case T.Table{rows, cols, strs}:
      categories.in(rows, strs, open("categories", name, cols))

# ---- the most frequent text ----

# more times, or the same and a smaller text
def better.tie(c: Cmp, less: Bool) -> Bool:
  match c less:
    case GT{} _:
      True{}
    case EQ{} True{}:
      True{}
    case _ _:
      False{}

def better.pick(a: Bool, f: Found, g: Found) -> Found:
  match a:
    case True{}:
      f
    case False{}:
      g

def better(f: Found, g: Found) -> Found:
  match f g:
    case Seen{+a, +n} Seen{+b, +m}:
      better.pick(better.tie(U32.cmp(n, m), String.is_lt(a, b)), Seen{a, n}, Seen{b, m})

def best(fs: List<&2, Found>, b: Found) -> Found:
  match fs:
    case Nil{}:
      b
    case Con{f, t}:
      best(t, better(f, b))

def Found.text(f: Found) -> String:
  match f:
    case Seen{text, _}:
      text

def most.end(name: String, s: Survey) -> T.Res(T.Table & String):
  match s:
    case Survey{_, _, False{}}:
      T.refuse(T.Table & String, bad_utf8("most", name))
    case Survey{_, Nil{}, True{}}:
      T.refuse(T.Table & String, "most: column " ++ T.quoted(name) ++ " has no values")
    case Survey{table, Con{f, t}, True{}}:
      Done{(table, Found.text(best(t, f)))}

def most.in(rows: U32, strs: S.Strs, o: Open) -> T.Res(T.Table & String):
  match o:
    case Opened{before, +name, dtype, cells, after}:
      most.end(name, survey(rows, strs, before, name, dtype, cells, after))
    case Shut{why}:
      T.refuse(T.Table & String, why)

def most(name: String, t: T.Table) -> T.Res(T.Table & String):
  match t:
    case T.Table{rows, cols, strs}:
      most.in(rows, strs, open("most", name, cols))

# ---- a list of categories in the dictionary ----

# `codes` gives the place in the list of each text of the dictionary, 2^31 for the others: the missing Int. `past` is the
# list so far, backwards, for who needs it again.
type Codes is Type:
  Codes{strs: S.Strs, codes: Array<U32>, room: U32, next: U32, past: List<&2, String>}
  Reject{why: String}

def codes.set(+text: String, +next: U32, past: List<&2, String>, strs: S.Strs, room: U32, +id: U32,
  r: Array<U32> & U32) -> Codes:
  match r:
    case Tuple{codes, 2147483648}:
      Codes{strs, Array.set(U32, codes, id, next), room, U32.inc(next), text <> past}
    case Tuple{_, _}:
      Reject{"category " ++ T.quoted(text) ++ " given twice"}

def spread(full: Bool, +d: Nat, +used: U32, codes: Array<U32>, room: U32) -> A.Grown:
  match full:
    case False{}:
      A.Grown{codes, room}
    case True{}:
      A.Grown{A.copy(U32.to_nat(used), 0, Array.new(U32, d, 2147483648), Array.get(U32, codes, 0)), U32.shln(1, d)}

def codes.grown(text: String, next: U32, past: List<&2, String>, strs: S.Strs, +id: U32, g: A.Grown) -> Codes:
  match g:
    case A.Grown{codes, room}:
      codes.set(text, next, past, strs, room, id, Array.get(U32, codes, id))

def codes.add(text: String, next: U32, past: List<&2, String>, codes: Array<U32>, +room: U32, r: S.Strs & U32) -> Codes:
  (strs, +id) = r
  codes.grown(text, next, past, strs, id, spread(U32.is_ge(id, room), A.depth(id), room, codes, room))

# a marker of a missing value is never in a column, so it is no category
def codes.step(v: V.Value, +text: String, strs: S.Strs, codes: Array<U32>, room: U32, next: U32,
  past: List<&2, String>) -> Codes:
  match v:
    case V.Missing{}:
      Reject{"category " ++ V.no_value(text)}
    case _:
      codes.add(text, next, past, codes, room, V.id(text, strs))

def codes(cats: List<&2, String>, c: Codes) -> Codes:
  match cats c:
    case Con{+text, t} Codes{strs, codes_, room, next, past}:
      codes(t, codes.step(V.of(text), text, strs, codes_, room, next, past))
    case _ c:
      c

def codes.of(cats: List<&2, String>, strs: S.Strs) -> Codes:
  codes(cats, Codes{strs, Array.new(U32, 4n, 2147483648), 16, 0, []})

# ---- the place in the list ----

# a text of the column that the array does not reach was never in the list
def encode.put(+i: U32, cells: Array<U32>, r: Array<U32> & U32) -> Tally:
  (codes, x) = r
  Tally{Array.set(U32, cells, i, x), codes}

def encode.cell(known: Bool, +i: U32, +x: U32, cells: Array<U32>, codes: Array<U32>) -> Tally:
  match known:
    case True{}:
      encode.put(i, cells, Array.get(U32, codes, x))
    case False{}:
      Tally{Array.set(U32, cells, i, 2147483648), codes}

def encode.at(+i: U32, +room: U32, codes: Array<U32>, r: Array<U32> & U32) -> Tally:
  (cells, +x) = r
  encode.cell(U32.is_lt(x, room), i, x, cells, codes)

# a missing text is past every room
def encode.cells(n: Nat, +i: U32, +room: U32, t: Tally) -> Array<U32>:
  match n t:
    case 0n Tally{cells, _}:
      cells
    case 1n+p Tally{cells, codes}:
      encode.cells(p, U32.inc(i), room, encode.at(i, room, codes, Array.get(U32, cells, i)))

def encode.end(+rows: U32, before: List<&1, T.Col>, name: String, cells: Array<U32>, after: List<&1, T.Col>, c: Codes)
  -> T.Res(T.Table):
  match c:
    case Codes{_, _, _, 0, _}:
      T.refuse(T.Table, "encode: no categories given")
    case Codes{strs, codes, room, _, _}:
      Done{T.Table{rows, T.unfocus(before, [T.Col{name, T.Int{},
        encode.cells(U32.to_nat(rows), 0, room, Tally{cells, codes})}], after), strs}}
    case Reject{why}:
      T.refuse(T.Table, "encode: " ++ why)

def encode.in(cats: List<&2, String>, rows: U32, strs: S.Strs, o: Open) -> T.Res(T.Table):
  match o:
    case Opened{before, name, _, cells, after}:
      encode.end(rows, before, name, cells, after, codes.of(cats, strs))
    case Shut{why}:
      T.refuse(T.Table, why)

# each text becomes its place in the list
def encode(name: String, cats: List<&2, String>, t: T.Table) -> T.Res(T.Table):
  match t:
    case T.Table{rows, cols, strs}:
      encode.in(cats, rows, strs, open("encode", name, cols))

# ---- a column of 0 and 1 for each category ----

def hot(n: Nat, +i: U32, +place: U32, to: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  match n r:
    case 0n Tuple{cells, _}:
      (cells, to)
    case 1n+p Tuple{cells, x}:
      +j = U32.inc(i)
      hot(p, j, place, Array.set(U32, to, i, Bool.to_u32(U32.is_eq(x, place))), Array.get(U32, cells, j))

type Hots is Type:
  Hots{cells: Array<U32>, done: List<&1, T.Col>}

def hots.put(name: String, done: List<&1, T.Col>, r: Array<U32> & Array<U32>) -> Hots:
  (cells, col) = r
  Hots{cells, T.Col{name, T.Int{}, col} <> done}

# `cells` has the places of the categories in the list, which comes backwards and ends before `place`
def hots(past: List<&2, String>, +place: U32, +rows: U32, +name: String, h: Hots) -> List<&1, T.Col>:
  match past h:
    case Nil{} Hots{_, done}:
      done
    case Con{text, t} Hots{cells, done}:
      +at = (place - 1 : U32)
      hots(t, at, rows, name, hots.put(name ++ "=" ++ text, done,
        hot(U32.to_nat(rows), 0, at, Array.new(U32, A.depth(rows), 0), Array.get(U32, cells, 0))))

def one_hot.end(+rows: U32, before: List<&1, T.Col>, name: String, cells: Array<U32>, after: List<&1, T.Col>,
  c: Codes) -> T.Res(T.Table):
  match c:
    case Codes{_, _, _, 0, _}:
      T.refuse(T.Table, "one_hot: no categories given")
    case Codes{strs, codes, room, next, past}:
      T.checked("one_hot", T.Table{rows, T.unfocus(before, hots(past, next, rows, name,
        Hots{encode.cells(U32.to_nat(rows), 0, room, Tally{cells, codes}), []}), after), strs})
    case Reject{why}:
      T.refuse(T.Table, "one_hot: " ++ why)

def one_hot.in(cats: List<&2, String>, rows: U32, strs: S.Strs, o: Open) -> T.Res(T.Table):
  match o:
    case Opened{before, name, _, cells, after}:
      one_hot.end(rows, before, name, cells, after, codes.of(cats, strs))
    case Shut{why}:
      T.refuse(T.Table, why)

# the column gives way to one of 0 and 1 for each category
def one_hot(name: String, cats: List<&2, String>, t: T.Table) -> T.Res(T.Table):
  match t:
    case T.Table{rows, cols, strs}:
      one_hot.in(cats, rows, strs, open("one_hot", name, cols))

# ---- Int as text ----

type Wordy is Type:
  Wordy{cells: Array<U32>, strs: S.Strs}

def word.put(+i: U32, cells: Array<U32>, r: S.Strs & U32) -> Wordy:
  (strs, id) = r
  Wordy{Array.set(U32, cells, i, id), strs}

def word.cell(missing: Bool, +i: U32, +x: U32, cells: Array<U32>, strs: S.Strs) -> Wordy:
  match missing:
    case True{}:
      Wordy{Array.set(U32, cells, i, 4294967295), strs}
    case False{}:
      word.put(i, cells, V.id(F.Int.show(x), strs))

def word.at(+i: U32, strs: S.Strs, r: Array<U32> & U32) -> Wordy:
  (cells, +x) = r
  word.cell(T.Dtype.is_missing(T.Int{}, x), i, x, cells, strs)

def words(n: Nat, +i: U32, w: Wordy) -> Wordy:
  match n w:
    case 0n w:
      w
    case 1n+p Wordy{cells, strs}:
      words(p, U32.inc(i), word.at(i, strs, Array.get(U32, cells, i)))

def as_text.end(rows: U32, before: List<&1, T.Col>, name: String, after: List<&1, T.Col>, w: Wordy) -> T.Res(T.Table):
  match w:
    case Wordy{cells, strs}:
      Done{T.Table{rows, T.unfocus(before, [T.Col{name, T.Str{}, cells}], after), strs}}

def empty.if(gone: Bool, rest: Unit -> Bool) -> Bool:
  match gone:
    case True{}:
      rest(Unit{})
    case False{}:
      False{}

# is there no value from cell i on?
def empty(n: Nat, +i: U32, +dtype: T.Dtype, r: Array<U32> & U32) -> Bool:
  match n r:
    case 0n _:
      True{}
    case 1n+p Tuple{cells, x}:
      +j = U32.inc(i)
      empty.if(T.Dtype.is_missing(dtype, x), u => empty(p, j, dtype, Array.get(U32, cells, j)))

# a column with no value at all is Num for want of evidence (T2), and may as well be text
def as_text.empty(yes: Bool, name: String, +rows: U32, strs: S.Strs, before: List<&1, T.Col>,
  after: List<&1, T.Col>) -> T.Res(T.Table):
  match yes:
    case True{}:
      Done{T.Table{rows, T.unfocus(before, [T.Col{name, T.Str{}, Array.new(U32, A.depth(rows), 4294967295)}], after),
        strs}}
    case False{}:
      T.refuse(T.Table, "as_text: column " ++ T.quoted(name) ++ " is Num; only Int has one way to be written")

def as_text.in(name: String, +rows: U32, strs: S.Strs, f: T.Around) -> T.Res(T.Table):
  match f:
    case T.Around{before, Some{T.Col{found, T.Int{}, cells}}, after}:
      as_text.end(rows, before, found, after, words(U32.to_nat(rows), 0, Wordy{cells, strs}))
    case T.Around{before, Some{T.Col{found, T.Str{}, cells}}, after}:
      Done{T.Table{rows, T.unfocus(before, [T.Col{found, T.Str{}, cells}], after), strs}}
    case T.Around{before, Some{T.Col{found, +dtype, cells}}, after}:
      as_text.empty(empty(U32.to_nat(rows), 0, dtype, Array.get(U32, cells, 0)), found, rows, strs, before, after)
    case T.Around{_, None{}, _}:
      T.refuse(T.Table, "as_text: " ++ T.absent(name))

# an Int column as the texts of its numbers; a column of text stays as it is
def as_text(+name: String, t: T.Table) -> T.Res(T.Table):
  match t:
    case T.Table{rows, cols, strs}:
      as_text.in(name, rows, strs, T.focus(name, cols))
