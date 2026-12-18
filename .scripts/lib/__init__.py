# template:sync
# ----------------------------------------------------------------
# Module: Shared Repository Hook & Gate Runtime Helpers
# ----------------------------------------------------------------
"""Minimal Python 3.11+ stdlib bootstrap helpers for repository gates.

These helpers remain independent of the opt-in ``_compat.py`` shim so every
repository in the workspace stays standalone with ``.scripts/{lib,hooks}/``.
"""

from __future__ import annotations

import sys

MIN_PYTHON: tuple[int, int] = (3, 11)


def configure_utf8_stdio() -> None:
    """Reconfigure standard output and error streams to UTF-8 when supported."""
    for stream in (sys.stdout, sys.stderr):
        reconfigure = getattr(stream, "reconfigure", None)
        if callable(reconfigure):
            try:
                reconfigure(encoding="utf-8", errors="replace")
            except (OSError, ValueError):
                pass


def ensure_min_python() -> None:
    """Exit with an error if the active interpreter is older than ``MIN_PYTHON``."""
    if sys.version_info < MIN_PYTHON:
        req = ".".join(str(part) for part in MIN_PYTHON)
        cur = ".".join(str(part) for part in sys.version_info[:3])
        sys.stderr.write(f"❌ Python {req}+ required (found {cur}).\n")
        raise SystemExit(1)
