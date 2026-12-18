# template:sync
# ----------------------------------------------------------------
# Hook: Universal Pre-Commit Self-Healing & Quality Gate
# ----------------------------------------------------------------
"""Orchestrate staged self-healing, policy, syntax, audit, and selective tests."""

from __future__ import annotations

import os
import subprocess
import sys
from pathlib import Path

_SCRIPTS_DIR = str(Path(__file__).resolve().parent.parent)
if _SCRIPTS_DIR not in sys.path:
    sys.path.insert(0, _SCRIPTS_DIR)

from lib import configure_utf8_stdio  # noqa: E402
from lib.policy import (  # noqa: E402
    audit_modes_and_eol,
    audit_prohibited_artifacts,
    audit_static_policy,
    audit_vault_encryption,
    git_z,
    heal_staged_files,
    is_vault_repo,
)
from lib.syntax import run_prettier, run_syntax_checks  # noqa: E402
from lib.testing import run_selective_tests  # noqa: E402

_POLICY_HEADERS: tuple[tuple[str, str], ...] = (
    ("shebang", "Non-portable shebang (expected #!/usr/bin/env ...):"),
    ("octal", "Octal ANSI escape detected in:"),
    ("redirect", "Unquoted /dev/null redirect in:"),
    ("banner", "Structural banner outside taxonomy (UPPERCASE, <=32 cols, no parens):"),
    ("identity", "Hardcoded personal OS path detected:"),
)


def _report_errors(header: str, items: list[str], limit: int = 20) -> int:
    """Print formatted pre-commit diagnostics to stderr and return exit code 1."""
    sys.stderr.write(f"❌ [pre-commit] {header}\n")
    for err in items[:limit]:
        sys.stderr.write(f"   - {err}\n")
    return 1


def main() -> int:
    """Execute the complete pre-commit validation pipeline."""
    configure_utf8_stdio()
    vault_flag = is_vault_repo()
    staged_acm = heal_staged_files(
        is_vault=vault_flag,
        format_fn=lambda targets: run_prettier(targets, check=False, label="pre-commit"),
    )

    if subprocess.run(["git", "diff", "--check", "--cached"]).returncode != 0:
        sys.stderr.write("❌ [pre-commit] Whitespace or merge conflict error detected!\n")
        return 1

    mode_errors, crlf_errors, tracked, tracked_attrs = audit_modes_and_eol()
    if mode_errors:
        return _report_errors("Regra 4a index permissions mismatch:", mode_errors, limit=30)
    if crlf_errors:
        return _report_errors("CRLF line endings detected in eol=lf files:", crlf_errors, limit=30)

    policy_errors = audit_static_policy(tracked, attrs=tracked_attrs, staged_set=set(staged_acm))
    for key, header in _POLICY_HEADERS:
        if policy_errors[key]:
            return _report_errors(header, policy_errors[key])

    staged_all = git_z("diff", "--cached", "-z", "--name-only", "--diff-filter=d")
    leaked = audit_prohibited_artifacts([*staged_all, *tracked])
    if leaked:
        return _report_errors("Prohibited temporary, backup, or bytecode file in commit:", leaked)

    if vault_flag:
        missing_attr, plain_leaks = audit_vault_encryption(tracked, staged_acm, tracked_attrs)
        if missing_attr:
            return _report_errors(
                "Sensitive Vault file missing filter=git-crypt in .gitattributes:",
                missing_attr,
            )
        if plain_leaks:
            return _report_errors("Sensitive Vault file not encrypted by git-crypt:", plain_leaks)

    if run_syntax_checks(tracked, label="pre-commit") != 0:
        return 1

    if os.path.isfile(".scripts/audit/all.py"):
        env = dict(os.environ)
        env["PYTHONDONTWRITEBYTECODE"] = "1"
        res = subprocess.run([sys.executable, "-B", ".scripts/audit/all.py"], env=env)
        if res.returncode != 0:
            return res.returncode

    staged_py = [path for path in staged_acm if path.endswith(".py")]
    if run_selective_tests(staged_py, tracked, label="pre-commit") != 0:
        return 1

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
