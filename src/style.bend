# How a file separates its fields and writes its decimals (docs/especificacao.md, C10). Pure.
import Base

type Style is Data:
  Style{sep: U32, dec: U32}

def Style.sep(y: Style) -> U32:
  match y:
    case Style{sep, _}:
      sep

def comma() -> Style:
  Style{44, 46}

# bytes that numbers, quotes and line ends need: + - . 0-9 E e " \n \r
def taken(+c: U32) -> Bool:
  Bool.or(U32.is_lt((c - 48 : U32), 10), List.contains(~U32, ~U32.is_eq, [43, 45, 46, 69, 101, 34, 10, 13], c))

def of.if(sep_good: Bool, dec_good: Bool, sep: U32, dec: U32) -> Result<&2, &2, String, Style>:
  match sep_good dec_good:
    case True{} True{}:
      Done{Style{sep, dec}}
    case False{} _:
      Fail{"the separator cannot be a character of numbers, quotes or line ends, nor the decimal, and has to be ASCII"}
    case True{} False{}:
      Fail{"the decimal has to be '.' or ','"}

def of(sep: Char, dec: Char) -> Result<&2, &2, String, Style>:
  match sep dec:
    case Chr{+s} Chr{+d}:
      of.if(Bool.and(U32.is_lt(s, 128), Bool.not(Bool.or(taken(s), U32.is_eq(s, d)))),
        Bool.or(U32.is_eq(d, 46), U32.is_eq(d, 44)), s, d)
