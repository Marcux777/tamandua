# reads in.csv, shows it, writes out.csv: the program that tests/compare.py drives
import Base
import ../tamandua.bend as T

def run(args: List<String>) -> IO(Unit):
  match args:
    case Con{_, Con{from, Con{to, _}}}:
      do IO<Unit>:
        t : T.Table() <- IO.try(T.Table(), T.read_csv(from))
        t : T.Table() <- T.show(t)
        t : T.Table() <- IO.try(T.Table(), T.write_csv(to, t))
        IO.pure(Unit, Unit{})
    case _:
      IO.die(Unit, 2, "usage: roundtrip in.csv out.csv")

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    run(args)
