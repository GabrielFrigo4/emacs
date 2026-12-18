# template:sync
# ----------------------------------------------------------------
# Runner: Repository Task CLI Entrypoint
# ----------------------------------------------------------------
"""Direct package entrypoint for ``python3 -B .scripts/tasks`` and Windows ``py -3``."""

import sys

if sys.version_info < (3, 11):
    if sys.argv[1:2] != ["check-py"]:
        cur = ".".join(str(part) for part in sys.version_info[:3])
        sys.stderr.write("Python 3.11+ required (found " + cur + ").\n")
    raise SystemExit(2)

if sys.argv[1:] == ["check-py"]:
    sys.stdout.write("ok\n")
    raise SystemExit(0)

from pathlib import Path  # noqa: E402

_SCRIPTS_DIR = str(Path(__file__).resolve().parent.parent)
if _SCRIPTS_DIR not in sys.path:
    sys.path.insert(0, _SCRIPTS_DIR)

from tasks.cli import main  # noqa: E402

if __name__ == "__main__":
    raise SystemExit(main())
