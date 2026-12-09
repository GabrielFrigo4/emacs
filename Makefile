.POSIX:
.SILENT:

MAKEFLAGS += --no-print-directory -s

# ----------------------------------------------------------------
# Makefile: Emacs Lisp Suite
# ----------------------------------------------------------------

.PHONY: actions actions-audit actions-logs actions-logs-all actions-rerun actions-cancel help hooks test batch test-filter test-guards test-suites indent format prettier ci upmodes treesit update clean audit

ACTIONS_REPOS = .

### ================================
### HELP & DOCUMENTATION
### ================================
help:
	_e=$$'\e'; \
	cmd() { printf "    $${_e}[36mmake %-22s$${_e}[0m %s\n" "$$1" "$$2"; }; \
	sec() { printf "\n  $${_e}[1;33m%s$${_e}[0m\n" "$$1"; }; \
	printf "\n  $${_e}[1;37mGNU Emacs — Ambiente Modular Elisp & Produtividade$${_e}[0m\n"; \
	printf "  ============================================================\n"; \
	sec "Setup & Ganchos:"; \
	cmd "hooks"          "Configura e aplica permissões canônicas em .githooks"; \
	sec "Qualidade & Formatação:"; \
	cmd "test"           "Valida inicialização limpa e filtros de avisos"; \
	cmd "test-filter"    "Valida filtro de avisos obsoletos (Elpaca vs Config)"; \
	cmd "test-guards"    "Valida guardas de PGTK, GTK3 e sockets do daemon"; \
	cmd "batch"          "Executa boot limpo batch do Emacs"; \
	cmd "audit"          "Audita conformidade estrutural e ausência de var/tmp"; \
	cmd "clean"          "Remove resíduos de execução e higieniza bancada"; \
	cmd "format"         "Formata arquivos Elisp e Markdown"; \
	cmd "indent"         "Formata e indenta arquivos Elisp"; \
	cmd "prettier"       "Formata documentações Markdown com Prettier"; \
	cmd "ci"             "Executa suíte de validação local do Emacs"; \
	sec "Sincronização & Modos Elisp:"; \
	cmd "update"         "Atualiza repositório GNU Emacs e submódulos Elisp"; \
	cmd "upmodes"        "Atualiza submódulos de modos locais (usr/local/*)"; \
	sec "Tree-sitter & Gramáticas:"; \
	cmd "treesit"        "Instala e compila as gramáticas Tree-sitter essenciais"; \
	echo ""
	@printf "  \x1b[1;32m%-16s\x1b[0m %s\n" "actions" "Resumo enxuto dos últimos runs de CI/CD (via gh)"
	@printf "  \x1b[1;32m%-16s\x1b[0m %s\n" "actions-audit" "Auditoria estruturada de CI/CD (jobs, falhas e sinais)"
	@printf "  \x1b[1;32m%-16s\x1b[0m %s\n" "actions-logs" "Exibe logs de falha dos últimos runs (via gh)"
	@printf "  \x1b[1;32m%-16s\x1b[0m %s\n" "actions-logs-all" "Exibe log completo de todos os últimos runs (via gh)"
	@printf "  \x1b[1;32m%-16s\x1b[0m %s\n" "actions-rerun" "Re-executa apenas jobs falhos/cancelados"
	@printf "  \x1b[1;32m%-16s\x1b[0m %s\n" "actions-cancel" "Cancela todos os runs ativos/travados"

### ================================
### GIT HOOKS & PERMISSIONS
### ================================
hooks:
	echo "🪝 Configurando ganchos Git (.githooks)..."
	chmod 0755 .githooks/pre-commit .githooks/commit-msg 2> "/dev/null" || true
	git config core.hooksPath .githooks 2> "/dev/null" || true
	echo "  ✅ Emacs: core.hooksPath -> .githooks"


### ================================
### TREE-SITTER
### ================================
treesit:
	echo "🌳 Compilando gramáticas Tree-sitter para GNU Emacs..."
	emacs -Q --batch -l early-init.el -l init.el --eval '\
		(dolist (lang (quote (elisp c cpp python bash rust go json toml yaml)))\
		  (condition-case err\
		      (progn (message "Compilando gramatica: %s..." lang) (treesit-install-language-grammar lang))\
		    (error (message "Erro ao compilar %s: %s" lang err))))' && echo "  ✅ Gramáticas Tree-sitter compiladas!"


### ================================
### SUBMODULES & UPDATES
### ================================
update:
	echo "⬇️  Atualizando repositório GNU Emacs..."
	git pull --ff-only 2> "/dev/null" || git pull || echo "⚠️  git pull falhou."

upmodes:
	echo "  ℹ️  Modos Elisp locais (usr/local/*) integrados nativamente no repositório."


### ================================
### TESTING & FORMATTING
### ================================
test: test-lint test-ert

test-lint:
	echo "🔍 Validando lint estático Elisp (lexical-binding, parênteses, guardas)..."
	if command -v emacs > "/dev/null" 2>&1; then \
		EMACS_OFFLINE_TEST=1 emacs -Q --batch -l test/lint-elisp.el || exit 1; \
	else \
		echo "ℹ️  emacs não encontrado no PATH; ignorando lint Elisp."; \
	fi

test-ert:
	echo "🧪 Executando suíte ERT offline completa (test/run-all.el)..."
	if command -v emacs > "/dev/null" 2>&1; then \
		EMACS_OFFLINE_TEST=1 GTK_THEME="Emacs-Doom-Dark" emacs -Q --batch -l test/run-all.el || exit 1; \
	else \
		echo "ℹ️  emacs não encontrado no PATH; ignorando suíte ERT."; \
	fi

test-daemon:
	echo "🧪 Validando daemon Emacs + emacsclient ao vivo..."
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
				echo "  ✅ Daemon smoke OK"; \
				exit 0; \
			fi; \
			sleep 0.25; \
			_i=$$((_i + 1)); \
		done; \
		exit 1; \
	else \
		echo "ℹ️  emacs/emacsclient não encontrados; ignorando test-daemon."; \
	fi

test-suites: test-ert

test-filter:
	echo "🧪 Validando filtro seletivo de avisos obsoletos (Elpaca vs Config)..."
	if command -v emacs > "/dev/null" 2>&1; then \
		EMACS_OFFLINE_TEST=1 emacs -Q --batch -l early-init.el -l test/test-obsolete-filter.el || exit 1; \
	else \
		echo "ℹ️  emacs não encontrado no PATH; ignorando teste de filtro."; \
	fi

test-guards:
	echo "🧪 Validando guardas de PGTK, temas GTK3 e sockets do daemon..."
	if command -v emacs > "/dev/null" 2>&1; then \
		EMACS_OFFLINE_TEST=1 GTK_THEME="Emacs-Doom-Dark" emacs -Q --batch -l early-init.el -l init.el -l test/test-runtime-guards.el || exit 1; \
	else \
		echo "ℹ️  emacs não encontrado no PATH; ignorando teste de guardas."; \
	fi

batch: test-lint
	echo "🧪 Validando inicialização batch offline e emulação TUI eat..."
	if command -v emacs > "/dev/null" 2>&1; then \
		EMACS_OFFLINE_TEST=1 emacs -Q --batch -l early-init.el -l init.el --eval '(if emacs/init-has-errors (kill-emacs 1) (message "Emacs batch OK"))' || exit 1; \
		echo "  ✅ Emacs: batch offline OK"; \
	else \
		echo "ℹ️  emacs não encontrado no PATH; ignorando teste batch."; \
	fi

clean:
	echo "🧹 Limpando artefatos temporários e de compilação..."
	rm -rf var tmp eln-cache tree-sitter elpa auto-save-list tramp 2> "/dev/null" || true
	find . -type f \( -name "*.elc" -o -name "*.eln" -o -name "*~" -o -name "$$(printf '\043*\043')" -o -name "*.tmp" -o -name "*.log" \) -exec rm -f {} + 2> "/dev/null" || true
	echo "  ✅ Ambiente limpo e higienizado!"

audit:
	echo "🔍 Auditando conformidade estrutural do Emacs..."
	if [ -d "var" ] || [ -d "tmp" ]; then \
		echo "❌ Erro: Diretórios var/ ou tmp/ encontrados na bancada!"; \
		exit 1; \
	fi
	echo "  ✅ Emacs: Auditoria aprovada sem inconformidades."

format: indent prettier
	echo "✅ Formatação concluída!"

prettier:
	echo "🎨 Formatando documentações e configurações com Prettier..."
	if command -v prettier > "/dev/null" 2>&1; then \
		prettier --write --ignore-unknown .; \
	elif command -v npx > "/dev/null" 2>&1; then \
		npx --yes prettier --write --ignore-unknown .; \
	else \
		echo "⚠️ Prettier não encontrado no PATH."; \
	fi

indent:
	if [ -f "bin/indent-all.sh" ]; then \
		sh bin/indent-all.sh; \
	fi

ci: test
	echo "🚀 Emacs 100% pronto para produção!"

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