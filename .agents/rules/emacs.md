---
description: Regras de engenharia, lexical-binding, docstrings Elisp e modo nativo para a configuração do GNU Emacs.
globs: "**/*"
always_on: true
---

# Emacs — Regras de Engenharia

Diretrizes de desenvolvimento para a configuração modular do GNU Emacs (`${HOME}/.emacs.d`).

## Invariantes de Código Elisp

1. **Robustez e fail-safe:** módulos dependentes de ferramentas externas (`gcc`, `libvterm`, `tree-sitter`) ou rede (`elpaca`, `llm`, `gptel`) devem usar checagens (`executable-find`, `condition-case`) e toggles em `init.el`.
2. **Arquitetura de comentários em 3 camadas:** topo com 64 `-` (`;; ----...`), seções principais com 32 `=` (`;;; ====...`) e subseções com 32 `-` (`;;; ----...`). Não use comentários narrativos inline.
3. **Namespace e escopo:** variáveis e funções privadas devem usar prefixo semântico (ex.: `scroll/`, `treesit/`, `ia/`), sem poluir o namespace global com símbolos curtos.
4. **Performance de inicialização:** adie pacotes pesados (`:defer t`, `with-eval-after-load`) e mantenha o boot interativo enxuto.
5. **Lexical binding na linha 1:** todo arquivo `.el` deve começar com `;;; -*- lexical-binding: t -*-` na linha 1, evitando warnings do compilador nativo e do byte-compiler em versões modernas do GNU Emacs e otimizando `.eln`.
6. **Padrão modal (Emacs nativo + `C-z` local):** o Emacs inicia em modo nativo em todos os buffers, `M-x` e minibuffer (sem `(evil-mode 1)` global). O modo Vim (`evil`) é ativado apenas sob demanda e por buffer via `C-z` (`evil-local-mode`).
7. **Autodocumentação Elisp:** todos os `defun`, `defmacro`, `defvar`, `defcustom` e `defface` devem possuir docstrings completas e autônomas (distintas de comentários `;;` narrativos, que não são permitidos): primeira linha concisa de ≤ 80 colunas, parâmetros formais em `MAIÚSCULAS` (ex.: `ARGS`, `FRAME`, `DIR`) e referências a símbolos na notação `` `simbolo' `` para hiperlinks em `*Help*` (`C-h f`, `C-h v`, `C-h k`, `which-key`).
