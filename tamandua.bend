# tamandua: tables for machine learning, in pure Bend. This is the whole public interface; src/ is not.
#
#   t : T.Table() <- IO.try(T.Table(), T.read_csv("train.csv"))
#   t : T.Table() <- IO.pass(T.Table(), T.select(["PassengerId", "Age"], t))
#   t : T.Table() <- T.show(t)
#
# A table has one owner: a function that takes one gives it back, alone or with what was asked of it, With(A). What can
# go wrong comes as a Res, Base's Result, which IO.pass and IO.try open, ending the program with the message.
import Base
import ./src/file.bend as File_
import ./src/style.bend as Style
import ./src/table.bend as Tab

def Table() -> Type:
  Tab.Table

def Res(-A: Type) -> Type:
  Result<&1, &1, U32 & String, A>

# the table, and what was asked of it
def With(-A: Type) -> Type:
  Table() & A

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
