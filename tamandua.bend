# tamandua: tables for machine learning, in pure Bend. This is the whole public interface; src/ is not.
#
#   t : T.Table() <- IO.try(T.Table(), T.read_csv("train.csv"))
#   t : T.Table() <- T.show(t)
#   t : T.Table() <- IO.pass(T.Table(), T.select(["PassengerId", "Survived"], t))
#   t : T.Table() <- IO.try(T.Table(), T.write_csv("submission.csv", t))
#
# A table has one owner: every function that takes one gives it back. What can go wrong comes as the Result of Base,
# which IO.try and IO.pass open, ending the program with the message.
import Base
import ./src/file.bend as File_
import ./src/show.bend as Show
import ./src/table.bend as Tab

def Table() -> Type:
  Tab.Table

# reads a whole file; the types come from all of its rows
def read_csv(+path: String) -> IO(Result<&1, &1, U32 & String, Table()>):
  File_.read(path)

# replaces the file
def write_csv(+path: String, t: Table()) -> IO(Result<&1, &1, U32 & String, Table()>):
  File_.write(path, t)

# the named columns, in the order asked; the others are gone
def select(names: List<&2, String>, t: Table()) -> Result<&1, &1, U32 & String, Table()>:
  Tab.select(names, t)

def show.print(r: Tab.Table & String) -> IO(Table()):
  (t, text) = r
  do IO<Table()>:
    IO.print(text)
    return t

# prints a line for each column: type, missing values and the first values
def show(t: Table()) -> IO(Table()):
  show.print(Show.show(t))
