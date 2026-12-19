# The only module with effects: it moves chunks of bytes between a path and the pure code, and prints.
import Base
import ./err.bend as E
import ./format.bend as F
import ./parse.bend as P
import ./show.bend as Show
import ./table.bend as T

# bytes read at a time
def CHUNK() -> U32:
  262144

# an error of the host, or of the data (code 22, EINVAL), with the path in front
def fail(-A: Type, path: String, code: U32, why: String) -> Result<&1, &1, U32 & String, A>:
  Fail{(code, path ++ ": " ++ why)}

# ---- reading ----

type Reading is Type:
  Reading{file: File, reader: P.Reader}
  Broken{file: File, code: U32, why: String}

def bom(first: Bool, bs: List<&2, U32>) -> List<&2, U32>:
  match first:
    case True{}:
      P.skip_bom(bs)
    case False{}:
      bs

def read.chunk(first: Bool, +n: U32, rd: P.Reader, m: File & Result<&1, &1, U32 & String, List<&2, U32>>) -> Reading:
  match m:
    case Tuple{file, Done{bs}}:
      Reading{file, P.feed(n, bom(first, bs), rd)}
    case Tuple{file, Fail{Tuple{code, why}}}:
      Broken{file, code, why}

# the bytes of the chunk at `off`, of the `size` the file had when it was opened
def span(+off: U32, +size: U32) -> U32:
  U32.min((size - off : U32), CHUNK())

def read.go(n: Nat, +off: U32, +size: U32, r: Reading) -> IO(Reading):
  match n r:
    case _ Reading{file, P.Failed{err}}:
      IO.pure(Reading, Reading{file, P.Failed{err}})
    case 1n+p Reading{file, rd}:
      do IO<Reading>:
        m : File & Result<&1, &1, U32 & String, List<&2, U32>> <- File.read_at(file, off, span(off, size))
        read.go(p, (off + CHUNK() : U32), size, read.chunk(U32.is_eq(off, 0), span(off, size), rd, m))
    case _ r:
      IO.pure(Reading, r)

def chunks(+size: U32) -> Nat:
  Nat.div(Nat.add(U32.to_nat(size), U32.to_nat((CHUNK() - 1 : U32))), U32.to_nat(CHUNK()))

# one pass over the file
def read.pass(rd: P.Reader, m: File & Result<&1, &1, U32 & String, U32>) -> IO(Reading):
  match m:
    case Tuple{file, Done{+size}}:
      read.go(chunks(size), 0, size, Reading{file, rd})
    case Tuple{file, Fail{Tuple{code, why}}}:
      IO.pure(Reading, Broken{file, code, why})

type End is Type:
  End{file: File, out: P.Out}
  Stop{file: File, code: U32, why: String}

def read.end(r: Reading) -> End:
  match r:
    case Reading{file, reader}:
      End{file, P.finish(reader)}
    case Broken{file, code, why}:
      Stop{file, code, why}

def read.once(file: File, rd: P.Reader) -> IO(End):
  do IO<End>:
    m : File & Result<&1, &1, U32 & String, U32> <- File.size(file)
    r : Reading <- read.pass(rd, m)
    return read.end(r)

# the second pass, when a column of numbers ended up as text
def read.twice(e: End) -> IO(End):
  match e:
    case End{file, P.Again{marks}}:
      read.once(file, P.restart(marks))
    case e:
      IO.pure(End, e)

def read.close(path: String, e: End) -> IO(Result<&1, &1, U32 & String, T.Table>):
  match e:
    case End{file, P.Good{table}}:
      do IO<Result<&1, &1, U32 & String, T.Table>>:
        File.close(file)
        return Done{table}
    case End{file, P.Bad{err}}:
      do IO<Result<&1, &1, U32 & String, T.Table>>:
        File.close(file)
        return fail(T.Table, path, 22, E.show(err))
    case End{file, P.Again{_}}:
      do IO<Result<&1, &1, U32 & String, T.Table>>:
        File.close(file)
        return fail(T.Table, path, 22, "the file changed while it was read")
    case Stop{file, code, why}:
      do IO<Result<&1, &1, U32 & String, T.Table>>:
        File.close(file)
        return fail(T.Table, path, code, why)

def read.open(path: String, r: Result<&1, &1, U32 & String, File>) -> IO(Result<&1, &1, U32 & String, T.Table>):
  match r:
    case Fail{Tuple{code, why}}:
      IO.pure(Result<&1, &1, U32 & String, T.Table>, fail(T.Table, path, code, why))
    case Done{file}:
      do IO<Result<&1, &1, U32 & String, T.Table>>:
        a : End <- read.once(file, P.start())
        b : End <- read.twice(a)
        read.close(path, b)

def read(+path: String) -> IO(Result<&1, &1, U32 & String, T.Table>):
  do IO<Result<&1, &1, U32 & String, T.Table>>:
    r : Result<&1, &1, U32 & String, File> <- File.open(path, "r")
    read.open(path, r)

# ---- writing ----

type Writing is Type:
  Writing{writer: F.Writer, put: File & Result<&1, &1, U32 & String, Unit>}

def write.put(p: F.Piece, file: File) -> IO(Writing):
  match p:
    case F.Piece{bytes, writer}:
      do IO<Writing>:
        m : File & Result<&1, &1, U32 & String, Unit> <- File.write_bytes(file, bytes)
        return Writing{writer, m}

# n is at least the number of pieces
def write.go(n: Nat, w: Writing) -> IO(Writing):
  match n w:
    case 1n+p Writing{writer, Tuple{file, Done{_}}}:
      do IO<Writing>:
        x : Writing <- write.put(F.next(writer), file)
        write.go(p, x)
    case _ w:
      IO.pure(Writing, w)

def write.end(path: String, w: Writing) -> IO(Result<&1, &1, U32 & String, T.Table>):
  match w:
    case Writing{writer, Tuple{file, Done{_}}}:
      do IO<Result<&1, &1, U32 & String, T.Table>>:
        File.close(file)
        return Done{F.close(writer)}
    case Writing{writer, Tuple{file, Fail{Tuple{code, why}}}}:
      do IO<Result<&1, &1, U32 & String, T.Table>>:
        File.close(file)
        return fail(T.Table, path, code, why)

def pieces(+rows: U32, +most: U32) -> Nat:
  Nat.div(Nat.add(U32.to_nat(rows), U32.to_nat((most - 1 : U32))), U32.to_nat(most))

def write.rows(w: Writing) -> IO(Writing):
  match w:
    case Writing{F.Writer{cols, strs, width, row, +count, +most}, put}:
      write.go(pieces(count, most), Writing{F.Writer{cols, strs, width, row, count, most}, put})

# the header, then the rows
def write.open(path: String, t: T.Table, r: Result<&1, &1, U32 & String, File>)
  -> IO(Result<&1, &1, U32 & String, T.Table>):
  match r:
    case Fail{Tuple{code, why}}:
      IO.pure(Result<&1, &1, U32 & String, T.Table>, fail(T.Table, path, code, why))
    case Done{file}:
      do IO<Result<&1, &1, U32 & String, T.Table>>:
        a : Writing <- write.put(F.open(t), file)
        b : Writing <- write.rows(a)
        write.end(path, b)

# gives the table back when all was written
def write(+path: String, t: T.Table) -> IO(Result<&1, &1, U32 & String, T.Table>):
  do IO<Result<&1, &1, U32 & String, T.Table>>:
    r : Result<&1, &1, U32 & String, File> <- File.open(path, "w")
    write.open(path, t, r)

# ---- the terminal ----

def show.print(r: T.Table & String) -> IO(T.Table):
  (t, text) = r
  do IO<T.Table>:
    IO.print(text)
    return t

def show(t: T.Table) -> IO(T.Table):
  show.print(Show.show(t))
