# What is read, shown, chosen and refused, case by case. The rules are those of docs/especificacao.md.
import Base
import ../tamandua.bend as T

def R() -> Type:
  Result<&1, &1, U32 & String, T.Table()>

def PATH() -> String:
  "build/case.csv"

def result(r: R()) -> IO(Unit):
  match r:
    case Fail{Tuple{_, why}}:
      IO.print("  " ++ why)
    case Done{t}:
      do IO<Unit>:
        t : T.Table() <- T.show(t)
        IO.pure(Unit, Unit{})

def written(title: String, r: File & Result<&1, &1, U32 & String, Unit>) -> IO(Unit):
  (f, w) = r
  do IO<Unit>:
    IO.pass(Unit, w)
    File.close(f)
    IO.print("# " ++ title)

# writes the file, reads it, and shows the table or the error
def given_bytes(title: String, bytes: List<&2, U32>) -> IO(Unit):
  do IO<Unit>:
    f : File <- IO.try(File, File.open(PATH(), "w"))
    w : File & Result<&1, &1, U32 & String, Unit> <- File.write_bytes(f, bytes)
    written(title, w)
    r : R() <- T.read_csv(PATH())
    result(r)

def given(title: String, text: String) -> IO(Unit):
  do IO<Unit>:
    f : File <- IO.try(File, File.open(PATH(), "w"))
    w : File & Result<&1, &1, U32 & String, Unit> <- File.write(f, text)
    written(title, w)
    r : R() <- T.read_csv(PATH())
    result(r)

def pick(names: List<&2, String>) -> IO(Unit):
  do IO<Unit>:
    t : T.Table() <- IO.try(T.Table(), T.read_csv(PATH()))
    result(T.select(names, t))

def main() -> IO(Unit):
  do IO<Unit>:
    given("types (T1-T4)",
      "i,n,s,late,id,zero,none\n1,1.5,a,1,1,007,\n-2,2,b,2.5,3000000000,1,NA\n,nan,,,null,2,None\n")
    given("a big integer among decimals is a number (T3)", "x\n3000000000\n0.5\n")
    given("numbers (C6)", "a,b,c,d,e\n.5,5.,1e3,-1E-2,1e+2\n")
    given("not numbers (C6)", "a,b,c,d,e,f\n+5,1e,-,.,1.2.3,5 \n")
    given("a leading zero is text, with decimals too (C6)", "a,b,c\n01.5,0.5,-0\n")
    given("markers in quotes are missing too (C5)", "a,b\n\"NA\",\"\"\n")
    given("quotes (C2)", "a,b\n\"x,y\",\"say \"\"hi\"\"\"\n\"two\nlines\",\"12\"\n")
    given("a quote inside a plain field (C2)", "a,b\n5\" pipe,x\"y\"\n")
    given("line ends and blank lines (C3, C4)", "\n\r\na,b\r\n1,2\r\n\n3,4")
    given("one column (C4)", "a\n1\n\n3\n")
    given("only a header", "a,b\n")
    given("an unnamed column", ",a\n0,x\n")
    given("a long text is cut in the view", "t\nabcdefghijklmnopqrstuvwxyz\nabcdefghijklmnopqrstuvwx\n")
    given_bytes("a byte order mark (C1)", [239, 187, 191, 97, 10, 49, 10])
    given_bytes("a name in Latin-1 (C1)", [97, 231, 227, 111, 10, 49, 10])
    given_bytes("a surrogate in a name (C1)", [237, 160, 128, 10, 49, 10])
    given_bytes("a name past U+10FFFF (C1)", [244, 144, 128, 128, 10, 49, 10])
    given("a return between two quotes (C2)", "a\n\"x\"\r\"y\"\n")
    given("an empty file", "")
    given("a repeated name (C1)", "a,b,a\n1,2,3\n")
    given("multiline header after blanks (C8)", "\n\r\n\"a\nb\",\"a\nb\"\n")
    given_bytes("invalid name after blanks (C8)", [10, 10, 255, 10])
    given("a short row (C4, C8)", "a,b,c\n1,2,3\n\"x\ny\",2,3\n1,2\n")
    given("a long row (C4)", "a,b\n1,2\n1,2,3\n")
    given("text after a quote (C2)", "a,b\n\"x\"y,2\n")
    given("a quote that never closes", "a,b\n1,2\n\"x,2\n3,4\n")
    given("a header that never closes", "\"a,b\n1,2\n")
    IO.print("# a file that does not exist")
    r : R() <- T.read_csv("build/nothing.csv")
    result(r)
    given("columns to choose from", "a,b,c\n1,x,2.5\n")
    IO.print("# chosen, in the order asked (S1)")
    pick(["c", "a"])
    IO.print("# no such column (S1)")
    pick(["a", "z"])
    IO.print("# asked twice (S1)")
    pick(["a", "b", "a"])
    IO.print("# none asked (S1)")
    pick([])
#|# types (T1-T4)
#|3 rows, 7 columns
#|i     Int  1 missing   1  -2  null
#|n     Num  1 missing   1.5  2.0  null
#|s     Str  1 missing   "a"  "b"  null
#|late  Num  1 missing   1.0  2.5  null
#|id    Str  1 missing   "1"  "3000000000"  null
#|zero  Str  0 missing   "007"  "1"  "2"
#|none  Num  3 missing   null  null  null
#|# a big integer among decimals is a number (T3)
#|2 rows, 1 columns
#|x  Num  0 missing   3000000000.0  0.5
#|# numbers (C6)
#|1 rows, 5 columns
#|a  Num  0 missing   0.5
#|b  Num  0 missing   5.0
#|c  Num  0 missing   1000.0
#|d  Num  0 missing   -0.01
#|e  Num  0 missing   100.0
#|# not numbers (C6)
#|1 rows, 6 columns
#|a  Str  0 missing   "+5"
#|b  Str  0 missing   "1e"
#|c  Str  0 missing   "-"
#|d  Str  0 missing   "."
#|e  Str  0 missing   "1.2.3"
#|f  Str  0 missing   "5 "
#|# a leading zero is text, with decimals too (C6)
#|1 rows, 3 columns
#|a  Str  0 missing   "01.5"
#|b  Num  0 missing   0.5
#|c  Int  0 missing   0
#|# markers in quotes are missing too (C5)
#|1 rows, 2 columns
#|a  Num  1 missing   null
#|b  Num  1 missing   null
#|# quotes (C2)
#|2 rows, 2 columns
#|a  Str  0 missing   "x,y"  "two lines"
#|b  Str  0 missing   "say "hi""  "12"
#|# a quote inside a plain field (C2)
#|1 rows, 2 columns
#|a  Str  0 missing   "5" pipe"
#|b  Str  0 missing   "x"y""
#|# line ends and blank lines (C3, C4)
#|2 rows, 2 columns
#|a  Int  0 missing   1  3
#|b  Int  0 missing   2  4
#|# one column (C4)
#|3 rows, 1 columns
#|a  Int  1 missing   1  null  3
#|# only a header
#|0 rows, 2 columns
#|a  Num  0 missing 
#|b  Num  0 missing 
#|# an unnamed column
#|1 rows, 2 columns
#|   Int  0 missing   0
#|a  Str  0 missing   "x"
#|# a long text is cut in the view
#|2 rows, 1 columns
#|t  Str  0 missing   "abcdefghijklmnopqrstuvw…"  "abcdefghijklmnopqrstuvwx"
#|# a byte order mark (C1)
#|1 rows, 1 columns
#|a  Int  0 missing   1
#|# a name in Latin-1 (C1)
#|  build/case.csv: line 1: a column name is not UTF-8
#|# a surrogate in a name (C1)
#|  build/case.csv: line 1: a column name is not UTF-8
#|# a name past U+10FFFF (C1)
#|  build/case.csv: line 1: a column name is not UTF-8
#|# a return between two quotes (C2)
#|  build/case.csv: line 2: text after a closing quote
#|# an empty file
#|  build/case.csv: no header line
#|# a repeated name (C1)
#|  build/case.csv: line 1: two columns have the same name
#|# multiline header after blanks (C8)
#|  build/case.csv: line 3: two columns have the same name
#|# invalid name after blanks (C8)
#|  build/case.csv: line 3: a column name is not UTF-8
#|# a short row (C4, C8)
#|  build/case.csv: line 5: the row has 2 fields and the header 3
#|# a long row (C4)
#|  build/case.csv: line 3: the row has more fields than the header, which has 2
#|# text after a quote (C2)
#|  build/case.csv: line 2: text after a closing quote
#|# a quote that never closes
#|  build/case.csv: line 3: a quoted field opened in this row never closes
#|# a header that never closes
#|  build/case.csv: line 1: a quoted field opened in this row never closes
#|# a file that does not exist
#|  build/nothing.csv: No such file or directory
#|# columns to choose from
#|1 rows, 3 columns
#|a  Int  0 missing   1
#|b  Str  0 missing   "x"
#|c  Num  0 missing   2.5
#|# chosen, in the order asked (S1)
#|1 rows, 2 columns
#|c  Num  0 missing   2.5
#|a  Int  0 missing   1
#|# no such column (S1)
#|  select: no column "z"
#|# asked twice (S1)
#|  select: column "a" asked twice
#|# none asked (S1)
#|  select: no columns asked
