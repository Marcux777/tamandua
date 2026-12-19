# The dictionary of a table: every distinct text once, numbered in order of appearance. Pure.
#
#   bytes  the texts one after another, a byte a cell
#   meta   2 * i: where text i starts; 2 * i + 1: its hash. Entry `count` holds where the next text will start.
#   table  open addressing over the hashes: i + 1, or 0 in a free slot
#
# Nothing grows while texts come in: `reserve` makes the room first, and keeps the table at most half full.
import Base
import ./arr.bend as A

type Strs is Type:
  Strs{bytes: Array<U32>, meta: Array<U32>, table: Array<U32>, count: U32, top: U32, room: U32, mask: U32}

def new() -> Strs:
  Strs{Array.new(U32, 4n, 0), Array.new(U32, 4n, 0), Array.new(U32, 4n, 0), 0, 0, 16, 15}

# ---- room ----

def slot_of(+h: U32, +mask: U32) -> U32:
  U32.and(U32.xor(h, U32.shrn(h, 15n)), mask)

# the first free slot at or after `slot`; the table is at most half full, so `mask` steps find one
def free(fuel: Nat, +slot: U32, +mask: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  match fuel r:
    case 1n+p Tuple{t, 0}:
      (t, slot)
    case 1n+p Tuple{t, _}:
      +s = U32.and(U32.inc(slot), mask)
      free(p, s, mask, Array.get(U32, t, s))
    case 0n Tuple{t, _}:
      (t, slot)

def put(+v: U32, r: Array<U32> & U32) -> Array<U32>:
  (t, slot) = r
  Array.set(U32, t, slot, v)

def seat(+v: U32, +h: U32, +mask: U32, t: Array<U32>) -> Array<U32>:
  +s = slot_of(h, mask)
  put(v, free(U32.to_nat(mask), s, mask, Array.get(U32, t, s)))

# seats texts i .. i + n - 1 in a new table; r holds meta and the hash of text i
def reseat(n: Nat, +i: U32, +mask: U32, t: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  match n r:
    case 0n Tuple{meta, _}:
      (meta, t)
    case 1n+p Tuple{meta, h}:
      +j = U32.inc(i)
      reseat(p, j, mask, seat(j, h, mask, t), Array.get(U32, meta, ((j * 2 : U32) + 1 : U32)))

def widen.end(+d: Nat, bytes: Array<U32>, count: U32, top: U32, room: U32, r: Array<U32> & Array<U32>) -> Strs:
  (meta, table) = r
  Strs{bytes, meta, table, count, top, room, (U32.shln(1, d) - 1 : U32)}

# meta and table have the same room
def widen(full: Bool, +d: Nat, s: Strs) -> Strs:
  match full s:
    case False{} s:
      s
    case True{} Strs{bytes, meta, table, +count, top, room, mask}:
      meta2 = A.copy(U32.to_nat(((count * 2 : U32) + 1 : U32)), 0, Array.new(U32, d, 0), Array.get(U32, meta, 0))
      widen.end(d, bytes, count, top, room,
        reseat(U32.to_nat(count), 0, (U32.shln(1, d) - 1 : U32), Array.new(U32, d, 0), Array.get(U32, meta2, 1)))

def reserve.end(+need: U32, meta: Array<U32>, table: Array<U32>, count: U32, top: U32, +mask: U32, g: A.Grown) -> Strs:
  match g:
    case A.Grown{bytes, room}:
      widen(U32.is_gt(need, mask), A.depth(need), Strs{bytes, meta, table, count, top, room, mask})

# room for more texts, at most `texts` of them with at most `bytes` bytes together
def reserve(+texts: U32, +more: U32, s: Strs) -> Strs:
  match s:
    case Strs{bytes, meta, table, +count, +top, room, mask}:
      reserve.end((((count + texts : U32) * 2 : U32) + 3 : U32), meta, table, count, top, mask,
        A.grow((top + more + 1 : U32), top, bytes, room))

# ---- a text comes in ----

# The text is cells from .. from + len - 1 of another array, `buf`, which every answer gives back.

def hash(n: Nat, +i: U32, +h: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  match n r:
    case 0n Tuple{buf, _}:
      (buf, h)
    case 1n+p Tuple{buf, c}:
      +j = U32.inc(i)
      hash(p, j, (U32.xor(h, c) * 16777619 : U32), Array.get(U32, buf, j))

type Same is Type:
  Same{buf: Array<U32>, bytes: Array<U32>, same: Bool}

def same.two(buf: Array<U32>, x: U32, r: Array<U32> & U32) -> Same:
  (bytes, y) = r
  Same{buf, bytes, U32.is_eq(x, y)}

def same.one(bytes: Array<U32>, +j: U32, r: Array<U32> & U32) -> Same:
  (buf, x) = r
  same.two(buf, x, Array.get(U32, bytes, j))

# are n cells of buf from i equal to those of bytes from j?
def same(n: Nat, +i: U32, +j: U32, s: Same) -> Same:
  match n s:
    case 1n+p Same{buf, bytes, True{}}:
      same(p, U32.inc(i), U32.inc(j), same.one(bytes, j, Array.get(U32, buf, i)))
    case _ s:
      s

# what a slot of the table says about the text
type Seen is Data:
  Free{}
  Known{id: U32}
  Other{}

type Look is Type:
  Looked{buf: Array<U32>, bytes: Array<U32>, meta: Array<U32>, table: Array<U32>, seen: Seen}

def look.end(id: U32, meta: Array<U32>, table: Array<U32>, s: Same) -> Look:
  match s:
    case Same{buf, bytes, True{}}:
      Looked{buf, bytes, meta, table, Known{id}}
    case Same{buf, bytes, False{}}:
      Looked{buf, bytes, meta, table, Other{}}

# same hash: the same length, and then the same bytes
def look.len(+id: U32, +from: U32, +len: U32, +start: U32, buf: Array<U32>, bytes: Array<U32>, table: Array<U32>,
  r: Array<U32> & U32) -> Look:
  (meta, next) = r
  look.end(id, meta, table, same(U32.to_nat(len), from, start, Same{buf, bytes, U32.is_eq((next - start : U32), len)}))

def look.start(+id: U32, +from: U32, +len: U32, buf: Array<U32>, bytes: Array<U32>, table: Array<U32>,
  r: Array<U32> & U32) -> Look:
  (meta, start) = r
  look.len(id, from, len, start, buf, bytes, table, Array.get(U32, meta, ((id * 2 : U32) + 2 : U32)))

def look.same(eq: Bool, +id: U32, +from: U32, +len: U32, buf: Array<U32>, bytes: Array<U32>, meta: Array<U32>,
  table: Array<U32>) -> Look:
  match eq:
    case True{}:
      look.start(id, from, len, buf, bytes, table, Array.get(U32, meta, (id * 2 : U32)))
    case False{}:
      Looked{buf, bytes, meta, table, Other{}}

def look.hash(+id: U32, +h: U32, +from: U32, +len: U32, buf: Array<U32>, bytes: Array<U32>, table: Array<U32>,
  r: Array<U32> & U32) -> Look:
  (meta, g) = r
  look.same(U32.is_eq(g, h), id, from, len, buf, bytes, meta, table)

def look(+h: U32, +from: U32, +len: U32, buf: Array<U32>, bytes: Array<U32>, meta: Array<U32>,
  r: Array<U32> & U32) -> Look:
  match r:
    case Tuple{table, 0}:
      Looked{buf, bytes, meta, table, Free{}}
    case Tuple{table, +v}:
      look.hash((v - 1 : U32), h, from, len, buf, bytes, table, Array.get(U32, meta, ((v * 2 : U32) - 1 : U32)))

# the slot of the text, or the free one where it goes
type Spot is Type:
  Spot{slot: U32, look: Look}

def seek(fuel: Nat, +mask: U32, +h: U32, +from: U32, +len: U32, p: Spot) -> Spot:
  match fuel p:
    case 1n+q Spot{slot, Looked{buf, bytes, meta, table, Other{}}}:
      +s = U32.and(U32.inc(slot), mask)
      seek(q, mask, h, from, len, Spot{s, look(h, from, len, buf, bytes, meta, Array.get(U32, table, s))})
    case _ p:
      p

type Interned is Type:
  Interned{buf: Array<U32>, strs: Strs, id: U32}

def store(n: Nat, +i: U32, +j: U32, to: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  match n r:
    case 0n Tuple{buf, _}:
      (buf, to)
    case 1n+p Tuple{buf, x}:
      +k = U32.inc(i)
      store(p, k, U32.inc(j), Array.set(U32, to, j, x), Array.get(U32, buf, k))

def intern.new(meta: Array<U32>, table: Array<U32>, +count: U32, +top: U32, room: U32, mask: U32,
  r: Array<U32> & Array<U32>) -> Interned:
  (buf, bytes) = r
  Interned{buf, Strs{bytes, meta, table, U32.inc(count), top, room, mask}, count}

def intern.end(+count: U32, +top: U32, room: U32, mask: U32, +h: U32, +from: U32, +len: U32, p: Spot) -> Interned:
  match p:
    case Spot{_, Looked{buf, bytes, meta, table, Known{id}}}:
      Interned{buf, Strs{bytes, meta, table, count, top, room, mask}, id}
    case Spot{slot, Looked{buf, bytes, meta, table, _}}:
      +end = (top + len : U32)
      intern.new(Array.set(U32, Array.set(U32, meta, ((count * 2 : U32) + 1 : U32), h), ((count * 2 : U32) + 2 : U32),
        end), Array.set(U32, table, slot, U32.inc(count)), count, end, room, mask,
        store(U32.to_nat(len), from, top, bytes, Array.get(U32, buf, from)))

def intern.go(bytes: Array<U32>, meta: Array<U32>, table: Array<U32>, count: U32, top: U32, room: U32, +mask: U32,
  +from: U32, +len: U32, r: Array<U32> & U32) -> Interned:
  (buf, +h) = r
  +slot = slot_of(h, mask)
  intern.end(count, top, room, mask, h, from, len, seek(U32.to_nat(mask), mask, h, from, len,
    Spot{slot, look(h, from, len, buf, bytes, meta, Array.get(U32, table, slot))}))

# the number of the text, a new one if it was never seen
def intern(buf: Array<U32>, +from: U32, +len: U32, s: Strs) -> Interned:
  match s:
    case Strs{bytes, meta, table, count, top, room, mask}:
      intern.go(bytes, meta, table, count, top, room, mask, from, len,
        hash(U32.to_nat(len), from, 2166136261, Array.get(U32, buf, from)))

# ---- a text goes out ----

# cells i + n - 1 down to i pushed in front of acc, so acc starts with the byte at i
def take(n: Nat, +i: U32, acc: List<&2, U32>, r: Array<U32> & U32) -> Array<U32> & List<&2, U32>:
  match n r:
    case 0n Tuple{b, _}:
      (b, acc)
    case 1n+p Tuple{b, x}:
      +j = (i - 1 : U32)
      take(p, j, x <> acc, Array.get(U32, b, j))

def text.end(meta: Array<U32>, table: Array<U32>, count: U32, top: U32, room: U32, mask: U32,
  r: Array<U32> & List<&2, U32>) -> Strs & List<&2, U32>:
  (bytes, t) = r
  (Strs{bytes, meta, table, count, top, room, mask}, t)

def text.span(+start: U32, acc: List<&2, U32>, bytes: Array<U32>, table: Array<U32>, count: U32, top: U32, room: U32,
  mask: U32, r: Array<U32> & U32) -> Strs & List<&2, U32>:
  (meta, +next) = r
  +last = (next - 1 : U32)
  text.end(meta, table, count, top, room, mask,
    take(U32.to_nat((next - start : U32)), last, acc, Array.get(U32, bytes, last)))

def text.from(+id: U32, acc: List<&2, U32>, bytes: Array<U32>, table: Array<U32>, count: U32, top: U32, room: U32,
  mask: U32, r: Array<U32> & U32) -> Strs & List<&2, U32>:
  (meta, start) = r
  text.span(start, acc, bytes, table, count, top, room, mask, Array.get(U32, meta, ((id * 2 : U32) + 2 : U32)))

# the bytes of text id, in front of acc
def text(+id: U32, acc: List<&2, U32>, s: Strs) -> Strs & List<&2, U32>:
  match s:
    case Strs{bytes, meta, table, count, top, room, mask}:
      text.from(id, acc, bytes, table, count, top, room, mask, Array.get(U32, meta, (id * 2 : U32)))
