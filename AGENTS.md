<!-- template:sync -->

# AI Agent Briefing

> Diretrizes canônicas, invariantes de engenharia e protocolo operacional para agentes de IA nos repositórios do ecossistema.

## Ordem de Leitura Local

1. [README.md](README.md): arquitetura, stack, topologia e comandos do repositório.
2. [TODO.md](TODO.md): status operacional, cobertura e roadmap.
3. [PRINCIPLES.md](PRINCIPLES.md): os 22 princípios UNIX e Clean Code.
4. [CONTRIBUTING.md](CONTRIBUTING.md): fluxo Git, commits semânticos e quality gates.
5. `ENVIRONMENT.md`: arquitetura federada do ecossistema (quando presente na raiz).

## Protocolo de Esclarecimento

- **Agente → Usuário:** esclareça ambiguidades de escopo, trade-offs críticos ou riscos colaterais antes de executar, usando a ferramenta de pergunta da plataforma ou um bloco destacado no formato `Confirmação / Dúvida => Justificativa` com `(Recomendado: ...)`. Exceto em ações destrutivas ou irreversíveis, omissão equivale a confirmar a opção recomendada.
- **Worker → Master:** subagentes pausam mutações e reportam ao orquestrador pai quando o contrato divergir do código real.

## Invariantes Críticas

1. **Bancada vs. produção (Zero-Dirty):** resolva a bancada dinamicamente (`$WORKSPACE_DIR`, hub ativo ou o próprio repo autônomo). Nunca edite clones de runtime (`~/.local/share/*`, `/usr/local/share/*`, `~/.config/*`, `~/.emacs.d`, `~/.vim`) nem os symlinks `~/.gemini/config/skills` e `rules` (edite em `Profile/agents/`). Valide, comite e envie na bancada; propague à produção via `git pull --ff-only`.
2. **Hermetismo (`rm -rf .agents`):** código, build e runtime de produção não dependem de `.agents/` nem `skills/`.
3. **Out-of-the-Box (`0755`/`0644`/`0700`/`0600`):** o repositório opera logo após `git clone`, sem `chmod +x` manual nem lembretes manuais para dependências obrigatórias.
4. **Comentários e documentação formal:** apenas comentários de _Sistema_ e _Estruturais 64/32_ (zero narrativos em código, configs ou blocos Markdown). Documentação formal de símbolos (docstrings e doc-comments) é documentação, não comentário, permitida no topo do módulo, tipos e funções/métodos em qualquer linguagem suportada.
5. **Portabilidade e 7 SOs:** suporte nativo a `Linux`, `FreeBSD`, `Windows`, `macOS`, `OpenBSD`, `NetBSD` e `illumos` via detecção dinâmica (`uname -s`), sem versões fixas. Scripts portáveis `sh` usam `#!/usr/bin/env sh`, `set -eu` e evitam `local` (compatíveis com `dash`, NetBSD `sh` e `ksh93`); `Shell` interativo foca na Classe Ouro (`zsh`, `bash`, FreeBSD `sh`, OpenBSD `ksh`).
6. **CI pós-push e `template:sync`:** após `git push`, rode `make actions` para confirmar workflows verdes e `make actions-logs` em falhas; nunca rode `make actions-cancel` no hub após push em filhos. Arquivos gerenciados por `Template/` levam `template:sync` no topo; blocos `template:sync:local:start`..`end` são preservados.

## Quality Gates

| Comando       | Finalidade                                         |
| :------------ | :------------------------------------------------- |
| `make help`   | Exibe o catálogo interativo de comandos            |
| `make test`   | Executa a suíte de testes locais                   |
| `make audit`  | Executa auditoria estática e integridade           |
| `make format` | Formata código e documentação (Prettier e linters) |
| `make ci`     | Executa a pipeline local completa                  |
| `make hooks`  | Configura ganchos Git com permissões canônicas     |
