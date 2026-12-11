.POSIX:
.SILENT:

MAKEFLAGS += --no-print-directory -s

# ----------------------------------------------------------------
# Makefile: Emacs Lisp Suite
# ----------------------------------------------------------------

.PHONY: actions actions-audit actions-logs actions-logs-all actions-rerun actions-cancel help hooks test batch test-filter test-guards test-suites indent format prettier ci upmodes treesit update clean audit

ACTIONS_REPOS = .
UI            = sh .scripts/ui.sh

### ================================
### HELP & DOCUMENTATION
### ================================
help:
	. ./.scripts/ui.sh; \
	_ui_help_header "GNU Emacs — Ambiente Modular Elisp & Produtividade"; \
	_ui_help_sec "Setup & Ganchos:"; \
	_ui_help_cmd "hooks"            "Configura e aplica permissões canônicas em .githooks"; \
	_ui_help_sec "Qualidade & Formatação:"; \
	_ui_help_cmd "test"             "Valida inicialização limpa e filtros de avisos"; \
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

### ================================
### GIT HOOKS & PERMISSIONS
### ================================
hooks:
	$(UI) step "Configurando ganchos Git (.githooks)..."
	chmod 0755 .githooks/pre-commit .githooks/commit-msg 2> "/dev/null" || true
	git config core.hooksPath .githooks 2> "/dev/null" || true
	$(UI) ok "Emacs: core.hooksPath -> .githooks"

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

clean:
	$(UI) step "Limpando artefatos temporários e de compilação..."
	rm -rf var tmp eln-cache tree-sitter elpa auto-save-list tramp 2> "/dev/null" || true
	find . -type f \( -name "*.elc" -o -name "*.eln" -o -name "*~" -o -name "$$(printf '\043*\043')" -o -name "*.tmp" -o -name "*.log" \) -exec rm -f {} + 2> "/dev/null" || true
	$(UI) ok "Ambiente limpo e higienizado"

audit:
	$(UI) step "Auditando conformidade estrutural do Emacs..."
	if [ -d "var" ] || [ -d "tmp" ]; then \
		$(UI) err "Diretórios var/ ou tmp/ encontrados na bancada!"; \
		exit 1; \
	fi
	$(UI) ok "Emacs: auditoria aprovada sem inconformidades"

format: indent prettier
	$(UI) ok "Formatação concluída"

prettier:
	$(UI) step "Formatando documentações e configurações com Prettier..."
	if command -v prettier > "/dev/null" 2>&1; then \
		prettier --write --ignore-unknown .; \
	elif command -v npx > "/dev/null" 2>&1; then \
		npx --yes prettier --write --ignore-unknown .; \
	else \
		$(UI) warn "Prettier não encontrado no PATH."; \
	fi

indent:
	if [ -f "bin/indent-all.sh" ]; then \
		sh bin/indent-all.sh; \
	fi

ci: test
	$(UI) ok "Emacs 100% pronto para produção"

### ================================
### GITHUB ACTIONS CLI
### ================================
actions:
	PYTHONDONTWRITEBYTECODE=1 python3 .scripts/actions.py summary $(ACTIONS_REPOS)

actions-audit:
	PYTHONDONTWRITEBYTECODE=1 python3 .scripts/actions.py audit $(ACTIONS_REPOS)

actions-logs:
	PYTHONDONTWRITEBYTECODE=1 python3 .scripts/actions.py logs-failed $(ACTIONS_REPOS)

actions-logs-all:
	PYTHONDONTWRITEBYTECODE=1 python3 .scripts/actions.py logs-all $(ACTIONS_REPOS)

actions-rerun:
	PYTHONDONTWRITEBYTECODE=1 python3 .scripts/actions.py rerun $(ACTIONS_REPOS)

actions-cancel:
	PYTHONDONTWRITEBYTECODE=1 python3 .scripts/actions.py cancel $(ACTIONS_REPOS)