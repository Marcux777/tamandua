# Reads a CSV, shows it, and writes two of its columns as a submission.
#   bend examples/submission.bend -o build/submission && build/submission
import Base
import ../tamandua.bend as T

def main() -> IO(Unit):
  do IO<Unit>:
    t : T.Table() <- IO.try(T.Table(), T.read_csv("examples/passengers.csv"))
    t : T.Table() <- T.show(t)
    t : T.Table() <- IO.pass(T.Table(), T.select(["PassengerId", "Survived"], t))
    t : T.Table() <- IO.try(T.Table(), T.write_csv("build/submission.csv", t))
    IO.print("written: build/submission.csv")
