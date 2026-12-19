# From two CSVs to the matrix of a model. What is learned from the training table is applied to both.
#   bend examples/features.bend -o build/features && build/features
import Base
import ../tamandua.bend as T

# the same steps for both tables, with what the training one taught
def prepare(+age: String, +fare: String, +tickets: List<&2, String>, t: T.Table()) -> IO(T.Table()):
  do IO<T.Table()>:
    t : T.Table() <- IO.pass(T.Table(), T.fill("Age", age, t))
    t : T.Table() <- IO.pass(T.Table(), T.fill("Fare", fare, t))
    IO.pass(T.Table(), T.one_hot("Ticket", tickets, t))

def columns(tickets: List<&2, String>) -> List<&2, String>:
  match tickets:
    case Nil{}:
      ["Age", "Fare"]
    case Con{x, t}:
      ("Ticket=" ++ x) <> columns(t)

def row(n: Nat, +i: U32, s: String, r: Array<F32> & F32) -> String:
  match n r:
    case 0n _:
      s
    case 1n+p Tuple{xs, x}:
      +j = U32.inc(i)
      row(p, j, s ++ "  " ++ F32.show(x), Array.get(F32, xs, j))

def main() -> IO(Unit):
  do IO<Unit>:
    train : T.Table() <- IO.try(T.Table(), T.read_csv("examples/passengers.csv"))
    test : T.Table() <- IO.try(T.Table(), T.read_csv("examples/passengers_test.csv"))
    train : T.Table() <- IO.pass(T.Table(), T.filter(T.negate(T.missing("Fare")), train))
    T.use(String, Unit, T.median("Age", train), train => +age =>
      T.use(String, Unit, T.mean("Fare", train), train => +fare =>
        T.use(List<&2, String>, Unit, T.categories("Ticket", train), train => +tickets =>
          do IO<Unit>:
            train : T.Table() <- prepare(age, fare, tickets, train)
            test : T.Table() <- prepare(age, fare, tickets, test)
            train : T.Table() <- T.show(train)
            test : T.Table() <- T.show(test)
            T.use(Array<F32>, Unit, T.matrix(columns(tickets), test), test => xs =>
              IO.print("first row of the test matrix:" ++ row(5n, 0, "", Array.get(F32, xs, 0)))))))
