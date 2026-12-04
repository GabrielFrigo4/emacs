---
name: universal-emacs
description: >-
    Runbook operacional interno do repositório Emacs (GNU Emacs 30+, Elpaca,
    Tree-sitter ABI >= 14, Eglot, modos vendor usr/local/*, arquitetura quádrupla
    de terminais, cursor tri-modal e testes em modo batch). Usar ao manter ou
    auditar esta configuração.
---

# 🔮 Universal Emacs — Runbook Operacional do Repositório

Diretrizes internas para desenvolvimento, manutenção, compilação Tree-sitter e validação da configuração GNU Emacs 30+ (preparada para 31+) instalada em `${HOME}/.emacs.d`.

---

## 🏛️ 1. Arquitetura FHS, Lexical Binding & Docstrings

- **Baseline & FHS:** Exige GNU Emacs 30+ (Tree-sitter ABI $\ge 14$, `libgccjit`, `eglot`). Separação estrita: `early-init.el` (`var/cache/eln-cache/`), `init.el`, `etc/{init,editor,lang,tools,apps}/`, `lib/`, modos vendor _in-tree_ em `usr/local/` (`aweshell`, `aweww`, `emacs-lisp-ts-mode`, sem submódulos) e estado volátil ignorado em `var/`. Zero symlinks manuais.
- **Lexical Binding (Linha 1):** Todo `.el` inicia estritamente com `;;; -*- lexical-binding: t -*-` na Linha 1, antes de qualquer régua (`;; ----...`) ou seção de 32 colunas (`;;; ================================` / `;;; --------------------------------`).
- **Autodocumentação Elisp:** 100% de `defun`, `defmacro`, `defvar`, `defcustom` e `defface` requerem docstring completa (1ª linha $\le 80$ cols, argumentos em `MAIÚSCULAS`, links `` `simbolo' ``), sem comentários narrativos `;;`.

---

## 🖥️ 2. Runtime, Terminais, EXWM & Pacotes Internos

- **Isolamento Per-Frame & Tool-Bar:** `interface/setup-frame`, `typography/init` e `interface/apply-tool-bar` rodam via `after-make-frame-functions` e `server-after-make-frame-hook` (`tool-bar-lines 0`, `tool-bar-mode -1`, `menu-bar`/`scroll-bar` apenas em frames gráficos).
- **Cursor & Seleção Estável:** Preserve `track-mouse nil` em todos os buffers (inclusive Dashboard e Aweshell) para não corromper `mouse-drag-track`.
- **Ortografia Bilíngue sem `/usr/bin/look`:** Desative `text-mode-ispell-word-completion` e `ispell-look-p` (`nil`), operando `hunspell` com `en_US,pt_BR` via `ispell-hunspell-add-multi-dic`.
- **Arquitetura Quádrupla de Terminais (`aweshell`, `eat`, `vterm`, `term`):**
    - `aweshell` (`usr/local/aweshell`): Eshell primário com Ghost Completion, `_ui_*` em paridade com `Shell/core/ui.sh` e matriz 2×2 de temas `multi`/`multi-mini`/`single`/`single-mini`. Consulte [`references/aweshell-parity.md`](references/aweshell-parity.md).
    - `eat`: Standalone (`M-x eat`, cascata `zsh -> bash -> sh`, Evil `eat-semi-char-mode`/`eat-emacs-mode`) e acoplado via `eat-eshell-mode` + `eat-eshell-visual-command-mode`, com retorno automático via `aweshell/cleanup-visual-buffer`.
    - `vterm` via `emacsmirror/vterm` (`master`) e `term`/`ansi-term` como retaguarda POSIX.
- **Dual-Realm EXWM / EWM:** Preserva atalhos nativos em terminais (`aweshell`, `vterm`, `eat`) e delega atalhos ergonômicos para apps X11/Wayland com sincronização Clipboard/Primary Selection.
- **Política de Pacotes & EmacsMirror:** Pacotes presentes no mirror usam `:ensure (:type git :host github :repo "emacsmirror/<pkg>" :branch "master")` validados via `git ls-remote --symref`; pacotes externos apontam ao host upstream (ex.: `:host codeberg :repo "akib/emacs-eat"`).

---

## 🎨 3. Cursor & Renderização Tri-Modal (GUI vs. PTY vs. Raw TTY)

- **Armadilha de `(getenv "TERM")`:** `tramp`/`comint` alteram `TERM=dumb`. Inspecione sempre `(tty-type frame)` (`display-raw-tty-p` em `lib/core.el`, `emacs/set-terminal-cursor` em `etc/editor/editor.el`).
- **Silent `-nw` & Faces 16 Cores (`interface/apply-tty-faces`):** `early-init.el` define `load-prefer-newer t`, `site-run-file nil`, oculta `menu-bar-lines` em TTY e silencia `inhibit-message t` até `emacs-startup-hook`. Faces TTY combinam os 8 nomes ANSI (`black`..`white`) com `:weight 'bold`.
- **Formas de Cursor:**
    - **GUI Wayland/PGTK (Evil):** `normal='box`, `insert='(bar . 2)`, `visual='hollow`, `replace='(hbar . 3)`, `operator='(hbar . 3)`, `emacs='(bar . 2)`.
    - **PTY Gráfico & FreeBSD `vt(4)` (DECSCUSR):** `insert/emacs/minibuffer=\e[5 q`, `normal/visual=\e[1 q`, `replace/operator=\e[3 q`, `exit/suspend=\e[0 q`.
    - **Linux Console (`(string-equal (tty-type frame) "linux")`):** `insert/emacs=\e[?2c`, `minibuffer=\e[?3c`, `operator/replace=\e[?4c`, `visual=\e[?5c`, `normal=\e[?6c`, restaurando `\e%G\e[?16;238;0c` em `suspend-hook` e `kill-emacs-hook`.

---

## 🛠️ 4. Quality Gates, Tree-sitter, Flags & Launcher

```sh
make test
./emacs.sh test
make treesit
make upmodes
make indent
sh bin/indent-all.sh
emacs -Q --batch -l early-init.el -l init.el --eval '(message "Emacs init OK")'
```

- **`make test`** executa `batch` (parênteses + boot + `eat`), `test-filter` (`test/test-obsolete-filter.el`) e `test-guards` (`test/test-runtime-guards.el`).
- **Feature Toggles:** `EMACS_AI=1`, `EMACS_LSP=0`, `EMACS_TREESIT=0`, `EMACS_EAF=0`.
- **Launcher Eshell:** `esh` / `open-eshell` em sessões gráficas ou `M-x esh` / `M-x eshell` (`aweshell/new`).

---

## 🔗 5. Referências do Repositório

- [GNU Emacs Manual](https://www.gnu.org/software/emacs/manual/html_node/emacs/index.html) | [Elisp Reference](https://www.gnu.org/software/emacs/manual/html_node/elisp/index.html) | [Elpaca](https://github.com/progfolio/elpaca)
- [Aweshell](https://github.com/GabrielFrigo4/aweshell) | [Aweww](https://github.com/GabrielFrigo4/aweww) | [Emacs Lisp Tree-sitter Mode](https://github.com/GabrielFrigo4/emacs-lisp-ts-mode)
