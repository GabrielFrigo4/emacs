# template:sync
# ----------------------------------------------------------------
# Hook: Universal Commit-Msg Normalization & Validation Gate
# ----------------------------------------------------------------
"""Normalize and validate commit messages against Conventional Commits."""

from __future__ import annotations

import os
import re
import sys
from pathlib import Path

_SCRIPTS_DIR = str(Path(__file__).resolve().parent.parent)
if _SCRIPTS_DIR not in sys.path:
    sys.path.insert(0, _SCRIPTS_DIR)

from lib import configure_utf8_stdio  # noqa: E402

VALID_TYPES: tuple[str, ...] = (
    "add", "update", "fix", "docs", "feat", "chore", "refactor",
    "style", "ci", "test", "sec", "init", "build", "perf", "revert",
)
SKIP_PREFIXES: tuple[str, ...] = ("Merge ", "Revert ", "fixup!", "squash!")

_SUBJECT_RX = re.compile(r"^([a-zA-Z]+)(\([a-zA-Z0-9_,./-]+\))?(!)?:\s*(.*)$")
_SEMANTIC_RX = re.compile(
    r"^(?:" + "|".join(VALID_TYPES) + r")(?:\([a-zA-Z0-9_,./-]+\))?!?:\s+.+"
)


def normalize_commit_subject(subject: str) -> str:
    """Normalize a commit subject line to canonical Conventional Commits format.

    >>> normalize_commit_subject("FIX(hooks):  trim spaces")
    'fix(hooks): trim spaces'
    >>> normalize_commit_subject("update readme")
    'chore: update readme'
    >>> normalize_commit_subject("Merge branch 'main'")
    "Merge branch 'main'"
    """
    trimmed = subject.strip()
    if not trimmed or trimmed.startswith("#") or trimmed.startswith(SKIP_PREFIXES):
        return subject
    match = _SUBJECT_RX.match(trimmed)
    if match:
        commit_type = match.group(1).lower()
        scope = match.group(2) or ""
        bang = match.group(3) or ""
        rest = match.group(4).strip()
        if commit_type in VALID_TYPES:
            return f"{commit_type}{scope}{bang}: {rest}"
    return f"chore: {trimmed}"


def normalize_message_file(path: str) -> bool:
    """Normalize the subject line and LF line endings of a commit message file.

    Args:
        path: Path to the commit message file passed by Git.

    Returns:
        True when the file was modified on disk.
    """
    try:
        with open(path, "r", encoding="utf-8", newline="") as fp:
            content = fp.read()
    except (OSError, UnicodeDecodeError):
        return False
    if not content.strip():
        return False
    lines = content.splitlines(keepends=True)
    if not lines:
        return False
    first_line = lines[0].rstrip("\r\n")
    new_first = normalize_commit_subject(first_line)
    if new_first == first_line and "\r" not in content:
        return False
    first_nl = "\n" if (len(lines) > 1 or content.endswith(("\n", "\r"))) else ""
    normalized = [new_first + first_nl] + [
        line.rstrip("\r\n") + ("\n" if line.endswith(("\n", "\r")) else "")
        for line in lines[1:]
    ]
    with open(path, "w", encoding="utf-8", newline="") as fp:
        fp.writelines(normalized)
    return True


def validate_message(content: str) -> list[str]:
    """Validate commit message text after stripping ``#`` comment lines.

    Args:
        content: Full commit message file contents.

    Returns:
        List of diagnostic error lines; empty when the message is valid.
    """
    visible = [
        line for line in content.splitlines()
        if not line.lstrip().startswith("#")
    ]
    if not visible:
        return ["❌ [commit-msg] Commit message cannot be empty!"]
    subject = visible[0].strip()
    if subject.startswith(SKIP_PREFIXES):
        return []
    if not subject:
        return ["❌ [commit-msg] Commit message cannot be empty!"]
    if len(subject) < 8:
        return ["❌ [commit-msg] Commit message too short (minimum 8 characters)."]
    if not _SEMANTIC_RX.match(subject):
        return [
            "❌ [commit-msg] Semantic prefix convention violated!",
            "   Allowed formats:",
            "     <type>: <description>",
            "     <type>(<scope>): <description>",
            "     <type>!: <description>",
            "     <type>(<scope>)!: <description>",
            f"   Allowed types: {', '.join(VALID_TYPES)}",
            "   Example: 'chore(submodules): update environment and module pointers'",
        ]
    return []


def main(argv: list[str] | None = None) -> int:
    """Run the commit-msg hook entrypoint."""
    configure_utf8_stdio()
    args = sys.argv[1:] if argv is None else argv
    msg_file = args[0] if args else ""
    if not msg_file or not os.path.isfile(msg_file):
        return 0
    normalize_message_file(msg_file)
    try:
        with open(msg_file, "r", encoding="utf-8", errors="replace") as fp:
            content = fp.read()
    except OSError as exc:
        sys.stderr.write(f"❌ [commit-msg] Failed to read commit message file: {exc}\n")
        return 1
    errors = validate_message(content)
    if errors:
        for line in errors:
            sys.stderr.write(f"{line}\n")
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
