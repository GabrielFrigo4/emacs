# template:sync
# ----------------------------------------------------------------
# Hook: Universal CI Quality Gate Dispatcher
# ----------------------------------------------------------------
"""Command-line wrapper exposing shared gate checks to ``.github/workflows/ci.yml``."""

from __future__ import annotations

import argparse
import subprocess
import sys
from pathlib import Path

_SCRIPTS_DIR = str(Path(__file__).resolve().parent.parent)
if _SCRIPTS_DIR not in sys.path:
    sys.path.insert(0, _SCRIPTS_DIR)

from lib import configure_utf8_stdio  # noqa: E402
from lib.policy import (  # noqa: E402
    audit_conflict_markers,
    audit_modes_and_eol,
    audit_prohibited_artifacts,
    audit_static_policy,
    check_attrs,
    ls_files,
)
from lib.syntax import find_prettier_targets, run_prettier, run_syntax_checks  # noqa: E402

_POLICY_LABELS: tuple[tuple[str, str], ...] = (
    ("shebang", "non-portable shebang"),
    ("octal", "octal ANSI escape"),
    ("redirect", "unquoted /dev/null redirect"),
    ("identity", "hardcoded personal OS path"),
    ("banner", "banner outside taxonomy"),
)


def _cmd_conflicts() -> int:
    """Run Git whitespace diff check and conflict marker scan."""
    has_parent = subprocess.run(
        ["git", "rev-parse", "--verify", "--quiet", "HEAD~1"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    ).returncode == 0
    diff_cmd = (
        ["git", "diff", "--check", "HEAD~1..HEAD"]
        if has_parent
        else ["git", "show", "--check", "--format=", "HEAD"]
    )
    if subprocess.run(diff_cmd).returncode != 0:
        return 1
    tracked = ls_files()
    errors = audit_conflict_markers(tracked)
    if errors:
        print("❌ Unresolved conflict markers:", errors, file=sys.stderr)
        return 1
    print("✅ Whitespace and conflict markers verified.")
    return 0


def _cmd_modes() -> int:
    """Verify Regra 4a Git index modes and LF line endings."""
    mode_errors, crlf_errors, _, _ = audit_modes_and_eol()
    if mode_errors:
        print("❌ Regra 4a index permission mismatches:", mode_errors, file=sys.stderr)
        return 1
    if crlf_errors:
        print("❌ CRLF line endings found in eol=lf files:", crlf_errors, file=sys.stderr)
        return 1
    print("✅ Regra 4a modes and LF line endings verified.")
    return 0


def _cmd_policy() -> int:
    """Run static policy and prohibited artifact checks."""
    tracked = ls_files()
    attrs = check_attrs(tracked, ("filter", "binary"))
    errors: list[str] = [
        f"{path}: prohibited temporary/backup/bytecode file tracked"
        for path in audit_prohibited_artifacts(tracked)
    ]
    findings = audit_static_policy(tracked, attrs=attrs)
    for key, desc in _POLICY_LABELS:
        for item in findings[key]:
            errors.append(f"{item}: {desc}")
    if errors:
        print("❌ Static policy violations:", *errors[:40], sep="\n  - ", file=sys.stderr)
        return 1
    print("✅ Static policy audit passed cleanly.")
    return 0


def _cmd_syntax() -> int:
    """Run shell, Lua, and Python syntax checks."""
    tracked = ls_files()
    rc = run_syntax_checks(tracked, label="ci")
    if rc != 0:
        return rc
    print("✅ Shell, Lua and Python syntax checks passed.")
    return 0


def _cmd_prettier() -> int:
    """Verify formatting of eligible tracked files with Prettier."""
    tracked = ls_files()
    attrs = check_attrs(tracked, ("filter",))
    targets = find_prettier_targets(tracked, attrs)
    rc = run_prettier(targets, check=True, label="ci", require_tool=True)
    if rc != 0:
        return rc
    print("✅ Prettier formatting verified.")
    return 0


def main(argv: list[str] | None = None) -> int:
    """Parse CLI arguments and dispatch the requested CI quality gate."""
    configure_utf8_stdio()
    parser = argparse.ArgumentParser(description="Universal CI quality gate dispatcher.")
    parser.add_argument(
        "gate",
        choices=("conflicts", "modes", "policy", "syntax", "prettier"),
        help="Quality gate stage to run.",
    )
    args = parser.parse_args(argv)
    dispatch = {
        "conflicts": _cmd_conflicts,
        "modes": _cmd_modes,
        "policy": _cmd_policy,
        "syntax": _cmd_syntax,
        "prettier": _cmd_prettier,
    }
    return dispatch[args.gate]()


if __name__ == "__main__":
    raise SystemExit(main())
