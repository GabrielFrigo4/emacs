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

_LUAC_RX = re.compile(r"^luac(\d+)\.(\d+)$")
_SHELL_NAMES = ("sh", "bash", "zsh", "ksh", "fish")
_PRETTIER_CHUNK = 100


def resolve_shell(name: str) -> str | None:
    """Locate a working shell executable supporting ``-n -c :``.

    Args:
        name: Shell binary name to look up.

    Returns:
        Absolute path to a functional shell interpreter, or ``None``.
    """
    for cand in (shutil.which(name), f"/usr/bin/{name}", f"/bin/{name}"):
        if cand and os.path.isfile(cand):
            res = subprocess.run(
                [cand, "-n", "-c", ":"],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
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
        if "node_modules/" in path or ".venv/" in path or not os.path.isfile(path):
            continue
        matched_key = next((key for suffix, key in ext_map if path.endswith(suffix)), None)
        if matched_key is not None:
            buckets[matched_key].append(path)
            continue
        if not (path.endswith(".sh") or path.startswith((".githooks/", ".scripts/"))):
            continue
        try:
            with open(path, "rb") as fp:
                first = fp.readline().decode("utf-8", "replace").strip()
        except OSError:
            continue
        if path.startswith(".scripts/") and not path.endswith(".sh"):
            if not (first.startswith("#!") and any(shell in first for shell in _SHELL_NAMES)):
                continue
        if path.startswith(".githooks/") or first in ("#!/usr/bin/env sh", "#!/bin/sh"):
            buckets["sh"].append(path)
        if "zsh" in first:
            buckets["zsh"].append(path)
        elif "bash" in first:
            buckets["bash"].append(path)
        elif "ksh" in first:
            buckets["ksh"].append(path)
        elif "fish" in first:
            buckets["fish"].append(path)
        elif "python" in first:
            continue
        else:
            segs = f"/{path}"
            is_bash = "/bash/" in segs or path.endswith("bash.sh")
            is_zsh = "/zsh/" in segs or path.endswith("zsh.sh")
            is_ksh = "/ksh/" in segs or path.endswith("ksh.sh")
            if not is_bash and not is_ksh:
                buckets["zsh"].append(path)
            if not is_zsh and not is_ksh:
                buckets["bash"].append(path)
            if is_ksh or path.startswith(("core/", "library/")):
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
        and "node_modules/" not in path
        and ".venv/" not in path
        and os.path.isfile(path)
        and path.endswith(PRETTIER_EXTS)
    ]


def resolve_prettier_cmd() -> list[str] | None:
    """Return the base command vector to invoke Prettier, or ``None`` if absent."""
    prettier_bin = shutil.which("prettier")
    if prettier_bin:
        if prettier_bin.lower().endswith(".ps1"):
            pwsh = shutil.which("pwsh") or shutil.which("powershell") or "pwsh"
            return [pwsh, "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", prettier_bin]
        return [prettier_bin]
    npx_bin = shutil.which("npx")
    if npx_bin:
        return [npx_bin, "--no-install", "prettier"]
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
            )
            if res.returncode != 0:
                sys.stderr.write(
                    f"⚠️  [{label}] prettier failed (exit {res.returncode}); check formatting before pushing.\n"
                )
    return 0
