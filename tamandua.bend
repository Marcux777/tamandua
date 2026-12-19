# tamandua: tables for machine learning, in pure Bend. This is the whole public interface; src/ is not.
#
#   t : T.Table() <- IO.try(T.Table(), T.read_csv("train.csv"))
#   t : T.Table() <- IO.pass(T.Table(), T.filter(T.lt("Age", "18"), t))
#   t : T.Table() <- T.show(t)
#
# A table has one owner: a function that takes one gives it back, alone or with what was asked of it, With(A). What can
# go wrong comes as a Res, Base's Result, which IO.pass and IO.try open, ending the program with the message.
#
# A value given to a function is written as it would be in a CSV: "18", "-2.5", "S". What `median` gives for one table
# goes as it is to `fill` for another.
import Base
import ./src/category.bend as Category
import ./src/file.bend as File_
import ./src/fill.bend as Fill
import ./src/matrix.bend as Matrix
import ./src/style.bend as Style
import ./src/table.bend as Tab
import ./src/where.bend as Where

def Table() -> Type:
  Tab.Table

def Res(-A: Type) -> Type:
  Result<&1, &1, U32 & String, A>

# the table, and what was asked of it
def With(-A: Type) -> Type:
  Table() & A

def opened(-A: Type, -B: Type, f: Table() -> A -> IO(B), r: With(A)) -> IO(B):
  (t, x) = r
  f(t, x)

# goes on with the table and the answer, or ends the program with the message. A `do` block cannot take a pair apart:
#   T.use(String, Unit, T.median("Age", t), t => +age => do IO<Unit>: ...)
def use(-A: Type, -B: Type, r: Res(With(A)), f: Table() -> A -> IO(B)) -> IO(B):
  IO.bind(With(A), B, IO.pass(With(A), r), r => opened(A, B, f, r))

# ---- files and the terminal ----

# reads a whole file; the types come from all of its rows
def read_csv(+path: String) -> IO(Res(Table())):
  File_.read(Style.comma(), path)

# replaces the file; if the writing fails, what was there is gone and the new file is incomplete
def write_csv(+path: String, t: Table()) -> IO(Res(Table())):
  File_.write(Style.comma(), path, t)

def read_as.if(s: Result<&2, &2, String, Style.Style>, +path: String) -> IO(Res(Table())):
  match s:
    case Done{y}:
      File_.read(y, path)
    case Fail{why}:
      IO.pure(Res(Table()), Tab.refuse(Table(), "read_as: " ++ why))

# the same with another separator and decimal: read_as(';', ',', path) for "1,5;2"
def read_as(sep: Char, dec: Char, +path: String) -> IO(Res(Table())):
  read_as.if(Style.of(sep, dec), path)

def write_as.if(s: Result<&2, &2, String, Style.Style>, +path: String, t: Table()) -> IO(Res(Table())):
  match s:
    case Done{y}:
      File_.write(y, path, t)
    case Fail{why}:
      IO.pure(Res(Table()), Tab.refuse(Table(), "write_as: " ++ why))

def write_as(sep: Char, dec: Char, +path: String, t: Table()) -> IO(Res(Table())):
  write_as.if(Style.of(sep, dec), path, t)

# prints a line for each column: type, missing values and the first values
def show(t: Table()) -> IO(Table()):
  File_.show(t)

# ---- columns ----

# the named columns, in the order asked; the others are gone
def select(names: List<&2, String>, t: Table()) -> Res(Table()):
  Tab.select(names, t)

# all but the named columns
def drop(names: List<&2, String>, t: Table()) -> Res(Table()):
  Tab.drop(names, t)

def names(t: Table()) -> With(List<&2, String>):
  Tab.names(t)

# ---- rows ----

def rows(t: Table()) -> With(U32):
  match t:
    case Tab.Table{+rows, cols, strs}:
      (Tab.Table{rows, cols, strs}, rows)

# may be used more than once, as any Data
def Cond() -> Data:
  Where.Cond

# the rows where the condition is true, in order
def filter(c: Cond(), t: Table()) -> Res(Table()):
  Where.filter(c, t)

# a column of numbers against a value: less than, at most, greater than, at least
def lt(name: String, value: String) -> Cond():
  Where.On{name, Where.Under{value, True{}, False{}}}

def le(name: String, value: String) -> Cond():
  Where.On{name, Where.Under{value, False{}, False{}}}

def gt(name: String, value: String) -> Cond():
  Where.On{name, Where.Under{value, False{}, True{}}}

def ge(name: String, value: String) -> Cond():
  Where.On{name, Where.Under{value, True{}, True{}}}

# any column against one value, or several
def eq(name: String, value: String) -> Cond():
  Where.On{name, Where.Among{Where.Value{value, Where.Ended{}}}}

def one_of(name: String, values: List<&2, String>) -> Cond():
  Where.On{name, Where.Among{Where.values(values)}}

def missing(name: String) -> Cond():
  Where.On{name, Where.Gap{}}

# a comparison with a missing value is neither true nor false, and `negate` leaves it so
def negate(a: Cond()) -> Cond():
  Where.Not{a}

def both(a: Cond(), b: Cond()) -> Cond():
  Where.Both{a, b}

def either(a: Cond(), b: Cond()) -> Cond():
  Where.Either{a, b}

# ---- missing values ----

# the value in the place of every missing one
def fill(+name: String, value: String, t: Table()) -> Res(Table()):
  Fill.fill(name, value, t)

# of the values that are there; written, so that it can go to `fill`, for this table or another
def mean(+name: String, t: Table()) -> Res(With(String)):
  Fill.stat(Fill.Mean{}, name, t)

def median(+name: String, t: Table()) -> Res(With(String)):
  Fill.stat(Fill.Median{}, name, t)

# the most frequent text
def most(name: String, t: Table()) -> Res(With(String)):
  Category.most(name, t)

# ---- categories ----

# the distinct texts of a column, in order
def categories(name: String, t: Table()) -> Res(With(List<&2, String>)):
  Category.categories(name, t)

# each text becomes its place in the list, from 0; one that is not there becomes missing
def encode(name: String, texts: List<&2, String>, t: Table()) -> Res(Table()):
  Category.encode(name, texts, t)

# the column gives way to one of 0 and 1 for each text of the list, called name=text
def one_hot(name: String, texts: List<&2, String>, t: Table()) -> Res(Table()):
  Category.one_hot(name, texts, t)

# an Int column as text, for numbers that are categories; also a column without any value, which is read as Num
def as_text(+name: String, t: Table()) -> Res(Table()):
  Category.as_text(name, t)

# ---- arrays ----

# a copy of a column of numbers; a missing value is NaN
def floats(name: String, t: Table()) -> Res(With(Array<F32>)):
  Matrix.floats(name, t)

# a copy of an Int column, in two's complement; a missing value is 0x80000000
def ints(+name: String, t: Table()) -> Res(With(Array<U32>)):
  Matrix.ints(name, t)

# the named columns as one array, row after row: row i, column j is at i * (number of names) + j
def matrix(+names: List<&2, String>, t: Table()) -> Res(With(Array<F32>)):
  Matrix.matrix(names, t)

# the first n cells as a column, n being the number of rows: a new one at the end, or in the place of the old one
def put_floats(name: String, n: U32, values: Array<F32>, t: Table()) -> Res(Table()):
  Matrix.put_floats(name, n, values, t)

def put_ints(name: String, n: U32, values: Array<U32>, t: Table()) -> Res(Table()):
  Matrix.put_ints(name, n, values, t)
