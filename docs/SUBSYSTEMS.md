# 🧩 Engenharia de Subsistemas Desacopláveis

> Arquitetura de ativação granular por ramos (`etc/`) e subsistemas opt-in sem efeitos colaterais ou dívida cognitiva.

---

## 🧭 Princípio de Isolamento & Custo Zero

A configuração do GNU Emacs organiza funcionalidades em **grandes ramos modulares** (`init/`, `editor/`, `apps/`, `lang/`, `tools/`) compostos por **subsistemas independentes** controlados pelo registro declarativo `emacs/subsystems-registry` em [`init.el`](../init.el):

- **Autodetecção Oportunística:** subsistemas com dependências externas (`treesit`, `ai`, `minuet`, `eaf`, `latex`) só ativam quando compiladores, runtimes ou credenciais existem no sistema.
- **Sobrescrita Explícita (`EMACS_*`):** toda flag aceita `1`/`0`, `true`/`false`, `yes`/`no` em tempo de inicialização via ambiente do SO.
- **Zero Efeito Colateral Quando Desativado:** nenhum subsistema cria diretórios em `$HOME` no boot (ex.: `~/.local/share/org` só é criado sob demanda via `org/open-todo`, `org-capture`, `org-agenda` ou `denote`) nem dispara carregamento ansioso no boot.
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
| `latex`     | `lang`   | `EMACS_LATEX`        | `latex/enable`     | `lualatex` ou `latex` no `PATH`       | AUCTeX, previews e pipeline `lualatex`                                                          |
| `org-suite` | `apps`   | `EMACS_ORG_SUITE`    | `org-suite/enable` | `t` (Ativo, criação sob demanda)      | Suíte estendida `~/.local/share/org`, `denote`, `org-noter` e `ox-pandoc`                       |
| `notes`     | `apps`   | `EMACS_NOTES`        | `notes/enable`     | `t` (Ativo, sem criar pastas no boot) | To-do local `~/.local/share/org/todo.org` (`C-c o T`) e `*notes-quick*` em `org-mode`           |
| `cp`        | `tools`  | `EMACS_CP`           | `cp/enable`        | `t` (Ativo)                           | Caderno Org efêmero (`C-c C-p o`) + runner Python/C++ `<f9>` (`AC`/`WA`)                        |

---

## 📂 Subsistema de Notas, To-Do Local & Manuais (`notes`, `org-suite`, `Manual`)

Em vez de criar `~/org/` à força ou misturar tarefas locais da máquina com documentos sincronizados na nuvem (OneDrive), a camada de notas separa dois escopos:

1. **Camada Leve `notes` (`EMACS_NOTES=1`, padrão):**
    - **`~/.local/share/org/` (`$XDG_DATA_HOME/org` / `$EMACS_ORG_DIR`):** caminho local padrão em UNIX e Windows para `todo.org`, `notes.org` e `journal.org`, criado apenas sob demanda (`C-c o T` `org/open-todo` ou `org-capture`).
    - **`notes/open` (`C-c o N`):** abre seletor quando existe pasta dedicada de notas; sem pasta dedicada, abre direto o rascunho `*notes-quick*` (`C-c o Q`) sempre em `org-mode`.
2. **Suíte Estendida `org-suite` (`EMACS_ORG_SUITE=1`, padrão ativo sob demanda):**
    - Habilita agenda unificada, templates completos do `org-capture`, `denote`, `org-noter`, `org-download` e exportadores `ox-latex`/`ox-pandoc`.
3. **`Manual` Offline-First (`C-c o M` / botão `Manual`):**
    - Em UNIX aplica cascata `man` → `woman` → `info`; no Windows usa `woman` (quando há manpages MSYS2/Git) com fallback imediato para `info` embutido do Emacs. Com `C-u`, abre menu explícito (`man` / `woman` / `mandoc` / `info`).
4. **`Remote` / TRAMP (`C-c o c` / botão `Remote`):**
    - Descobre dinamicamente VPS em nuvem (`Vault/servers/hosts.env` com chaves SSH `0600`), **todas as VMs locais multi-OS** registradas em `~/.local/state/shell/vms/*.env` (`lx`, `fb`, `ob`, `nb`, `il` e instâncias `-n <nome>` em FreeBSD Bhyve, Linux KVM, OpenBSD VMM, NetBSD NVMM, illumos Bhyve, macOS QEMU e Windows Hyper-V), além de **Containers/Jails locais** (FreeBSD Bastille `fbc`, FreeBSD Linuxulator `lxc`, Linux Incus, illumos Zones e Windows WSL). Abre arquivos direto via TRAMP (`/ssh:`, `/doas::`/`/sudo::` ou `/incus:`); com `C-u`, abre sessão de terminal interativa.

---

## ⚔️ Programação Competitiva Zero-Bloat em Org-mode (`cp` / `Contest`)

Uma única estrutura Org genérica focada em **Codeforces, AtCoder, CSES, LeetCode, Advent of Code, Beecrowd, Judge0, ICPC/OBI/SBC, USACO, Kattis e SPOJ** funciona para **qualquer linguagem** suportada em `cp/org-languages-alist` (**Python, C++, C, Java, Rust, Go, Haskell, JS, TS, Lua**) sem templates pesados nem dependência de `ob-*`:

- `C-c C-p o` (`contest` / aliases `cp/org` e `leetcode` / botão `Contest`): escolhe a linguagem e o toolchain (`linguagem (binário)`, ordenados lexicograficamente com instalados primeiro) e abre o caderno `*contest*` em `contest-mode` com `* Enunciado`, `* Casos` (`** Caso N` com `Entrada:` e `Esperado:`), `* Solução` (`** Solução N`) e `* Saída` — sem obrigar salvar em disco.
- `<f2>` (`contest-run` / `cp/org-run`): compila e executa a solução ativa **assincronamente** (sem travar o Emacs, com cancelamento em `C-c C-p x` ou clicando em `Running...`), com limite de tempo (`3.0`s), memória (`256` MiB) e stack C/C++ (`256` MiB), preenchendo `* Saída` com veredito colorido e tempo em `ms` (**`AC`**, **`OK`**, **`WA`**, **`CE`**, **`RTE`**, **`TLE`** ou **`MLE`**); clique direito em `Run`/`Trace` roda todas as soluções em comparativo (total `casos×soluções`) e em `Copy`/`Solution` exporta todas em Markdown.
- `C-c C-p n` (`cp/new-problem`) + `C-c C-p w` (`cp/workspace`): fluxo clássico de arquivo isolado + `in.txt`.
- `C-c C-p i` (`cp/insert-snippet`): descobre dinamicamente arquivos `.cpp`/`.hpp`/`.h` em `$CP_TEMPLATES_DIR` ou `~/Workspace/Training/{Algorithms,Marathon}`.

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
