.POSIX:
.SILENT:

MAKEFLAGS += --no-print-directory -s

# ----------------------------------------------------------------
# Makefile: Emacs Lisp Suite
# ----------------------------------------------------------------

.PHONY: help hooks test batch test-filter test-guards test-suites indent format prettier ci upmodes treesit update clean audit actions actions-logs actions-rerun actions-audit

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
	@printf "  \x1b[1;32m%-16s\x1b[0m %s\n" "actions" "Exibe o status dos últimos runs do GitHub Actions (gh)"
	@printf "  \x1b[1;32m%-16s\x1b[0m %s\n" "actions-logs" "Exibe os logs de falha dos últimos runs no GitHub Actions"
	@printf "  \x1b[1;32m%-16s\x1b[0m %s\n" "actions-rerun" "Re-executa apenas jobs falhos/cancelados no GitHub Actions"
	@printf "  \x1b[1;32m%-16s\x1b[0m %s\n" "actions-audit" "Auditoria completa de CI/CD (7 OSes, logs e benchmarks)"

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
	if ! command -v gh > "/dev/null" 2>&1; then \
		echo "Erro: GitHub CLI (gh) não encontrado."; \
		exit 1; \
	fi
	for _r in $(ACTIONS_REPOS); do \
		[ -e "$$_r/.git" ] || continue; \
		if [ "$(ACTIONS_REPOS)" != "." ]; then printf "\n=== %s ===\n" "$$_r"; fi; \
		( \
			cd "$$_r" && \
			for _id in $$(gh run list --limit 10 --json databaseId,workflowName --jq 'group_by(.workflowName) | map(max_by(.databaseId)) | sort_by(.workflowName) | .[].databaseId'); do \
				gh run view "$$_id"; \
			done \
		); \
	done

actions-logs:
	if ! command -v gh > "/dev/null" 2>&1; then \
		echo "Erro: GitHub CLI (gh) não encontrado."; \
		exit 1; \
	fi
	for _r in $(ACTIONS_REPOS); do \
		[ -e "$$_r/.git" ] || continue; \
		if [ "$(ACTIONS_REPOS)" != "." ]; then printf "\n=== %s ===\n" "$$_r"; fi; \
		( \
			cd "$$_r" && \
			for _id in $$(gh run list --limit 10 --json databaseId,workflowName,conclusion --jq 'group_by(.workflowName) | map(max_by(.databaseId)) | sort_by(.workflowName) | .[] | select(.conclusion=="failure" or .conclusion=="cancelled") | .databaseId'); do \
				gh run view "$$_id" --log-failed; \
			done \
		); \
	done

actions-rerun:
	if ! command -v gh > "/dev/null" 2>&1; then \
		echo "Erro: GitHub CLI (gh) não encontrado."; \
		exit 1; \
	fi
	for _r in $(ACTIONS_REPOS); do \
		[ -e "$$_r/.git" ] || continue; \
		if [ "$(ACTIONS_REPOS)" != "." ]; then printf "\n=== %s ===\n" "$$_r"; fi; \
		( \
			cd "$$_r" && \
			for _id in $$(gh run list --limit 10 --json databaseId,workflowName,conclusion --jq 'group_by(.workflowName) | map(max_by(.databaseId)) | sort_by(.workflowName) | .[] | select(.conclusion=="failure" or .conclusion=="cancelled") | .databaseId'); do \
				gh run rerun "$$_id" --failed; \
			done \
		); \
	done

actions-audit:
	if ! command -v gh > "/dev/null" 2>&1; then \
		echo "Erro: GitHub CLI (gh) não encontrado."; \
		exit 1; \
	fi
	PYTHONDONTWRITEBYTECODE=1 python3 -c 'import json, os, re, subprocess, sys; OS = {"Linux": 1, "FreeBSD": 2, "OpenBSD": 3, "NetBSD": 4, "illumos": 5, "macOS": 6, "Windows": 7}; SIG = re.compile(r"(\b\d+(?:\.\d+)?\s*ms\b|ULTRA|PASS|WARN|APROVADO|REPROVADO|Daemon smoke OK|Elisp lint passed|OK: test-|Benchmark completed|Detected OS:|Todos os loaders|Todos os testes)"); NOISE = re.compile(r"(cache\.restoreCache|Skip cache|apt-get|Failed to fetch|qemu-system|ipxe-qemu|warning: terminate)"); gh = lambda c, *a: subprocess.run(["gh", *a], cwd=c, capture_output=True, text=True); ok = lambda n: next(((v, n) for k, v in OS.items() if k in n), (99, n)); ic = lambda c: "✅" if c == "success" else ("❌" if c in ("failure", "cancelled") else "⏳"); repos = [r for r in sys.argv[1:] if os.path.exists(os.path.join(r, ".git"))]; fails = [0]; [(print("\n==================== {} ====================".format(r)), (lambda p: print("  [ERRO gh] " + p.stderr.strip()) if p.returncode != 0 else (lambda lt: [(print("\n  [{}] run {} | status={} | conclusion={} | {}".format(w, lt[w]["databaseId"], lt[w].get("status", "?"), lt[w].get("conclusion") or "running", lt[w].get("displayTitle", ""))), (lambda jp: [((lambda jn, js, jc, jid, s, e: (print("    {} {:<26} | {}/{} | {} -> {}".format(ic(jc), jn, js, jc, s, e)), (fails.__setitem__(0, fails[0] + 1), (lambda fl: fl and (print("       [LOG FAILED - ultimas 35 linhas]"), [print("         " + ln) for ln in fl]))([ln for ln in gh(r, "run", "view", "--job", jid, "--log-failed").stdout.splitlines() if ln.strip()][-35:])) if jc in ("failure", "cancelled") else ((lambda hs: hs and (print("       [SINAIS / BENCHMARKS]"), [print("         " + ln[-160:]) for ln in hs]))([ln for ln in gh(r, "run", "view", "--job", jid, "--log").stdout.splitlines() if SIG.search(ln) and not NOISE.search(ln) and "[group]" not in ln and "[endgroup]" not in ln][-10:]) if w in ("Tests", "Test") and js == "completed" else None)))(j.get("name", "?"), j.get("status", "?"), j.get("conclusion") or "running", str(j["databaseId"]), (j.get("startedAt") or "")[11:19], (j.get("completedAt") or "")[11:19])) for j in sorted(json.loads(jp.stdout).get("jobs", []), key=lambda x: ok(x.get("name", "")))] if jp.stdout.strip() else None)(gh(r, "run", "view", str(lt[w]["databaseId"]), "--json", "jobs"))) for w in sorted(lt)])({w: max([x for x in json.loads(p.stdout) if x.get("workflowName", "?") == w], key=lambda x: x["databaseId"]) for w in {x.get("workflowName", "?") for x in json.loads(p.stdout)}}))(gh(r, "run", "list", "--limit", "10", "--json", "databaseId,workflowName,status,conclusion,displayTitle"))) for r in repos]; print("\nResumo: {} repo(s) auditado(s) | {} job(s) com falha/cancelamento".format(len(repos), fails[0]))' $(ACTIONS_REPOS)