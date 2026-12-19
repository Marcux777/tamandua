# Applies operations given in the command line: the program that tests/compare_ops.py drives.
#   apply in.csv out.csv SEP DEC [OP NAME VALUE]...
# Conditions are given in postfix order and `keep` filters by the one made. Lists are separated by |.
import Base
import ../tamandua.bend as T

type State is Type:
  State{table: T.Table(), conds: List<&2, T.Cond()>}

def given(r: T.Res(T.Table())) -> IO(State):
  do IO<State>:
    t : T.Table() <- IO.pass(T.Table(), r)
    return State{t, []}

# the answer goes into the same column
def filled(+name: String, r: T.With(String)) -> IO(State):
  (t, value) = r
  given(T.fill(name, value, t))

def encoded(+name: String, r: T.With(List<&2, String>)) -> IO(State):
  (t, texts) = r
  given(T.encode(name, texts, t))

def hot(+name: String, r: T.With(List<&2, String>)) -> IO(State):
  (t, texts) = r
  given(T.one_hot(name, texts, t))

def floated(name: String, xs: Array<F32>, r: T.With(U32)) -> IO(State):
  (t, n) = r
  given(T.put_floats(name, n, xs, t))

def counted_f32(name: String, r: T.With(Array<F32>)) -> IO(State):
  (t, xs) = r
  floated(name, xs, T.rows(t))

def inted(name: String, xs: Array<U32>, r: T.With(U32)) -> IO(State):
  (t, n) = r
  given(T.put_ints(name, n, xs, t))

def counted_u32(name: String, r: T.With(Array<U32>)) -> IO(State):
  (t, xs) = r
  inted(name, xs, T.rows(t))

def joined(all: Bool, t: T.Table(), conds: List<&2, T.Cond()>) -> State:
  match all conds:
    case True{} Con{b, Con{a, u}}:
      State{t, T.both(a, b) <> u}
    case False{} Con{b, Con{a, u}}:
      State{t, T.either(a, b) <> u}
    case _ u:
      State{t, u}

def negated(t: T.Table(), conds: List<&2, T.Cond()>) -> State:
  match conds:
    case Con{a, u}:
      State{t, T.negate(a) <> u}
    case u:
      State{t, u}

def kept(t: T.Table(), conds: List<&2, T.Cond()>) -> IO(State):
  match conds:
    case Con{c, _}:
      given(T.filter(c, t))
    case Nil{}:
      IO.die(State, 2, "keep without a condition")

def step(op: String, +name: String, value: String, s: State) -> IO(State):
  match op s:
    case "lt" State{t, cs}:
      IO.pure(State, State{t, T.lt(name, value) <> cs})
    case "le" State{t, cs}:
      IO.pure(State, State{t, T.le(name, value) <> cs})
    case "gt" State{t, cs}:
      IO.pure(State, State{t, T.gt(name, value) <> cs})
    case "ge" State{t, cs}:
      IO.pure(State, State{t, T.ge(name, value) <> cs})
    case "eq" State{t, cs}:
      IO.pure(State, State{t, T.eq(name, value) <> cs})
    case "one_of" State{t, cs}:
      IO.pure(State, State{t, T.one_of(name, String.split(value, '|')) <> cs})
    case "missing" State{t, cs}:
      IO.pure(State, State{t, T.missing(name) <> cs})
    case "negate" State{t, cs}:
      IO.pure(State, negated(t, cs))
    case "both" State{t, cs}:
      IO.pure(State, joined(True{}, t, cs))
    case "either" State{t, cs}:
      IO.pure(State, joined(False{}, t, cs))
    case "keep" State{t, cs}:
      kept(t, cs)
    case "select" State{t, _}:
      given(T.select(String.split(value, '|'), t))
    case "drop" State{t, _}:
      given(T.drop(String.split(value, '|'), t))
    case "fill" State{t, _}:
      given(T.fill(name, value, t))
    case "mean" State{t, _}:
      do IO<State>:
        r : T.With(String) <- IO.pass(T.With(String), T.mean(name, t))
        filled(name, r)
    case "median" State{t, _}:
      do IO<State>:
        r : T.With(String) <- IO.pass(T.With(String), T.median(name, t))
        filled(name, r)
    case "most" State{t, _}:
      do IO<State>:
        r : T.With(String) <- IO.pass(T.With(String), T.most(name, t))
        filled(name, r)
    case "categories" State{t, _}:
      do IO<State>:
        r : T.With(List<&2, String>) <- IO.pass(T.With(List<&2, String>), T.categories(name, t))
        encoded(name, r)
    case "encode" State{t, _}:
      given(T.encode(name, String.split(value, '|'), t))
    case "hot" State{t, _}:
      do IO<State>:
        r : T.With(List<&2, String>) <- IO.pass(T.With(List<&2, String>), T.categories(name, t))
        hot(name, r)
    case "one_hot" State{t, _}:
      given(T.one_hot(name, String.split(value, '|'), t))
    case "as_text" State{t, _}:
      given(T.as_text(name, t))
    case "floats" State{t, _}:
      do IO<State>:
        r : T.With(Array<F32>) <- IO.pass(T.With(Array<F32>), T.floats(name, t))
        counted_f32(value, r)
    case "ints" State{t, _}:
      do IO<State>:
        r : T.With(Array<U32>) <- IO.pass(T.With(Array<U32>), T.ints(name, t))
        counted_u32(value, r)
    case "matrix" State{t, _}:
      # the first cells of the matrix become a column: enough to see its order
      do IO<State>:
        r : T.With(Array<F32>) <- IO.pass(T.With(Array<F32>), T.matrix(String.split(value, '|'), t))
        counted_f32(name, r)
    case _ _:
      IO.die(State, 2, "unknown operation")

def steps(ops: List<String>, s: State) -> IO(State):
  match ops:
    case Con{op, Con{name, Con{value, t}}}:
      do IO<State>:
        r : State <- step(op, name, value, s)
        steps(t, r)
    case _:
      IO.pure(State, s)

def first(s: String) -> Char:
  match s:
    case SCon{c, _}:
      c
    case SNil{}:
      ' '

def finish(+sep: Char, +dec: Char, to: String, s: State) -> IO(Unit):
  match s:
    case State{t, _}:
      do IO<Unit>:
        t : T.Table() <- T.show(t)
        t : T.Table() <- IO.try(T.Table(), T.write_as(sep, dec, to, t))
        IO.pure(Unit, Unit{})

def go(+sep: Char, +dec: Char, from: String, to: String, ops: List<String>) -> IO(Unit):
  do IO<Unit>:
    t : T.Table() <- IO.try(T.Table(), T.read_as(sep, dec, from))
    s : State <- steps(ops, State{t, []})
    finish(sep, dec, to, s)

def run(args: List<String>) -> IO(Unit):
  match args:
    case Con{_, Con{from, Con{to, Con{sep, Con{dec, ops}}}}}:
      go(first(sep), first(dec), from, to, ops)
    case _:
      IO.die(Unit, 2, "usage: apply in.csv out.csv SEP DEC [OP NAME VALUE]...")

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    run(args)
