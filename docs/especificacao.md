# Especificação do tamandua 0.2

Tabelas para preparar dados de ML em Bend puro. Esta é a fonte do comportamento esperado; mudou o
comportamento, muda aqui primeiro. Os testes citam as regras pelo código (T1, C4...).

## Escopo

Lê um CSV, mostra o que leu, prepara as colunas para um modelo (escolher, filtrar, preencher faltantes, codificar
categorias), entrega os valores como vetores e grava um CSV. Agrupamento e junção vêm depois. Ficam de fora por
decisão: SQL, planos lazy, otimizador de consultas, datas e processamento maior que a memória.

## Tipos de coluna

| Tipo | Guarda | Faltante |
|---|---|---|
| `Int` | inteiro de -2147483647 a 2147483647 | `0x80000000` |
| `Num` | `F32` | NaN |
| `Str` | número do texto no dicionário da tabela | `0xFFFFFFFF` |

- **T1.** O tipo vem de **todas** as linhas, nunca de uma amostra.
- **T2.** Algum texto: `Str`. Senão, algum número com ponto ou expoente: `Num`. Senão, só inteiros: `Int`. Tudo
  faltante: `Num`.
- **T3.** Numa coluna só de inteiros, um que não cabe em `Int` torna a coluna `Str`, porque costuma ser identificador; e
  zero à esquerda (`007`) é texto. O texto original é preservado, sem perda silenciosa de dígitos.
- **T4.** Numa coluna `Num`, inteiros acima de 2^24 são arredondados para o `F32` mais próximo.

## Leitura de CSV

- **C1.** A primeira linha não vazia traz os nomes. Nome repetido, ou que não é UTF-8, é erro. Um BOM UTF-8 no início é
  ignorado. Os textos das linhas são guardados byte a byte, sem conversão.
- **C2.** O separador é a vírgula, salvo em C10. Campo entre aspas pode conter separador, quebra de linha e aspas
  dobradas (`""`). Depois da aspa de fecho só pode vir separador ou fim de linha; outra coisa é erro. Aspa no meio de
  um campo sem aspas é um caractere comum.
- **C3.** `\n` e `\r\n` terminam a linha. Fora de aspas, `\r` é ignorado. A última linha pode não ter `\n`.
- **C4.** Linha com mais ou menos campos que o cabeçalho é erro. Linha em branco é pulada, salvo em arquivo de uma
  coluna, onde é um valor faltante.
- **C5.** Faltante: campo vazio, `NA`, `N/A`, `NaN`, `nan`, `null`, `NULL`, `None`, com ou sem aspas.
- **C6.** Número: `-?dígitos[.dígitos][e[+-]dígitos]`, também `5.` e `.5`. Espaço em volta ou zero à
  esquerda sobrando (`007`, `01.5`) faz dele texto.
- **C7.** Número com até 9 algarismos significativos: é o `F32` mais próximo do decimal quando, escrito como inteiro
  vezes 10^k, k fica entre -15 e 6. Fora dessa faixa (`1e-20`, `1e25`) o erro é de até 3 ulps nos testes. Algarismos
  além do nono podem ser descartados, com erro de no máximo 1 ulp. Acima de 3,4e38, infinito.
- **C8.** A leitura para no primeiro erro, com arquivo, linha e motivo. Nenhuma linha é descartada em silêncio.
- **C9.** Limites: arquivo menor que 4 GiB e menos de 2^31 linhas, bytes de texto distinto e bytes numa linha. Passou
  disso, é erro.

- **C10.** `read_as` e `write_as` trocam o separador de campos e o decimal. O separador é qualquer byte ASCII que não
  faça parte de um número, de aspas ou de fim de linha, e é diferente do decimal. O decimal é `.` ou `,`. Não há
  separador de milhar: `1.234,56` é texto. Um arquivo lido com o separador errado não é erro: vira uma tabela de
  uma coluna, que `show` deixa ver.

## Valores escritos

- **V1.** Um valor passado a uma função é escrito como apareceria num CSV com ponto decimal, e é lido pelas mesmas
  regras (C5 a C7): `"18"`, `"-2.5"`, `"S"`. Um marcador de faltante (C5) não é um valor: é erro.
- **V2.** Valor que não cabe no tipo da coluna é erro, nunca um resultado vazio.

## Colunas

- **S1.** `select` devolve as colunas pedidas, na ordem pedida. Nome que não existe, nome pedido duas vezes
  ou lista vazia é erro.
- **S2.** `show` imprime uma linha por coluna: nome, tipo, quantos faltantes e os 5 primeiros valores. Texto com mais de
  24 caracteres é cortado, e caractere de controle sai como espaço.
- **S3.** `drop` tira as colunas pedidas e mantém as outras na ordem. Valem os erros de S1; tirar todas é erro.
- **S4.** Uma tabela nunca tem duas colunas com o mesmo nome.

## Filtro

- **F1.** `filter` mantém, na ordem, as linhas em que a condição é verdadeira.
- **F2.** Condições: `lt`, `le`, `gt`, `ge` (colunas de número), `eq` e `one_of` (qualquer coluna), `missing`, e as
  combinações `negate`, `both`, `either`.
- **F3.** Comparar um valor faltante não dá verdadeiro nem falso, e sim desconhecido. `negate` de desconhecido é
  desconhecido. Com um lado desconhecido, `both` é falso se o outro for falso, `either` é verdadeiro se o outro for
  verdadeiro, e nos demais casos o resultado é desconhecido. Linha desconhecida sai.
- **F4.** Numa coluna `Int` a comparação é exata, sem arredondar a coluna nem o limite, que pode ter decimais e quantos
  algarismos quiser (`"17.9999999"`). Em `eq` e `one_of`, o valor é escrito como inteiro (`"18"`, não `"18.0"`). Numa
  coluna `Num` o valor escrito vira o `F32` mais próximo antes de comparar, como os da coluna.
- **F5.** `one_of` com lista vazia é falso para todo valor presente.

## Faltantes

- **M1.** `fill` troca os faltantes de uma coluna por um valor. Numa coluna `Int`, um valor com decimais torna a coluna
  `Num` (como em T2), e os inteiros acima de 2^24 arredondam como em T4. Texto numa coluna de número é erro.
- **M2.** `mean` e `median` ignoram os faltantes e devolvem um valor escrito. Coluna de texto, ou sem nenhum valor, é
  erro. A mediana de uma quantidade par é a média dos dois centrais. A média é acumulada em `F32` com compensação de
  erro, e os inteiros entram na soma sem arredondar. Uma soma que não cabe em `F32` não estraga a média. Um infinito
  na coluna dá resultado infinito; infinitos dos dois sinais são erro.
- **M3.** O valor sai separado do preenchimento para que a estatística do treino seja usada também no teste.

## Categorias

- **K1.** `categories` devolve os textos distintos de uma coluna `Str`, em ordem de código Unicode, sem os faltantes.
- **K2.** `most` devolve o texto mais frequente; no empate, o menor na ordem de K1.
- **K3.** `encode` troca cada texto pela posição dele na lista dada, a partir de 0, numa coluna `Int`. Texto fora da
  lista vira faltante.
- **K4.** `one_hot` troca a coluna por uma coluna `Int` de 0 e 1 para cada texto da lista, chamada `coluna=texto`.
  Faltante, ou texto fora da lista, é 0 em todas.
- **K5.** Lista vazia, com texto repetido ou com marcador de faltante é erro. `categories`, `most`, `encode` e
  `one_hot` pedem uma coluna `Str`; `as_text` transforma em `Str` uma coluna `Int`, ou uma sem nenhum valor, que T2
  fez `Num`. Texto que não é UTF-8 é erro em `categories` e `most`.

## Vetores

- **A1.** `floats` copia uma coluna de número para um `Array<F32>`: a linha `i` na posição `i`, faltante como NaN.
  `ints` copia uma coluna `Int` para um `Array<U32>` em complemento de dois, faltante como `0x80000000`.
- **A2.** `matrix` copia as colunas pedidas para um `Array<F32>`, linha após linha: a linha `i`, coluna `j` da lista, na
  posição `i * n + j`. Coluna de texto é erro, e também passar de 2^31 números.
- **A3.** `put_floats` e `put_ints` fazem o caminho inverso: trocam a coluna de mesmo nome ou criam uma no fim. O número
  de valores informado tem de ser o de linhas. NaN e `0x80000000` são faltantes.
- **A4.** Os vetores têm capacidade em potência de dois; as posições além das usadas não significam nada.

## Gravação de CSV

- **G1.** Faltante vira campo vazio. Texto com separador, aspas, `\r` ou `\n` sai entre aspas.
- **G2.** Ler o que foi gravado devolve os mesmos valores. O tipo também é o mesmo se a coluna ainda tem o que o define
  (T2): uma coluna `Str` em que o filtro só deixou `12` volta `Int`, e o texto `1,5` gravado com vírgula decimal
  volta `Num`. `Num` sai sempre com ponto ou expoente (`892.0`), e
  infinito sai como `1e39`. Única exceção: os `F32` fora da faixa de C7 podem mudar até 3 ulps.
- **G3.** Gravar substitui o arquivo. Se a gravação falha no meio, o conteúdo anterior se perdeu e o novo está
  incompleto; o erro avisa.

## Como é verificado

- `make test`: `tests/csv.bend` (leitura) e `tests/ops.bend` (operações e recusas), caso a caso, com a saída esperada
  nas linhas `#|`.
- `make compare`: CSVs aleatórios, inclusive maiores que um bloco de leitura, contra uma leitura independente em Python
  (`tests/compare.py`). Compara tipos, faltantes e cada valor; os `F32` são conferidos com frações exatas. Também
  confere G2.
- `make compare` também sorteia sequências de operações sobre tabelas pequenas e compara com um modelo em Python
  escrito a partir desta especificação (`tests/compare_ops.py`): tipos, valores, ordem, e o que tem de ser recusado. A
  média é comparada com tolerância; o resto, bit a bit.
- `F32` não é provado em Bend: os números são testados, não demonstrados. Ainda não há leis provadas sobre o código.
