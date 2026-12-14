#!/usr/bin/env sh
# template:sync
# ----------------------------------------------------------------
# Utility: Semantic Terminal UI Emission
# ----------------------------------------------------------------
set -eu

### ================================
### ANSI ESCAPE SEQUENCES
### ================================
# shellcheck disable=SC3003
		_ui_escape=$'\e'
if [ "${#_ui_escape}" -ne 1 ]; then
	_ui_escape="$(printf '\x1b')"
fi
if [ "${#_ui_escape}" -ne 1 ]; then
	_ui_escape="$(awk 'BEGIN { printf "%c", 27 }')"
fi
_ui_reset="${_ui_escape}[0m"
_ui_bold="${_ui_escape}[1m"
_ui_white="${_ui_escape}[1;37m"
_ui_cyan="${_ui_escape}[1;36m"
_ui_cyan_plain="${_ui_escape}[36m"
_ui_green="${_ui_escape}[1;32m"
_ui_yellow="${_ui_escape}[1;33m"
_ui_red="${_ui_escape}[1;31m"
_ui_blue="${_ui_escape}[1;34m"
_ui_magenta="${_ui_escape}[1;35m"

_ui_has_color() {
	[ -z "${NO_COLOR:-}" ] || return 1
	[ -t "${1:-1}" ] || return 1
	case "${TERM:-}" in dumb|"") return 1 ;; *) return 0 ;; esac
}

### ================================
### SEMANTIC UI EMISSION
### ================================
_ui_step() { _ui_has_color && printf "%s==>%s %s\n" "${_ui_cyan}" "${_ui_reset}" "$*" || printf "==> %s\n" "$*"; }
_ui_sub()  { _ui_has_color && printf "%s  ↳%s %s\n" "${_ui_blue}" "${_ui_reset}" "$*" || printf "  -> %s\n" "$*"; }
_ui_ok()   { _ui_has_color && printf "%s  ✅%s %s\n" "${_ui_green}" "${_ui_reset}" "$*" || printf "  OK %s\n" "$*"; }
_ui_warn() { _ui_has_color && printf "%s  ⚠️ %s %s\n" "${_ui_yellow}" "${_ui_reset}" "$*" || printf "  WARN %s\n" "$*"; }
_ui_err()  { _ui_has_color 2 && printf "%s  ❌%s %s\n" "${_ui_red}" "${_ui_reset}" "$*" >&2 || printf "  FAIL %s\n" "$*" >&2; }
_ui_info() { _ui_has_color && printf "%s  ℹ️ %s %s\n" "${_ui_magenta}" "${_ui_reset}" "$*" || printf "  INFO %s\n" "$*"; }

_ui_banner() {
	_title="${1:-}"
	_sep="================================================================"
	printf "\n"
	if _ui_has_color; then
		printf "%s%s%s\n" "${_ui_cyan}" "${_sep}" "${_ui_reset}"
		printf "%s  %s%s\n" "${_ui_bold}" "${_title}" "${_ui_reset}"
		printf "%s%s%s\n" "${_ui_cyan}" "${_sep}" "${_ui_reset}"
	else
		printf "%s\n  %s\n%s\n" "${_sep}" "${_title}" "${_sep}"
	fi
	printf "\n"
}

### ================================
### MAKEFILE HELP CATALOG HELPERS
### ================================
_ui_help_header() {
	_title="${1:-}"
	_suffix="${2:-}"
	if _ui_has_color; then
		if [ -n "${_suffix}" ]; then
			printf "\n  %s%s%s %s\n" "${_ui_white}" "${_title}" "${_ui_reset}" "${_suffix}"
		else
			printf "\n  %s%s%s\n" "${_ui_white}" "${_title}" "${_ui_reset}"
		fi
	else
		if [ -n "${_suffix}" ]; then
			printf "\n  %s %s\n" "${_title}" "${_suffix}"
		else
			printf "\n  %s\n" "${_title}"
		fi
	fi
	printf "  ============================================================\n"
}

_ui_help_sec() {
	if _ui_has_color; then
		printf "\n  %s%s%s\n" "${_ui_yellow}" "${1:-}" "${_ui_reset}"
	else
		printf "\n  %s\n" "${1:-}"
	fi
}

_ui_help_sub() {
	if _ui_has_color; then
		printf "  %s  ── %s ──%s\n" "${_ui_blue}" "${1:-}" "${_ui_reset}"
	else
		printf "    -- %s --\n" "${1:-}"
	fi
}

_ui_help_cmd() {
	if _ui_has_color; then
		printf "    %smake %-22s%s %s\n" "${_ui_cyan_plain}" "${1:-}" "${_ui_reset}" "${2:-}"
	else
		printf "    make %-22s %s\n" "${1:-}" "${2:-}"
	fi
}

### ================================
### DIRECT CLI INVOCATION
### ================================
case "${0##*/}" in
	ui.sh)
		_ui_cmd="${1:-}"
		[ "$#" -gt 0 ] && shift
		case "${_ui_cmd}" in
			step)        _ui_step "$@" ;;
			sub)         _ui_sub "$@" ;;
			ok)          _ui_ok "$@" ;;
			warn)        _ui_warn "$@" ;;
			err)         _ui_err "$@" ;;
			info)        _ui_info "$@" ;;
			banner)      _ui_banner "$@" ;;
			help-header) _ui_help_header "$@" ;;
			help-sec)    _ui_help_sec "$@" ;;
			help-sub)    _ui_help_sub "$@" ;;
			help-cmd)    _ui_help_cmd "$@" ;;
			*)
				printf "Uso: ui.sh <step|sub|ok|warn|err|info|banner|help-header|help-sec|help-sub|help-cmd> [args...]\n" >&2
				exit 2
				;;
		esac
		;;
esac
