# What can be wrong with a CSV file. It stays data until it is shown: building text inside the reading would keep the
# compiler from turning its loops into plain C.
import Base

type Why is Data:
  NoHeader{}
  SameName{}
  NotUtf8{}
  AfterQuote{}
  NeverCloses{}
  Fewer{has: U32, wants: U32}
  More{wants: U32}
  TooBig{}

# the line it happened on; 0 is the file as a whole
type Err is Data:
  Err{line: U32, why: Why}

def Why.show(w: Why) -> String:
  match w:
    case NoHeader{}:
      "no header line"
    case SameName{}:
      "two columns have the same name"
    case NotUtf8{}:
      "a column name is not UTF-8"
    case AfterQuote{}:
      "text after a closing quote"
    case NeverCloses{}:
      "a quoted field opened in this row never closes"
    case Fewer{has, wants}:
      "the row has " ++ U32.show(has) ++ " fields and the header " ++ U32.show(wants)
    case More{wants}:
      "the row has more fields than the header, which has " ++ U32.show(wants)
    case TooBig{}:
      "more than 2^31 rows, or bytes of distinct text, or bytes in a row"

def show.at(+line: U32, why: String) -> String:
  match line:
    case 0:
      why
    case _:
      "line " ++ U32.show(line) ++ ": " ++ why

def show(e: Err) -> String:
  match e:
    case Err{line, why}:
      show.at(line, Why.show(why))
