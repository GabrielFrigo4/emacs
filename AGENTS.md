<!-- template:sync -->

# 🤖 AI Agent Briefing

> Diretrizes canônicas, invariantes de engenharia e protocolo operacional para agentes de IA nos repositórios do ecossistema.

---

## 🧭 Identidade & Fonte de Contexto

Ancore toda decisão na documentação canônica local, consultando nesta ordem:

1. [README.md](README.md) — Arquitetura, stack técnica, topologia e comandos do repositório.
2. [TODO.md](TODO.md) — Status operacional, matriz de cobertura e roadmap.
3. [PRINCIPLES.md](PRINCIPLES.md) — Os 22 Princípios de Engenharia UNIX e Clean Code.
4. [CONTRIBUTING.md](CONTRIBUTING.md) — Fluxo Git, commits semânticos e quality gates.
5. `ENVIRONMENT.md` — Arquitetura federada do ecossistema (quando presente na raiz).

---

## 🤝 Protocolo Bidirecional de Esclarecimento

- **Master -> User:** Toda ambiguidade de escopo, trade-off arquitetural crítico ou risco colateral DEVE ser esclarecido proativamente via `ask_question` antes da execução.
- **Worker -> Master:** Subagentes devem interromper mutações e escalonar ao orquestrador pai via `send_message` diante de divergência entre plano e código real.

---

## ⚠️ Regras Críticas & Invariantes Soberanas

1. **Bancada vs. Produção, Fallback & Zero-Dirty:**
    - **Resolução da Bancada:** Resolva dinamicamente via `$WORKSPACE_DIR`, raiz do hub ativo (`<dev-hub>`) ou o próprio repositório autônomo quando não houver clone de runtime separado (sem caminho fixo).
    - **Proibição de Runtime Sujo:** Nunca edite clones de produção diretamente (`~/.local/share/*`, `/usr/local/share/*`, `~/.config/*`, `~/.emacs.d`, `~/.vim`) nem os symlinks `~/.gemini/config/skills` e `~/.gemini/config/rules` (edite fisicamente na bancada do `Profile`).
    - **Cascata de Fallback:** (a) Existindo bancada local para o componente, edite/valide/comite/envie lá e propague à produção exclusivamente via `git pull` mantendo `git status` 100% limpo (_Zero-Dirty_); (b) Repositórios de projeto independentes já são a própria bancada; (c) Em servidores/containers sem bancada local, edite/comite/envie no clone isolado mantendo o repo limpo; (d) Em caso de dúvida sobre a topologia, pergunte ao usuário via `ask_question` antes de alterar o runtime.
2. **Hermetismo (`rm -rf .agents`):** Código de produção não depende de `.agents/` nem `skills/`; se removidos, tudo opera com 100% de integridade.
3. **Invariante Out-of-the-Box (`0755`/`0644`/`0700`/`0600`):** O repo deve funcionar logo após `git clone`, com modos corretos no Git Index e self-healing de permissões em runtime (`0700`/`0600` em cofres e chaves).
4. **Taxonomia Tripartite de Comentários & Padrões de Código:** Permitidos apenas _Sistema_ e _Estruturais 64/32_ (proibidos comentários explicativos/narrativos em código, configs e blocos de código em Markdowns). Em scripts/Makefiles: `#!/usr/bin/env sh`, `.POSIX: .SILENT:`, UI via `_ui_*`, refatoração Clean-Break sem legado e Boy Scout Rule.
5. **SO, Transporte VCS & CI Pós-Push (`make actions`):** Execute nativamente nos 7 SOs cidadãos de primeira classe (`Linux`, `FreeBSD`, `Windows`, `macOS`, `OpenBSD`, `NetBSD`, `illumos`) com detecção dinâmica (`uname -s`). Prefira `gh` com fallback SSH no GitHub e paridade Git/Got. Após qualquer `git push`, rode `make actions` (ou `make actions-audit`) para confirmar workflows verdes e `make actions-logs` em falhas; nunca rode `make actions-cancel` no hub logo após push em filhos.
6. **Propagação Estática Federada (`template:sync` & Híbrido `template:sync:local`):** `make sync-template` no hub `Environment` varre `$WORKSPACE_ROOT` (`..`) para propagar arquivos estáticos a partir de `Template/` (_Single Source of Truth_). Todo arquivo gerenciado carrega `<!-- template:sync -->` ou `# template:sync`; blocos `template:sync:local:start`..`end` (ou `template:sync:local` até EOF) são preservados; remover o marcador congela o arquivo em _opt-out_.

---

## 🚀 Comandos Canônicos (Quality Gates)

| Comando       | Finalidade Operacional                                    |
| :------------ | :-------------------------------------------------------- |
| `make help`   | Exibe o catálogo interativo de comandos disponíveis       |
| `make test`   | Executa a suíte automatizada de testes locais             |
| `make audit`  | Executa auditoria estática de padrões e integridade       |
| `make format` | Formata código-fonte e documentações com Prettier/linters |
| `make ci`     | Executa a pipeline local completa de validação integrada  |
| `make hooks`  | Configura os ganchos Git com permissões canônicas (0755)  |

---

## 📖 Referências

- [README.md](README.md) · [TODO.md](TODO.md) · [PRINCIPLES.md](PRINCIPLES.md) · [CONTRIBUTING.md](CONTRIBUTING.md)
