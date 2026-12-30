# template:sync
# ----------------------------------------------------------------
# Module: Selective Unittest & AST-Gated Doctest Runner
# ----------------------------------------------------------------
"""Runs only matching Python tests and staged doctests during pre-commit."""

from __future__ import annotations

import ast
import os
import re
import subprocess
import sys
from pathlib import Path
from typing import TYPE_CHECKING

if TYPE_CHECKING:
    from collections.abc import Mapping

IGNORE_TEST_DIRS: frozenset[str] = frozenset({
    ".git", ".githooks", ".venv", "venv", "node_modules", "usr", "elpaca",
    "elpa", "build", "dist", "target", "var", "tmp", "cache", ".cache",
    "vendor", "third_party", "_OLD_", "examples", "references", "resources",
    "templates", "docs", "agents", "skills", "__pycache__",
})

GENERIC_TOKENS: frozenset[str] = frozenset({
    "scripts", "library", "functions", "common", "core", "test", "tests",
    "utils", "util", "init", "main", "python", "template", "lib", "src",
    "cli", "defaults", "help", "text", "base", "types", "config", "state",
    "profile", "ops", "ui",
})

GENERIC_CONTAINER_DIRS: frozenset[str] = frozenset({"", ".", ".scripts", "test", "tests", "scripts"})

GIT_LOCAL_ENV_VARS: frozenset[str] = frozenset({
    "GIT_ALTERNATE_OBJECT_DIRECTORIES",
    "GIT_COMMON_DIR",
    "GIT_CONFIG",
    "GIT_CONFIG_COUNT",
    "GIT_CONFIG_PARAMETERS",
    "GIT_DIR",
    "GIT_GRAFT_FILE",
    "GIT_IMPLICIT_WORK_TREE",
    "GIT_INDEX_FILE",
    "GIT_INTERNAL_SUPER_PREFIX",
    "GIT_NO_REPLACE_OBJECTS",
    "GIT_OBJECT_DIRECTORY",
    "GIT_PREFIX",
    "GIT_REPLACE_REF_BASE",
    "GIT_SHALLOW_FILE",
    "GIT_SUPER_PREFIX",
    "GIT_WORK_TREE",
})

_GIT_CONFIG_ENV_PREFIXES: tuple[str, ...] = ("GIT_CONFIG_KEY_", "GIT_CONFIG_VALUE_")

_TOKEN_SPLIT_RX = re.compile(r"[-_]+")
_DOCTEST_RUNNER = (
    "import doctest, importlib, importlib.util, sys\n"
    "file_path, pkg_root, mod_name = sys.argv[1], sys.argv[2], sys.argv[3]\n"
    "if pkg_root and pkg_root not in sys.path:\n"
    "    sys.path.insert(0, pkg_root)\n"
    "if '.' in mod_name:\n"
    "    mod = importlib.import_module(mod_name)\n"
    "    res = doctest.testmod(mod, verbose=False)\n"
    "else:\n"
    "    spec = importlib.util.spec_from_file_location('_doctest_target', file_path)\n"
    "    if spec is None or spec.loader is None:\n"
    "        raise SystemExit(1)\n"
    "    mod = importlib.util.module_from_spec(spec)\n"
    "    prev = sys.modules.get(spec.name)\n"
    "    sys.modules[spec.name] = mod\n"
    "    try:\n"
    "        spec.loader.exec_module(mod)\n"
    "        res = doctest.testmod(mod, verbose=False)\n"
    "    finally:\n"
    "        if prev is None:\n"
    "            sys.modules.pop(spec.name, None)\n"
    "        else:\n"
    "            sys.modules[spec.name] = prev\n"
    "raise SystemExit(1 if res.failed else 0)\n"
)


def build_test_env(base_env: Mapping[str, str] | None = None) -> dict[str, str]:
    """Return an environment copy stripped of hook-inherited Git repo variables.

    Git exports repository-local variables such as ``GIT_DIR`` and
    ``GIT_INDEX_FILE`` during hooks (using absolute paths inside submodules
    and linked worktrees). Removing them keeps nested ``git`` calls in tests
    and doctests from targeting or mutating the outer repository.

    Args:
        base_env: Source environment mapping; defaults to ``os.environ``.

    Returns:
        Sanitized environment dictionary with ``PYTHONDONTWRITEBYTECODE=1``.
    """
    source = os.environ if base_env is None else base_env
    env = {
        key: value
        for key, value in source.items()
        if key not in GIT_LOCAL_ENV_VARS and not key.startswith(_GIT_CONFIG_ENV_PREFIXES)
    }
    env["PYTHONDONTWRITEBYTECODE"] = "1"
    env["PYTHONUTF8"] = "1"
    env["PYTHONIOENCODING"] = "utf-8"
    return env


def _norm_posix(path: str) -> str:
    """Convert path separators to POSIX forward slashes."""
    return path.replace("\\", "/")


def _path_tokens(path: str) -> set[str]:
    """Extract non-generic lowercase identifier tokens from a staged path."""
    norm = _norm_posix(path)
    parts = [part for part in norm.split("/") if part]
    tokens: set[str] = set()
    for part in parts:
        stem = part[:-3] if part.endswith(".py") else part
        cleaned = stem.lstrip("_.")
        for chunk in _TOKEN_SPLIT_RX.split(cleaned):
            low = chunk.lower()
            if len(low) >= 4 and low not in GENERIC_TOKENS:
                tokens.add(low)
    if ".scripts" in parts and "lib" in parts:
        tokens.add("hooks")
    return tokens


def _test_stem_tokens(path: str) -> set[str]:
    """Extract non-generic lowercase identifier tokens from a test filename stem."""
    base = os.path.basename(_norm_posix(path))
    stem = base[:-3] if base.endswith(".py") else base
    tokens: set[str] = set()
    for chunk in _TOKEN_SPLIT_RX.split(stem.lstrip("_")):
        low = chunk.lower()
        if len(low) >= 4 and low not in GENERIC_TOKENS:
            tokens.add(low)
    return tokens


def _is_ignored_test_path(path: str) -> bool:
    """Return True when any parent directory of ``path`` is excluded from test discovery."""
    parts = _norm_posix(path).split("/")[:-1]
    return any(part in IGNORE_TEST_DIRS for part in parts)


def find_candidate_tests(paths: list[str]) -> list[str]:
    """Return sorted test files matching ``test_*.py`` or ``test-*.py``."""
    candidates: set[str] = set()
    for path in paths:
        norm = _norm_posix(path)
        if not norm.endswith(".py") or _is_ignored_test_path(norm):
            continue
        base = os.path.basename(norm)
        if base.startswith(("test_", "test-")) and os.path.isfile(norm):
            candidates.add(norm)
    return sorted(candidates)


def _is_ancestor_dir(candidate_dir: str, staged_dir: str) -> bool:
    """Return True when non-generic ``candidate_dir`` contains ``staged_dir``."""
    if not candidate_dir or os.path.basename(candidate_dir) in GENERIC_CONTAINER_DIRS:
        return False
    return staged_dir == candidate_dir or staged_dir.startswith(f"{candidate_dir}/")


def _clean_stem(path: str) -> str:
    """Return the normalized lowercase module stem without leading underscores."""
    base = os.path.basename(_norm_posix(path))
    stem = base[:-3] if base.endswith(".py") else base
    return stem.lstrip("_.").lower()


def _exact_test_target(cand_path: str) -> str:
    """Return the target stem for ``test_<name>.py`` or ``test-<name>.py``."""
    base = os.path.basename(_norm_posix(cand_path))
    stem = base[:-3] if base.endswith(".py") else base
    for prefix in ("test_", "test-"):
        if stem.startswith(prefix):
            return stem[len(prefix):].lower()
    return ""


def find_matching_tests(staged_py: list[str], candidate_tests: list[str]) -> list[str]:
    """Select candidate tests relevant to the staged Python files.

    Args:
        staged_py: Staged Python file paths.
        candidate_tests: Available repository test file paths.

    Returns:
        Sorted list of matched test paths without duplicates.
    """
    matched: set[str] = set()
    cand_info = [
        (
            cand,
            os.path.dirname(_norm_posix(cand)),
            _test_stem_tokens(cand),
            _exact_test_target(cand),
        )
        for cand in candidate_tests
    ]
    exact_allowed_generic = GENERIC_TOKENS - {"ui"}
    for raw_staged in staged_py:
        staged = _norm_posix(raw_staged)
        if not staged.endswith(".py"):
            continue
        staged_dir = os.path.dirname(staged)
        staged_tokens = _path_tokens(staged)
        staged_stem = _clean_stem(staged)
        staged_is_test = os.path.basename(staged).startswith(("test_", "test-"))
        for cand, cand_dir, cand_tokens, cand_target in cand_info:
            if staged == cand:
                matched.add(cand)
            elif staged_is_test:
                continue
            elif _is_ancestor_dir(cand_dir, staged_dir):
                matched.add(cand)
            elif staged_stem and staged_stem == cand_target and staged_stem not in exact_allowed_generic:
                matched.add(cand)
            elif staged_tokens and cand_tokens and (staged_tokens & cand_tokens):
                matched.add(cand)
    return sorted(matched)


def has_doctest_examples(path: str) -> bool:
    """Return True when ``path`` defines any docstring containing a ``>>> `` example."""
    try:
        with open(path, "r", encoding="utf-8") as fp:
            source = fp.read()
        tree = ast.parse(source, filename=path)
    except (OSError, UnicodeDecodeError, SyntaxError, ValueError):
        return False
    for node in ast.walk(tree):
        if isinstance(node, (ast.Module, ast.ClassDef, ast.FunctionDef, ast.AsyncFunctionDef)):
            doc = ast.get_docstring(node, clean=False)
            if doc and any(line.lstrip().startswith(">>> ") for line in doc.splitlines()):
                return True
    return False


def _is_doctest_candidate(path: str) -> bool:
    """Return True when ``path`` is eligible for isolated doctest execution."""
    norm = _norm_posix(path)
    base = os.path.basename(norm)
    if not norm.endswith(".py") or base == "__init__.py" or base.startswith(("test_", "test-")):
        return False
    if norm.startswith(".scripts/audit/") or "/.scripts/audit/" in norm:
        return False
    return not _is_ignored_test_path(norm)


def _resolve_import_target(path: str) -> tuple[str, str, str]:
    """Resolve absolute file path, package root, and dotted module name."""
    abs_path = Path(path).resolve()
    parts = [abs_path.stem]
    cur = abs_path.parent
    while (cur / "__init__.py").is_file():
        parts.append(cur.name)
        cur = cur.parent
    parts.reverse()
    return str(abs_path), str(cur), ".".join(parts)


def run_doctest_file(path: str) -> int:
    """Execute doctests for ``path`` in an isolated subprocess without invoking ``__main__``."""
    abs_path, pkg_root, mod_name = _resolve_import_target(path)
    env = build_test_env()
    res = subprocess.run(
        [sys.executable, "-B", "-c", _DOCTEST_RUNNER, abs_path, pkg_root, mod_name],
        env=env,
    )
    return res.returncode


def run_selective_tests(
    staged_py: list[str],
    tracked: list[str],
    label: str = "pre-commit",
) -> int:
    """Run matching unit tests and AST-gated doctests for staged Python files.

    Set ``SKIP_HOOK_TESTS=1`` in the environment to bypass execution.

    Args:
        staged_py: Staged Python file paths.
        tracked: All tracked repository file paths.
        label: Tag used in diagnostic messages.

    Returns:
        Zero on success, or the first non-zero exit status.
    """
    if os.environ.get("SKIP_HOOK_TESTS") == "1":
        return 0
    existing_staged = sorted({
        _norm_posix(path) for path in staged_py
        if path.endswith(".py") and os.path.isfile(path)
    })
    if not existing_staged:
        return 0

    env = build_test_env()
    candidates = find_candidate_tests([*tracked, *existing_staged])
    matched = find_matching_tests(existing_staged, candidates)
    for test_path in matched:
        base = os.path.basename(test_path)
        parent = os.path.dirname(test_path) or "."
        if base.startswith("test_"):
            cmd = [sys.executable, "-B", "-m", "unittest", "discover", "-s", parent, "-p", base]
        else:
            cmd = [sys.executable, "-B", test_path]
        res = subprocess.run(cmd, env=env)
        if res.returncode != 0:
            sys.stderr.write(f"❌ [{label}] Selective test failed: {test_path}\n")
            return res.returncode

    for path in existing_staged:
        if _is_doctest_candidate(path) and has_doctest_examples(path):
            rc = run_doctest_file(path)
            if rc != 0:
                sys.stderr.write(f"❌ [{label}] Doctest failed: {path}\n")
                return rc
    return 0
