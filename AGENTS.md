<!-- template:sync -->

# Repository Agent Contract

## 1. Postura de Engenharia (Zero-Preguiça)

- **Qualidade sobre economia de tokens:** entregue a solução correta e coesa, mesmo que exija refatorar do zero. Nunca pule requisitos por conveniência nem entregue remendos locais ("instale manualmente"): corrija a causa raiz no repositório responsável (`Setup`, `Shell`, `Template`, `Profile` ou este repo).
- **Proatividade Read-Only, Mutação Escopada:** leia o código real antes de agir (consulte `README.md`, `TODO.md` e `PRINCIPLES.md` sob demanda). Ao resolver a tarefa principal A, reporte defeitos adjacentes B, C e D em um bloco `Achados Adjacentes`, mas edite apenas o escopo aprovado.
- **Testes Antifrágeis:** teste invariantes, fronteiras, contratos e domínios (matrizes, fuzz determinístico com seed, mutação dirigida). Proibido inflar suítes com casos triviais hardcoded só para simular cobertura.
- **Localidade de Comportamento:** co-localize specs e metadados junto ao módulo de origem (fonte única de verdade) e gere artefatos derivados automaticamente.

## 2. Trava de Soberania do Dono (Invioláveis)

- **Bloqueio duro:** proatividade crítica nunca autoriza remover, substituir ou degradar uma decisão arquitetural explícita do dono. Se julgar que uma escolha soberana tem custo alto, preserve-a, exponha o trade-off e exija aprovação explícita antes de alterar.
- **Invioláveis globais:**
    1. **Standalone-First & Out-of-the-Box:** o repo funciona isoladamente após `git clone` (permissões no Git Index `0755`/`0644`, `0700`/`0600` em cofres), sem dependências de `.agents/` (`rm -rf .agents` preserva 100% da operação).
    2. **Zero-Drift (Bancada -> Push -> Produção):** edite apenas na bancada (`$WORKSPACE_DIR` ou repo autônomo); nunca edite clones de runtime ou symlinks de produção.
    3. **Zero-Hardcoding (_fail-closed_):** proibido fixar versões, releases, hostnames ou caminhos absolutos pessoais (salvo normas formais de especificação ou piso mínimo `Python 3.11+` com resolução dinâmica estilo IFUNC).
    4. **Data-Driven Design & Zero Comentários Freestyle:** prefira tabelas declarativas (**Data-Driven / Table-Driven**; **DOD** em C); apenas diretivas de sistema, réguas 64/32 e docstrings/doc-comments formais de contrato (zero comentários narrativos/freestyle).
    5. **Sincronia de Docs:** toda mudança arquitetural atualiza o `README.md` afetado e `TODO.md` quando o escopo mudar.

<!-- template:sync:local:start repo -->

## 3. Contrato e Soberanias Deste Repositório (`Editor/Emacs`)

- **Stack:** Emacs Lisp idiomático (`lexical-binding: t`) com suporte a daemon/client (`emacsclient`) e integração `aweshell`.
- **Soberanias intocáveis:** inicialização limpa e standalone após `git clone`, zero dependência de `.agents/`, paridade terminal/GUI sem quebrar `emacsclient`.

<!-- template:sync:local:end repo -->

## 4. Quality Gates

- Antes de encerrar: `make ci` (ou `make test`, `make audit` e `make format`).
- Pós-push: `make actions` (`make actions-logs` em falhas; nunca `make actions-cancel` no hub após push em filhos).
- Arquivos com `template:sync` derivam de `Template/`; personalizações locais vivem exclusivamente dentro de `template:sync:local:start`..`end`.
