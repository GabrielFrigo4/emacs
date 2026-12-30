# template:sync
# ----------------------------------------------------------------
# Module: Shared Git Policy, Permissions & Self-Healing Engine
# ----------------------------------------------------------------
"""Single source of truth for Git permissions, EOL, and static policy audits.

Used by both ``.scripts/hooks/pre_commit.py`` and ``.scripts/hooks/ci_gate.py``
so local hooks and remote CI workflows evaluate identical rules.
"""

from __future__ import annotations

import os
import re
import shutil
import subprocess
import sys
from collections.abc import Callable

NON_EXEC_EXTS: frozenset[str] = frozenset({
    ".md", ".txt", ".json", ".jsonc", ".yml", ".yaml", ".toml", ".ini", ".conf",
    ".css", ".scss", ".html", ".svg", ".tex", ".bib", ".cls", ".sty", ".pdf",
    ".png", ".jpg", ".jpeg", ".gif", ".webp", ".avif", ".ico", ".bmp", ".tiff",
    ".ps1", ".cmd", ".bat", ".reg", ".sln", ".vcxproj", ".desktop", ".profile",
    ".terminfo", ".pub", ".env", ".org", ".texi", ".kdl", ".xml", ".csv",
    ".c", ".h", ".cpp", ".hpp", ".cc", ".rs", ".go", ".java", ".js", ".mjs",
    ".cjs", ".ts", ".jsx", ".tsx", ".svelte", ".el", ".lisp", ".vim", ".nix",
    ".typ", ".glsl", ".vert", ".frag", ".sql", ".fish", ".nu",
})

NON_EXEC_NAMES: frozenset[str] = frozenset({
    ".gitignore", ".gitmodules", ".gitattributes", ".editorconfig", ".prettierrc",
    ".clang-format", ".stylua.toml", ".clangd", ".luarc.json", "Makefile",
    "GNUmakefile", "BSDmakefile", "CMakeLists.txt", "Dockerfile", "Containerfile",
    "Bastillefile", "Justfile", "justfile", "Procfile", "Vagrantfile",
    "LICENSE", "VERSION", "editrc", "Xresources", "authinfo", "extensions.txt",
})

CRLF_EXTS: frozenset[str] = frozenset({".bat", ".cmd", ".ps1", ".reg", ".sln", ".vcxproj"})

TEXT_EXTS: frozenset[str] = frozenset({
    ".sh", ".bash", ".zsh", ".ksh", ".fish", ".nu", ".py", ".pyw", ".md", ".txt",
    ".json", ".jsonc", ".yml", ".yaml", ".toml", ".ini", ".css", ".scss",
    ".el", ".lisp", ".lua", ".vim", ".conf", ".c", ".h", ".cpp", ".hpp",
    ".cc", ".rs", ".go", ".java", ".js", ".mjs", ".cjs", ".ts", ".jsx",
    ".tsx", ".svelte", ".html", ".svg", ".tex", ".bib", ".cls", ".sty",
    ".org", ".texi", ".kdl", ".xml", ".csv", ".sql", ".nix", ".typ",
    ".glsl", ".vert", ".frag", ".env", ".desktop", ".profile", ".terminfo", ".pub",
})

BINARY_SKIP_EXTS: tuple[str, ...] = (
    ".pdf", ".png", ".jpg", ".jpeg", ".gif", ".webp", ".ico",
    ".zip", ".gz", ".bin", ".o", ".a", ".so",
)

SHELL_SRC_EXTS: frozenset[str] = frozenset({".sh", ".bash", ".zsh", ".ksh"})
CODE_EXTS: frozenset[str] = frozenset({
    ".sh", ".bash", ".zsh", ".ksh", ".fish", ".nu",
    ".ps1", ".cmd", ".lua", ".py", ".yml", ".yaml",
})
MAKEFILE_NAMES: frozenset[str] = frozenset({"Makefile", "GNUmakefile", "BSDmakefile"})
PRETTIER_EXTS: tuple[str, ...] = (".md", ".json", ".jsonc", ".yml", ".yaml")
BANNER_DELIMS: frozenset[str] = frozenset({
    "### --------------------------------",
    "### ================================",
})

_OCTAL_033 = chr(92) + "033"
_OCTAL_001 = chr(92) + "001"
_REDIR_RX = re.compile(">" + r"\s*/dev/null")
_USER_PREFIX = "gab" + "riel"
_PATH_RX = re.compile(
    rf"(/home/{_USER_PREFIX}|/Users/{_USER_PREFIX}|C:[\\/]+Users[\\/]+{_USER_PREFIX}|{_USER_PREFIX}f@)",
    re.IGNORECASE,
)
_LEAKED_RX = re.compile(
    r"^(?:\.DS_Store|Thumbs\.db|vault_env_.*\.bat)$|\.(?:bak|tmp|swp|py[cod])$|~$"
)
_VALID_SHEBANG_RX = re.compile(
    rb"^#!(?:/usr/bin/env|/usr/libexec/flua|/sbin/openrc-run)(?:[ \t\r\n]|$)"
)
_CONFLICT_PREFIXES: tuple[str, str] = ("<" * 7 + " ", ">" * 7 + " ")


def git_z(*args: str) -> list[str]:
    """Run a Git command that emits NUL-delimited paths and decode the output.

    Args:
        *args: Arguments forwarded directly to ``git -c core.quotePath=false``.

    Returns:
        Decoded non-empty path strings in the order returned by Git.
    """
    out = subprocess.check_output(["git", "-c", "core.quotePath=false", *args])
    return [item.decode("utf-8", "replace") for item in out.split(b"\0") if item]


def check_attrs(
    paths: list[str],
    names: tuple[str, ...] = ("eol", "filter", "binary"),
) -> dict[str, dict[str, str]]:
    """Query ``git check-attr`` for multiple paths in a single process call.

    Args:
        paths: Repository-relative paths to inspect.
        names: Git attribute names to query.

    Returns:
        Mapping of path to ``{attribute_name: attribute_value}``.
    """
    attrs: dict[str, dict[str, str]] = {}
    if not paths:
        return attrs
    proc = subprocess.Popen(
        ["git", "-c", "core.quotePath=false", "check-attr", "-z", "--stdin", *names],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
    )
    payload = b"\0".join(path.encode("utf-8") for path in paths) + b"\0"
    out, _ = proc.communicate(payload)
    tokens = [token.decode("utf-8", "replace") for token in out.split(b"\0")]
    idx = 0
    while idx + 2 < len(tokens):
        path, attr, val = tokens[idx], tokens[idx + 1], tokens[idx + 2]
        attrs.setdefault(path, {})[attr] = val
        idx += 3
    return attrs


def ls_stage() -> list[tuple[str, str]]:
    """Return ``(mode, path)`` pairs from ``git ls-files --stage`` for regular blobs."""
    raw_rows = subprocess.check_output(
        ["git", "-c", "core.quotePath=false", "ls-files", "-z", "--stage"]
    ).split(b"\0")
    entries: list[tuple[str, str]] = []
    for row in raw_rows:
        if not row or b"\t" not in row:
            continue
        meta, raw_path = row.split(b"\t", 1)
        mode = meta.split()[0].decode("ascii", "replace")
        if mode in ("120000", "160000"):
            continue
        entries.append((mode, raw_path.decode("utf-8", "replace")))
    return entries


def ls_files() -> list[str]:
    """Return tracked regular file paths from the Git index."""
    return [path for _, path in ls_stage()]


def is_vault_repo() -> bool:
    """Return True when the current working directory is the private Vault repo."""
    return os.path.basename(os.getcwd()).lower() == "vault" or os.path.isfile("vault.sh")


def is_entrypoint(path: str) -> bool:
    """Determine whether ``path`` should carry the executable bit under Regra 4a.

    Args:
        path: File path to inspect on disk.

    Returns:
        True for Git hooks and non-excluded files starting with a ``#!`` shebang.
    """
    if not os.path.isfile(path):
        return False
    if path.startswith(".githooks/"):
        return True
    base = os.path.basename(path)
    _, ext = os.path.splitext(path)
    if base in NON_EXEC_NAMES or ext.lower() in NON_EXEC_EXTS:
        return False
    try:
        with open(path, "rb") as fp:
            return fp.read(2) == b"#!"
    except OSError:
        return False


def is_prohibited_artifact(path: str) -> bool:
    """Return True if ``path`` represents a prohibited temporary or bytecode file.

    >>> is_prohibited_artifact("src/__pycache__/mod.cpython-311.pyc")
    True
    >>> is_prohibited_artifact("node_modules/pkg/.DS_Store")
    False
    >>> is_prohibited_artifact("src/app.py")
    False
    """
    parts = path.replace("\\", "/").split("/")
    if any(part in ("node_modules", ".venv", "venv") for part in parts[:-1]):
        return False
    return bool(
        _LEAKED_RX.search(parts[-1])
        or "__pycache__" in parts
    )


def is_sensitive_vault_path(path: str) -> bool:
    """Return True if ``path`` inside Vault must be encrypted by ``git-crypt``."""
    low = path.lower()
    if low.endswith((".pub", ".md")):
        return False
    base = os.path.basename(low)
    if base in ("vault.key", "age.key"):
        return False
    return low.endswith((".key", ".ppk", ".pem", ".env")) or path.startswith("tokens/")


def _target_mode(path: str, is_vault: bool) -> int:
    """Return canonical POSIX permission bits for ``path``."""
    exec_flag = is_entrypoint(path)
    if is_vault:
        return 0o700 if exec_flag else 0o600
    return 0o755 if exec_flag else 0o644


def _safe_chmod(path: str, mode: int) -> None:
    """Apply POSIX file permissions ignoring platform errors."""
    try:
        os.chmod(path, mode)
    except OSError:
        pass


def _is_text_candidate(path: str, info: dict[str, str]) -> bool:
    """Return True if ``path`` should receive EOL and whitespace healing."""
    _, ext = os.path.splitext(path)
    base = os.path.basename(path)
    return (
        ext.lower() in TEXT_EXTS
        or base in NON_EXEC_NAMES
        or path.startswith((".githooks/", ".scripts/"))
        or info.get("eol") in ("lf", "crlf")
    )


def _normalize_text_file(path: str, info: dict[str, str]) -> None:
    """Normalize line endings and trailing whitespace in a UTF-8 text file."""
    try:
        with open(path, "rb") as fp:
            text = fp.read().decode("utf-8")
    except (OSError, UnicodeDecodeError):
        return
    _, ext = os.path.splitext(path)
    eol_attr = info.get("eol")
    force_lf = (eol_attr == "lf") or (ext.lower() not in CRLF_EXTS and eol_attr != "crlf")
    keep_trailing = ext.lower() == ".md"
    new_lines: list[str] = []
    changed = False
    for line in text.splitlines(keepends=True):
        body = line.rstrip("\r\n")
        if not keep_trailing:
            body = body.rstrip(" \t")
        if force_lf:
            nl = "\n" if line.endswith(("\n", "\r")) else ""
        else:
            nl = "\r\n" if line.endswith(("\r\n", "\n", "\r")) else ""
        cleaned = body + nl
        if cleaned != line:
            changed = True
        new_lines.append(cleaned)
    if changed:
        with open(path, "w", encoding="utf-8", newline="") as fp:
            fp.writelines(new_lines)


def heal_staged_files(
    is_vault: bool | None = None,
    format_fn: Callable[[list[str]], int] | None = None,
) -> list[str]:
    """Normalize modes, line endings, formatting, and banners on staged files.

    Args:
        is_vault: Override Vault detection when provided.
        format_fn: Optional callable formatting Prettier-eligible paths in place.

    Returns:
        List of staged ``ACMR`` file paths still present on disk.
    """
    vault_flag = is_vault_repo() if is_vault is None else is_vault
    staged_existing = [
        path for path in git_z("diff", "--cached", "-z", "--name-only", "--diff-filter=d")
        if os.path.isfile(path)
    ]
    for path in staged_existing:
        exec_flag = is_entrypoint(path)
        _safe_chmod(path, (0o700 if exec_flag else 0o600) if vault_flag else (0o755 if exec_flag else 0o644))
        subprocess.run(
            ["git", "update-index", "--chmod=+x" if exec_flag else "--chmod=-x", "--", path],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )

    staged_acm = [
        path for path in git_z("diff", "--cached", "-z", "--name-only", "--diff-filter=ACMR")
        if os.path.isfile(path)
    ]
    unstaged_dirty = set(git_z("diff", "-z", "--name-only"))
    skipped_partial = [path for path in staged_acm if path in unstaged_dirty]
    if skipped_partial:
        sys.stderr.write(
            f"⚠️  [pre-commit] Skipping auto-heal on {len(skipped_partial)} partially staged file(s) with unstaged edits.\n"
        )
    healable = [path for path in staged_acm if path not in unstaged_dirty]

    staged_attrs = check_attrs(healable)
    for path in healable:
        info = staged_attrs.get(path, {})
        if info.get("filter") == "git-crypt" or info.get("binary") == "set":
            continue
        if _is_text_candidate(path, info):
            _normalize_text_file(path, info)

    prettier_targets = [
        path for path in healable
        if path.lower().endswith(PRETTIER_EXTS)
        and staged_attrs.get(path, {}).get("filter") != "git-crypt"
    ]
    if prettier_targets:
        if format_fn is not None:
            format_fn(prettier_targets)
        else:
            from lib.syntax import run_prettier

            run_prettier(prettier_targets, check=False, label="pre-commit")
        if vault_flag:
            for path in prettier_targets:
                _safe_chmod(path, 0o600)

    if os.path.isfile(".scripts/audit/banners.py"):
        sh_staged = [path for path in healable if path.lower().endswith(".sh")]
        for idx in range(0, len(sh_staged), 100):
            chunk = sh_staged[idx:idx + 100]
            subprocess.run(
                [sys.executable, "-B", ".scripts/audit/banners.py", "--fix", *chunk],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
            if vault_flag:
                for path in chunk:
                    _safe_chmod(path, _target_mode(path, True))

    if healable:
        healed_dirty = sorted(set(git_z("diff", "-z", "--name-only")) & set(healable))
        if healed_dirty:
            payload = b"\0".join(path.encode("utf-8") for path in healed_dirty) + b"\0"
            subprocess.run(
                ["git", "add", "--pathspec-from-file=-", "--pathspec-file-nul"],
                input=payload,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
    return staged_acm


def audit_conflict_markers(
    tracked: list[str],
    attrs: dict[str, dict[str, str]] | None = None,
) -> list[str]:
    """Scan tracked text files for unresolved Git merge conflict markers."""
    file_attrs = check_attrs(tracked, ("filter", "binary")) if attrs is None else attrs
    errors: list[str] = []
    for path in tracked:
        if not os.path.isfile(path) or path.lower().endswith(BINARY_SKIP_EXTS):
            continue
        info = file_attrs.get(path, {})
        if info.get("filter") == "git-crypt" or info.get("binary") == "set":
            continue
        try:
            with open(path, "r", encoding="utf-8", errors="ignore") as fp:
                for idx, line in enumerate(fp, 1):
                    if line.startswith(_CONFLICT_PREFIXES):
                        errors.append(f"{path}:{idx}")
        except OSError:
            pass
    return errors


def audit_modes_and_eol() -> tuple[list[str], list[str], list[str], dict[str, dict[str, str]]]:
    """Audit Git index executable bits and LF line endings for tracked files.

    Returns:
        Tuple of ``(mode_errors, crlf_errors, tracked_paths, tracked_attrs)``.
    """
    mode_errors: list[str] = []
    tracked: list[str] = []
    for mode, path in ls_stage():
        tracked.append(path)
        if not os.path.isfile(path):
            continue
        expected = "100755" if is_entrypoint(path) else "100644"
        if mode != expected:
            mode_errors.append(f"{path}: mode {mode}, expected {expected}")

    tracked_attrs = check_attrs(tracked)
    crlf_errors: list[str] = []
    for path in tracked:
        if not os.path.isfile(path) or path.lower().endswith(BINARY_SKIP_EXTS):
            continue
        info = tracked_attrs.get(path, {})
        if info.get("filter") == "git-crypt" or info.get("binary") == "set":
            continue
        if info.get("eol") == "lf":
            try:
                with open(path, "rb") as fp:
                    if b"\r\n" in fp.read():
                        crlf_errors.append(path)
            except OSError:
                pass
    return mode_errors, crlf_errors, tracked, tracked_attrs


def _is_policy_exempt(path: str) -> bool:
    """Return True for files intentionally holding policy pattern definitions."""
    return (
        path == ".githooks/pre-commit"
        or path.startswith(".scripts/audit/")
        or "/.scripts/audit/" in path
        or path == ".scripts/lib/policy.py"
        or path.endswith("/.scripts/lib/policy.py")
    )


def audit_static_policy(
    tracked: list[str],
    attrs: dict[str, dict[str, str]] | None = None,
    staged_set: set[str] | None = None,
) -> dict[str, list[str]]:
    """Run static policy checks for shebangs, octal escapes, redirects, banners, and paths.

    Args:
        tracked: Repository-relative paths to inspect.
        attrs: Optional pre-fetched ``git check-attr`` map.
        staged_set: Optional set of staged paths whose shebangs are also checked.

    Returns:
        Dictionary mapping violation category to formatted violation strings.
    """
    file_attrs = check_attrs(tracked, ("filter", "binary")) if attrs is None else attrs
    staged = staged_set or set()
    results: dict[str, list[str]] = {
        "shebang": [],
        "octal": [],
        "redirect": [],
        "banner": [],
        "identity": [],
    }
    for path in tracked:
        if "node_modules/" in path or ".venv/" in path or not os.path.isfile(path):
            continue
        info = file_attrs.get(path, {})
        if info.get("filter") == "git-crypt" or info.get("binary") == "set":
            continue
        _, ext = os.path.splitext(path)
        ext_l = ext.lower()
        is_shell_src = ext_l in SHELL_SRC_EXTS or path.startswith(".githooks/")
        is_code = (
            ext_l in CODE_EXTS
            or os.path.basename(path) in MAKEFILE_NAMES
            or path.startswith((".githooks/", ".scripts/", ".github/"))
        )
        if is_code or path in staged:
            try:
                with open(path, "rb") as fp:
                    first_line = fp.readline()
                if first_line.startswith(b"#!") and not _VALID_SHEBANG_RX.match(first_line):
                    decoded = first_line.decode("utf-8", "replace").strip()
                    results["shebang"].append(f"{path}: {decoded}")
            except OSError:
                pass
        if not is_code or _is_policy_exempt(path):
            continue
        try:
            with open(path, "r", encoding="utf-8", errors="replace") as fp:
                lines = fp.read().splitlines()
        except OSError:
            continue
        for idx, line in enumerate(lines):
            if ext_l != ".md" and (_OCTAL_033 in line or _OCTAL_001 in line):
                results["octal"].append(f"{path}:{idx + 1}")
            if is_shell_src and _REDIR_RX.search(line):
                results["redirect"].append(f"{path}:{idx + 1}")
            if _PATH_RX.search(line):
                results["identity"].append(f"{path}:{idx + 1}")
            stripped = line.lstrip()
            if stripped in BANNER_DELIMS and idx + 1 < len(lines):
                next_stripped = lines[idx + 1].lstrip()
                if next_stripped.startswith("### "):
                    title = next_stripped[4:]
                    if len(title) > 32 or title != title.upper() or "(" in title or ")" in title:
                        results["banner"].append(f"{path}:{idx + 2}: {title!r}")
    return results


def audit_prohibited_artifacts(paths: list[str]) -> list[str]:
    """Return sorted deduplicated prohibited artifact paths from ``paths``."""
    return sorted({path for path in paths if is_prohibited_artifact(path)})


def audit_vault_encryption(
    tracked: list[str],
    staged_acm: list[str],
    attrs: dict[str, dict[str, str]] | None = None,
) -> tuple[list[str], list[str]]:
    """Verify sensitive Vault files declare and satisfy ``git-crypt`` encryption.

    Returns:
        Tuple of ``(missing_attr_paths, plaintext_leak_paths)``.
    """
    all_paths = sorted(set(tracked) | set(staged_acm))
    file_attrs = check_attrs(all_paths, ("filter",)) if attrs is None else attrs
    missing_attr: list[str] = []
    for path in all_paths:
        if not os.path.isfile(path) or not is_sensitive_vault_path(path):
            continue
        info = file_attrs.get(path) or check_attrs([path], ("filter",)).get(path, {})
        if info.get("filter") != "git-crypt":
            missing_attr.append(path)

    plain_leaks: list[str] = []
    git_crypt_bin = shutil.which("git-crypt")
    if git_crypt_bin:
        gc_res = subprocess.run(
            [git_crypt_bin, "status"],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
        if gc_res.returncode == 0:
            prefix = "not encrypted: "
            for line in gc_res.stdout.splitlines():
                if line.startswith(prefix):
                    rel = line[len(prefix):].strip()
                    if is_sensitive_vault_path(rel):
                        plain_leaks.append(rel)
    return missing_attr, plain_leaks
