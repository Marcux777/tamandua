# tamandua

Tabelas para aprendizado de máquina em [Bend 2](https://github.com/bendlang/bend) puro. O nome é do tamanduá-bandeira,
o "urso-formigueiro" brasileiro.

Versão 0.1, em desenvolvimento: lê CSV, mostra o que leu, escolhe colunas e grava CSV.

```python
import Base
import ./tamandua.bend as T

def main() -> IO(Unit):
  do IO<Unit>:
    t : T.Table() <- IO.try(T.Table(), T.read_csv("examples/passengers.csv"))
    t : T.Table() <- T.show(t)
    t : T.Table() <- IO.pass(T.Table(), T.select(["PassengerId", "Survived"], t))
    t : T.Table() <- IO.try(T.Table(), T.write_csv("build/submission.csv", t))
    IO.print("ok")
```

```
4 rows, 7 columns
PassengerId  Int  0 missing   1  2  3  4
Survived     Int  0 missing   0  1  1  1
Name         Str  0 missing   "Silva, João"  "Souza, Maria "Mia""  "Lima, Ana"  "São João, Conceição"
Age          Int  1 missing   22  38  null  35
Ticket       Str  0 missing   "113803"  "PC 17599"  "STON/O2. 3101282"  "113803"
Fare         Num  0 missing   7.25  71.2833  7.925  53.1
Cabin        Str  2 missing   null  "C85"  null  "C123"
ok
```

- **Três tipos de coluna:** `Int`, `Num` (`F32`) e `Str`, todos com valor faltante. O tipo vem de todas as linhas, não
  de uma amostra, e um identificador como `007` continua texto.
- **Texto vira número na leitura:** cada texto distinto entra uma vez num dicionário e a célula guarda o código.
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
| `column.bend` | de campos a uma coluna, com o tipo que cresce com a evidência |
| `strs.bend` | o dicionário de textos |
| `table.bend` | a tabela, os tipos e `select` |
| `format.bend` | de células a texto e ao CSV gravado |
| `show.bend` | o que `show` imprime |
| `err.bend`, `arr.bend`, `utf8.bend` | erros, vetores que crescem, UTF-8 |

A leitura tem dois estágios por bloco de 256 KiB: `lex.bend` separa os campos, depois cada coluna pega os seus num laço
próprio para o seu tipo. Se uma coluna de números revela um texto no meio do arquivo, o arquivo é lido outra vez, já
com os tipos certos.

## Velocidade

Leitura de 200 mil linhas e 11 colunas (16 MB), melhor de 15, num Ryzen 7 7700 ocupado com outros trabalhos
(19/12/2026):

| | Tempo | CPU | Memória |
|---|---|---|---|
| tamandua | 0,136 s | 0,135 s | 35 MB |
| bend-frame | 0,205 s | 0,252 s | 56 MB |
| Polars, 1 thread | 0,036 a 0,048 s | | |
| Polars, todas as threads | 0,026 a 0,031 s | | |

A leitura usa uma thread. Gravar o mesmo arquivo leva cerca de 1 s: quase tudo está na conversão de `F32` em texto da
biblioteca base do Bend.

## Próximos passos

Filtro, preencher faltantes, codificar categorias, agrupar e juntar tabelas.
