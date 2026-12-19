# tamandua

Tabelas para aprendizado de máquina em [Bend 2](https://github.com/bendlang/bend) puro. O nome é do tamanduá-bandeira,
o "urso-formigueiro" brasileiro.

Versão 0.2, em desenvolvimento: lê CSV, prepara as colunas para um modelo e entrega uma matriz.

```python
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

[examples/features.bend](examples/features.bend) vai de dois arquivos, treino e teste, até a matriz do modelo.

| Para | Funções |
|---|---|
| arquivos e terminal | `read_csv`, `write_csv`, `read_as`, `write_as` (outro separador e vírgula decimal), `show` |
| colunas e linhas | `select`, `drop`, `names`, `rows` |
| filtro | `filter` com `lt`, `le`, `gt`, `ge`, `eq`, `one_of`, `missing`, `negate`, `both`, `either` |
| faltantes | `fill`, `mean`, `median`, `most` |
| categorias | `categories`, `encode`, `one_hot`, `as_text` |
| vetores | `floats`, `ints`, `matrix`, `put_floats`, `put_ints` |

- **Três tipos de coluna:** `Int`, `Num` (`F32`) e `Str`, todos com valor faltante. O tipo vem de todas as linhas, não
  de uma amostra, e um identificador como `007` continua texto.
- **Texto vira número na leitura:** cada texto distinto entra uma vez num dicionário e a célula guarda o código.
- **Estatística separada do preenchimento:** `median` devolve um valor e `fill` o usa, para que o número do treino valha
  também no teste.
- **Faltante não é falso:** `Age < 30` não é verdadeiro nem falso para quem não tem idade, e negar não muda isso.
- **Erro com endereço:** `train.csv: line 17: the row has 4 fields and the header 12`.

O comportamento exato está em [docs/especificacao.md](docs/especificacao.md).

## Como usar

O Bend (2.0.40) e o clang ficam no contêiner; nada é instalado na máquina.

```sh
docker compose up -d dev                # cria e liga o contêiner
docker compose exec dev make check      # verifica os módulos e roda os testes
docker compose exec dev make bench      # mede a leitura contra o Polars
docker compose exec dev bash -c 'bend examples/submission.bend -o build/submission && build/submission'
```

Python e Polars só aparecem nos testes e nas medições. A biblioteca não depende deles.

## Organização

`tamandua.bend` é toda a interface pública. Em `src/`, só `file.bend` faz entrada e saída; o resto é puro.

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

A leitura tem dois estágios por bloco de 256 KiB: `lex.bend` separa os campos, depois cada coluna pega os seus num laço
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
leitura usa uma thread. Gravar o mesmo arquivo leva cerca de 1 s: quase tudo está na conversão de `F32` em texto da
biblioteca base do Bend.

**Cuidado com `+` em listas.** O Bend 2.0.40 decide por tipo, no programa inteiro, o que precisa de contagem de
referência. Se o seu programa entrega a mesma `List` a duas funções, como `+textos` usado no `encode` do treino e no do
teste, os bytes do arquivo também passam a ser contados, e ler fica cerca de 40% mais lento (0,15 s para 0,21 s nessa
tabela). O resultado é o mesmo. Para evitar, escreva a lista como uma função (`def FEATURES() -> List<&2, String>`) ou
peça `categories` duas vezes. Textos e condições podem ser reutilizados sem custo.

## Próximos passos

Agrupar e juntar tabelas.

## Problemas e ideias

Abra uma [issue](https://github.com/Marcux777/tamandua/issues), em português ou inglês.

- **Algo deu errado:** mande o menor CSV e o menor programa que mostram o problema, o que saiu e o que você esperava. Se
  souber, cite a regra da [especificação](docs/especificacao.md), como `C4` ou `F3`.
- **Falta alguma coisa:** conte o que você quer fazer com os dados, de preferência com um exemplo de entrada e de saída.

Não publique dados pessoais ou sigilosos nos exemplos.

## Licença

[MIT](LICENSE).
