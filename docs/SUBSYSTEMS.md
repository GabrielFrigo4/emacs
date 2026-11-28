# 🧩 Engenharia de Subsistemas Desacopláveis

> Arquitetura de ativação granular por ramos (`etc/`) e subsistemas opt-in sem efeitos colaterais ou dívida cognitiva.

---

## 🧭 Princípio de Isolamento & Custo Zero

A configuração do GNU Emacs organiza funcionalidades em **grandes ramos modulares** (`init/`, `editor/`, `apps/`, `lang/`, `tools/`) compostos por **subsistemas independentes** controlados pelo registro declarativo `emacs/subsystems-registry` em [`init.el`](../init.el):

- **Autodetecção Oportunística:** subsistemas com dependências externas (`treesit`, `ai`, `minuet`, `eaf`, `latex`) só ativam quando compiladores, runtimes ou credenciais existem no sistema.
- **Sobrescrita Explícita (`EMACS_*`):** toda flag aceita `1`/`0`, `true`/`false`, `yes`/`no` em tempo de inicialização via ambiente do SO.
- **Zero Efeito Colateral Quando Desativado:** nenhum subsistema desativado cria diretórios em `$HOME` (ex.: `~/org` só existe se `EMACS_ORG_SUITE=1`) nem dispara carregamento ansioso no boot.
- **Inspeção em Tempo Real:** execute `M-x emacs/subsystems-status` para abrir o painel `*Subsystems*` com o ramo, variável de controle, estado ativo/inativo e descrição de cada subsistema.

---

## 📊 Matriz de Subsistemas Registrados

| Subsistema  | Ramo     | Variável de Ambiente | Símbolo Elisp      | Padrão / Detecção                     | Papel Operacional                                                                               |
| :---------- | :------- | :------------------- | :----------------- | :------------------------------------ | :---------------------------------------------------------------------------------------------- |
| `scroll`    | `editor` | `EMACS_SCROLL`       | `scroll/enable`    | `t` (Ativo)                           | Scroll suave adaptativo (`ultra-scroll` / `pixel-scroll`)                                       |
| `treesit`   | `editor` | `EMACS_TREESIT`      | `treesit/enable`   | `treesit-available-p`                 | Gramáticas e remapeamento nativo Tree-sitter (ABI $\ge 14$)                                     |
| `lsp`       | `editor` | `EMACS_LSP`          | `lsp/enable`       | `t` (Ativo)                           | `lsp-mode`, `yasnippet` e ganchos sob demanda por binário                                       |
| `minuet`    | `apps`   | `EMACS_MINUET`       | `minuet/enable`    | `GEMINI_API_KEY` ou `.authinfo`       | Completamento inline assistido por IA                                                           |
| `ai`        | `apps`   | `EMACS_AI`           | `ia/enable`        | API key, `.authinfo`, `ollama` ou CLI | 3 camadas: Ollama (`gemma4`), APIs (`Gemini`/`OpenAI`/`Claude`/`DeepSeek`) e CLI (`agy-inline`) |
| `acp`       | `apps`   | `EMACS_ACP`          | `acp/enable`       | `nil` (Opt-in)                        | Sessões agênticas estruturadas (`agy acp` / `agent-shell`)                                      |
| `eaf`       | `apps`   | `EMACS_EAF`          | `eaf/enable`       | Frame gráfico + `opt/eaf` + `python3` | Emacs Application Framework (QT/WebEngine)                                                      |
| `latex`     | `lang`   | `EMACS_LATEX`        | `latex/enable`     | `latex` ou `pdflatex` no `PATH`       | AUCTeX, previews e pipeline `xelatex`                                                           |
| `org-suite` | `apps`   | `EMACS_ORG_SUITE`    | `org-suite/enable` | `nil` (Opt-in)                        | Suíte estendida `~/org`, `denote`, `org-noter` e `ox-pandoc`                                    |
| `notes`     | `apps`   | `EMACS_NOTES`        | `notes/enable`     | `t` (Ativo, sem criar pastas)         | Cascata leve `notes/open`, `notes/search` e `notes/quick`                                       |
| `cp`        | `tools`  | `EMACS_CP`           | `cp/enable`        | `t` (Ativo)                           | Runner `<f9>`, `cp/workspace`, starter e snippets externos                                      |

---

## 📂 Subsistema de Notas vs. Suíte Org (`notes` & `org-suite`)

Em vez de forçar a criação de `~/org/` ou depender de sincronização imediata de arquivos na nuvem, a camada de notas separa dois níveis:

1. **Camada Leve `notes` (`EMACS_NOTES=1`, padrão):**
    - `notes/resolve-dir` procura diretórios já existentes em cascata (`$EMACS_NOTES_DIR` -> `~/org` -> `~/Notes` -> `~/Notas` -> `~/OneDrive/Documentos` -> `~/OneDrive/Documents` -> `~/Documentos` -> `~/Documents` -> `~`) sem criar pastas novas.
    - `C-c o N` (`notes/open`), `C-c o S` (`notes/search`) e `C-c o Q` (`notes/quick` em buffer efêmero `*notes-quick*`) permitem capturar e buscar imediatamente com zero carga cognitiva.
2. **Suíte Estendida `org-suite` (`EMACS_ORG_SUITE=1`, opt-in):**
    - Habilita agenda unificada, templates completos do `org-capture`, `denote`, `org-noter`, `org-download` e exportadores `ox-latex`/`ox-pandoc`.

---

## ⚔️ Programação Competitiva Zero-Bloat (`cp`)

O repositório de configuração do Emacs **não armazena bibliotecas nem templates extensos de algoritmos** internamente:

- `C-c C-p n` (`cp/new-problem`): gera apenas um esqueleto mínimo C++23 (`fast I/O`) quando o arquivo está vazio e abre o layout de 3 painéis (`cp/workspace`).
- `<f9>` (`cp/compile-and-run`): compila e executa C++23/C23 (com sanitizers no UNIX) ou Python/Lua alimentando `in.txt`.
- `C-c C-p i` (`cp/insert-snippet`): descobre dinamicamente arquivos `.cpp`/`.hpp`/`.h` em `$CP_TEMPLATES_DIR` ou `~/Documentos/Training/{Algorithms,Marathon}` quando presentes localmente.

---

## 🪟 Estratégia Híbrida de Terminal no Windows 11

No GNU Emacs para Windows (`w32`), subprocessos nativos utilizam pipes anônimos sem `ConPTY` integrado no núcleo C. Por isso:

- **`aweshell`** é o shell primário dentro do Emacs no Windows (execução direta e ponte PowerShell sem depender de PTY).
- **`C-c E` / `C-c o e` (`shell/open-terminal`), `agy*` e TUIs no `Aweshell`:** com `shell/windows-prefer-wt` ativo (padrão), abrem nativamente no **Windows Terminal (`wt.exe -d <dir>`)** — cobrindo `agy`, `nvim`, `hx`, `btop`, `lazygit`, `yazi` e demais comandos visuais.
- **`C-c C-e` / `C-u C-c E` (`eat`):** quando invocado explicitamente no Windows, endurece o wrapper `conhost.exe` desativando `PSReadLine`, injetando `TERM=xterm-256color` e isolando o patch CRLF exclusivamente para `windows-nt`.

---

## 🧠 Arquitetura de 3 Camadas de IA (`ai` & `acp`)

Os provedores de IA dentro do Emacs são **complementares** (sem concorrência):

1. **Local Offline (Ollama):** `gemma4:e2b` / `gemma4:e4b` via `gptel` (zero custo, privacidade local, toggle `C-c T`).
2. **APIs Diretas em Nuvem:** Google Gemini, OpenAI ChatGPT, Anthropic Claude (`claude-backend`) e DeepSeek com troca rápida em **`C-c I g`** (`ai/select-gptel-backend`), além de `minuet` e diretivas (`code`, `org`, `cp-coach`, `gamedev`).
3. **Backend CLI & ACP (`agy` / `claude`):** **`agy-inline`** (`C-c o I` ou `C-c I i`) consulta `agy -p` assincronamente abrindo Markdown em `*ai-cli*` (ou aplica direto no buffer com `C-u` / **`C-c I r`** `ai/cli-rewrite`), **`C-c I b`** alterna o CLI ativo e **`EMACS_ACP=1`** (`C-c I a`) habilita sessões `agy acp` via `agent-shell`. Já os comandos interativos **`agy`**, `a`, `aa`, `agyc`, `agya` no Aweshell (no Windows via `wt.exe`) ou no botão **`Antigravity`** do Dashboard abrem a sessão interativa completa/IDE.
