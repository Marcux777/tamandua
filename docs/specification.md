# Tamandua 0.2 specification

**English** · [Português (Brasil)](especificacao.md) · [Home](../README.md)

Tamandua prepares tabular data for machine learning in pure Bend. This is the English translation of the
[Portuguese specification](especificacao.md), the reference for behavior. Update the specification before
changing behavior. Tests refer to rules by ID, such as T1 and C4.

## Scope

Tamandua reads and previews CSV files, selects columns, filters rows, fills missing values, encodes categories,
exports arrays and writes CSV files. Grouping and joins are planned. SQL, lazy plans, query optimization,
dates and processing datasets larger than memory are outside the current scope.

## Column types

| Type | Representation | Missing value |
|---|---|---|
| `Int` | Integer from −2147483647 to 2147483647 | `0x80000000` |
| `Num` | `F32` | NaN |
| `Str` | String ID in the table dictionary | `0xFFFFFFFF` |

- **T1.** Type inference examines **every row**.
- **T2.** Any text makes the column `Str`. Otherwise, a decimal point or exponent makes it `Num`.
  Integers alone give `Int`, subject to T3. An entirely missing column is `Num`.
- **T3.** In an integer-only column, a value outside the `Int` range makes the whole column `Str`.
  Such values often represent identifiers. Leading zeros (`007`) also indicate text. Preserve the original
  text and all its digits.
- **T4.** In a `Num` column, round integers above 2^24 to the nearest `F32`.

## Reading CSV

- **C1.** The first nonblank row contains column names. Reject duplicate names and invalid UTF-8 in names.
  Ignore an initial UTF-8 BOM. Store text in data rows byte for byte without conversion.
- **C2.** The default delimiter is a comma, subject to C10. Quoted fields may contain delimiters, line breaks
  and doubled quotes (`""`). Only a delimiter or the end of the record may follow a closing quote.
  Treat a quote inside an unquoted field as an ordinary character.
- **C3.** Both `\n` and `\r\n` end a line. Ignore `\r` outside quotes. The last line may omit its final `\n`.
- **C4.** Reject any row with more or fewer fields than the header. Skip blank lines except in a single-column
  file, where a blank line represents a missing value.
- **C5.** An empty field, `NA`, `N/A`, `NaN`, `nan`, `null`, `NULL` and `None` are missing, quoted or unquoted.
- **C6.** Numbers follow `-?digits[.digits][e[+-]digits]`. Also accept `5.` and `.5`. Surrounding whitespace
  or redundant leading zeros (`007`, `01.5`) make the field text.
- **C7.** Read the entire decimal and round once to the nearest `F32`, breaking ties toward the even significand.
  This also applies to T4, function arguments, filters and fills. Combine the decimal point position with the
  exponent before limiting the scale. Preserve subnormals. Magnitudes at or below `2^-150` give zero.
  Magnitudes at or above `2^128 − 2^103` give infinity. Preserve the sign. Both zeros compare equal in a table.
- **C8.** Stop reading at the first error. Report the file and the reason. For data errors, report the physical
  line number starting at 1. For duplicate or invalid names, identify the first line of the header, even after
  blank lines or when the header spans multiple lines. File-wide errors such as a missing header have no line.
- **C9.** The file must be smaller than 4 GiB. The row count, the number of bytes of distinct text and the
  number of bytes in a row must each be below 2^31. Reject inputs that exceed these limits.
- **C10.** `read_as` and `write_as` set the field delimiter and decimal separator. The delimiter must be an
  ASCII byte distinct from the decimal separator and cannot be part of a number, quote or line ending.
  The decimal separator is `.` or `,`. There is no thousands separator. `1.234,56` is text.
  Choosing the wrong delimiter can produce a one-column table that you can inspect with `show`.

## Values passed to functions

- **V1.** Write values as they would appear in a CSV with a decimal point, such as `"18"`, `"-2.5"` and `"S"`.
  Parse them according to C5–C7. Reject missing markers as arguments where a value is required.
- **V2.** A value incompatible with the column type must raise an error, even if the result would be empty.

## Columns

- **S1.** `select` returns columns in the requested order. Reject unknown names, duplicate requests and empty lists.
- **S2.** `show` prints one line per column with its name, type, missing count and first five values. Truncate
  text longer than 24 characters and display control characters as spaces.
- **S3.** `drop` removes the requested columns and preserves the order of the rest. Apply the errors from S1
  and reject requests that remove every column.
- **S4.** Column names must be unique within a table.

## Filtering

- **F1.** `filter` keeps rows where the condition is true, preserving their order.
- **F2.** Numeric columns support `lt`, `le`, `gt` and `ge`. All columns support `eq`, `one_of` and `missing`.
  Combine conditions with `negate`, `both` and `either`.
- **F3.** A comparison involving a missing value is unknown. Applying `negate` leaves it unknown. With one unknown
  operand, `both` is false if the other is false, and `either` is true if the other is true. All other such
  combinations are unknown. Drop rows where the condition is unknown.
- **F4.** Comparisons on `Int` columns are exact for both the integer and the bound, which may contain decimals
  and any number of digits (`"17.9999999"`). For `eq` and `one_of`, use integer notation (`"18"` rather than
  `"18.0"`). On `Num` columns, round the argument to the nearest `F32` before comparing, as for column values.
- **F5.** With an empty list, `one_of` is false for every present value.

## Missing values

- **M1.** `fill` validates the argument even when no values are missing. A complete column keeps its type and
  values. Otherwise fill only missing positions. For an `Int` column, inserting a value with a decimal point
  or exponent promotes the column to `Num` and rounds present values according to T4.
  Reject text in numeric columns.
- **M2.** `mean` and `median` ignore missing values and return a string representation. Reject text columns and
  columns with no present values. For the mean, divide the exact sum of the integers or parsed `F32` values
  by the number of present values and round once according to C7. Infinities of one sign give an infinite
  mean of that sign. Infinities of both signs make the mean undefined and must produce an error.
  For an even count, use the two middle values for the median. For `Int` the result is exact, including half
  units. For `Num` round the average of the middle values according to C7. Only opposite infinities **in those
  two positions** make the median undefined.
- **M3.** A statistic computed on training data can be applied to test data. Reading its numeric result back
  preserves the value, including the largest finite `F32`.

## Categories

- **K1.** `categories` returns the distinct strings in a `Str` column in Unicode code point order, omitting
  missing values.
- **K2.** `most` returns the most frequent string. Ties go to the first string in K1 order.
- **K3.** `encode` produces an `Int` column of zero-based positions in the supplied list. Strings outside
  the list become missing.
- **K4.** `one_hot` replaces the column with one binary `Int` column named `column=text` per listed string.
  Missing and unlisted values produce zeros in every output column.
- **K5.** Reject an empty list, duplicate strings or missing markers. `categories`, `most`, `encode` and
  `one_hot` require a `Str` column. `as_text` converts an `Int` column or an entirely missing `Num` column
  inferred under T2 to `Str`. Reject invalid UTF-8 in `categories` and `most`.

## Arrays

- **A1.** `floats` copies a numeric column into an `Array<F32>` with row `i` at position `i` and NaN for missing
  values. `ints` copies an `Int` column into an `Array<U32>` in two’s complement with `0x80000000` for missing values.
- **A2.** `matrix` copies the requested columns into an `Array<F32>` in row-major order. For n columns, row `i`
  and column `j` go at `i * n + j`. Reject text columns and matrices with more than `2^31` numbers. Check this
  inclusive limit before multiplying.
- **A3.** `put_floats` and `put_ints` replace a column of the same name in place or append a new column.
  The supplied value count must equal the row count. NaN and `0x80000000` represent missing values.
- **A4.** Array capacity is a power of two. Ignore unused slots. Use perfect binary trees such as those
  produced by `Array.new`. A3 rejects arrays with fewer slots than declared values. The native Bend 2.0.40
  runtime can stop while constructing a hand-built irregular `Array` before the library receives it.

## Writing CSV

- **G1.** Write missing values as empty fields. Quote text containing the delimiter, quotes, `\r` or `\n`.
- **G2.** Reading the output preserves values. It also preserves type when the column still contains the evidence
  that determined it under T2. A filtered `Str` column containing only `12` comes back as `Int`. The text `1,5`
  written with a decimal comma comes back as `Num`. Write `Num` with a decimal separator or exponent (`892.0`)
  and infinities as `1e39` or `-1e39`. Each numeric cell must retain its value according to C7.
- **G3.** Writing replaces the file. If writing fails partway through, the previous contents are lost and the
  new file is incomplete. Report the error.

## Verification

- `make test` checks CSV reading in [`tests/csv.bend`](../tests/csv.bend) and operations and errors in
  [`tests/ops.bend`](../tests/ops.bend). Lines beginning with `#|` give the expected output.
- `make compare` checks random CSVs, including files larger than one read chunk, against an independent Python
  reader in [`tests/compare.py`](../tests/compare.py). It compares types, missing counts and every value on both reads.
  Exact fractions check `F32` rounding around midpoints across all finite binary exponents.
- `make compare` also checks random operation sequences on small tables against a Python model of this
  specification in [`tests/compare_ops.py`](../tests/compare_ops.py). It compares types, values, order and rejections.
  Every numeric result, including the mean, is compared with the rounded reference.
- The numeric checks are empirical. There are no formal Bend proofs of the code yet.
