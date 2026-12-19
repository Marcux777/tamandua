# The grammar of CSV: from bytes to fields and rows (docs/especificacao.md, C2 to C4). Pure: no file, no table, and
# nothing about what a field means.
#
# Two small tables hold it: `ev` says what a byte means in a mode and `next` says which mode follows. `scan` is the
# fast way over the bytes that mean nothing special, and `split` runs them over a chunk.
import Base
import ./arr.bend as A
import ./err.bend as E

type Cls is Data:
  Sep{}
  Nl{}
  Quo{}
  Cr{}
  Oth{}

def Cls.pick(sep: Bool, nl: Bool, quo: Bool, cr: Bool) -> Cls:
  match sep nl quo cr:
    case True{} _ _ _:
      Sep{}
    case False{} True{} _ _:
      Nl{}
    case False{} False{} True{} _:
      Quo{}
    case False{} False{} False{} True{}:
      Cr{}
    case False{} False{} False{} False{}:
      Oth{}

# `sep` separates the fields
def Cls.of(+sep: U32, +c: U32) -> Cls:
  Cls.pick(U32.is_eq(c, sep), U32.is_eq(c, 10), U32.is_eq(c, 34), U32.is_eq(c, 13))

type Mode is Data:
  Begin{}   # nothing of the field read yet
  Plain{}   # inside an unquoted field
  Quoted{}  # inside quotes
  Closed{}  # a quote inside quotes: the closing one, or the first of a doubled pair
  After{}   # a return after the closing quote: only the end of the field may follow
  Dead{}    # nothing more is read: an error, or the end of the header

type Ev is Data:
  Skip{}
  Byte{}
  Field{}
  Record{}
  Junk{}

def ev(m: Mode, k: Cls) -> Ev:
  match m k:
    case Dead{} _:
      Skip{}
    case Quoted{} Quo{}:
      Skip{}
    case Quoted{} _:
      Byte{}
    case Closed{} Quo{}:
      Byte{}
    case Closed{} Sep{}:
      Field{}
    case Closed{} Nl{}:
      Record{}
    case Closed{} Cr{}:
      Skip{}
    case Closed{} _:
      Junk{}
    case After{} Sep{}:
      Field{}
    case After{} Nl{}:
      Record{}
    case After{} Cr{}:
      Skip{}
    case After{} _:
      Junk{}
    case Begin{} Quo{}:
      Skip{}
    case _ Sep{}:
      Field{}
    case _ Nl{}:
      Record{}
    case _ Cr{}:
      Skip{}
    case _ _:
      Byte{}

def next(m: Mode, k: Cls) -> Mode:
  match m k:
    case Dead{} _:
      Dead{}
    case Quoted{} Quo{}:
      Closed{}
    case Quoted{} _:
      Quoted{}
    case Closed{} Quo{}:
      Quoted{}
    case Closed{} Cr{}:
      After{}
    case Closed{} Sep{}:
      Begin{}
    case Closed{} Nl{}:
      Begin{}
    case Closed{} _:
      Dead{}
    case After{} Cr{}:
      After{}
    case After{} Sep{}:
      Begin{}
    case After{} Nl{}:
      Begin{}
    case After{} _:
      Dead{}
    case Begin{} Quo{}:
      Quoted{}
    case _ Sep{}:
      Begin{}
    case _ Nl{}:
      Begin{}
    case m Cr{}:
      m
    case _ _:
      Plain{}

def Mode.is_begin(m: Mode) -> Bool:
  match m:
    case Begin{}:
      True{}
    case _:
      False{}

def Mode.is_quoted(m: Mode) -> Bool:
  match m:
    case Quoted{}:
      True{}
    case _:
      False{}

# after ordinary bytes
def Mode.inside(m: Mode) -> Mode:
  match m:
    case Begin{}:
      Plain{}
    case m:
      m

# ---- the fast way ----

# Does this byte surely belong to the field? False sends it to the tables, which are always right. A line end inside
# quotes is for them too: it counts a line.
def plain(m: Mode, +sep: U32, +c: U32) -> Bool:
  match m:
    case Begin{}:
      Bool.and(U32.is_ne(c, sep), Bool.or(U32.is_gt(c, 44), U32.is_eq(c, 32)))
    case Plain{}:
      Bool.and(U32.is_ne(c, sep), Bool.or(U32.is_gt(c, 44), U32.is_eq(c, 32)))
    case Quoted{}:
      Bool.or(U32.is_gt(c, 34), U32.is_eq(c, 32))
    case _:
      False{}

# `to` got the bytes up to `top`; `c` is the byte that stopped the scan and `bs` what follows it, unless the input ended
type Scan is Type:
  Scan{bs: List<&2, U32>, ended: Bool, c: U32, to: Array<U32>, top: U32}

def scan(bs: List<&2, U32>, go: Bool, +sep: U32, +c: U32, +m: Mode, to: Array<U32>, +top: U32) -> Scan:
  match bs go:
    case bs False{}:
      Scan{bs, False{}, c, to, top}
    case Con{+d, t} True{}:
      scan(t, plain(m, sep, d), sep, d, m, Array.set(U32, to, top, c), U32.inc(top))
    case Nil{} True{}:
      Scan{[], True{}, c, Array.set(U32, to, top, c), U32.inc(top)}

# ---- a chunk ----

# Field i is buf[at[i] .. at[i + 1]), without quotes or separators; `count` fields are complete and `top` ends the
# bytes. The row being read began at field `row`, in line `start`; `line` is the line being read.
type Fields is Type:
  Fields{buf: Array<U32>, at: Array<U32>, top: U32, count: U32, row: U32, line: U32, start: U32, mode: Mode,
    errs: List<&2, E.Err>}

# the fields, and what was not read of the chunk
type Split is Type:
  Split{bs: List<&2, U32>, fields: Fields}

def new() -> Fields:
  Fields{Array.new(U32, 4n, 0), Array.new(U32, 4n, 0), 0, 0, 0, 1, 1, Begin{}, []}

def fail(why: E.Why, +line: U32, f: Fields) -> Fields:
  match f:
    case Fields{buf, at, top, count, row, at_line, start, mode, errs}:
      Fields{buf, at, top, count, row, at_line, start, Dead{}, [E.Err{line, why}]}

# how many fields a row must have; 0 while the header is being read, which then ends the split
def misfit(last: Bool, +has: U32, +want: U32) -> Bool:
  match last:
    case True{}:
      Bool.and(U32.is_ne(has, want), U32.is_ne(want, 0))
    case False{}:
      Bool.and(U32.is_ge(has, want), U32.is_ne(want, 0))

def after_row(header: Bool, mode: Mode) -> Mode:
  match header:
    case True{}:
      Dead{}
    case False{}:
      mode

# Keep the first physical line of the header until its names have been checked.
def next_start(want: U32, start: U32, line: U32) -> U32:
  match want:
    case 0:
      start
    case _:
      line

def end_field(bad: Bool, last: Bool, +want: U32, f: Fields) -> Fields:
  match bad last f:
    case False{} False{} Fields{buf, at, +top, +count, row, line, start, mode, errs}:
      +n = U32.inc(count)
      Fields{buf, Array.set(U32, at, n, top), top, n, row, line, start, mode, errs}
    case False{} True{} Fields{buf, at, +top, +count, row, +line, start, mode, errs}:
      +n = U32.inc(count)
      Fields{buf, Array.set(U32, at, n, top), top, n, n, line, next_start(want, start, line),
        after_row(U32.is_eq(want, 0), mode), errs}
    case True{} True{} Fields{buf, at, top, +count, +row, line, +start, mode, errs}:
      fail(E.Fewer{(U32.inc(count) - row : U32), want}, start,
        Fields{buf, at, top, count, row, line, start, mode, errs})
    case True{} False{} Fields{buf, at, top, count, row, line, +start, mode, errs}:
      fail(E.More{want}, start, Fields{buf, at, top, count, row, line, start, mode, errs})

def field(+last: Bool, +want: U32, f: Fields) -> Fields:
  match f:
    case Fields{buf, at, top, +count, +row, line, start, mode, errs}:
      end_field(misfit(last, (U32.inc(count) - row : U32), want), last, want,
        Fields{buf, at, top, count, row, line, start, mode, errs})

# a blank line is skipped, except in a file of one column, where it is a missing value (C4)
def record(blank: Bool, +want: U32, f: Fields) -> Fields:
  match blank f:
    case True{} Fields{buf, at, top, count, row, +line, start, mode, errs}:
      Fields{buf, at, top, count, row, line, line, mode, errs}
    case False{} f:
      field(True{}, want, f)

# `fresh` says that nothing of the row was read, not even a quote
def act(e: Ev, fresh: Bool, +c: U32, +want: U32, f: Fields) -> Fields:
  match e f:
    case Byte{} Fields{buf, at, +top, count, row, line, start, mode, errs}:
      Fields{Array.set(U32, buf, top, c), at, U32.inc(top), count, row, line, start, mode, errs}
    case Skip{} f:
      f
    case Field{} f:
      field(False{}, want, f)
    case Record{} f:
      record(Bool.and(fresh, U32.is_ne(want, 1)), want, f)
    case Junk{} Fields{buf, at, top, count, row, +line, start, mode, errs}:
      fail(E.AfterQuote{}, line, Fields{buf, at, top, count, row, line, start, mode, errs})

def byte(+sep: U32, +c: U32, +want: U32, f: Fields) -> Fields:
  match f:
    case Fields{buf, at, top, +count, +row, line, start, +mode, errs}:
      +k = Cls.of(sep, c)
      act(ev(mode, k), Bool.and(Mode.is_begin(mode), U32.is_eq(count, row)), c, want,
        Fields{buf, at, top, count, row, (line + Bool.to_u32(U32.is_eq(c, 10)) : U32), start, next(mode, k), errs})

# a scan that moved is inside the field
def mode_after(still: Bool, mode: Mode) -> Mode:
  match still:
    case True{}:
      mode
    case False{}:
      Mode.inside(mode)

def scanned(+sep: U32, +want: U32, +from: U32, at: Array<U32>, count: U32, row: U32, line: U32, start: U32, mode: Mode,
  errs: List<&2, E.Err>, s: Scan) -> Split:
  match s:
    case Scan{bs, True{}, _, buf, top}:
      Split{bs, Fields{buf, at, top, count, row, line, start, Mode.inside(mode), errs}}
    case Scan{bs, False{}, c, buf, +top}:
      Split{bs, byte(sep, c, want, Fields{buf, at, top, count, row, line, start, mode_after(U32.is_eq(top, from), mode),
        errs})}

# at least one byte: ordinary ones by the fast way, and the one that stops it by the tables
def step(+sep: U32, +c: U32, bs: List<&2, U32>, +want: U32, f: Fields) -> Split:
  match f:
    case Fields{buf, at, +top, count, row, line, start, +mode, errs}:
      scanned(sep, want, top, at, count, row, line, start, mode, errs,
        scan(bs, plain(mode, sep, c), sep, c, mode, buf, top))

# n is at least the number of bytes; room for them all was made by `reserve`
def split(n: Nat, +sep: U32, +want: U32, s: Split) -> Split:
  match n s:
    case _ Split{bs, Fields{buf, at, top, count, row, line, start, Dead{}, errs}}:
      Split{bs, Fields{buf, at, top, count, row, line, start, Dead{}, errs}}
    case 1n+p Split{Con{c, t}, f}:
      split(p, sep, want, step(sep, c, t, want, f))
    case _ s:
      s

# ---- between chunks ----

# The arrays and what they have room for
type Store is Type:
  Store{fields: Fields, broom: U32, aroom: U32}

def reserve.put(top: U32, count: U32, row: U32, line: U32, start: U32, mode: Mode, errs: List<&2, E.Err>, b: A.Grown,
  a: A.Grown) -> Store:
  match b a:
    case A.Grown{buf, broom} A.Grown{at, aroom}:
      Store{Fields{buf, at, top, count, row, line, start, mode, errs}, broom, aroom}

# room for n more bytes, each of which can end a field, and for the end of the file
def reserve(+n: U32, s: Store) -> Store:
  match s:
    case Store{Fields{buf, at, +top, +count, row, line, start, mode, errs}, broom, aroom}:
      reserve.put(top, count, row, line, start, mode, errs, A.grow((top + n + 2 : U32), top, buf, broom),
        A.grow((count + n + 4 : U32), U32.inc(count), at, aroom))

def rest.at(+top: U32, +count: U32, +row: U32, +line: U32, +start: U32, mode: Mode, errs: List<&2, E.Err>,
  buf: Array<U32>, r: Array<U32> & U32) -> Fields:
  (at, +from) = r
  Fields{A.shift(U32.to_nat((top - from : U32)), from, 0, 0, Array.get(U32, buf, from)),
    A.shift(U32.to_nat((U32.inc(count) - row : U32)), row, 0, from, Array.get(U32, at, row)),
    (top - from : U32), (count - row : U32), 0, line, start, mode, errs}

# forgets the complete rows: the one being read moves to the front
def rest(f: Fields) -> Fields:
  match f:
    case Fields{buf, at, top, count, +row, line, start, mode, errs}:
      rest.at(top, count, row, line, start, mode, errs, buf, Array.get(U32, at, row))

# the end of the file ends the last line too
def finish.if(quoted: Bool, idle: Bool, +sep: U32, +want: U32, f: Fields) -> Fields:
  match quoted idle f:
    case True{} _ Fields{buf, at, top, count, row, line, +start, mode, errs}:
      fail(E.NeverCloses{}, start, Fields{buf, at, top, count, row, line, start, mode, errs})
    case False{} True{} f:
      f
    case False{} False{} f:
      byte(sep, 10, want, f)

def finish(+sep: U32, +want: U32, f: Fields) -> Fields:
  match f:
    case Fields{buf, at, top, +count, +row, line, start, +mode, errs}:
      finish.if(Mode.is_quoted(mode), Bool.and(Mode.is_begin(mode), U32.is_eq(count, row)), sep,
        want, Fields{buf, at, top, count, row, line, start, mode, errs})
