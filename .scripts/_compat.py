# template:sync
# ----------------------------------------------------------------
# Module: Python Runtime Capability & Compatibility Dispatch
# ----------------------------------------------------------------
"""Progressive enhancement via IFUNC-style runtime capability dispatch on Python 3.11+.

All source files stay syntactically compatible with Python 3.11 while opting
into faster or stricter standard-library primitives when the running interpreter
exposes them (probing capabilities directly instead of assuming version tuples).
"""

from __future__ import annotations

__lazy_modules__ = ["shutil", "stat"]

import builtins
import importlib
import os
import shutil
import stat
import sys
import tarfile
from pathlib import Path
from types import MappingProxyType
from typing import TYPE_CHECKING

if TYPE_CHECKING:
    from collections.abc import Callable, Iterable, Iterator, Mapping
    from typing import IO, Any, TypeVar

    K = TypeVar("K")
    V = TypeVar("V")

MIN_PYTHON: tuple[int, int] = (3, 11)

_IO_REPARSE_TAG_MOUNT_POINT = 0xA0000003
_FILE_ATTRIBUTE_REPARSE_POINT = 0x400

try:
    _ZSTD_MODULE: Any = importlib.import_module("compression.zstd")
except (ImportError, OSError):
    _ZSTD_MODULE = None

_FROZENDICT: Any = getattr(builtins, "frozendict", None)

HAS_ZSTD: bool = _ZSTD_MODULE is not None and callable(getattr(_ZSTD_MODULE, "open", None))
HAS_TARFILE_ZSTD: bool = (
    HAS_ZSTD
    and "zst" in getattr(tarfile.TarFile, "OPEN_METH", {})
    and callable(getattr(tarfile.TarFile, "zstopen", None))
)
HAS_DATA_FILTER: bool = callable(getattr(tarfile, "data_filter", None)) and sys.version_info[:3] != (
    3,
    11,
    4,
)
HAS_ISJUNCTION: bool = callable(getattr(os.path, "isjunction", None))
HAS_PROCESS_CPU_COUNT: bool = callable(getattr(os, "process_cpu_count", None))
HAS_PATH_COPY: bool = callable(getattr(Path, "copy", None))
HAS_PATH_MOVE: bool = callable(getattr(Path, "move", None))
HAS_PATH_WALK: bool = callable(getattr(Path, "walk", None))
HAS_FROZENDICT: bool = callable(_FROZENDICT)
HAS_LAZY_IMPORTS: bool = callable(getattr(sys, "set_lazy_imports", None))

__all__ = (
    "HAS_DATA_FILTER",
    "HAS_FROZENDICT",
    "HAS_ISJUNCTION",
    "HAS_LAZY_IMPORTS",
    "HAS_PATH_COPY",
    "HAS_PATH_MOVE",
    "HAS_PATH_WALK",
    "HAS_PROCESS_CPU_COUNT",
    "HAS_TARFILE_ZSTD",
    "HAS_ZSTD",
    "MIN_PYTHON",
    "capabilities",
    "configure_lazy_imports",
    "configure_utf8_stdio",
    "copy_file",
    "frozen_mapping",
    "is_junction",
    "move_path",
    "open_zstd",
    "process_cpu_count",
    "safe_tar_filter",
    "walk_dir",
)


def configure_utf8_stdio(streams: Iterable[Any] | None = None) -> None:
    """Reconfigure text streams to UTF-8 with replacement error handling.

    Avoids legacy code-page encoding errors on Windows consoles and redirected
    pipes without raising when a stream does not expose `reconfigure`.

    Args:
        streams: Optional iterable of stream objects; defaults to
            `(sys.stdin, sys.stdout, sys.stderr)`.
    """
    targets = (sys.stdin, sys.stdout, sys.stderr) if streams is None else streams
    for stream in targets:
        reconfigure = getattr(stream, "reconfigure", None)
        if callable(reconfigure):
            try:
                if stream is sys.stdin:
                    reconfigure(encoding="utf-8", errors="replace")
                else:
                    reconfigure(encoding="utf-8", errors="replace", newline="\n")
            except (OSError, ValueError):
                pass


def configure_lazy_imports(mode: str = "all") -> bool:
    """Apply the Python 3.15+ PEP 810 lazy-import mode when supported.

    Only `"all"` and `"normal"` are accepted because those are the documented
    runtime modes exposed consistently by Python 3.15+.

    Args:
        mode: Target lazy-import mode (`"all"` or `"normal"`).

    Returns:
        `True` when `sys.set_lazy_imports` was invoked, `False` on older runtimes.

    Raises:
        ValueError: When MODE is neither `"all"` nor `"normal"`.
    """
    if mode not in ("all", "normal"):
        raise ValueError(f"Unsupported lazy imports mode: {mode!r}")
    if not HAS_LAZY_IMPORTS:
        return False
    setter = getattr(sys, "set_lazy_imports", None)
    if not callable(setter):
        return False
    setter(mode)
    return True


def open_zstd(
    file: str | os.PathLike[str] | IO[bytes],
    mode: str = "rb",
    *,
    level: int | None = None,
) -> Any:
    """Open FILE with the Python 3.14+ stdlib `compression.zstd` module.

    Args:
        file: Filesystem path or binary stream accepted by `compression.zstd.open`.
        mode: Stream open mode such as `"rb"` or `"wb"`.
        level: Optional compression level forwarded only when not `None`.

    Returns:
        Open Zstandard file object from `compression.zstd.open`.

    Raises:
        ModuleNotFoundError: When stdlib `compression.zstd` is unavailable.
    """
    if not HAS_ZSTD or _ZSTD_MODULE is None:
        raise ModuleNotFoundError("compression.zstd is unavailable on this Python runtime")
    if level is not None:
        return _ZSTD_MODULE.open(file, mode, level=level)
    return _ZSTD_MODULE.open(file, mode)


def safe_tar_filter() -> Callable[..., Any] | None:
    """Return `tarfile.data_filter` when available and unaffected by 3.11.4 bug.

    Returns:
        The `tarfile.data_filter` callable, or `None` when absent or excluded.
    """
    if not HAS_DATA_FILTER:
        return None
    filt = getattr(tarfile, "data_filter", None)
    return filt if callable(filt) else None


def is_junction(path: str | os.PathLike[str]) -> bool:
    """Return whether PATH refers to an NTFS directory junction.

    Uses `os.path.isjunction` on Python 3.12+ and falls back to `os.lstat`
    reparse-point attribute inspection on Windows Python 3.11.

    Args:
        path: Filesystem path to inspect without following links.

    Returns:
        `True` when PATH is a directory junction, otherwise `False`.
    """
    if HAS_ISJUNCTION:
        fn = getattr(os.path, "isjunction", None)
        if callable(fn):
            try:
                return bool(fn(path))
            except (OSError, ValueError):
                return False
    if os.name != "nt":
        return False
    try:
        st = os.lstat(path)
    except (OSError, ValueError):
        return False
    attrs = getattr(st, "st_file_attributes", 0)
    reparse_flag = getattr(stat, "FILE_ATTRIBUTE_REPARSE_POINT", _FILE_ATTRIBUTE_REPARSE_POINT)
    if not (attrs & reparse_flag):
        return False
    tag = getattr(st, "st_reparse_tag", 0)
    mount_tag = getattr(stat, "IO_REPARSE_TAG_MOUNT_POINT", _IO_REPARSE_TAG_MOUNT_POINT)
    if tag:
        return bool(tag == mount_tag)
    return not stat.S_ISLNK(st.st_mode)


def process_cpu_count() -> int:
    """Return the usable logical CPU count for the current process.

    Prefers `os.process_cpu_count()` (Python 3.13+), then `os.sched_getaffinity`,
    and finally `os.cpu_count() or 1`.

    Returns:
        Positive integer CPU count (at least `1`).
    """
    if HAS_PROCESS_CPU_COUNT:
        fn = getattr(os, "process_cpu_count", None)
        if callable(fn):
            count = fn()
            if count and count > 0:
                return int(count)
    getaffinity = getattr(os, "sched_getaffinity", None)
    if callable(getaffinity):
        try:
            count = len(getaffinity(0))
            if count > 0:
                return int(count)
        except (OSError, AttributeError):
            pass
    return os.cpu_count() or 1


def frozen_mapping(data: Mapping[K, V] | Iterable[tuple[K, V]]) -> Mapping[K, V]:
    """Return an immutable mapping backed by `frozendict` on Python 3.15+.

    Falls back to `types.MappingProxyType(dict(data))` on earlier versions.

    Args:
        data: Mapping or iterable of `(key, value)` pairs to freeze.

    Returns:
        Read-only mapping view containing the copied entries of DATA.
    """
    if HAS_FROZENDICT and _FROZENDICT is not None:
        return _FROZENDICT(data)
    return MappingProxyType(dict(data))


def copy_file(
    src: str | os.PathLike[str],
    dst: str | os.PathLike[str],
    *,
    follow_symlinks: bool = True,
) -> Path:
    """Copy file contents from SRC to DST, preferring `Path.copy` on Python 3.14+.

    Args:
        src: Source file path.
        dst: Destination file path (overwritten when it is an existing file).
        follow_symlinks: When `False`, preserve a symlink instead of copying its
            target where supported by the runtime.

    Returns:
        `Path` pointing to the destination file.
    """
    src_path = Path(src)
    dst_path = Path(dst)
    if HAS_PATH_COPY:
        copy_fn = getattr(src_path, "copy", None)
        if callable(copy_fn):
            return Path(copy_fn(dst_path, follow_symlinks=follow_symlinks))
    return Path(shutil.copyfile(src_path, dst_path, follow_symlinks=follow_symlinks))


def _is_same_file(first: Path, second: Path) -> bool:
    """Return whether FIRST and SECOND refer to the same filesystem entry.

    Args:
        first: First filesystem path.
        second: Second filesystem path.

    Returns:
        `True` when `os.path.samefile` confirms identity, otherwise `False`.
    """
    try:
        return os.path.samefile(first, second)
    except OSError:
        return False


def move_path(src: str | os.PathLike[str], dst: str | os.PathLike[str]) -> Path:
    """Move SRC to DST, preferring `Path.move` on Python 3.14+.

    Normalizes replacement semantics when DST is an existing file or symlink so
    Windows and POSIX behave consistently across `Path.move` and `shutil.move`.

    Args:
        src: Source path to move.
        dst: Destination path.

    Returns:
        `Path` pointing to the moved entry at DST.
    """
    src_path = Path(src)
    dst_path = Path(dst)
    if HAS_PATH_MOVE:
        move_fn = getattr(src_path, "move", None)
        if callable(move_fn):
            if (dst_path.is_symlink() or dst_path.is_file()) and not _is_same_file(
                src_path, dst_path
            ):
                dst_path.unlink()
            return Path(move_fn(dst_path))
    return Path(shutil.move(str(src_path), str(dst_path)))


def walk_dir(
    top: str | os.PathLike[str],
    *,
    top_down: bool = True,
    on_error: Callable[[OSError], object] | None = None,
    follow_symlinks: bool = False,
) -> Iterator[tuple[Path, list[str], list[str]]]:
    """Yield `(dirpath, dirnames, filenames)` tuples with `Path` roots.

    Delegates to `Path.walk` on Python 3.12+ and falls back to `os.walk` on 3.11.

    Args:
        top: Root directory to traverse.
        top_down: When `True`, yield each directory before its subdirectories.
        on_error: Optional callback invoked with `OSError` during scanning.
        follow_symlinks: When `True`, descend into symbolic-link directories.

    Yields:
        Tuples of `(Path, dirnames, filenames)` matching `Path.walk`.
    """
    root = Path(top)
    if HAS_PATH_WALK:
        walk_fn = getattr(root, "walk", None)
        if callable(walk_fn):
            yield from walk_fn(
                top_down=top_down,
                on_error=on_error,
                follow_symlinks=follow_symlinks,
            )
            return
    for current, dirnames, filenames in os.walk(
        root,
        topdown=top_down,
        onerror=on_error,
        followlinks=follow_symlinks,
    ):
        yield (Path(current), dirnames, filenames)


def capabilities() -> Mapping[str, bool]:
    """Return an immutable snapshot of active runtime capability flags.

    Returns:
        Read-only mapping from each `HAS_*` capability flag name to its `bool`.
    """
    return frozen_mapping(
        {
            "zstd": bool(HAS_ZSTD),
            "tarfile_zstd": bool(HAS_TARFILE_ZSTD),
            "data_filter": bool(HAS_DATA_FILTER),
            "isjunction": bool(HAS_ISJUNCTION),
            "process_cpu_count": bool(HAS_PROCESS_CPU_COUNT),
            "path_copy": bool(HAS_PATH_COPY),
            "path_move": bool(HAS_PATH_MOVE),
            "path_walk": bool(HAS_PATH_WALK),
            "frozendict": bool(HAS_FROZENDICT),
            "lazy_imports": bool(HAS_LAZY_IMPORTS),
        }
    )
