# template:sync
# ----------------------------------------------------------------
# Module: Cross-Platform Repository Task Subcommands
# ----------------------------------------------------------------
"""Shared Python 3.11+ stdlib task runner invoked by ``Makefile`` or ``py -3``."""

from __future__ import annotations

import argparse
import fnmatch
import os
import re
import shutil
import subprocess
import sys
import tomllib
from pathlib import Path

_SCRIPTS_DIR = str(Path(__file__).resolve().parent.parent)
if _SCRIPTS_DIR not in sys.path:
    sys.path.insert(0, _SCRIPTS_DIR)

from lib import configure_utf8_stdio, ensure_min_python  # noqa: E402
from lib.policy import ls_files  # noqa: E402
from lib.syntax import resolve_prettier_cmd  # noqa: E402
from lib.testing import IGNORE_TEST_DIRS, has_doctest_examples, run_doctest_file  # noqa: E402

_TOP_CLEAN_DIRS: tuple[str, ...] = (".venv", "build", "dist", ".tmp", ".eggs", "htmlcov")
_TOP_CLEAN_GLOBS: tuple[str, ...] = ("*.log", "*.egg-info", ".coverage")
_REC_CLEAN_DIRS: frozenset[str] = frozenset({
    "__pycache__",
    ".pytest_cache",
    ".ruff_cache",
    ".mypy_cache",
})
_REC_CLEAN_GLOBS: tuple[str, ...] = ("*.pyc", "*.pyo", "*.pyd", "*~", ".DS_Store")
_EMACS_AUTOSAVE_GLOB = chr(35) + "*" + chr(35)
_PRETTIER_ALL_EXTS: frozenset[str] = frozenset({
    ".md", ".json", ".jsonc", ".yml", ".yaml", ".html", ".css", ".scss",
    ".js", ".mjs", ".cjs", ".ts", ".jsx", ".tsx",
})
_PRETTIER_PRUNE: frozenset[str] = frozenset({
    ".git", "node_modules", ".venv", "venv", "Open Source", "OSS",
})
_TOML_PRUNE: frozenset[str] = frozenset({
    ".git", ".venv", "venv", "node_modules", "__pycache__", "build", "dist",
})
_BYTECODE_PRUNE: frozenset[str] = frozenset({".git", ".venv", "venv", "node_modules"})
_VAULT_SECRET_DIRS: frozenset[str] = frozenset({
    "keys", "config", "network", "servers", "tokens", "ssh",
})
_DOCTEST_PRUNE: frozenset[str] = IGNORE_TEST_DIRS | frozenset({"Open Source", "OSS"})
_PIPE_DIRTY_RX = re.compile(
    r"\x1b(?:\[[0-?]*[ -/]*[@-~]|\][^\x07\x1b]*(?:\x07|\x1b\\)|[()][A-Za-z0-9]|[@-Z\\-_])"
    r"|[\ue000-\uf8ff\U000f0000-\U0010ffff]"
)
_HELP_CMD_RX = re.compile(r'(?:_ui_help_cmd|\$\(UI\)\s+help-cmd)\s+"([^"]+)"\s+"([^"]+)"')
_PHONY_RX = re.compile(r"^\.PHONY:\s*(.+)$", re.MULTILINE)
_ACTION_CHOICES: tuple[str, ...] = (
    "summary", "audit", "logs-failed", "logs-all", "rerun", "cancel",
)
_UNITTEST_DIRS: tuple[str, ...] = ("tests", "test", "common/vm")


def _child_env() -> dict[str, str]:
    """Return environment dictionary configured for UTF-8 and zero bytecode."""
    env = dict(os.environ)
    env["PYTHONDONTWRITEBYTECODE"] = "1"
    env["PYTHONUTF8"] = "1"
    env["PYTHONIOENCODING"] = "utf-8"
    env["PYTHON_LAZY_IMPORTS"] = "all"
    return env


def _is_vault_dir(repo_dir: Path) -> bool:
    """Return True when ``repo_dir`` corresponds to the private Vault repository."""
    try:
        resolved = repo_dir.resolve()
    except OSError:
        resolved = repo_dir
    return resolved.name.lower() == "vault" or (resolved / "vault.sh").is_file()


def _safe_chmod(path: Path, mode: int) -> None:
    """Apply POSIX permission bits ignoring platform-specific failures."""
    try:
        os.chmod(path, mode)
    except OSError:
        pass


def _safe_remove(path: Path) -> None:
    """Remove a file, symlink, or directory tree without raising on OS errors."""
    try:
        if path.is_symlink() or path.is_file():
            path.unlink()
        elif path.is_dir():
            shutil.rmtree(path, ignore_errors=True)
    except OSError:
        pass


def _print_step(message: str) -> None:
    """Print a section step message to standard output."""
    print(f"==> {message}", flush=True)


def _print_ok(message: str) -> None:
    """Print a completion message to standard output."""
    print(f"  OK {message}", flush=True)


def _print_info(message: str) -> None:
    """Print an informational message to standard output."""
    print(f"  INFO {message}", flush=True)


def _print_warn(message: str) -> None:
    """Print a warning message to standard error."""
    print(f"  WARN {message}", file=sys.stderr, flush=True)


def _print_err(message: str) -> None:
    """Print an error message to standard error."""
    print(f"  FAIL {message}", file=sys.stderr, flush=True)


def is_pipe_clean(text: str) -> bool:
    """Return True when ``text`` contains no ANSI escapes or Nerd Font PUA glyphs.

    >>> is_pipe_clean("Makefile\\nREADME.md\\n")
    True
    >>> is_pipe_clean("ok " + chr(27) + "[32mgreen")
    False
    >>> is_pipe_clean("icon " + chr(0xE0A0))
    False
    """
    return _PIPE_DIRTY_RX.search(text) is None


def _cmd_check_py() -> int:
    """Print ``ok`` when the active interpreter satisfies the 3.11+ floor."""
    print("ok")
    return 0


def _cmd_help(parser: argparse.ArgumentParser) -> int:
    """Display task runner commands plus any local Makefile targets discovered."""
    parser.print_help()
    makefile = Path("Makefile")
    if not makefile.is_file():
        return 0
    try:
        content = makefile.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return 0
    entries = _HELP_CMD_RX.findall(content)
    if entries:
        print("\nMakefile targets:")
        for name, desc in entries:
            print(f"  {name:<18s} {desc}")
        return 0
    match = _PHONY_RX.search(content)
    if match:
        print(f"\nMakefile .PHONY targets: {match.group(1).strip()}")
    return 0


def _cmd_hooks(repos: list[str]) -> int:
    """Configure ``core.hooksPath`` and canonical hook permissions across ``repos``."""
    _print_step("Configurando ganchos Git (.githooks)...")
    targets = repos or ["."]
    for raw_repo in targets:
        repo_path = Path(raw_repo)
        if not repo_path.is_dir():
            if raw_repo != ".":
                _print_info(f"{raw_repo}: ausente, pulando.")
            continue
        vault_flag = _is_vault_dir(repo_path)
        mode = 0o700 if vault_flag else 0o755
        hooks_dir = repo_path / ".githooks"
        if hooks_dir.is_dir():
            for entry in sorted(hooks_dir.iterdir()):
                if entry.is_file() and not entry.is_symlink():
                    _safe_chmod(entry, mode)
        if (repo_path / ".git").exists():
            label = repo_path.resolve().name if raw_repo == "." else raw_repo
            try:
                res = subprocess.run(
                    ["git", "-C", str(repo_path), "config", "core.hooksPath", ".githooks"],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.PIPE,
                    text=True,
                    encoding="utf-8",
                    errors="replace",
                )
            except FileNotFoundError:
                _print_err("git não encontrado no PATH.")
                return 1
            if res.returncode != 0:
                detail = (res.stderr or "").strip()
                _print_err(
                    f"{label}: falha ao configurar core.hooksPath ({detail or f'exit {res.returncode}'})"
                )
                return res.returncode
            _print_ok(f"{label}: core.hooksPath -> .githooks")
        elif hooks_dir.is_dir():
            label = repo_path.resolve().name if raw_repo == "." else raw_repo
            _print_ok(f"{label}: permissões de .githooks atualizadas")
    return 0


def _restore_vault_prettier_modes(repo_path: Path) -> None:
    """Restore ``0600`` mode on Prettier-eligible regular files inside ``repo_path``."""
    for root, dirs, files in os.walk(repo_path, topdown=True):
        dirs[:] = [d for d in sorted(dirs) if d not in _PRETTIER_PRUNE]
        for fname in files:
            if os.path.splitext(fname)[1].lower() in _PRETTIER_ALL_EXTS:
                full = Path(root) / fname
                if not full.is_symlink():
                    _safe_chmod(full, 0o600)


def _cmd_prettier(repos: list[str], check: bool, require: bool) -> int:
    """Run Prettier across each repository honoring its local ``.prettierignore``."""
    cmd = resolve_prettier_cmd()
    if cmd is None:
        if require:
            _print_err("Prettier não encontrado no PATH.")
            return 1
        if check:
            _print_info("Prettier não encontrado no PATH; pulando validação.")
        else:
            _print_warn("Prettier não encontrado no PATH; pulando formatação.")
        return 0

    mode_flag = "--check" if check else "--write"
    if check:
        _print_step("Validando formatação com Prettier...")
    else:
        _print_step("Formatando arquivos com Prettier...")

    exit_code = 0
    for raw_repo in repos or ["."]:
        repo_path = Path(raw_repo)
        if not repo_path.is_dir():
            continue
        res = subprocess.run(
            [*cmd, mode_flag, "--ignore-unknown", "."],
            cwd=str(repo_path),
        )
        if res.returncode != 0:
            exit_code = res.returncode
        if not check and _is_vault_dir(repo_path):
            _restore_vault_prettier_modes(repo_path)

    if exit_code == 0:
        _print_ok("Formatação em conformidade" if check else "Formatação concluída")
    return exit_code


def _cmd_clean(extra_dirs: list[str], extra_globs: list[str], emacs: bool) -> int:
    """Remove caches, temporary files, and optional repository-declared artifacts."""
    _print_step("Limpando artefatos temporários e caches...")
    cwd = Path.cwd().resolve()
    top_dirs = list(_TOP_CLEAN_DIRS) + [
        name for name in extra_dirs if name not in ("", ".", ".git") and ".." not in Path(name).parts
    ]
    for name in top_dirs:
        target = cwd / name
        if target.is_symlink():
            if target.parent.resolve() == cwd:
                _safe_remove(target)
        elif target.exists():
            candidate = target.resolve()
            if candidate != cwd and cwd in candidate.parents:
                _safe_remove(target)

    for entry in sorted(cwd.iterdir()):
        if any(fnmatch.fnmatch(entry.name, pat) for pat in _TOP_CLEAN_GLOBS):
            _safe_remove(entry)

    rec_globs = list(_REC_CLEAN_GLOBS) + list(extra_globs)
    if emacs:
        rec_globs.append(_EMACS_AUTOSAVE_GLOB)

    for root, dirs, files in os.walk(cwd, topdown=True):
        root_path = Path(root)
        kept_dirs: list[str] = []
        for dname in sorted(dirs):
            if dname == ".git":
                continue
            dpath = root_path / dname
            if dname in _REC_CLEAN_DIRS:
                _safe_remove(dpath)
                continue
            if (dpath / ".git").exists():
                continue
            kept_dirs.append(dname)
        dirs[:] = kept_dirs
        for fname in files:
            if any(fnmatch.fnmatch(fname, pat) for pat in rec_globs):
                _safe_remove(root_path / fname)

    _print_ok("Workspace limpo")
    return 0


def _is_doctest_eligible(path: str) -> bool:
    """Return True when ``path`` is a Python module eligible for isolated doctests."""
    norm = path.replace("\\", "/")
    base = os.path.basename(norm)
    if not norm.endswith(".py") or base == "__init__.py" or base.startswith(("test_", "test-")):
        return False
    if norm.startswith(".scripts/audit/") or "/.scripts/audit/" in norm:
        return False
    parts = [part for part in norm.split("/")[:-1] if part and part != "."]
    return not any(part in _DOCTEST_PRUNE for part in parts) and os.path.isfile(norm)


def _walk_python_files(root_dir: Path, is_vault: bool) -> list[str]:
    """Collect Python file paths under ``root_dir`` pruning ignored and nested Git dirs."""
    prune = _DOCTEST_PRUNE | (_VAULT_SECRET_DIRS if is_vault else frozenset())
    found: list[str] = []
    for root, dirs, files in os.walk(root_dir, topdown=True):
        root_path = Path(root)
        dirs[:] = [
            d for d in sorted(dirs)
            if d not in prune and not (root_path / d / ".git").exists()
        ]
        for fname in sorted(files):
            if fname.endswith(".py"):
                full = root_path / fname
                try:
                    found.append(os.path.relpath(full, Path.cwd()))
                except ValueError:
                    found.append(str(full))
    return found


def _collect_doctest_candidates(paths: list[str]) -> list[str]:
    """Gather eligible Python paths containing ``>>> `` docstring examples."""
    vault_flag = _is_vault_dir(Path.cwd())
    raw_paths: list[str] = []
    if paths:
        for item in paths:
            p = Path(item)
            if p.is_file():
                raw_paths.append(item)
            elif p.is_dir():
                raw_paths.extend(_walk_python_files(p, vault_flag))
    else:
        in_git = False
        try:
            in_git = subprocess.run(
                ["git", "rev-parse", "--is-inside-work-tree"],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            ).returncode == 0
        except OSError:
            in_git = False
        if in_git:
            try:
                raw_paths = ls_files()
            except (OSError, subprocess.CalledProcessError):
                raw_paths = _walk_python_files(Path.cwd(), vault_flag)
        else:
            raw_paths = _walk_python_files(Path.cwd(), vault_flag)

    targets = sorted({
        path.replace("\\", "/")
        for path in raw_paths
        if _is_doctest_eligible(path) and has_doctest_examples(path)
    })
    return targets


def _cmd_doctest(paths: list[str]) -> int:
    """Execute AST-gated doctests in isolated subprocesses."""
    targets = _collect_doctest_candidates(paths)
    if not targets:
        _print_info("Nenhum doctest encontrado; pulando.")
        return 0
    for path in targets:
        rc = run_doctest_file(path)
        if rc != 0:
            _print_err(f"Doctest falhou: {path}")
            return rc
    _print_ok(f"Doctests aprovados ({len(targets)} arquivo(s))")
    return 0


def _cmd_check_bytecode() -> int:
    """Fail if ``__pycache__`` directories or ``*.py[cod]`` files exist in the tree."""
    hits: list[str] = []
    cwd = Path.cwd()
    for root, dirs, files in os.walk(cwd, topdown=True):
        root_path = Path(root)
        kept: list[str] = []
        for dname in sorted(dirs):
            if dname in _BYTECODE_PRUNE:
                continue
            if dname == "__pycache__":
                hits.append(os.path.relpath(root_path / dname, cwd))
                continue
            if (root_path / dname / ".git").exists():
                continue
            kept.append(dname)
        dirs[:] = kept
        for fname in sorted(files):
            if fname.endswith((".pyc", ".pyo", ".pyd")):
                hits.append(os.path.relpath(root_path / fname, cwd))
    if hits:
        _print_err("Arquivos __pycache__ ou *.py[cod] encontrados:")
        for item in sorted(hits)[:40]:
            print(f"  - {item}", file=sys.stderr)
        return 1
    return 0


def _cmd_check_toml(paths: list[str]) -> int:
    """Parse TOML files using stdlib ``tomllib`` and fail on syntax errors."""
    toml_files: set[Path] = set()
    for item in paths or ["."]:
        p = Path(item)
        if p.is_file():
            toml_files.add(p)
        elif p.is_dir():
            for root, dirs, files in os.walk(p, topdown=True):
                dirs[:] = [d for d in sorted(dirs) if d not in _TOML_PRUNE]
                for fname in sorted(files):
                    if fname.endswith(".toml"):
                        toml_files.add(Path(root) / fname)

    ordered = sorted(toml_files)
    failed = 0
    for path in ordered:
        try:
            with open(path, "rb") as fp:
                tomllib.load(fp)
        except (OSError, tomllib.TOMLDecodeError) as exc:
            _print_err(f"TOML inválido em {path}: {exc}")
            failed += 1
    if failed:
        return 1
    _print_ok(f"TOML válido ({len(ordered)} arquivo(s))")
    return 0


def _cmd_check_pipe_clean() -> int:
    """Exit zero iff standard input contains no ANSI escapes or PUA glyphs."""
    return 0 if is_pipe_clean(sys.stdin.read()) else 1


def _cmd_actions(action: str, repos: list[str]) -> int:
    """Delegate GitHub Actions CLI subcommands to ``.scripts/actions.py``."""
    script = Path(".scripts/actions.py")
    if not script.is_file():
        _print_err("Script .scripts/actions.py não encontrado.")
        return 1
    targets = repos or ["."]
    return subprocess.run(
        [sys.executable, "-B", str(script), action, *targets],
        env=_child_env(),
    ).returncode


def _cmd_audit() -> int:
    """Run ``.scripts/audit/all.py`` when present and verify zero bytecode."""
    script = Path(".scripts/audit/all.py")
    if script.is_file():
        _print_step("Executando suíte de auditoria estática...")
        rc = subprocess.run(
            [sys.executable, "-B", str(script)],
            env=_child_env(),
        ).returncode
        if rc != 0:
            return rc
    else:
        _print_info("Nenhuma suíte .scripts/audit/all.py neste repositório.")
    return _cmd_check_bytecode()


def _cmd_test() -> int:
    """Run pure-Python unit tests, doctests, and bytecode check without ``make``."""
    _print_step("Executando suíte Python local...")
    env = _child_env()
    for rel_dir in _UNITTEST_DIRS:
        candidate = Path(rel_dir)
        if not candidate.is_dir():
            continue
        for test_file in sorted(candidate.rglob("test_*.py")):
            rc = subprocess.run(
                [
                    sys.executable, "-B", "-m", "unittest", "discover",
                    "-s", str(test_file.parent), "-p", test_file.name, "-v",
                ],
                env=env,
            ).returncode
            if rc != 0:
                return rc
    sync_test = Path(".scripts/test-sync-template.py")
    if sync_test.is_file():
        rc = subprocess.run([sys.executable, "-B", str(sync_test)], env=env).returncode
        if rc != 0:
            return rc
    rc = _cmd_doctest([])
    if rc != 0:
        return rc
    rc = _cmd_check_bytecode()
    if rc != 0:
        return rc
    _print_ok("Testes Python concluídos")
    return 0


def build_parser() -> argparse.ArgumentParser:
    """Construct the CLI argument parser for the shared repository task runner."""
    parser = argparse.ArgumentParser(
        prog="python3 -B .scripts/tasks",
        description="Cross-platform repository task runner (works without make).",
    )
    sub = parser.add_subparsers(dest="command")

    sub.add_parser("help", aliases=("list",), help="Show task commands and Makefile targets.")
    sub.add_parser("check-py", help="Verify Python 3.11+ availability.")

    p_hooks = sub.add_parser("hooks", help="Configure core.hooksPath and .githooks modes.")
    p_hooks.add_argument("repos", nargs="*", help="Target repository directories (default: .).")

    for name, help_text in (
        ("prettier", "Format or check files with Prettier respecting .prettierignore."),
        ("format", "Alias for prettier --write."),
        ("lint", "Alias for prettier --check."),
    ):
        p_pr = sub.add_parser(name, help=help_text)
        p_pr.add_argument("--check", action="store_true", help="Check without modifying files.")
        p_pr.add_argument("--require", action="store_true", help="Fail if Prettier is absent.")
        p_pr.add_argument("repos", nargs="*", help="Target repository directories (default: .).")

    p_clean = sub.add_parser("clean", help="Remove temporary files and caches.")
    p_clean.add_argument("--dir", action="append", default=[], dest="dirs", help="Extra top-level directory to remove.")
    p_clean.add_argument("--glob", action="append", default=[], dest="globs", help="Extra recursive filename glob to remove.")
    p_clean.add_argument("--emacs", action="store_true", help="Also remove Emacs auto-save files.")

    p_doc = sub.add_parser("doctest", help="Run AST-gated doctests across Python modules.")
    p_doc.add_argument("paths", nargs="*", help="Optional files or directories to scan.")

    sub.add_parser("check-bytecode", help="Fail if __pycache__ or *.py[cod] exists.")

    p_toml = sub.add_parser("check-toml", help="Validate TOML files with stdlib tomllib.")
    p_toml.add_argument("paths", nargs="*", help="Optional TOML files or directories (default: .).")

    sub.add_parser("check-pipe-clean", help="Exit 1 if stdin has ANSI escapes or PUA glyphs.")

    p_act = sub.add_parser("actions", help="Delegate commands to .scripts/actions.py.")
    p_act.add_argument("action", choices=_ACTION_CHOICES, help="GitHub Actions subcommand.")
    p_act.add_argument("repos", nargs="*", help="Target repository directories (default: .).")

    sub.add_parser("audit", help="Run .scripts/audit/all.py and check-bytecode.")
    sub.add_parser("test", help="Run local Python unittest suites, doctests, and bytecode check.")
    return parser


def main(argv: list[str] | None = None) -> int:
    """Parse ``argv`` and execute the requested repository task."""
    configure_utf8_stdio()
    ensure_min_python()
    parser = build_parser()
    args = parser.parse_args(argv)
    cmd = args.command

    if cmd in (None, "help", "list"):
        return _cmd_help(parser)
    if cmd == "check-py":
        return _cmd_check_py()
    if cmd == "hooks":
        return _cmd_hooks(args.repos)
    if cmd == "prettier":
        return _cmd_prettier(args.repos, check=args.check, require=args.require)
    if cmd == "format":
        return _cmd_prettier(args.repos, check=False, require=args.require)
    if cmd == "lint":
        return _cmd_prettier(args.repos, check=True, require=args.require)
    if cmd == "clean":
        return _cmd_clean(args.dirs, args.globs, args.emacs)
    if cmd == "doctest":
        return _cmd_doctest(args.paths)
    if cmd == "check-bytecode":
        return _cmd_check_bytecode()
    if cmd == "check-toml":
        return _cmd_check_toml(args.paths)
    if cmd == "check-pipe-clean":
        return _cmd_check_pipe_clean()
    if cmd == "actions":
        return _cmd_actions(args.action, args.repos)
    if cmd == "audit":
        return _cmd_audit()
    if cmd == "test":
        return _cmd_test()
    parser.print_help()
    return 2
