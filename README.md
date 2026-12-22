# tamandua

**English** · [Português (Brasil)](README.pt-BR.md)

Prepare CSV data for machine learning in pure [Bend 2](https://github.com/bendlang/bend).
Tamandua reads tables, fills missing values, encodes categories and produces an `F32` matrix.
The project takes its name from Brazil’s giant anteater, the *tamanduá-bandeira*.

**Version 0.2 in development** · [API](tamandua.bend) · [Specification](docs/specification.md) · [Contributing](CONTRIBUTING.md#english)

## From CSV to your first matrix

With Git and Docker Compose installed, run the [train and test example](examples/features.bend).
The container includes Bend 2.0.40 and Clang.

```sh
git clone https://github.com/Marcux777/tamandua.git
cd tamandua
docker compose up -d dev
docker compose exec dev sh -c 'mkdir -p build && bend examples/features.bend -o build/features && build/features'
```

The example learns the median age, mean fare and ticket categories from the training set.
It applies them to both tables. The last line shows three ticket indicators, an age filled
with the training median and the fare.

```text
first row of the test matrix:  0  1  0  35  8.05
```

## Filter rows and fill missing values

This example keeps fares above 7.50. The median of the known ages in that group is 36.5.
Save the snippet as `demo.bend` in the repository root and run `docker compose exec dev bend demo.bend`.

```bend
import Base
import ./tamandua.bend as T

def main() -> IO(Unit):
  do IO<Unit>:
    t : T.Table() <- IO.try(T.Table(), T.read_csv("examples/passengers.csv"))
    t : T.Table() <- IO.pass(T.Table(), T.filter(T.gt("Fare", "7.5"), t))
    T.use(String, Unit, T.median("Age", t), t => age =>
      do IO<Unit>:
        t : T.Table() <- IO.pass(T.Table(), T.fill("Age", age, t))
        t : T.Table() <- IO.pass(T.Table(), T.select(["PassengerId", "Age", "Fare", "Cabin"], t))
        t : T.Table() <- T.show(t)
        IO.print("ok"))
```

```
3 rows, 4 columns
PassengerId  Int  0 missing   2  3  4
Age          Num  0 missing   38.0  36.5  35.0
Fare         Num  0 missing   71.2833  7.925  53.1
Cabin        Str  1 missing   "C85"  null  "C123"
ok
```

## Available operations

| Task | Functions |
|---|---|
| Files and terminal | `read_csv`, `write_csv`, `read_as`, `write_as` (custom separators and decimal commas), `show` |
| Columns and rows | `select`, `drop`, `names`, `rows` |
| Filtering | `filter` with `lt`, `le`, `gt`, `ge`, `eq`, `one_of`, `missing`, `negate`, `both`, `either` |
| Missing values | `fill`, `mean`, `median`, `most` |
| Categories | `categories`, `encode`, `one_hot`, `as_text` |
| Arrays | `floats`, `ints`, `matrix`, `put_floats`, `put_ints` |

- Columns can be `Int`, `Num` (`F32`) or `Str`. All three support missing values.
  Type inference examines every row and preserves identifiers such as `007`.
- Each distinct string goes into the table dictionary once. Cells store its code.
- You can compute the median on training data and pass the result to `fill` on test data.
- When age is missing, both `Age < 30` and its negation are unknown. The filter drops that row.
- Errors tell you where to look, as in `train.csv: line 17: the row has 4 fields and the header 12`.

See the [specification](docs/specification.md) for the full behavior.

## Tests and other examples

These commands check the library, benchmark reading against Polars and run
[a CSV writing example](examples/submission.bend) that creates `build/submission.csv`.
Python and Polars are for testing and benchmarking. The library itself only needs Bend.

```sh
docker compose exec dev make check
docker compose exec dev make bench
docker compose exec dev sh -c 'mkdir -p build && bend examples/submission.bend -o build/submission && build/submission'
```

### CSV with decimal commas

The [decimal comma example](examples/decimal-comma.bend) reads two fictional
rows from [a semicolon-delimited CSV](examples/decimal-comma.csv). Run it from
the repository root with the development container already running:

```sh
docker compose exec dev sh -c 'mkdir -p build && bend examples/decimal-comma.bend -o build/decimal-comma && build/decimal-comma'
```

`read_as(';', ',', path)` separates fields on semicolons and treats the comma
as the decimal separator ([C10](docs/specification.md#reading-csv)). The preview marks
`preco` as `Num`, with values `7.5` and `12.25`, and `id` as `Int`.

## Project structure

[`tamandua.bend`](tamandua.bend) exposes the public API. In `src/`, only `file.bend` performs I/O.
The other modules are pure.

| Module | Responsibility |
|---|---|
| `file.bend` | Opening files, reading chunks, writing and printing |
| `parse.bend` | Header, rows, end of file and second pass |
| `lex.bend` | Splitting CSV bytes into fields |
| `field.bend` | Recognizing missing values, numbers and text |
| `num.bend` | Converting a decimal to the nearest `F32` |
| `wide.bend` | Integer arithmetic for rounding decimals and means |
| `column.bend` | Building a column and refining its type as evidence arrives |
| `strs.bend` | The string dictionary |
| `table.bend` | Tables, types and column lookup |
| `value.bend` | Interpreting a function argument such as `"18"` as a cell |
| `where.bend` | Conditions and filtering |
| `limit.bend` | Comparing integers against decimal bounds without rounding |
| `fill.bend` | Filling missing values, means and medians |
| `category.bend` | Categories and numeric encoding |
| `matrix.bend` | Converting between columns and arrays |
| `format.bend` | Formatting cells and CSV output |
| `style.bend` | Field and decimal separators |
| `show.bend` | Table previews |
| `err.bend`, `arr.bend`, `utf8.bend` | Errors, growing arrays and UTF-8 |

Reading runs in two stages per 256 KiB chunk. First, `lex.bend` splits fields. Each column then reads
its own fields in a loop specialized for its type. If text turns up in a numeric column, the reader
makes a second pass with the final column types.

## Performance

These measurements predate the changes to rounding and means. The table covers 200,000 rows and 11 columns
(16 MB), using the best of 15 runs on a Ryzen 7 7700 sharing the machine with other work on December 19, 2026.

| Reader | Elapsed | CPU | Memory |
|---|---|---|---|
| tamandua | 0.136 s | 0.135 s | 35 MB |
| bend-frame | 0.205 s | 0.252 s | 56 MB |
| Polars, 1 thread | 0.036 to 0.048 s | | |
| Polars, all threads | 0.026 to 0.031 s | | |

On the same table, filtering, computing the mean and encoding categories each took up to 4 ms.
The median took about 15 ms. Reading used one thread. Writing took about 1 s, mostly in Bend’s
standard library converting `F32` values to text.

**Reusing lists with `+`.** Bend 2.0.40 chooses reference counting per type across the whole program.
Passing one `List` to two functions, such as using `+texts` to encode both training and test data,
can also enable reference counting for the file bytes. Reading took about 40% longer on this table
(0.15 s to 0.21 s) with the same result. You can define the list as a function
(`def FEATURES() -> List<&2, String>`) or call `categories` twice. Strings and conditions can be reused at no cost.

## Contributing

We welcome [issues](https://github.com/Marcux777/tamandua/issues) and pull requests in English or Brazilian Portuguese.
A small CSV that reproduces a parsing error or a usage example makes a good first contribution.
See the [contributing guide](CONTRIBUTING.md#english). Keep personal and confidential data out of examples.

Grouping and joins are next on the roadmap. For machine learning models in Bend,
see [Sucuri](https://github.com/Marcux777/sucuri), currently at the contract stage.

## License

[MIT](LICENSE).
