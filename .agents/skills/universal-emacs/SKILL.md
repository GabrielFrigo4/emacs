---
name: universal-emacs
description: >-
    ATIVE ao manter, auditar ou depurar o repositório Editor/Emacs: GNU Emacs moderno,
    Elpaca, Tree-sitter nativo, Eglot, modos vendor usr/local/* (aweshell, aweww),
    arquitetura quádrupla de terminais, cursor tri-modal e testes em modo batch.
---

# Universal Emacs — Runbook Operacional

Diretrizes para manutenção, compilação Tree-sitter e validação da configuração modular do GNU Emacs moderno instalada em `${HOME}/.emacs.d`.

## 1. Arquitetura FHS, Lexical Binding e Docstrings

- **Baseline e FHS:** GNU Emacs moderno com Tree-sitter nativo, `libgccjit` e `eglot`. Estrutura: `early-init.el` (`var/cache/eln-cache/`), `init.el`, `etc/{init,editor,lang,tools,apps}/`, `lib/`, modos vendor _in-tree_ em `usr/local/` (`aweshell`, `aweww`, `emacs-lisp-ts-mode`, sem submódulos) e estado volátil em `var/`. Zero symlinks manuais.
- **Lexical binding (linha 1):** todo `.el` inicia com `;;; -*- lexical-binding: t -*-` na linha 1, antes de qualquer régua (`;; ----...`) ou seção de 32 colunas (`;;; ===...` / `;;; ---...`).
- **Autodocumentação Elisp:** todos os `defun`, `defmacro`, `defvar`, `defcustom` e `defface` exigem docstring completa (1ª linha ≤ 80 cols, argumentos em `MAIÚSCULAS`, links `` `simbolo' ``), sem comentários narrativos `;;`.

## 2. Runtime, Terminais, EXWM e Pacotes

- **Isolamento per-frame e tool-bar:** `interface/setup-frame`, `typography/init` e `interface/apply-tool-bar` rodam via `after-make-frame-functions` e `server-after-make-frame-hook` (`tool-bar-lines 0`, `tool-bar-mode -1`, `menu-bar`/`scroll-bar` apenas em frames gráficos).
- **Cursor e seleção:** preserve `track-mouse nil` em todos os buffers (inclusive Dashboard e Aweshell) para não corromper `mouse-drag-track`.
- **Ortografia bilíngue:** desative `text-mode-ispell-word-completion` e `ispell-look-p` (`nil`), operando `hunspell` com `en_US,pt_BR` via `ispell-hunspell-add-multi-dic`.
- **Quatro terminais (`aweshell`, `eat`, `vterm`, `term`):**
    - `aweshell` (`usr/local/aweshell`): Eshell primário com Ghost Completion, `_ui_*` em paridade com `Shell/core/ui.sh` e matriz 2×2 `multi`/`multi-mini`/`single`/`single-mini`. Consulte [references/aweshell-parity.md](references/aweshell-parity.md).
    - `eat`: standalone (`M-x eat`, cascata `zsh → bash → sh`, Evil `eat-semi-char-mode`/`eat-emacs-mode`) e acoplado via `eat-eshell-mode` + `eat-eshell-visual-command-mode`, com retorno via `aweshell/cleanup-visual-buffer`.
    - `vterm` via `emacsmirror/vterm` (`master`) e `term`/`ansi-term` como retaguarda POSIX.
- **Dual-Realm EXWM / EWM:** preserva atalhos nativos em terminais e delega atalhos ergonômicos para apps X11/Wayland com sincronização Clipboard/Primary Selection.
- **Pacotes e EmacsMirror:** pacotes presentes no mirror usam `:ensure (:type git :host github :repo "emacsmirror/<pkg>" :branch "master")` validados via `git ls-remote --symref`; externos apontam ao upstream (ex.: `:host codeberg :repo "akib/emacs-eat"`).

## 3. Cursor e Renderização Tri-Modal (GUI vs. PTY vs. Raw TTY)

- **Armadilha de `(getenv "TERM")`:** `tramp`/`comint` alteram `TERM=dumb`; inspecione `(tty-type frame)` (`display-raw-tty-p` em `lib/core.el`, `emacs/set-terminal-cursor` em `etc/editor/editor.el`).
- **Silent `-nw` e faces 16 cores:** `early-init.el` define `load-prefer-newer t`, `site-run-file nil`, oculta `menu-bar-lines` em TTY e mantém `inhibit-message t` até `emacs-startup-hook`. Faces TTY combinam os 8 nomes ANSI (`black`..`white`) com `:weight 'bold`.
- **Formas de cursor:**
    - **GUI Wayland/PGTK (Evil):** `normal='box`, `insert='(bar . 2)`, `visual='hollow`, `replace='(hbar . 3)`, `operator='(hbar . 3)`, `emacs='(bar . 2)`.
    - **PTY gráfico e FreeBSD `vt(4)` (DECSCUSR):** `insert/emacs/minibuffer=\e[5 q`, `normal/visual=\e[1 q`, `replace/operator=\e[3 q`, `exit/suspend=\e[0 q`.
    - **Linux console (`(string-equal (tty-type frame) "linux")`):** `insert/emacs=\e[?2c`, `minibuffer=\e[?3c`, `operator/replace=\e[?4c`, `visual=\e[?5c`, `normal=\e[?6c`, restaurando `\e%G\e[?16;238;0c` em `suspend-hook` e `kill-emacs-hook`.

## 4. Quality Gates, Flags e Referências

```sh
make test
./emacs.sh test
make treesit
make upmodes
make indent
emacs -Q --batch -l early-init.el -l init.el --eval '(message "Emacs init OK")'
```

- `make test` executa `batch` (parênteses + boot + `eat`), `test-filter` (`test/test-obsolete-filter.el`) e `test-guards` (`test/test-runtime-guards.el`).
- Toggles: `EMACS_AI=1`, `EMACS_LSP=0`, `EMACS_TREESIT=0`, `EMACS_EAF=0`. Launcher: `esh` / `open-eshell` ou `M-x esh` (`aweshell/new`).
- Referências: [GNU Emacs Manual](https://www.gnu.org/software/emacs/manual/html_node/emacs/index.html) | [Elisp Reference](https://www.gnu.org/software/emacs/manual/html_node/elisp/index.html) | [Elpaca](https://github.com/progfolio/elpaca) | [Aweshell](https://github.com/GabrielFrigo4/aweshell) | [Aweww](https://github.com/GabrielFrigo4/aweww) | [Emacs Lisp Tree-sitter Mode](https://github.com/GabrielFrigo4/emacs-lisp-ts-mode).
