# tamandua

[English](README.md) · **Português (Brasil)**

Prepare dados de CSV para aprendizado de máquina em [Bend 2](https://github.com/bendlang/bend) puro.
O Tamanduá lê tabelas, trata valores faltantes, codifica categorias e entrega uma matriz `F32`.
O nome vem do tamanduá-bandeira brasileiro.

**Versão 0.2 em desenvolvimento** · [API](tamandua.bend) · [Especificação](docs/especificacao.md) · [Como contribuir](CONTRIBUTING.md#pt-br)

## Do CSV à primeira matriz

Com Git e Docker Compose, rode o exemplo de [treino e teste](examples/features.bend).
O contêiner inclui o Bend 2.0.40 e o Clang.

```sh
git clone https://github.com/Marcux777/tamandua.git
cd tamandua
docker compose up -d dev
docker compose exec dev sh -c 'mkdir -p build && bend examples/features.bend -o build/features && build/features'
```

O exemplo calcula a mediana da idade, a média da tarifa e a lista de categorias de bilhetes no treino.
Depois aplica esses valores às duas tabelas. A última linha da saída mostra três indicadores de bilhete,
a idade preenchida com a mediana do treino e a tarifa.

```text
first row of the test matrix:  0  1  0  35  8.05
```

## Filtrar e preencher dados

Neste exemplo, o filtro mantém as tarifas acima de 7,50. A mediana das idades conhecidas
no grupo é 36,5. Salve o trecho como `demo.bend` na raiz e rode `docker compose exec dev bend demo.bend`.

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

## Operações disponíveis

| Para | Funções |
|---|---|
| arquivos e terminal | `read_csv`, `write_csv`, `read_as`, `write_as` (outro separador e vírgula decimal), `show` |
| colunas e linhas | `select`, `drop`, `names`, `rows` |
| filtro | `filter` com `lt`, `le`, `gt`, `ge`, `eq`, `one_of`, `missing`, `negate`, `both`, `either` |
| faltantes | `fill`, `mean`, `median`, `most` |
| categorias | `categories`, `encode`, `one_hot`, `as_text` |
| vetores | `floats`, `ints`, `matrix`, `put_floats`, `put_ints` |

- Cada coluna tem um dos três tipos, `Int`, `Num` (`F32`) ou `Str`. Todos admitem faltantes.
  A inferência examina todas as linhas e preserva identificadores como `007`.
- Cada texto distinto entra uma vez no dicionário da tabela. A célula guarda seu código.
- Você pode calcular a mediana no treino e passar o resultado a `fill` no teste.
- Se a idade estiver ausente, tanto `Age < 30` quanto sua negação são desconhecidas. O filtro descarta a linha.
- Os erros indicam onde procurar, como em `train.csv: line 17: the row has 4 fields and the header 12`.

O comportamento exato está em [docs/especificacao.md](docs/especificacao.md).

## Testes e outros exemplos

Os comandos abaixo verificam a biblioteca, medem a leitura contra o Polars e executam
[um exemplo de escrita](examples/submission.bend) que gera `build/submission.csv`.
Python e Polars servem aos testes e às medições. A biblioteca só precisa do Bend.

```sh
docker compose exec dev make check
docker compose exec dev make bench
docker compose exec dev sh -c 'mkdir -p build && bend examples/submission.bend -o build/submission && build/submission'
```

### CSV com vírgula decimal

O [exemplo de vírgula decimal](examples/decimal-comma.bend) lê duas linhas
fictícias de [um CSV separado por ponto e vírgula](examples/decimal-comma.csv).
Na raiz do repositório, com o contêiner de desenvolvimento em execução:

```sh
docker compose exec dev sh -c 'mkdir -p build && bend examples/decimal-comma.bend -o build/decimal-comma && build/decimal-comma'
```

`read_as(';', ',', path)` separa os campos por ponto e vírgula e usa a vírgula
como separador decimal ([C10](docs/especificacao.md#leitura-de-csv)). A prévia mostra a
coluna `preco` como `Num`, com os valores `7.5` e `12.25`, e `id` como `Int`.

## Organização

`tamandua.bend` é toda a interface pública. Em `src/`, apenas `file.bend` faz entrada e saída. Os demais módulos são puros.

| Módulo | Cuida de |
|---|---|
| `file.bend` | abrir, ler em blocos, gravar, imprimir |
| `parse.bend` | a leitura inteira: cabeçalho, linhas, fim do arquivo, segunda leitura |
| `lex.bend` | a gramática do CSV: de bytes a campos |
| `field.bend` | o que um campo diz: faltante, número ou texto |
| `num.bend` | o `F32` mais próximo de um decimal |
| `wide.bend` | aritmética inteira para arredondar decimais e médias |
| `column.bend` | de campos a uma coluna, com o tipo que cresce com a evidência |
| `strs.bend` | o dicionário de textos |
| `table.bend` | a tabela, os tipos e as colunas por nome |
| `value.bend` | um valor escrito na chamada (`"18"`), como célula de uma coluna |
| `where.bend` | as condições e o filtro |
| `limit.bend` | comparar inteiros com um limite decimal, sem arredondar |
| `fill.bend` | preencher faltantes, média e mediana |
| `category.bend` | textos como categorias e como números |
| `matrix.bend` | colunas como vetores e vetores como colunas |
| `format.bend` | de células a texto e ao CSV gravado |
| `style.bend` | o separador e o decimal de um arquivo |
| `show.bend` | o que `show` imprime |
| `err.bend`, `arr.bend`, `utf8.bend` | erros, vetores que crescem, UTF-8 |

A leitura tem dois estágios por bloco de 256 KiB. `lex.bend` separa os campos, depois cada coluna pega os seus num laço
próprio para o seu tipo. Se uma coluna de números revela um texto no meio do arquivo, o arquivo é lido outra vez, já
com os tipos certos.

## Velocidade

As medições abaixo são anteriores à mudança de arredondamento e média. A leitura de 200 mil linhas e 11 colunas
(16 MB) usou o melhor tempo de 15 execuções num Ryzen 7 7700 ocupado com outros trabalhos em 19/12/2026.

| | Tempo | CPU | Memória |
|---|---|---|---|
| tamandua | 0,136 s | 0,135 s | 35 MB |
| bend-frame | 0,205 s | 0,252 s | 56 MB |
| Polars, 1 thread | 0,036 a 0,048 s | | |
| Polars, todas as threads | 0,026 a 0,031 s | | |

Nessa mesma tabela, filtrar, calcular a média e codificar categorias levam até 4 ms cada, e a mediana, uns 15 ms. A
leitura usa uma thread. Gravar o mesmo arquivo leva cerca de 1 s. Quase tudo está na conversão de `F32` em texto da
biblioteca base do Bend.

**Cuidado com `+` em listas.** O Bend 2.0.40 decide por tipo, no programa inteiro, o que precisa de contagem de
referência. Se o seu programa entrega a mesma `List` a duas funções, como `+textos` usado no `encode` do treino e no do
teste, os bytes do arquivo também passam a ser contados, e ler fica cerca de 40% mais lento (0,15 s para 0,21 s nessa
tabela). O resultado é o mesmo. Para evitar, escreva a lista como uma função (`def FEATURES() -> List<&2, String>`) ou
peça `categories` duas vezes. Textos e condições podem ser reutilizados sem custo.

## Como contribuir

Aceitamos [issues](https://github.com/Marcux777/tamandua/issues) e pull requests em português ou inglês.
Uma primeira contribuição pode ser um CSV pequeno que reproduza um erro de leitura ou um exemplo de uso.
Veja [como contribuir](CONTRIBUTING.md#pt-br). Não publique dados pessoais ou sigilosos.

Os próximos recursos previstos são agrupamentos e junções. Se você quer trabalhar com modelos em Bend,
conheça a [Sucuri](https://github.com/Marcux777/sucuri), que está na fase de contratos.

## Licença

[MIT](LICENSE).
