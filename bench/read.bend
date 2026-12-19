# reads the file given and counts nothing: the time is the reading
import Base
import ../tamandua.bend as T

def run(args: List<String>) -> IO(Unit):
  match args:
    case Con{_, Con{path, _}}:
      do IO<Unit>:
        t : T.Table() <- IO.try(T.Table(), T.read_csv(path))
        IO.pure(Unit, Unit{})
    case _:
      IO.die(Unit, 2, "usage: read file.csv")

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    run(args)
