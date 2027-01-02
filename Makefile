.POSIX:
.SILENT:
# template:sync

MAKEFLAGS += --no-print-directory -s

# template:sync:local:start header
# ----------------------------------------------------------------
# Makefile: Emacs Lisp Suite
# ----------------------------------------------------------------
# template:sync:local:end header

_PY_                 = python3
_PY_Windows_NT       = python
PYTHON              ?= $(_PY_$(OS))
PY                   = $(PYTHON) -B -X utf8
TASKS                = $(PY) .scripts/tasks
_MODE_WIN_           = PY
_MODE_WIN_UCRT64     = SH
_MODE_WIN_MSYS       = SH
_MODE_WIN_MINGW64    = SH
_MODE_WIN_MINGW32    = SH
_MODE_WIN_CLANG64    = SH
_MODE_WIN_CLANGARM64 = SH
_MODE_               = SH
_MODE_Windows_NT     = $(_MODE_WIN_$(MSYSTEM))
_MODE                = $(_MODE_$(OS))
_UI_SH               = sh .scripts/ui.sh
_UI_PY               = $(PY) .scripts/_ui.py
UI                  ?= $(_UI_$(_MODE))
_NL_SH               = printf '\n'
_NL_PY               = $(PY) -c "print()"
_NL                  = $(_NL_$(_MODE))
_DOC_SH              = if command -v $(PYTHON) > "/dev/null" 2>&1 && [ "$$($(TASKS) check-py 2> "/dev/null" || true)" = "ok" ]; then $(TASKS) doctest; else $(UI) info "Python 3.11+ ausente; pulando doctests."; fi
_DOC_PY              = $(PY) -c "import sys, subprocess; sys.exit(subprocess.call([sys.executable, '-B', '-X', 'utf8', '.scripts/tasks', 'doctest']) if sys.version_info >= (3, 11) else 0)"
DOCTEST_OPTIONAL     = $(_DOC_$(_MODE))

LOCAL_PHONY      =
ACTIONS_REPOS    = .
HOOKS_REPOS      = .
PRETTIER_REPOS   = .
CLEAN_ARGS       =
CLEAN_SUBDIRS    =
FORMAT_DEPS      =

# template:sync:local:start vars
FORMAT_DEPS      = indent
CLEAN_ARGS       = --dir var --dir tmp --dir eln-cache --dir tree-sitter --dir elpa --dir auto-save-list --dir tramp --glob '*.elc' --glob '*.eln' --glob '*.tmp' --glob '*.log' --emacs
LOCAL_PHONY      = test test-lint test-ert test-daemon batch test-filter test-guards test-suites indent ci upmodes treesit update audit
# template:sync:local:end vars

.PHONY: help hooks format prettier lint lint-format doctest clean actions actions-audit actions-logs actions-logs-all actions-rerun actions-cancel $(LOCAL_PHONY)

### ================================
### HELP & DOCUMENTATION
### ================================
# template:sync:local:start help
help:
	. ./.scripts/ui.sh; \
	_ui_help_header "GNU Emacs — Ambiente Modular Elisp & Produtividade"; \
	_ui_help_sec "Setup & Ganchos:"; \
	_ui_help_cmd "hooks"            "Configura e aplica permissões canônicas em .githooks"; \
	_ui_help_sec "Qualidade & Formatação:"; \
	_ui_help_cmd "test"             "Valida inicialização limpa e filtros de avisos"; \
	_ui_help_cmd "doctest"          "Executa doctests Python filtrados via AST"; \
	_ui_help_cmd "test-filter"      "Valida filtro de avisos obsoletos (Elpaca vs Config)"; \
	_ui_help_cmd "test-guards"      "Valida guardas de PGTK, GTK3 e sockets do daemon"; \
	_ui_help_cmd "batch"            "Executa boot limpo batch do Emacs"; \
	_ui_help_cmd "audit"            "Audita conformidade estrutural e ausência de var/tmp"; \
	_ui_help_cmd "clean"            "Remove resíduos de execução e higieniza bancada"; \
	_ui_help_cmd "format"           "Formata arquivos Elisp e Markdown"; \
	_ui_help_cmd "indent"           "Formata e indenta arquivos Elisp"; \
	_ui_help_cmd "prettier"         "Formata documentações Markdown com Prettier"; \
	_ui_help_cmd "ci"               "Executa suíte de validação local do Emacs"; \
	_ui_help_sec "Sincronização & Modos Elisp:"; \
	_ui_help_cmd "update"           "Atualiza repositório GNU Emacs e submódulos Elisp"; \
	_ui_help_cmd "upmodes"          "Atualiza submódulos de modos locais (usr/local/*)"; \
	_ui_help_sec "Tree-sitter & Gramáticas:"; \
	_ui_help_cmd "treesit"          "Instala e compila as gramáticas Tree-sitter essenciais"; \
	_ui_help_sec "CI/CD & GitHub Actions:"; \
	_ui_help_cmd "actions"          "Resumo enxuto dos últimos runs de CI/CD (via gh)"; \
	_ui_help_cmd "actions-audit"    "Auditoria estruturada de CI/CD (jobs, falhas e sinais)"; \
	_ui_help_cmd "actions-logs"     "Exibe logs de falha dos últimos runs (via gh)"; \
	_ui_help_cmd "actions-logs-all" "Exibe log completo de todos os últimos runs (via gh)"; \
	_ui_help_cmd "actions-rerun"    "Re-executa apenas jobs falhos/cancelados"; \
	_ui_help_cmd "actions-cancel"   "Cancela todos os runs ativos/travados"; \
	printf '\n'
# template:sync:local:end help

### ================================
### SHARED TASKS & HOOKS
### ================================
hooks:
	$(TASKS) hooks $(HOOKS_REPOS)

doctest:
	$(TASKS) doctest

format: $(FORMAT_DEPS) prettier

prettier:
	$(TASKS) prettier $(PRETTIER_REPOS)

lint:
	$(TASKS) prettier --check $(PRETTIER_REPOS)

lint-format: lint

clean:
	$(PY) -c "from pathlib import Path; import subprocess; [subprocess.run([r'$(MAKE)', 'clean'], cwd=d, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL) for d in '$(CLEAN_SUBDIRS)'.split() if (Path(d) / 'Makefile').exists()]"
	$(TASKS) clean $(CLEAN_ARGS)

### ================================
### GITHUB ACTIONS CLI
### ================================
actions:
	$(TASKS) actions summary $(ACTIONS_REPOS)

actions-audit:
	$(TASKS) actions audit $(ACTIONS_REPOS)

actions-logs:
	$(TASKS) actions logs-failed $(ACTIONS_REPOS)

actions-logs-all:
	$(TASKS) actions logs-all $(ACTIONS_REPOS)

actions-rerun:
	$(TASKS) actions rerun $(ACTIONS_REPOS)

actions-cancel:
	$(TASKS) actions cancel $(ACTIONS_REPOS)

# template:sync:local:start local
### ================================
### TREE-SITTER
### ================================
treesit:
	$(UI) step "Compilando gramáticas Tree-sitter para GNU Emacs..."
	emacs -Q --batch -l early-init.el -l init.el --eval '\
		(dolist (lang (quote (elisp c cpp python bash rust go json toml yaml)))\
		  (condition-case err\
		      (progn (message "Compilando gramatica: %s..." lang) (treesit-install-language-grammar lang))\
		    (error (message "Erro ao compilar %s: %s" lang err))))' && $(UI) ok "Gramáticas Tree-sitter compiladas"

### ================================
### SUBMODULES & UPDATES
### ================================
update:
	$(UI) step "Atualizando repositório GNU Emacs..."
	git pull --ff-only 2> "/dev/null" || git pull || $(UI) warn "git pull falhou."

upmodes:
	$(UI) info "Modos Elisp locais (usr/local/*) integrados nativamente no repositório."

### ================================
### TESTING & FORMATTING
### ================================
test: test-lint test-ert
	$(DOCTEST_OPTIONAL)

test-lint:
	$(UI) step "Validando lint estático Elisp (lexical-binding, parênteses, guardas)..."
	if command -v emacs > "/dev/null" 2>&1; then \
		EMACS_OFFLINE_TEST=1 emacs -Q --batch -l test/lint-elisp.el || exit 1; \
	else \
		$(UI) info "emacs não encontrado no PATH; ignorando lint Elisp."; \
	fi

test-ert:
	$(UI) step "Executando suíte ERT offline completa (test/run-all.el)..."
	if command -v emacs > "/dev/null" 2>&1; then \
		EMACS_OFFLINE_TEST=1 GTK_THEME="Emacs-Doom-Dark" emacs -Q --batch -l test/run-all.el || exit 1; \
	else \
		$(UI) info "emacs não encontrado no PATH; ignorando suíte ERT."; \
	fi

test-daemon:
	$(UI) step "Validando daemon Emacs + emacsclient ao vivo..."
	if command -v emacs > "/dev/null" 2>&1 && command -v emacsclient > "/dev/null" 2>&1; then \
		TERM="" EMACS_OFFLINE_TEST=1 emacs -Q --fg-daemon=ci-smoke -l early-init.el -l init.el > "/dev/null" 2>&1 & \
		_dpid=$$!; \
		trap 'kill "$$_dpid" 2> "/dev/null" || true' EXIT; \
		_i=0; \
		while [ "$$_i" -lt 40 ]; do \
			if emacsclient -s ci-smoke --eval '(if emacs/init-has-errors "ERR" "OK")' 2> "/dev/null" | grep -q 'OK'; then \
				emacsclient -s ci-smoke --eval '(kill-emacs)' > "/dev/null" 2>&1 || true; \
				wait "$$_dpid" 2> "/dev/null" || true; \
				trap - EXIT; \
				$(UI) ok "Daemon smoke OK"; \
				exit 0; \
			fi; \
			sleep 0.25; \
			_i=$$((_i + 1)); \
		done; \
		exit 1; \
	else \
		$(UI) info "emacs/emacsclient não encontrados; ignorando test-daemon."; \
	fi

test-suites: test-ert

test-filter:
	$(UI) step "Validando filtro seletivo de avisos obsoletos (Elpaca vs Config)..."
	if command -v emacs > "/dev/null" 2>&1; then \
		EMACS_OFFLINE_TEST=1 emacs -Q --batch -l early-init.el -l test/test-obsolete-filter.el || exit 1; \
	else \
		$(UI) info "emacs não encontrado no PATH; ignorando teste de filtro."; \
	fi

test-guards:
	$(UI) step "Validando guardas de PGTK, temas GTK3 e sockets do daemon..."
	if command -v emacs > "/dev/null" 2>&1; then \
		EMACS_OFFLINE_TEST=1 GTK_THEME="Emacs-Doom-Dark" emacs -Q --batch -l early-init.el -l init.el -l test/test-runtime-guards.el || exit 1; \
	else \
		$(UI) info "emacs não encontrado no PATH; ignorando teste de guardas."; \
	fi

batch: test-lint
	$(UI) step "Validando inicialização batch offline e emulação TUI eat..."
	if command -v emacs > "/dev/null" 2>&1; then \
		EMACS_OFFLINE_TEST=1 emacs -Q --batch -l early-init.el -l init.el --eval '(if emacs/init-has-errors (kill-emacs 1) (message "Emacs batch OK"))' || exit 1; \
		$(UI) ok "Emacs: batch offline OK"; \
	else \
		$(UI) info "emacs não encontrado no PATH; ignorando teste batch."; \
	fi

audit:
	$(UI) step "Auditando conformidade estrutural do Emacs..."
	if [ -d "var" ] || [ -d "tmp" ]; then \
		$(UI) err "Diretórios var/ ou tmp/ encontrados na bancada!"; \
		exit 1; \
	fi
	$(UI) ok "Emacs: auditoria aprovada sem inconformidades"

indent:
	if [ -f "bin/indent-all.sh" ]; then \
		sh bin/indent-all.sh; \
	fi

ci: test
	$(UI) ok "Emacs 100% pronto para produção"
# template:sync:local:end local
