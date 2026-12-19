# Arrays of U32 that grow. An array has a power of two of cells and its owner keeps that number, `room`.
import Base

# cells i .. i + n - 1 of one array into the same places of another; r holds the first and its cell i
def copy(n: Nat, +i: U32, to: Array<U32>, r: Array<U32> & U32) -> Array<U32>:
  match n r:
    case 0n _:
      to
    case 1n+p Tuple{from, x}:
      +j = U32.inc(i)
      copy(p, j, Array.set(U32, to, i, x), Array.get(U32, from, j))

# the least depth d with 2^d > n
def depth(n: U32) -> Nat:
  1n+U32.log2(n)

type Grown is Type:
  Grown{cells: Array<U32>, room: U32}

def grow.if(full: Bool, +d: Nat, +used: U32, cells: Array<U32>, room: U32) -> Grown:
  match full:
    case False{}:
      Grown{cells, room}
    case True{}:
      Grown{copy(U32.to_nat(used), 0, Array.new(U32, d, 0), Array.get(U32, cells, 0)), U32.shln(1, d)}

# room for `need` cells, keeping the first `used`
def grow(+need: U32, +used: U32, cells: Array<U32>, +room: U32) -> Grown:
  grow.if(U32.is_gt(need, room), depth(need), used, cells, room)

# cells from .. from + n - 1 to i .. i + n - 1, in the same array, with i <= from; each loses `less`
def shift(n: Nat, +from: U32, +i: U32, +less: U32, r: Array<U32> & U32) -> Array<U32>:
  match n r:
    case 0n Tuple{a, _}:
      a
    case 1n+p Tuple{a, +x}:
      +j = U32.inc(from)
      shift(p, j, U32.inc(i), less, Array.get(U32, Array.set(U32, a, i, (x - less : U32)), j))

# a list in the first cells of `to`, from i on
def fill(xs: List<&2, U32>, +i: U32, to: Array<U32>) -> Array<U32>:
  match xs:
    case Nil{}:
      to
    case Con{x, t}:
      fill(t, U32.inc(i), Array.set(U32, to, i, x))
