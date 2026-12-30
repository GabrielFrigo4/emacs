# template:sync
# ----------------------------------------------------------------
# Module: Shared Shell, Lua, Python Syntax & Prettier Runner
# ----------------------------------------------------------------
"""Interpreter discovery, syntax verification, and Prettier execution helpers."""

from __future__ import annotations

import os
import re
import shutil
import subprocess
import sys

from lib.policy import PRETTIER_EXTS

_LUAC_RX = re.compile(r"^luac(\d+)\.(\d+)(?:\.exe)?$", re.IGNORECASE)
_SHEBANG_INTERP_RX = re.compile(
    r"^#!\s*(?:/usr/bin/env\s+(?:(?:-\S+|[A-Za-z_]\w*=\S*)\s+)*)?(?:[^\s]*/)?(sh|bash|zsh|ksh|fish|python\d*(?:\.\d+)*)\b"
)
_SHELL_NAMES = ("sh", "bash", "zsh", "ksh", "fish")
_SKIP_DIRS = frozenset({"node_modules", ".venv", "venv"})
_PRETTIER_CHUNK = 100


def _is_ignored_win_shell(cand: str) -> bool:
    """Return True for WSL bash or WindowsApps stubs on Windows."""
    if os.name != "nt":
        return False
    low = cand.replace("/", "\\").lower()
    return "\\system32\\bash.exe" in low or "\\windowsapps\\" in low


def _iter_shell_candidates(name: str) -> list[str]:
    """Collect candidate interpreter paths for ``name`` across platforms."""
    candidates: list[str] = []
    direct = shutil.which(name)
    if direct:
        candidates.append(direct)
    if os.name == "nt":
        for directory in os.environ.get("PATH", "").split(os.pathsep):
            if not directory:
                continue
            for ext in (".exe", ""):
                cand = os.path.join(directory, f"{name}{ext}")
                if cand not in candidates:
                    candidates.append(cand)
    else:
        for cand in (f"/usr/bin/{name}", f"/bin/{name}"):
            if cand not in candidates:
                candidates.append(cand)
    return candidates


def resolve_shell(name: str) -> str | None:
    """Locate a working shell executable supporting ``-n -c :``.

    Args:
        name: Shell binary name to look up.

    Returns:
        Absolute path to a functional shell interpreter, or ``None``.
    """
    for cand in _iter_shell_candidates(name):
        if _is_ignored_win_shell(cand):
            continue
        if cand and os.path.isfile(cand):
            try:
                res = subprocess.run(
                    [cand, "-n", "-c", ":"],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                )
            except OSError:
                continue
            if res.returncode == 0:
                return cand
    return None


def resolve_luac() -> str | None:
    """Locate ``luac`` or the highest versioned ``luacX.Y`` binary in ``PATH``."""
    direct = shutil.which("luac")
    if direct:
        return direct
    best: tuple[tuple[int, int], str] | None = None
    for directory in os.environ.get("PATH", "").split(os.pathsep):
        if not directory or not os.path.isdir(directory):
            continue
        try:
            entries = os.listdir(directory)
        except OSError:
            continue
        for entry in entries:
            match = _LUAC_RX.match(entry)
            if not match:
                continue
            cand = os.path.join(directory, entry)
            if os.path.isfile(cand) and os.access(cand, os.X_OK):
                version = (int(match.group(1)), int(match.group(2)))
                if best is None or version > best[0]:
                    best = (version, cand)
    return best[1] if best else None


def has_hyphen_function_support(sh_bin: str | None) -> bool:
    """Return True when ``sh_bin`` accepts hyphens inside shell function names."""
    if not sh_bin:
        return False
    res = subprocess.run(
        [sh_bin, "-c", "f-f() { :; }"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    return res.returncode == 0


def classify_targets(tracked: list[str], sh_compat: bool) -> dict[str, list[str]]:
    """Group tracked source files by target syntax checker.

    Args:
        tracked: Repository-relative file paths.
        sh_compat: Whether ``sh`` permits hyphenated function names.

    Returns:
        Mapping of interpreter key to ordered list of paths to check.
    """
    buckets: dict[str, list[str]] = {
        "bash": [],
        "zsh": [],
        "sh": [],
        "ksh": [],
        "fish": [],
        "lua": [],
        "py": [],
    }
    ext_map = (
        (".py", "py"),
        (".lua", "lua"),
        (".fish", "fish"),
        (".ksh", "ksh"),
        (".zsh", "zsh"),
        (".bash", "bash"),
    )
    for path in tracked:
        norm = path.replace("\\", "/")
        parts = norm.split("/")[:-1]
        if any(part in _SKIP_DIRS for part in parts) or not os.path.isfile(path):
            continue
        matched_key = next((key for suffix, key in ext_map if norm.endswith(suffix)), None)
        if matched_key is not None:
            buckets[matched_key].append(path)
            continue
        if not (norm.endswith(".sh") or norm.startswith((".githooks/", ".scripts/"))):
            continue
        try:
            with open(path, "rb") as fp:
                first = fp.readline().decode("utf-8", "replace").strip()
        except OSError:
            continue
        sb_match = _SHEBANG_INTERP_RX.match(first)
        interp = sb_match.group(1) if sb_match else ""
        if interp.startswith("python"):
            buckets["py"].append(path)
            continue
        if norm.startswith(".scripts/") and not norm.endswith(".sh"):
            if interp not in _SHELL_NAMES:
                continue
        if interp == "zsh":
            buckets["zsh"].append(path)
        elif interp == "bash":
            buckets["bash"].append(path)
        elif interp == "ksh":
            buckets["ksh"].append(path)
        elif interp == "fish":
            buckets["fish"].append(path)
        elif interp == "sh" or norm.startswith(".githooks/"):
            buckets["sh"].append(path)
        else:
            segs = f"/{norm}"
            is_bash = "/bash/" in segs or norm.endswith("bash.sh")
            is_zsh = "/zsh/" in segs or norm.endswith("zsh.sh")
            is_ksh = "/ksh/" in segs or norm.endswith("ksh.sh")
            if not is_bash and not is_ksh:
                buckets["zsh"].append(path)
            if not is_zsh and not is_ksh:
                buckets["bash"].append(path)
            if is_ksh or norm.startswith(("core/", "library/")):
                buckets["ksh"].append(path)
            if sh_compat and not (is_zsh or is_bash or is_ksh) and path not in buckets["sh"]:
                buckets["sh"].append(path)
    return buckets


def run_syntax_checks(tracked: list[str], label: str = "syntax") -> int:
    """Validate syntax across shell, Python, and Lua files without creating bytecode.

    Args:
        tracked: Repository-relative tracked paths.
        label: Tag used in diagnostic messages.

    Returns:
        Zero on success, or a non-zero exit code on the first failure.
    """
    sh_bin = resolve_shell("sh")
    sh_compat = has_hyphen_function_support(sh_bin)
    buckets = classify_targets(tracked, sh_compat)
    shell_runners = (
        (resolve_shell("bash"), buckets["bash"]),
        (resolve_shell("zsh"), buckets["zsh"]),
        (sh_bin, buckets["sh"]),
        (resolve_shell("ksh") or resolve_shell("oksh"), buckets["ksh"]),
        (resolve_shell("fish"), buckets["fish"]),
    )
    for shell_bin, targets in shell_runners:
        if not shell_bin or not targets:
            continue
        for path in targets:
            res = subprocess.run([shell_bin, "-n", path])
            if res.returncode != 0:
                return res.returncode

    for path in buckets["py"]:
        try:
            with open(path, "rb") as fp:
                compile(fp.read(), path, "exec")
        except (SyntaxError, ValueError, OSError) as exc:
            lineno = getattr(exc, "lineno", None)
            msg = getattr(exc, "msg", str(exc))
            loc = f"{path}:{lineno}" if lineno is not None else path
            sys.stderr.write(f"❌ [{label}] Python syntax error in {loc}: {msg}\n")
            return 1

    luac_bin = resolve_luac()
    if luac_bin and buckets["lua"]:
        for path in buckets["lua"]:
            res = subprocess.run([luac_bin, "-p", path])
            if res.returncode != 0:
                return res.returncode
    return 0


def find_prettier_targets(
    paths: list[str],
    attrs: dict[str, dict[str, str]],
) -> list[str]:
    """Filter ``paths`` to unencrypted, existing Prettier-supported files."""
    return [
        path for path in paths
        if attrs.get(path, {}).get("filter") != "git-crypt"
        and not any(part in _SKIP_DIRS for part in path.replace("\\", "/").split("/")[:-1])
        and os.path.isfile(path)
        and path.lower().endswith(PRETTIER_EXTS)
    ]


def _wrap_script_cmd(bin_path: str) -> list[str]:
    """Wrap ``.ps1`` shims with ``pwsh``/``powershell`` for direct subprocess execution."""
    if bin_path.lower().endswith(".ps1"):
        pwsh = shutil.which("pwsh") or shutil.which("powershell") or "pwsh"
        return [pwsh, "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", bin_path]
    return [bin_path]


def resolve_prettier_cmd() -> list[str] | None:
    """Return the base command vector to invoke Prettier, or ``None`` if absent."""
    prettier_bin = shutil.which("prettier")
    if prettier_bin:
        return _wrap_script_cmd(prettier_bin)
    npx_bin = shutil.which("npx")
    if npx_bin:
        return [*_wrap_script_cmd(npx_bin), "--no-install", "prettier"]
    return None


def run_prettier(
    targets: list[str],
    check: bool = False,
    label: str = "pre-commit",
    require_tool: bool = False,
) -> int:
    """Run Prettier in check or write mode across ``targets`` in bounded batches.

    Args:
        targets: Files to inspect or format.
        check: Pass ``--check`` instead of ``--write`` when True.
        label: Tag used in diagnostic messages.
        require_tool: Fail with exit code 1 when Prettier is absent if True.

    Returns:
        Exit status code. Non-zero failures in ``--write`` mode warn and return 0.
    """
    if not targets:
        return 0
    cmd = resolve_prettier_cmd()
    if cmd is None:
        if require_tool:
            sys.stderr.write(f"❌ [{label}] prettier not found in PATH.\n")
            return 1
        sys.stderr.write(
            f"⚠️  [{label}] prettier not found in PATH; skipped formatting {len(targets)} file(s).\n"
        )
        return 0

    mode_flag = "--check" if check else "--write"
    for idx in range(0, len(targets), _PRETTIER_CHUNK):
        chunk = targets[idx:idx + _PRETTIER_CHUNK]
        if check:
            res = subprocess.run([*cmd, mode_flag, "--", *chunk])
            if res.returncode != 0:
                return res.returncode
        else:
            res = subprocess.run(
                [*cmd, mode_flag, "--", *chunk],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.PIPE,
                text=True,
                encoding="utf-8",
                errors="replace",
            )
            if res.returncode != 0:
                detail = (res.stderr or "").strip()
                suffix = f": {detail}" if detail else ""
                sys.stderr.write(
                    f"⚠️  [{label}] prettier failed (exit {res.returncode}){suffix}\n"
                )
    return 0
