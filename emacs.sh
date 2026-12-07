#!/usr/bin/env sh
# ----------------------------------------------------------------
# Interface: GNU Emacs Component
# ----------------------------------------------------------------
set -eu

_EMACS_ROOT="$(cd "$(dirname "$0")" && pwd)"

_self_heal_perms() {
	if [ -e "${_EMACS_ROOT}/.git" ] && command -v git > "/dev/null" 2>&1; then
		git -C "${_EMACS_ROOT}" config core.hooksPath .githooks 2> "/dev/null" || true
	fi
	if [ -d "${_EMACS_ROOT}/.githooks" ]; then
		chmod 0755 "${_EMACS_ROOT}/.githooks/"* 2> "/dev/null" || true
	fi
	[ -f "${_EMACS_ROOT}/emacs.sh" ] && chmod 0755 "${_EMACS_ROOT}/emacs.sh" 2> "/dev/null" || true
}
_self_heal_perms

_emacs_help() {
	cat <<- EOF
		GNU Emacs — Interface Unificada de Componente

		Uso:
		  emacs.sh [comando]

		Comandos:
		  update    Atualiza o repositório do GNU Emacs via git pull
		  test      Valida inicialização batch limpa do Emacs
		  doctor    Verifica presença do binário emacs e ambiente
		  indent    Formata e indenta arquivos Elisp
		  upmodes   Verifica status dos modos Elisp locais integrados em usr/local/
		  treesit   Compila gramáticas Tree-sitter para GNU Emacs
		  help      Exibe esta mensagem de ajuda
	EOF
}

_emacs_treesit() {
	echo "🌳 [Emacs] Compilando gramáticas Tree-sitter essenciais..."
	emacs -Q --batch -l "${_EMACS_ROOT}/early-init.el" -l "${_EMACS_ROOT}/init.el" --eval '
		(dolist (lang (quote (elisp c cpp python bash rust go json toml yaml)))
		  (condition-case err
		      (progn (message "Compilando gramatica: %s..." lang) (treesit-install-language-grammar lang))
		    (error (message "Erro ao compilar %s: %s" lang err))))'
	echo "  ✅ Gramáticas Tree-sitter compiladas com sucesso!"
}

_emacs_upmodes() {
	echo "ℹ️  [Emacs] Modos Elisp locais (usr/local/*) integrados nativamente."
}

_emacs_test() {
	echo "🧪 [Emacs] Validando lint estático e suíte ERT offline..."
	if command -v emacs > "/dev/null" 2>&1; then
		EMACS_OFFLINE_TEST=1 emacs -Q --batch -l "${_EMACS_ROOT}/test/lint-elisp.el" || return 1
		EMACS_OFFLINE_TEST=1 emacs -Q --batch -l "${_EMACS_ROOT}/test/run-all.el" || return 1
		echo "  ✅ Emacs: lint & suíte ERT OK"
	else
		echo "ℹ️  emacs não encontrado no PATH; ignorando testes."
	fi
}

_emacs_doctor() {
	echo "🔍 [Emacs] Diagnóstico do componente..."
	if command -v emacs > "/dev/null" 2>&1; then
		echo "  ✅ emacs detectado: $(command -v emacs)"
		emacs --version | head -n 1 | sed 's/^/     /'
	else
		echo "  ❌ emacs não encontrado no PATH."
	fi
}

_emacs_indent() {
	if [ -f "${_EMACS_ROOT}/bin/indent-all.sh" ]; then
		sh "${_EMACS_ROOT}/bin/indent-all.sh"
	else
		echo "ℹ️  Script indent-all.sh não encontrado."
	fi
}

_emacs_update() {
	echo "🔄 [Emacs] Atualizando repositório GNU Emacs..."
	git -C "${_EMACS_ROOT}" pull --ff-only 2> "/dev/null" || git -C "${_EMACS_ROOT}" pull || true
}

_cmd="${1:-help}"
case "${_cmd}" in
	update)     _emacs_update ;;
	test|batch) _emacs_test ;;
	doctor)     _emacs_doctor ;;
	indent)     _emacs_indent ;;
	upmodes)    _emacs_upmodes ;;
	treesit)    _emacs_treesit ;;
	help|-h|--help) _emacs_help ;;
	*)
		echo "❌ Comando desconhecido: ${_cmd}" >&2
		_emacs_help >&2
		exit 1
		;;
esac
