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
	[ "${CLICOLOR:-}" != "0" ] || return 1
	[ -t "${1:-1}" ] || return 1
	case "${TERM:-}" in dumb|"") return 1 ;; *) return 0 ;; esac
}

_ui_has_icons() {
	_ui_has_color "${1:-1}" || return 1
	[ -z "${NO_ICONS:-}" ] || return 1
	case "${FORCE_RAW_TTY:-}" in 1|true|yes) return 1 ;; esac
	case ":${RAW_TTY:-}:${LC_RAW_TTY:-}:${UNIVERSAL_RAW_TTY:-}:" in
		*:0:*|*:false:*|*:no:*) return 0 ;;
		*:1:*|*:true:*|*:yes:*) return 1 ;;
	esac
	case "${TERM:-}" in linux|cons25*|wvt25*|wsvt*|vt[0-9]*) return 1 ;; esac
	return 0
}

### ================================
### SEMANTIC UI EMISSION
### ================================
_ui_step() { _ui_has_color && printf "%s==>%s %s\n" "${_ui_cyan}" "${_ui_reset}" "$*" || printf "==> %s\n" "$*"; }
_ui_sub()  { if _ui_has_icons; then printf "%s  ↳%s %s\n" "${_ui_blue}" "${_ui_reset}" "$*"; elif _ui_has_color; then printf "%s  ->%s %s\n" "${_ui_blue}" "${_ui_reset}" "$*"; else printf "  -> %s\n" "$*"; fi; }
_ui_ok()   { if _ui_has_icons; then printf "%s  ✔%s %s\n" "${_ui_green}" "${_ui_reset}" "$*"; elif _ui_has_color; then printf "%s  OK%s %s\n" "${_ui_green}" "${_ui_reset}" "$*"; else printf "  OK %s\n" "$*"; fi; }
_ui_warn() { if _ui_has_icons 2; then printf "%s  %s %s\n" "${_ui_yellow}" "${_ui_reset}" "$*" >&2; elif _ui_has_color 2; then printf "%s  WARN%s %s\n" "${_ui_yellow}" "${_ui_reset}" "$*" >&2; else printf "  WARN %s\n" "$*" >&2; fi; }
_ui_err()  { if _ui_has_icons 2; then printf "%s  ✘%s %s\n" "${_ui_red}" "${_ui_reset}" "$*" >&2; elif _ui_has_color 2; then printf "%s  FAIL%s %s\n" "${_ui_red}" "${_ui_reset}" "$*" >&2; else printf "  FAIL %s\n" "$*" >&2; fi; }
_ui_info() { if _ui_has_icons; then printf "%s  %s %s\n" "${_ui_magenta}" "${_ui_reset}" "$*"; elif _ui_has_color; then printf "%s  INFO%s %s\n" "${_ui_magenta}" "${_ui_reset}" "$*"; else printf "  INFO %s\n" "$*"; fi; }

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
	unset _title _sep
}

### ================================
### INTERACTIVE PROMPT CONTRACT
### ================================
_ui_has_tty() {
	( : < "/dev/tty" && : > "/dev/tty" ) 2> "/dev/null"
}

_ui_is_interactive() {
	if [ "${UI_FORCE_INTERACTIVE:-0}" = "1" ] || [ "${HYP_FORCE_INTERACTIVE:-0}" = "1" ]; then
		return 0
	fi
	[ -t 0 ] || return 1
	_ui_has_tty && return 0
	[ -t 2 ]
}

_ui_prompt() {
	_ui_p_var="${1:-}"
	_ui_p_msg="${2:-}"
	_ui_p_def="${3-}"
	case "${_ui_p_var}" in
		""|[0-9]*|*[!A-Za-z0-9_]*)
			unset _ui_p_var _ui_p_msg _ui_p_def
			return 2
			;;
	esac
	_ui_p_ans=""
	if [ "${UI_FORCE_INTERACTIVE:-0}" = "1" ] || [ "${HYP_FORCE_INTERACTIVE:-0}" = "1" ]; then
		printf "%s" "${_ui_p_msg}" >&2
		if ! read -r _ui_p_ans; then _ui_p_ans="${_ui_p_def}"; fi
		[ -t 0 ] || printf "\n" >&2
	elif [ -t 0 ] && _ui_has_tty; then
		printf "%s" "${_ui_p_msg}" > "/dev/tty"
		if ! read -r _ui_p_ans < "/dev/tty"; then _ui_p_ans="${_ui_p_def}"; fi
	elif [ -t 0 ] && [ -t 2 ]; then
		printf "%s" "${_ui_p_msg}" >&2
		if ! read -r _ui_p_ans; then _ui_p_ans="${_ui_p_def}"; fi
	else
		eval "${_ui_p_var}=\"\${_ui_p_def}\""
		unset _ui_p_var _ui_p_msg _ui_p_def _ui_p_ans
		return 1
	fi
	eval "${_ui_p_var}=\"\${_ui_p_ans}\""
	unset _ui_p_var _ui_p_msg _ui_p_def _ui_p_ans
	return 0
}

_ui_confirm() {
	_ui_c_ans=""
	_ui_prompt _ui_c_ans "${1:-Confirmar?} [s/N]: " "n" || { unset _ui_c_ans; return 1; }
	case "${_ui_c_ans}" in
		s|S|y|Y) unset _ui_c_ans; return 0 ;;
		*) unset _ui_c_ans; return 1 ;;
	esac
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
	if _ui_has_icons; then
		printf "  %s  ── %s ──%s\n" "${_ui_blue}" "${1:-}" "${_ui_reset}"
	elif _ui_has_color; then
		printf "  %s  -- %s --%s\n" "${_ui_blue}" "${1:-}" "${_ui_reset}"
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
