# The operations at their edges, and what they refuse. The rules are those of docs/especificacao.md.
import Base
import ../tamandua.bend as T
import ../src/matrix.bend as Matrix

def R() -> Type:
  T.Res(T.Table())

def PATH() -> String:
  "build/ops.csv"

def result(r: R()) -> IO(Unit):
  match r:
    case Fail{Tuple{_, why}}:
      IO.print("  " ++ why)
    case Done{t}:
      do IO<Unit>:
        t : T.Table() <- T.show(t)
        IO.pure(Unit, Unit{})

def closed(r: File & Result<&1, &1, U32 & String, Unit>) -> IO(Unit):
  (f, w) = r
  do IO<Unit>:
    IO.pass(Unit, w)
    File.close(f)

def file(text: String) -> IO(Unit):
  do IO<Unit>:
    f : File <- IO.try(File, File.open(PATH(), "w"))
    w : File & Result<&1, &1, U32 & String, Unit> <- File.write(f, text)
    closed(w)

def table(text: String) -> IO(T.Table()):
  do IO<T.Table()>:
    file(text)
    IO.try(T.Table(), T.read_csv(PATH()))

# an empty title goes on with the case before
def titled(title: String) -> IO(Unit):
  match title:
    case SNil{}:
      IO.print("")
    case title:
      IO.print("\n# " ++ title)

def given(title: String, text: String, op: T.Table() -> R()) -> IO(Unit):
  do IO<Unit>:
    t : T.Table() <- table(text)
    titled(title)
    result(op(t))

def read(r: File & Result<&1, &1, U32 & String, String>) -> IO(Unit):
  (f, s) = r
  do IO<Unit>:
    s : String <- IO.pass(String, s)
    File.close(f)
    IO.print("\n# written with ; and a decimal comma (C10)\n" ++ s)

# the table, with what was answered as a comment
def told(r: T.With(String)) -> IO(R()):
  (t, s) = r
  do IO<R()>:
    IO.print("  answer: " ++ s)
    return Done{t}

def answer(r: T.Res(T.With(String))) -> IO(Unit):
  match r:
    case Fail{Tuple{_, why}}:
      IO.print("  " ++ why)
    case Done{a}:
      do IO<Unit>:
        b : R() <- told(a)
        IO.pure(Unit, Unit{})

def asked(title: String, text: String, op: T.Table() -> T.Res(T.With(String))) -> IO(Unit):
  do IO<Unit>:
    t : T.Table() <- table(text)
    titled(title)
    answer(op(t))

def joined(r: T.With(List<&2, String>)) -> T.With(String):
  (t, xs) = r
  (t, String.join(xs, " | "))

def list(r: T.Res(T.With(List<&2, String>))) -> T.Res(T.With(String)):
  match r:
    case Fail{e}:
      Fail{e}
    case Done{a}:
      Done{joined(a)}

# ---- arrays ----

def shown(n: Nat, +i: U32, s: String, r: Array<F32> & F32) -> String:
  match n r:
    case 0n _:
      s
    case 1n+p Tuple{xs, x}:
      +j = U32.inc(i)
      shown(p, j, s ++ " " ++ F32.show(x), Array.get(F32, xs, j))

def first(n: Nat, r: T.With(Array<F32>)) -> T.With(String):
  (t, xs) = r
  (t, shown(n, 0, "", Array.get(F32, xs, 0)))

def floats(n: Nat, r: T.Res(T.With(Array<F32>))) -> T.Res(T.With(String)):
  match r:
    case Fail{e}:
      Fail{e}
    case Done{a}:
      Done{first(n, a)}

def half(x: F32) -> F32:
  (x * 0.5 : F32)

def halved.put(r: T.With(Array<F32>)) -> R():
  (t, xs) = r
  T.put_floats("half", 3, Array.map(~F32, ~F32, ~half, xs), t)

def halved(r: T.Res(T.With(Array<F32>))) -> R():
  match r:
    case Fail{e}:
      Fail{e}
    case Done{a}:
      halved.put(a)

def PEOPLE() -> String:
  "id,age,fare,port\n1,22,7.25,S\n2,,71.5,C\n3,35,,\n4,22,8,S\n"

def main() -> IO(Unit):
  do IO<Unit>:
    given("a missing value is not less, nor not less (F3)", PEOPLE(), t => T.filter(T.lt("age", "30"), t))
    given("", PEOPLE(), t => T.filter(T.negate(T.lt("age", "30")), t))
    given("unknown or true is true (F3)", PEOPLE(), t => T.filter(T.either(T.lt("age", "30"), T.eq("port", "C")), t))
    given("no row is left", PEOPLE(), t => T.filter(T.both(T.missing("age"), T.missing("port")), t))
    given("a text that is nowhere in the table", PEOPLE(), t => T.filter(T.negate(T.one_of("port", ["Q", "C"])), t))
    given("the ends of Int (F4)", "x\n2147483647\n-2147483647\n0\n", t => T.filter(T.lt("x", "2147483648"), t))
    given("", "x\n2147483647\n-2147483647\n0\n", t => T.filter(T.gt("x", "-2147483648"), t))
    given("", "x\n2147483647\n-2147483647\n0\n", t => T.filter(T.ge("x", "2147483648"), t))
    given("an Int against a limit with decimals (F4)", "x\n-2\n-1\n0\n1\n", t => T.filter(T.ge("x", "-1.5"), t))
    given("a limit closer to an integer than any F32 (F4)", "x\n17\n18\n19\n", t => T.filter(T.gt("x", "17.9999999"), t))
    given("", "x\n16777216\n16777217\n16777218\n", t => T.filter(T.le("x", "16777217.5"), t))
    given("", "x\n-18\n-17\n0\n", t => T.filter(T.lt("x", "-0.00179999999e4"), t))
    given("", "x\n-18\n-17\n0\n", t => T.filter(T.lt("x", "1e-400"), t))
    given("one_of nothing (F5)", PEOPLE(), t => T.filter(T.one_of("port", []), t))
    given("the two zeros are equal (F4)", "x\n-0.0\n0.0\n0.5\n", t => T.filter(T.eq("x", "0"), t))
    given("", "x\n-0.0\n0.0\n0.5\n", t => T.filter(T.eq("x", "-0.0"), t))
    given("what filter refuses", PEOPLE(), t => T.filter(T.lt("port", "S"), t))
    given("", PEOPLE(), t => T.filter(T.lt("age", "old"), t))
    given("", PEOPLE(), t => T.filter(T.eq("age", "NA"), t))
    given("", PEOPLE(), t => T.filter(T.eq("age", "22.5"), t))
    given("", PEOPLE(), t => T.filter(T.both(T.lt("age", "1"), T.missing("Age")), t))
    given("fill (M1)", PEOPLE(), t => T.fill("age", "30", t))
    given("an Int column filled with decimals becomes Num (M1)", PEOPLE(), t => T.fill("age", "29.5", t))
    given("a text that was not in the table", PEOPLE(), t => T.fill("port", "Q", t))
    given("what fill refuses", PEOPLE(), t => T.fill("age", "x", t))
    given("", PEOPLE(), t => T.fill("age", "3000000000", t))
    given("", PEOPLE(), t => T.fill("port", "", t))
    given("", PEOPLE(), t => T.fill("ports", "S", t))
    asked("mean and median (M2, M3)", PEOPLE(), t => T.mean("fare", t))
    asked("", PEOPLE(), t => T.median("age", t))
    asked("", PEOPLE(), t => T.median("fare", t))
    asked("between two integers", "x\n-3\n-2\n", t => T.median("x", t))
    asked("", "x\n2147483647\n-2147483647\n", t => T.median("x", t))
    asked("", "x\n2147483647\n2147483646\n", t => T.median("x", t))
    asked("negative numbers have their order", "x\n-0.5\n-7.5\n3\n-2.5\n1e9\n", t => T.median("x", t))
    asked("", PEOPLE(), t => T.median("port", t))
    asked("", "x,y\n,1\nNA,2\n", t => T.mean("x", t))
    asked("the mean of integers that do not fit in an F32 (M2)", "x\n2147483647\n-2147483645\n16777217\n", t =>
      T.mean("x", t))
    asked("a sum that is past every F32 (M2)", "x\n3.4e38\n3.4e38\n3.4e38\n", t => T.mean("x", t))
    asked("", "x\n3.4028234e38\n9e30\n9e30\n9e30\n", t => T.mean("x", t))
    asked("", "x\n3.4e38\n3.4e38\n", t => T.median("x", t))
    asked("the smallest F32 (M2)", "x\n1e-45\n", t => T.median("x", t))
    asked("infinity (M2)", "x\n1e39\n1\n2\n", t => T.mean("x", t))
    asked("", "x\n1e39\n-1e39\n", t => T.mean("x", t))
    asked("", "x\n1e39\n-1e39\n", t => T.median("x", t))
    asked("what they refuse", "x\n1e39\n", t => T.most("x", t))
    asked("most, and the smaller text on a tie (K2)", PEOPLE(), t => T.most("port", t))
    asked("", "a\nz\nb\nb\nz\n", t => T.most("a", t))
    asked("", PEOPLE(), t => T.most("age", t))
    asked("categories, in order (K1)", "a\nz\nB\nab\nç\na\nz\n", t => list(T.categories("a", t)))
    asked("", "a,b\n,1\nNA,2\n", t => list(T.categories("a", t)))
    given("encode, with a text that is not in the list (K3)", PEOPLE(), t => T.encode("port", ["S", "Q"], t))
    given("one_hot: missing is 0 in all (K4)", PEOPLE(), t => T.one_hot("port", ["S", "C"], t))
    given("what they refuse", PEOPLE(), t => T.encode("port", [], t))
    given("", PEOPLE(), t => T.encode("port", ["S", "C", "S"], t))
    given("", PEOPLE(), t => T.encode("port", ["S", "NA"], t))
    given("", PEOPLE(), t => T.encode("age", ["22"], t))
    given("", "a,a=x\nx,1\n", t => T.one_hot("a", ["y", "x"], t))
    given("numbers as categories (K5)", PEOPLE(), t => T.as_text("age", t))
    given("", PEOPLE(), t => T.as_text("fare", t))
    given("a column without values as text (K5)", "a,b\n,1\nNA,2\n", t => T.as_text("a", t))
    given("", "a,b\n,1\n2.5,2\n", t => T.as_text("a", t))
    asked("a matrix, row after row (A2)", PEOPLE(), t => floats(8n, T.matrix(["age", "id"], t)))
    asked("", PEOPLE(), t => floats(0n, T.matrix(["id", "port"], t)))
    asked("", PEOPLE(), t => floats(0n, T.matrix([], t)))
    given("a column from an array (A3)", "x\n1\n2\n\n", t => halved(T.floats("x", t)))
    given("in the place of another", "half,x\na,1\nb,2\nc,3\n", t => halved(T.floats("x", t)))
    given("the wrong number of values (A3)", PEOPLE(), t => halved(T.floats("id", t)))
    given("too few slots (A3)", "x\n1\n2\n3\n", t => T.put_ints("a", 3, [0 : U32*2n], t))
    given("", "x\n1\n2\n3\n", t => T.put_floats("a", 3, [0.0 : F32*2n], t))
    given("extra slots (A4)", "x\n1\n2\n3\n", t => T.put_ints("a", 3, [7 : U32*4n], t))
    IO.print("# capacity at and above 2^31, depth at the limit (A2)")
    IO.print(U32.show(Bool.to_u32(Matrix.fits(1048576, 2048))) ++ " " ++
      U32.show(Bool.to_u32(Matrix.fits(1048577, 2048))) ++ " " ++ Nat.show(Matrix.depth(2147483648)))
    given("invalid fill even without missing values (M1)", "x\n1\n", t => T.fill("x", "oops", t))
    given("drop (S3)", PEOPLE(), t => T.drop(["fare", "id"], t))
    given("", PEOPLE(), t => T.drop(["id", "Id"], t))
    given("", "a,b\n1,2\n", t => T.drop(["a", "b"], t))
    IO.print("\n# read with ; and a decimal comma (C10)")
    file("id;v\n1;2,5\n2;-0,125\n")
    r : R() <- T.read_as(';', ',', PATH())
    result(r)
    t : T.Table() <- table("a,b\n1.5,\"x;y\"\n2,z\n")
    t : T.Table() <- IO.try(T.Table(), T.write_as(';', ',', PATH(), t))
    f : File <- IO.try(File, File.open(PATH(), "r"))
    r : File & Result<&1, &1, U32 & String, String> <- File.read(f, 100)
    read(r)
    IO.print("\n# what read_as refuses")
    r : R() <- T.read_as(',', ',', PATH())
    result(r)
    r : R() <- T.read_as('e', '.', PATH())
    result(r)
    r : R() <- T.read_as(';', ':', PATH())
    result(r)
#|
#|# a missing value is not less, nor not less (F3)
#|2 rows, 4 columns
#|id    Int  0 missing   1  4
#|age   Int  0 missing   22  22
#|fare  Num  0 missing   7.25  8.0
#|port  Str  0 missing   "S"  "S"
#|
#|1 rows, 4 columns
#|id    Int  0 missing   3
#|age   Int  0 missing   35
#|fare  Num  1 missing   null
#|port  Str  1 missing   null
#|
#|# unknown or true is true (F3)
#|3 rows, 4 columns
#|id    Int  0 missing   1  2  4
#|age   Int  1 missing   22  null  22
#|fare  Num  0 missing   7.25  71.5  8.0
#|port  Str  0 missing   "S"  "C"  "S"
#|
#|# no row is left
#|0 rows, 4 columns
#|id    Int  0 missing 
#|age   Int  0 missing 
#|fare  Num  0 missing 
#|port  Str  0 missing 
#|
#|# a text that is nowhere in the table
#|2 rows, 4 columns
#|id    Int  0 missing   1  4
#|age   Int  0 missing   22  22
#|fare  Num  0 missing   7.25  8.0
#|port  Str  0 missing   "S"  "S"
#|
#|# the ends of Int (F4)
#|3 rows, 1 columns
#|x  Int  0 missing   2147483647  -2147483647  0
#|
#|3 rows, 1 columns
#|x  Int  0 missing   2147483647  -2147483647  0
#|
#|0 rows, 1 columns
#|x  Int  0 missing 
#|
#|# an Int against a limit with decimals (F4)
#|3 rows, 1 columns
#|x  Int  0 missing   -1  0  1
#|
#|# a limit closer to an integer than any F32 (F4)
#|2 rows, 1 columns
#|x  Int  0 missing   18  19
#|
#|2 rows, 1 columns
#|x  Int  0 missing   16777216  16777217
#|
#|1 rows, 1 columns
#|x  Int  0 missing   -18
#|
#|3 rows, 1 columns
#|x  Int  0 missing   -18  -17  0
#|
#|# one_of nothing (F5)
#|0 rows, 4 columns
#|id    Int  0 missing 
#|age   Int  0 missing 
#|fare  Num  0 missing 
#|port  Str  0 missing 
#|
#|# the two zeros are equal (F4)
#|2 rows, 1 columns
#|x  Num  0 missing   -0.0  0.0
#|
#|2 rows, 1 columns
#|x  Num  0 missing   -0.0  0.0
#|
#|# what filter refuses
#|  filter: column "port" is text, which only eq and one_of compare
#|
#|  filter: column "age": "old" is not a number, as the column is
#|
#|  filter: column "age": "NA" stands for a missing value, not for a value
#|
#|  filter: column "age": "22.5" does not fit in a column of type Int
#|
#|  filter: no column "Age"
#|
#|# fill (M1)
#|4 rows, 4 columns
#|id    Int  0 missing   1  2  3  4
#|age   Int  0 missing   22  30  35  22
#|fare  Num  1 missing   7.25  71.5  null  8.0
#|port  Str  1 missing   "S"  "C"  null  "S"
#|
#|# an Int column filled with decimals becomes Num (M1)
#|4 rows, 4 columns
#|id    Int  0 missing   1  2  3  4
#|age   Num  0 missing   22.0  29.5  35.0  22.0
#|fare  Num  1 missing   7.25  71.5  null  8.0
#|port  Str  1 missing   "S"  "C"  null  "S"
#|
#|# a text that was not in the table
#|4 rows, 4 columns
#|id    Int  0 missing   1  2  3  4
#|age   Int  1 missing   22  null  35  22
#|fare  Num  1 missing   7.25  71.5  null  8.0
#|port  Str  0 missing   "S"  "C"  "Q"  "S"
#|
#|# what fill refuses
#|  fill: column "age": "x" is not a number, as the column is
#|
#|  fill: column "age": "3000000000" does not fit in a column of type Int
#|
#|  fill: column "port": "" stands for a missing value, not for a value
#|
#|  fill: no column "ports"
#|
#|# mean and median (M2, M3)
#|  answer: 28.916666
#|
#|  answer: 22
#|
#|  answer: 8.0
#|
#|# between two integers
#|  answer: -2.5
#|
#|  answer: 0
#|
#|  answer: 2147483646.5
#|
#|# negative numbers have their order
#|  answer: -0.5
#|
#|  median: column "port" is text
#|
#|  mean: column "x" has no mean: no values, or infinities of both signs
#|
#|# the mean of integers that do not fit in an F32 (M2)
#|  answer: 5592406.5
#|
#|# a sum that is past every F32 (M2)
#|  answer: 3.4e+38
#|
#|  answer: 8.507059e+37
#|
#|  answer: 3.4e+38
#|
#|# the smallest F32 (M2)
#|  answer: 1.0e-45
#|
#|# infinity (M2)
#|  answer: 1e39
#|
#|  mean: column "x" has no mean: no values, or infinities of both signs
#|
#|  median: column "x" has no median: no values, or infinities of both signs
#|
#|# what they refuse
#|  most: column "x" is Num, not text; as_text makes it text if it has no values
#|
#|# most, and the smaller text on a tie (K2)
#|  answer: S
#|
#|  answer: b
#|
#|  most: column "age" is Int; as_text makes it text
#|
#|# categories, in order (K1)
#|  answer: B | a | ab | z | ç
#|
#|  categories: column "a" is Num, not text; as_text makes it text if it has no values
#|
#|# encode, with a text that is not in the list (K3)
#|4 rows, 4 columns
#|id    Int  0 missing   1  2  3  4
#|age   Int  1 missing   22  null  35  22
#|fare  Num  1 missing   7.25  71.5  null  8.0
#|port  Int  2 missing   0  null  null  0
#|
#|# one_hot: missing is 0 in all (K4)
#|4 rows, 5 columns
#|id      Int  0 missing   1  2  3  4
#|age     Int  1 missing   22  null  35  22
#|fare    Num  1 missing   7.25  71.5  null  8.0
#|port=S  Int  0 missing   1  0  0  1
#|port=C  Int  0 missing   0  1  0  0
#|
#|# what they refuse
#|  encode: no categories given
#|
#|  encode: category "S" given twice
#|
#|  encode: category "NA" stands for a missing value, not for a value
#|
#|  encode: column "age" is Int; as_text makes it text
#|
#|  one_hot: two columns would be called "a=x"
#|
#|# numbers as categories (K5)
#|4 rows, 4 columns
#|id    Int  0 missing   1  2  3  4
#|age   Str  1 missing   "22"  null  "35"  "22"
#|fare  Num  1 missing   7.25  71.5  null  8.0
#|port  Str  1 missing   "S"  "C"  null  "S"
#|
#|  as_text: column "fare" is Num; only Int has one way to be written
#|
#|# a column without values as text (K5)
#|2 rows, 2 columns
#|a  Str  2 missing   null  null
#|b  Int  0 missing   1  2
#|
#|  as_text: column "a" is Num; only Int has one way to be written
#|
#|# a matrix, row after row (A2)
#|  answer:  22 1 nan 2 35 3 22 4
#|
#|  matrix: column "port" is text; encode or one_hot makes it a number
#|
#|  matrix: no columns asked
#|
#|# a column from an array (A3)
#|3 rows, 2 columns
#|x     Int  1 missing   1  2  null
#|half  Num  1 missing   0.5  1.0  null
#|
#|# in the place of another
#|3 rows, 2 columns
#|half  Num  0 missing   0.5  1.0  1.5
#|x     Int  0 missing   1  2  3
#|
#|# the wrong number of values (A3)
#|  put_floats: column "half": the number of values is not the number of rows
#|
#|# too few slots (A3)
#|  put_ints: column "a": the array has too few cells
#|
#|  put_floats: column "a": the array has too few cells
#|
#|# extra slots (A4)
#|3 rows, 2 columns
#|x  Int  0 missing   1  2  3
#|a  Int  0 missing   7  7  7
#|# capacity at and above 2^31, depth at the limit (A2)
#|1 0 31
#|
#|# invalid fill even without missing values (M1)
#|  fill: column "x": "oops" is not a number, as the column is
#|
#|# drop (S3)
#|4 rows, 2 columns
#|age   Int  1 missing   22  null  35  22
#|port  Str  1 missing   "S"  "C"  null  "S"
#|
#|  drop: no column "Id"
#|
#|  drop: no column would be left
#|
#|# read with ; and a decimal comma (C10)
#|2 rows, 2 columns
#|id  Int  0 missing   1  2
#|v   Num  0 missing   2.5  -0.125
#|
#|# written with ; and a decimal comma (C10)
#|a;b
#|1,5;"x;y"
#|2,0;z
#|
#|
#|# what read_as refuses
#|  read_as: the separator cannot be a character of numbers, quotes or line ends, nor the decimal, and has to be ASCII
#|  read_as: the separator cannot be a character of numbers, quotes or line ends, nor the decimal, and has to be ASCII
#|  read_as: the decimal has to be '.' or ','
