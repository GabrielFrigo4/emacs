---
description: Diretrizes canônicas das 5 regras soberanas (18 a 22) e invariantes práticos de repositório.
globs: "**/*"
always_on: true
---

# Princípios Soberanos e Invariantes

Os 17 princípios clássicos UNIX (Eric S. Raymond) vivem em `PRINCIPLES.md` na raiz do repositório. Esta regra mantém em foco apenas as **5 extensões soberanas do ecossistema** e os invariantes operacionais de repositório.

## As 5 Regras Soberanas (18 a 22)

1. **18. Soberania do Usuário:** Infraestrutura e dados pertencem ao criador; prefira ferramentas locais e elevação configurada pelo usuário (`doas` com `doas.conf` ou `sudo`).
2. **19. Autonomia Reentrante:** Toda operação é idempotente, executável repetidamente sem efeitos colaterais e opera isolada mesmo fora do hub.
3. **20. Hermetismo de Produção (`rm -rf .agents`):** Nenhum script, build ou runtime de produção depende de `.agents/` ou `.githooks/`.
4. **21. Desacoplamento Dev-Hub:** O código canônico fica na bancada; clones de produção recebem atualizações apenas via `git pull --ff-only`, mantendo `git status` limpo.
5. **22. Antifragilidade e Resiliência Ativa:** Valide pré-requisitos, resolva caminhos dinamicamente sem versões fixas e falhe de forma explícita (_fail-closed_).

## Invariantes Operacionais

- **Makefile silencioso:** Cabeçalho `.POSIX:` e `.SILENT:` com catálogo `make help`.
- **Githooks autônomos:** `pre-commit` e `commit-msg` em POSIX `sh` sem dependências globais externas.
- **Permissões canônicas (4 dígitos):** `0755` para executáveis e `.githooks/*`, `0644` para bibliotecas _sourced_, configs e docs (`0700`/`0600` no `Vault`).
- **Documentação sincronizada:** Atualize o `README.md` do diretório tocado e `TODO.md` quando o escopo mudar.
