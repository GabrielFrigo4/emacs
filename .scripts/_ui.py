# template:sync
# ----------------------------------------------------------------
# Module: Unified Semantic Terminal UI & OS Glyph Lookup
# ----------------------------------------------------------------
"""Three-tier terminal UI emission and canonical OS glyph lookup.

Implements IFUNC-style runtime capability dispatch over Python 3.11+ stdlib
with zero external dependencies:

- ``rich``: color-capable PTY with Nerd Font vector glyphs enabled.
- ``ansi``: color-capable raw TTY or ``NO_ICONS`` with ANSI 16 and ASCII labels.
- ``plain``: pipe, redirected stream, ``NO_COLOR``, ``CLICOLOR=0``, or ``TERM=dumb``.

Glyph codepoints mirror ``Shell/core/ui.sh`` and
``Profile/agents/skills/terminal-typography-tty/references/canonical-os-glyphs.md``.
"""

from __future__ import annotations

import builtins
import os
import sys
from types import MappingProxyType
from typing import TYPE_CHECKING, Literal

if TYPE_CHECKING:
    from collections.abc import Mapping
    from typing import Any, TextIO, TypeVar

    K = TypeVar("K")
    V = TypeVar("V")

UiTier = Literal["rich", "ansi", "plain"]

_FROZENDICT: Any = getattr(builtins, "frozendict", None)


def _freeze(items: Mapping[K, V]) -> Mapping[K, V]:
    """Return an immutable mapping backed by ``frozendict`` when available.

    Args:
        items: Source key-value mapping to freeze.

    Returns:
        Read-only mapping view or native ``frozendict`` instance.
    """
    if callable(_FROZENDICT):
        return _FROZENDICT(items)
    return MappingProxyType(dict(items))


_ESC = "\x1b"
_RAW_TTY_TRUE: tuple[str, ...] = ("1", "true", "yes")
_RAW_TTY_FALSE: tuple[str, ...] = ("0", "false", "no")
_RAW_TERM_PREFIXES: tuple[str, ...] = ("cons25", "wvt25", "wsvt")
_BANNER_SEP = "=" * 64

ANSI_COLORS: Mapping[str, str] = _freeze({
    "reset": f"{_ESC}[0m",
    "bold": f"{_ESC}[1m",
    "dim": f"{_ESC}[2m",
    "white": f"{_ESC}[1;37m",
    "cyan": f"{_ESC}[1;36m",
    "cyan_plain": f"{_ESC}[36m",
    "blue": f"{_ESC}[1;34m",
    "green": f"{_ESC}[1;32m",
    "yellow": f"{_ESC}[1;33m",
    "red": f"{_ESC}[1;31m",
    "magenta": f"{_ESC}[1;36m",
})

STATUS_GLYPHS: Mapping[str, str] = _freeze({
    "step": "==>",
    "sub": "\u21b3",
    "ok": "\u2714",
    "warn": "\u25b2",
    "err": "\u2718",
    "info": "\u2022",
})

STATUS_ASCII: Mapping[str, str] = _freeze({
    "step": "==>",
    "sub": "->",
    "ok": "OK",
    "warn": "WARN",
    "err": "FAIL",
    "info": "INFO",
})

DEFAULT_OS_ICON = "\ue8cc"

OS_ICON_PREFIXES: tuple[tuple[str, str], ...] = (
    ("opensuse", "\uf314"),
    ("msys", "\ue62a"),
    ("mingw", "\ue62a"),
    ("cygwin", "\ue62a"),
)

OS_ICONS: Mapping[str, str] = _freeze({
    "fedora": "\uf30a",
    "arch": "\uf303",
    "manjaro": "\uf312",
    "endeavouros": "\uf322",
    "garuda": "\U000f06d3",
    "cachyos": "\uf385",
    "artix": "\uf31f",
    "debian": "\uf306",
    "devuan": "\uf307",
    "ubuntu": "\uf31b",
    "kubuntu": "\uf333",
    "xubuntu": "\uf368",
    "lubuntu": "\uf364",
    "linuxmint": "\uf30e",
    "mint": "\uf30e",
    "pop": "\uf32a",
    "kali": "\uf327",
    "parrot": "\uf329",
    "tails": "\uf343",
    "mx": "\uf33f",
    "zorin": "\uf32f",
    "elementary": "\uf309",
    "neon": "\uf331",
    "nobara": "\uf380",
    "solus": "\uf32d",
    "slackware": "\uf318",
    "raspbian": "\uf315",
    "rocky": "\uf32b",
    "alma": "\uf31d",
    "almalinux": "\uf31d",
    "centos": "\uf304",
    "rhel": "\uf316",
    "ol": "\U000f0337",
    "oracle": "\U000f0337",
    "oraclelinux": "\U000f0337",
    "azurelinux": "\U000f0805",
    "mariner": "\U000f0805",
    "amzn": "\uf270",
    "amazon": "\uf270",
    "amazonlinux": "\uf270",
    "flatcar": "\uf305",
    "talos": "\U000f10fe",
    "qubes": "\uf342",
    "guix": "\uf325",
    "openwrt": "\uf382",
    "puppy": "\uf341",
    "mageia": "\uf310",
    "sles": "\uf314",
    "void": "\uf32e",
    "alpine": "\uf300",
    "gentoo": "\uf30d",
    "nixos": "\uf313",
    "linux": "\uf31a",
    "tux": "\uf31a",
    "android": "\uf17b",
    "freebsd": "\uf30c",
    "ghostbsd": "\uf30c",
    "nomadbsd": "\uf30c",
    "openbsd": "\uf328",
    "netbsd": "\uf024",
    "dragonfly": "\ue28e",
    "dragonflybsd": "\ue28e",
    "solaris": "\U000f05a8",
    "sunos": "\U000f05a8",
    "omnios": "\uf326",
    "smartos": "\uf326",
    "openindiana": "\uf326",
    "illumos": "\uf326",
    "macos": "\uf302",
    "darwin": "\uf302",
    "windows10": "\uf17a",
    "win10": "\uf17a",
    "windows-legacy": "\uf17a",
    "windows": "\ue62a",
    "windows11": "\ue62a",
    "win11": "\ue62a",
    "win": "\ue62a",
    "unix": "\ue8cc",
    "aix": "\ue8cc",
})


def has_color(stream: TextIO | None = None) -> bool:
    """Return whether ANSI color output is permitted on ``stream``.

    Args:
        stream: Target text stream to inspect; defaults to ``sys.stdout``.

    Returns:
        ``True`` when ``stream`` is a color-capable TTY and neither ``NO_COLOR``
        nor ``CLICOLOR=0`` disables color.
    """
    if os.environ.get("NO_COLOR"):
        return False
    if os.environ.get("CLICOLOR") == "0":
        return False
    if os.environ.get("TERM", "") in ("", "dumb"):
        return False
    target = sys.stdout if stream is None else stream
    try:
        return bool(target.isatty())
    except (OSError, ValueError):
        return False


def has_icons(stream: TextIO | None = None) -> bool:
    """Return whether Nerd Font vector glyphs are permitted on ``stream``.

    Args:
        stream: Target text stream to inspect; defaults to ``sys.stdout``.

    Returns:
        ``True`` on color-capable PTYs when ``NO_ICONS`` and raw-TTY guards
        are inactive. Explicit false flags (``0``, ``false``, ``no``) across
        ``RAW_TTY``, ``LC_RAW_TTY``, and ``UNIVERSAL_RAW_TTY`` take precedence
        over true flags and console ``TERM`` heuristics.
    """
    if not has_color(stream) or os.environ.get("NO_ICONS"):
        return False
    if os.environ.get("FORCE_RAW_TTY", "") in _RAW_TTY_TRUE:
        return False
    flags = (
        os.environ.get("RAW_TTY", ""),
        os.environ.get("LC_RAW_TTY", ""),
        os.environ.get("UNIVERSAL_RAW_TTY", ""),
    )
    if any(flag in _RAW_TTY_FALSE for flag in flags):
        return True
    if any(flag in _RAW_TTY_TRUE for flag in flags):
        return False
    term = os.environ.get("TERM", "")
    if term == "linux" or term.startswith(_RAW_TERM_PREFIXES):
        return False
    if len(term) >= 3 and term.startswith("vt") and term[2].isdigit():
        return False
    return True


def ui_tier(stream: TextIO | None = None) -> UiTier:
    """Resolve the active UI degradation tier for ``stream``.

    Args:
        stream: Target text stream to inspect; defaults to ``sys.stdout``.

    Returns:
        ``"rich"``, ``"ansi"``, or ``"plain"``.
    """
    if has_icons(stream):
        return "rich"
    if has_color(stream):
        return "ansi"
    return "plain"


def emit(
    color: str,
    tty_prefix: str,
    plain_prefix: str,
    message: str,
    stream: TextIO,
) -> None:
    """Write a formatted semantic status line to ``stream`` and flush.

    Args:
        color: ANSI SGR sequence applied on ``rich`` and ``ansi`` tiers.
        tty_prefix: Vector-glyph prefix emitted on the ``rich`` tier.
        plain_prefix: ASCII prefix emitted on ``ansi`` and ``plain`` tiers.
        message: Status message body.
        stream: Destination text stream.
    """
    tier = ui_tier(stream)
    if tier == "rich":
        stream.write(f"{color}{tty_prefix}{ANSI_COLORS['reset']} {message}\n")
    elif tier == "ansi":
        stream.write(f"{color}{plain_prefix}{ANSI_COLORS['reset']} {message}\n")
    else:
        stream.write(f"{plain_prefix} {message}\n")
    stream.flush()


def step(message: str, stream: TextIO | None = None) -> None:
    """Emit a primary step header line.

    Args:
        message: Step description.
        stream: Optional destination stream; defaults to ``sys.stdout``.
    """
    emit(
        ANSI_COLORS["cyan"],
        STATUS_GLYPHS["step"],
        STATUS_ASCII["step"],
        message,
        sys.stdout if stream is None else stream,
    )


def sub(message: str, stream: TextIO | None = None) -> None:
    """Emit a secondary sub-step line.

    Args:
        message: Sub-step description.
        stream: Optional destination stream; defaults to ``sys.stdout``.
    """
    emit(
        ANSI_COLORS["blue"],
        f"  {STATUS_GLYPHS['sub']}",
        f"  {STATUS_ASCII['sub']}",
        message,
        sys.stdout if stream is None else stream,
    )


def ok(message: str, stream: TextIO | None = None) -> None:
    """Emit a success status line.

    Args:
        message: Success description.
        stream: Optional destination stream; defaults to ``sys.stdout``.
    """
    emit(
        ANSI_COLORS["green"],
        f"  {STATUS_GLYPHS['ok']}",
        f"  {STATUS_ASCII['ok']}",
        message,
        sys.stdout if stream is None else stream,
    )


def warn(message: str, stream: TextIO | None = None) -> None:
    """Emit a warning status line to stderr by default.

    Args:
        message: Warning description.
        stream: Optional destination stream; defaults to ``sys.stderr``.
    """
    emit(
        ANSI_COLORS["yellow"],
        f"  {STATUS_GLYPHS['warn']}",
        f"  {STATUS_ASCII['warn']}",
        message,
        sys.stderr if stream is None else stream,
    )


def err(message: str, stream: TextIO | None = None) -> None:
    """Emit an error status line to stderr by default.

    Args:
        message: Error description.
        stream: Optional destination stream; defaults to ``sys.stderr``.
    """
    emit(
        ANSI_COLORS["red"],
        f"  {STATUS_GLYPHS['err']}",
        f"  {STATUS_ASCII['err']}",
        message,
        sys.stderr if stream is None else stream,
    )


def info(message: str, stream: TextIO | None = None) -> None:
    """Emit an informational status line.

    Args:
        message: Informational text.
        stream: Optional destination stream; defaults to ``sys.stdout``.
    """
    emit(
        ANSI_COLORS["magenta"],
        f"  {STATUS_GLYPHS['info']}",
        f"  {STATUS_ASCII['info']}",
        message,
        sys.stdout if stream is None else stream,
    )


def banner(title: str, stream: TextIO | None = None) -> None:
    """Emit a 64-column section banner respecting color capability.

    Args:
        title: Banner title line.
        stream: Optional destination stream; defaults to ``sys.stdout``.
    """
    target = sys.stdout if stream is None else stream
    if has_color(target):
        cyan = ANSI_COLORS["cyan"]
        bold = ANSI_COLORS["bold"]
        reset = ANSI_COLORS["reset"]
        target.write(
            f"\n{cyan}{_BANNER_SEP}{reset}\n"
            f"{bold}  {title}{reset}\n"
            f"{cyan}{_BANNER_SEP}{reset}\n\n"
        )
    else:
        target.write(f"\n{_BANNER_SEP}\n  {title}\n{_BANNER_SEP}\n\n")
    target.flush()


def _lookup_os_glyph(token: str) -> str:
    """Resolve a single normalized OS or distribution token to a glyph.

    Args:
        token: Lowercase stripped identifier.

    Returns:
        Matching Nerd Font glyph, or an empty string when unrecognized.
    """
    if not token:
        return ""
    direct = OS_ICONS.get(token)
    if direct is not None:
        return direct
    for prefix, glyph in OS_ICON_PREFIXES:
        if token.startswith(prefix):
            return glyph
    return ""


def os_icon(
    distro_id: str,
    *,
    fallback_os: str = "",
    stream: TextIO | None = None,
    raw: bool = False,
    trailing_space: bool = True,
) -> str:
    """Return the canonical Nerd Font glyph for ``distro_id``.

    Returns an empty string when ``raw`` is ``False`` and ``has_icons(stream)``
    is ``False`` so callers rendering names alongside icons emit ``1:debian``
    rather than redundant ``[DEBIAN] debian`` on raw TTYs and pipes.

    Args:
        distro_id: Distribution or OS identifier (case-insensitive).
        fallback_os: Optional OS family identifier consulted if ``distro_id``
            is unrecognized.
        stream: Stream inspected for icon capability when ``raw`` is ``False``.
        raw: When ``True``, bypass TTY/icon capability checks and always return
            the vector glyph.
        trailing_space: Append a single breathing space after the glyph.

    Returns:
        Vector glyph (optionally suffixed with a space), or ``""`` when hidden.
    """
    if not raw and not has_icons(stream):
        return ""
    glyph = _lookup_os_glyph(distro_id.strip().lower())
    if not glyph and fallback_os:
        glyph = _lookup_os_glyph(fallback_os.strip().lower())
    if not glyph:
        glyph = DEFAULT_OS_ICON
    return f"{glyph} " if trailing_space else glyph


def help_header(
    title: str,
    suffix: str = "",
    stream: TextIO | None = None,
) -> None:
    """Emit a Makefile help catalog header respecting color capability."""
    target = sys.stdout if stream is None else stream
    if has_color(target):
        white = ANSI_COLORS["white"]
        reset = ANSI_COLORS["reset"]
        tail = f" {suffix}" if suffix else ""
        target.write(f"\n  {white}{title}{reset}{tail}\n")
    else:
        tail = f" {suffix}" if suffix else ""
        target.write(f"\n  {title}{tail}\n")
    target.write("  ============================================================\n")
    target.flush()


def help_sec(title: str, stream: TextIO | None = None) -> None:
    """Emit a Makefile help catalog section title."""
    target = sys.stdout if stream is None else stream
    if has_color(target):
        yellow = ANSI_COLORS["yellow"]
        reset = ANSI_COLORS["reset"]
        target.write(f"\n  {yellow}{title}{reset}\n")
    else:
        target.write(f"\n  {title}\n")
    target.flush()


def help_cmd(cmd: str, desc: str, stream: TextIO | None = None) -> None:
    """Emit a Makefile help catalog command row."""
    target = sys.stdout if stream is None else stream
    if has_color(target):
        cyan = ANSI_COLORS["cyan_plain"]
        reset = ANSI_COLORS["reset"]
        target.write(f"    {cyan}make {cmd:<22}{reset} {desc}\n")
    else:
        target.write(f"    make {cmd:<22} {desc}\n")
    target.flush()


def main(argv: list[str] | None = None) -> int:
    """CLI entrypoint for cross-platform Makefile and script UI output."""
    args = list(sys.argv[1:] if argv is None else argv)
    if not args:
        sys.stderr.write(
            "Uso: _ui.py <step|sub|ok|warn|err|info|sec|banner|help-header|help-sec|help-cmd> [args...]\n"
        )
        return 2

    cmd = args[0]
    rest = args[1:]
    message = " ".join(rest)

    if cmd == "step":
        step(message)
        return 0
    if cmd == "sub":
        sub(message)
        return 0
    if cmd == "ok":
        ok(message)
        return 0
    if cmd == "warn":
        warn(message)
        return 0
    if cmd == "err":
        err(message)
        return 0
    if cmd == "info":
        info(message)
        return 0
    if cmd in ("sec", "help-sec"):
        help_sec(message)
        return 0
    if cmd == "banner":
        banner(message)
        return 0
    if cmd == "help-header":
        title = rest[0] if rest else ""
        meta = rest[1] if len(rest) > 1 else ""
        help_header(title, meta)
        return 0
    if cmd == "help-cmd":
        name = rest[0] if rest else ""
        desc = " ".join(rest[1:]) if len(rest) > 1 else ""
        help_cmd(name, desc)
        return 0

    sys.stderr.write(
        "Uso: _ui.py <step|sub|ok|warn|err|info|sec|banner|help-header|help-sec|help-cmd> [args...]\n"
    )
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
