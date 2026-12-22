# Run from the repository root with Bend 2.
import Base
import ../tamandua.bend as T

def main() -> IO(Unit):
  do IO<Unit>:
    t : T.Table() <- IO.try(T.Table(), T.read_as(';', ',', "examples/decimal-comma.csv"))
    t : T.Table() <- T.show(t)
    IO.pure(Unit, Unit{})
