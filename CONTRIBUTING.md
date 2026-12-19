# Contributing to Tamandua · Como contribuir

[English](#english) · [Português (Brasil)](#pt-br)

## English

Use English or Brazilian Portuguese for [issues](https://github.com/Marcux777/tamandua/issues), pull requests and reviews.
You can start with a question, a translation fix or a small example. Use synthetic data and remove private details.

**Report a bug.** Include a minimal CSV, the Bend call, the expected and actual output, and your Bend version.
For example, a report about **M1** could use a complete integer column containing `16777217` and `16777218`.
After `fill("x", "1.5", t)`, both integers and the column type should stay the same.

**Change code.** Follow the [setup instructions](README.md). For a behavior change, describe the rule in the
[specification](docs/specification.md) first. Add a focused case to [CSV tests](tests/csv.bend) or
[operation tests](tests/ops.bend). Lines starting with `#|` hold expected output. Run
`docker compose exec dev make check` and tell reviewers what you checked.

For documentation changes, check links and examples. Keep rule IDs consistent across languages.
If you can only update one translation, mention it in the pull request so someone can help.

## PT-BR

Use português ou inglês em [issues](https://github.com/Marcux777/tamandua/issues), pull requests e revisões.
Você pode começar com uma dúvida, um ajuste de tradução ou um exemplo pequeno. Use dados fictícios e remova informações privadas.

**Relate um erro.** Inclua um CSV mínimo, a chamada em Bend, a saída esperada, a saída obtida e a versão do Bend.
Por exemplo, um relato sobre **M1** pode usar uma coluna inteira sem faltantes com `16777217` e `16777218`.
Após `fill("x", "1.5", t)`, os dois inteiros e o tipo da coluna devem permanecer iguais.

**Altere o código.** Siga as [instruções de preparação](README.pt-BR.md). Para mudar um comportamento,
descreva a regra primeiro na [especificação](docs/especificacao.md). Acrescente um caso focado aos
[testes de CSV](tests/csv.bend) ou aos [testes de operações](tests/ops.bend). As linhas que começam com
`#|` guardam a saída esperada. Rode `docker compose exec dev make check` e conte o que verificou.

Para mudanças na documentação, confira links e exemplos. Mantenha os códigos das regras iguais nos dois idiomas.
Se conseguir atualizar só uma versão, avise no pull request para que outra pessoa possa ajudar.
