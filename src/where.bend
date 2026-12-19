# Conditions on rows and the filter (docs/especificacao.md, F1 to F4). Pure.
#
# A condition becomes a list of steps in postfix order, run on a stack of masks: one cell a row, 0 false, 1 true and
# 2 unknown.
import Base
import ./arr.bend as A
import ./limit.bend as L
import ./num.bend as N
import ./strs.bend as S
import ./table.bend as T
import ./value.bend as V

# The values of one_of. Not a List: Bend marks a type as shared for the whole program, and a condition used twice, with
# a List in it, would make it count the references of the bytes being read, which takes half as long again.
type Values is Data:
  Ended{}
  Value{written: String, more: Values}

def values(written: List<&2, String>) -> Values:
  match written:
    case Nil{}:
      Ended{}
    case Con{s, t}:
      Value{s, values(t)}

def Values.size(vs: Values, n: U32) -> U32:
  match vs:
    case Ended{}:
      n
    case Value{_, t}:
      Values.size(t, U32.inc(n))

# what is asked of a column
type Ask is Data:
  Under{written: String, strict: Bool, over: Bool}   # less than if strict, else at most; `over` negates it
  Among{values: Values}
  Gap{}

type Cond is Data:
  On{name: String, ask: Ask}
  Not{a: Cond}
  Both{a: Cond, b: Cond}
  Either{a: Cond, b: Cond}

type Step is Data:
  Leaf{name: String, ask: Ask}
  Flip{}
  Join{all: Bool}

def steps(c: Cond, after: List<&2, Step>) -> List<&2, Step>:
  match c:
    case Not{a}:
      steps(a, Flip{} <> after)
    case Both{a, b}:
      steps(a, steps(b, Join{True{}} <> after))
    case Either{a, b}:
      steps(a, steps(b, Join{False{}} <> after))
    case On{name, ask}:
      Leaf{name, ask} <> after

# ---- one test on every cell of a column ----

type Test is Data:
  AtMost{key: U32}               # an Int, by the order of L.key
  Below{x: F32, strict: Bool}    # a Num
  Nothing{}                      # a missing value

def below(strict: Bool, +cell: F32, +x: F32) -> Bool:
  match strict:
    case True{}:
      F32.is_lt(cell, x)
    case False{}:
      F32.is_le(cell, x)

def test.cell(missing: Bool, t: Test, +over: Bool, x: U32) -> U32:
  match missing t:
    case True{} Nothing{}:
      1
    case True{} _:
      2
    case False{} Nothing{}:
      0
    case False{} AtMost{k}:
      Bool.to_u32(Bool.xor(over, U32.is_le(L.key(x), k)))
    case False{} Below{y, strict}:
      Bool.to_u32(Bool.xor(over, below(strict, N.of_bits(x), y)))

# the mask of a column, and the column back
type Seen is Type:
  Seen{cells: Array<U32>, mask: Array<U32>}

def test(n: Nat, +i: U32, +dtype: T.Dtype, +t: Test, +over: Bool, mask: Array<U32>, r: Array<U32> & U32) -> Seen:
  match n r:
    case 0n Tuple{cells, _}:
      Seen{cells, mask}
    case 1n+p Tuple{cells, +x}:
      +j = U32.inc(i)
      test(p, j, dtype, t, over, Array.set(U32, mask, i, test.cell(T.Dtype.is_missing(dtype, x), t, over, x)),
        Array.get(U32, cells, j))

# ---- is the cell one of these? ----

# `set` holds the k cells looked for
def member(k: Nat, +j: U32, +x: U32, found: Bool, r: Array<U32> & U32) -> Array<U32> & Bool:
  match k found r:
    case _ True{} Tuple{set, _}:
      (set, True{})
    case 0n False{} Tuple{set, _}:
      (set, False{})
    case 1n+p False{} Tuple{set, y}:
      +i = U32.inc(j)
      member(p, i, x, U32.is_eq(x, y), Array.get(U32, set, i))

# F32 has two zeros that are equal: the cell -0.0 is looked for as 0.0
def plain_zero(zero: Bool, x: U32) -> U32:
  match zero:
    case True{}:
      0
    case False{}:
      x

def same_as(dtype: T.Dtype, +x: U32) -> U32:
  match dtype:
    case T.Num{}:
      plain_zero(U32.is_eq(x, 2147483648), x)
    case _:
      x

type Among is Type:
  Amid{cells: Array<U32>, mask: Array<U32>, set: Array<U32>}

def among.put(missing: Bool, +i: U32, cells: Array<U32>, mask: Array<U32>, r: Array<U32> & Bool) -> Among:
  match missing r:
    case True{} Tuple{set, _}:
      Amid{cells, Array.set(U32, mask, i, 2), set}
    case False{} Tuple{set, found}:
      Amid{cells, Array.set(U32, mask, i, Bool.to_u32(found)), set}

def among.cell(+k: Nat, +i: U32, +dtype: T.Dtype, mask: Array<U32>, set: Array<U32>, r: Array<U32> & U32) -> Among:
  (cells, +x) = r
  among.put(T.Dtype.is_missing(dtype, x), i, cells, mask,
    member(k, 0, same_as(dtype, x), False{}, Array.get(U32, set, 0)))

def among(n: Nat, +i: U32, +k: Nat, +dtype: T.Dtype, s: Among) -> Seen:
  match n s:
    case 0n Amid{cells, mask, _}:
      Seen{cells, mask}
    case 1n+p Amid{cells, mask, set}:
      among(p, U32.inc(i), k, dtype, among.cell(k, i, dtype, mask, set, Array.get(U32, cells, i)))

# the cells of the values looked for
type Wanted is Type:
  Wanted{strs: S.Strs, set: Array<U32>, k: U32}
  Unfit{why: String}

def wanted.put(+dtype: T.Dtype, set: Array<U32>, +k: U32, c: V.Cell) -> Wanted:
  match c:
    case V.Cell{strs, cell}:
      Wanted{strs, Array.set(U32, set, k, same_as(dtype, cell)), U32.inc(k)}
    case V.Misfit{why}:
      Unfit{why}

def wanted(vs: Values, +dtype: T.Dtype, w: Wanted) -> Wanted:
  match vs w:
    case Value{s, t} Wanted{strs, set, +k}:
      wanted(t, dtype, wanted.put(dtype, set, k, V.cell(dtype, s, strs)))
    case _ w:
      w

def looked(+dtype: T.Dtype, strs: S.Strs, +vs: Values) -> Wanted:
  wanted(vs, dtype, Wanted{strs, Array.new(U32, A.depth(Values.size(vs, 0)), 0), 0})

# ---- what is asked of a column, as a test ----

# the test of a column against the limit as it was written
type Judge is Type:
  Judge{test: Test}
  Cannot{why: String}

def judge.text(name: String) -> Judge:
  Cannot{"column " ++ T.quoted(name) ++ " is text, which only eq and one_of compare"}

def judge.value(dtype: T.Dtype, v: V.Value, name: String, +strict: Bool, +written: String) -> Judge:
  match dtype v:
    case _ V.Missing{}:
      Cannot{"column " ++ T.quoted(name) ++ ": " ++ V.no_value(written)}
    case _ V.Str{}:
      Cannot{"column " ++ T.quoted(name) ++ ": " ++ V.no_number(written)}
    case T.Num{} V.Int{x}:
      Judge{Below{N.of_int(x), strict}}
    case T.Num{} V.Num{x}:
      Judge{Below{N.of_bits(x), strict}}
    case T.Num{} V.Big{x}:
      Judge{Below{N.of_bits(x), strict}}
    case _ _:
      Judge{AtMost{L.under(strict, written)}}

def judge(dtype: T.Dtype, name: String, strict: Bool, +written: String) -> Judge:
  match dtype:
    case T.Str{}:
      judge.text(name)
    case dtype:
      judge.value(dtype, V.of(written), name, strict, written)

# ---- masks together ----

def flip.cell(x: U32) -> U32:
  match x:
    case 0:
      1
    case 1:
      0
    case _:
      2

def flip(n: Nat, +i: U32, r: Array<U32> & U32) -> Array<U32>:
  match n r:
    case 0n Tuple{mask, _}:
      mask
    case 1n+p Tuple{mask, x}:
      +j = U32.inc(i)
      flip(p, j, Array.get(U32, Array.set(U32, mask, i, flip.cell(x)), j))

# true only if both are, false if one is; and the opposite way around
def join.cell(all: Bool, x: U32, y: U32) -> U32:
  match all x y:
    case True{} 0 _:
      0
    case True{} _ 0:
      0
    case True{} 1 1:
      1
    case False{} 1 _:
      1
    case False{} _ 1:
      1
    case False{} 0 0:
      0
    case _ _ _:
      2

def join.put(+all: Bool, +i: U32, a: Array<U32>, x: U32, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (b, y) = r
  (Array.set(U32, a, i, join.cell(all, x, y)), b)

def join.one(all: Bool, +i: U32, b: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (a, x) = r
  join.put(all, i, a, x, Array.get(U32, b, i))

def join(n: Nat, +i: U32, +all: Bool, r: Array<U32> & Array<U32>) -> Array<U32>:
  match n r:
    case 0n Tuple{a, _}:
      a
    case 1n+p Tuple{a, b}:
      join(p, U32.inc(i), all, join.one(all, i, b, Array.get(U32, a, i)))

# ---- the machine ----

type Machine is Type:
  Machine{cols: List<&1, T.Col>, strs: S.Strs, stack: List<&1, Array<U32>>}
  Wrong{why: String}

def blank(rows: U32) -> Array<U32>:
  Array.new(U32, A.depth(rows), 0)

def leaf.seen(before: List<&1, T.Col>, after: List<&1, T.Col>, name: String, dtype: T.Dtype, strs: S.Strs,
  stack: List<&1, Array<U32>>, s: Seen) -> Machine:
  match s:
    case Seen{cells, mask}:
      Machine{T.unfocus(before, [T.Col{name, dtype, cells}], after), strs, mask <> stack}

def leaf.test(+rows: U32, over: Bool, before: List<&1, T.Col>, after: List<&1, T.Col>, name: String,
  +dtype: T.Dtype, cells: Array<U32>, strs: S.Strs, stack: List<&1, Array<U32>>, j: Judge) -> Machine:
  match j:
    case Judge{t}:
      leaf.seen(before, after, name, dtype, strs, stack,
        test(U32.to_nat(rows), 0, dtype, t, over, blank(rows), Array.get(U32, cells, 0)))
    case Cannot{why}:
      Wrong{why}

def leaf.among(+rows: U32, before: List<&1, T.Col>, after: List<&1, T.Col>, +name: String, +dtype: T.Dtype,
  cells: Array<U32>, stack: List<&1, Array<U32>>, w: Wanted) -> Machine:
  match w:
    case Wanted{strs, set, k}:
      leaf.seen(before, after, name, dtype, strs, stack,
        among(U32.to_nat(rows), 0, U32.to_nat(k), dtype, Amid{cells, blank(rows), set}))
    case Unfit{why}:
      Wrong{"column " ++ T.quoted(name) ++ ": " ++ why}

def leaf(a: Ask, name: String, +rows: U32, strs: S.Strs, stack: List<&1, Array<U32>>, f: T.Around) -> Machine:
  match a f:
    case Under{written, strict, over} T.Around{before, Some{T.Col{+found, +dtype, cells}}, after}:
      leaf.test(rows, over, before, after, found, dtype, cells, strs, stack, judge(dtype, found, strict, written))
    case Among{vs} T.Around{before, Some{T.Col{found, +dtype, cells}}, after}:
      leaf.among(rows, before, after, found, dtype, cells, stack, looked(dtype, strs, vs))
    case Gap{} T.Around{before, Some{T.Col{found, +dtype, cells}}, after}:
      leaf.test(rows, False{}, before, after, found, dtype, cells, strs, stack, Judge{Nothing{}})
    case _ T.Around{_, None{}, _}:
      Wrong{T.absent(name)}

def step(s: Step, +rows: U32, m: Machine) -> Machine:
  match s m:
    case Leaf{+name, ask} Machine{cols, strs, stack}:
      leaf(ask, name, rows, strs, stack, T.focus(name, cols))
    case Flip{} Machine{cols, strs, Con{a, t}}:
      Machine{cols, strs, flip(U32.to_nat(rows), 0, Array.get(U32, a, 0)) <> t}
    case Join{all} Machine{cols, strs, Con{b, Con{a, t}}}:
      Machine{cols, strs, join(U32.to_nat(rows), 0, all, (a, b)) <> t}
    case _ m:
      m

def run(ss: List<&2, Step>, +rows: U32, m: Machine) -> Machine:
  match ss m:
    case _ Wrong{why}:
      Wrong{why}
    case Nil{} m:
      m
    case Con{s, t} m:
      run(t, rows, step(s, rows, m))

# ---- the rows that stay ----

# cell i goes to place k, not after it, when its row stays
type Sieve is Type:
  Sieve{cells: Array<U32>, mask: Array<U32>, k: U32}

def sieve.put(stays: Bool, +i: U32, +k: U32, mask: Array<U32>, r: Array<U32> & U32) -> Sieve:
  match stays r:
    case True{} Tuple{cells, x}:
      Sieve{Array.set(U32, cells, k, x), mask, U32.inc(k)}
    case False{} Tuple{cells, _}:
      Sieve{cells, mask, k}

def sieve.one(+i: U32, +k: U32, cells: Array<U32>, r: Array<U32> & U32) -> Sieve:
  (mask, m) = r
  sieve.put(U32.is_eq(m, 1), i, k, mask, Array.get(U32, cells, i))

def sieve(n: Nat, +i: U32, s: Sieve) -> Sieve:
  match n s:
    case 0n s:
      s
    case 1n+p Sieve{cells, mask, k}:
      sieve(p, U32.inc(i), sieve.one(i, k, cells, Array.get(U32, mask, i)))

type Kept is Type:
  Kept{done: List<&1, T.Col>, mask: Array<U32>, rows: U32}

def keep.put(name: String, dtype: T.Dtype, done: List<&1, T.Col>, s: Sieve) -> Kept:
  match s:
    case Sieve{cells, mask, k}:
      Kept{T.Col{name, dtype, cells} <> done, mask, k}

def keep(cols: List<&1, T.Col>, +rows: U32, k: Kept) -> Kept:
  match cols k:
    case Nil{} k:
      k
    case Con{T.Col{name, dtype, cells}, t} Kept{done, mask, _}:
      keep(t, rows, keep.put(name, dtype, done, sieve(U32.to_nat(rows), 0, Sieve{cells, mask, 0})))

def filter.kept(strs: S.Strs, k: Kept) -> T.Res(T.Table):
  match k:
    case Kept{done, _, rows}:
      Done{T.Table{rows, List.reverse(&1, T.Col, done), strs}}

def filter.end(+rows: U32, m: Machine) -> T.Res(T.Table):
  match m:
    case Machine{cols, strs, Con{mask, _}}:
      filter.kept(strs, keep(cols, rows, Kept{[], mask, 0}))
    case Machine{_, _, Nil{}}:
      T.refuse(T.Table, "filter: no condition")
    case Wrong{why}:
      T.refuse(T.Table, "filter: " ++ why)

# the rows where the condition is true
def filter(c: Cond, t: T.Table) -> T.Res(T.Table):
  match t:
    case T.Table{+rows, cols, strs}:
      filter.end(rows, run(steps(c, []), rows, Machine{cols, strs, []}))
