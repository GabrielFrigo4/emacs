# template:sync
# ----------------------------------------------------------------
# Module: Argparse to JSON CLI Schema Extractor
# ----------------------------------------------------------------
"""Serialize ``argparse.ArgumentParser`` trees into deterministic JSON schemas."""

from __future__ import annotations

import argparse
import json
from typing import Any


def _serialize_action(action: argparse.Action) -> dict[str, Any]:
    """Convert a single argparse Action into a JSON-serializable dictionary."""
    entry: dict[str, Any] = {
        "dest": action.dest,
        "flags": list(action.option_strings),
        "required": bool(getattr(action, "required", False)),
        "help": action.help if action.help and action.help != argparse.SUPPRESS else "",
    }
    if action.nargs is not None:
        entry["nargs"] = action.nargs
    if action.choices is not None:
        entry["choices"] = [str(choice) for choice in action.choices]
    if action.default not in (None, argparse.SUPPRESS):
        entry["default"] = action.default if isinstance(action.default, (bool, int, float, str, list)) else str(action.default)
    return entry


def parser_to_schema(parser: argparse.ArgumentParser) -> dict[str, Any]:
    """Extract a deterministic schema dictionary from an ``ArgumentParser``.

    Args:
        parser: Configured ``argparse.ArgumentParser`` instance.

    Returns:
        Dictionary containing ``prog``, ``description``, ``options``,
        ``positionals``, and nested ``subcommands``.
    """
    options: list[dict[str, Any]] = []
    positionals: list[dict[str, Any]] = []
    subcommands: dict[str, dict[str, Any]] = {}

    for action in parser._actions:
        if isinstance(action, argparse._HelpAction):
            continue
        if isinstance(action, argparse._SubParsersAction):
            for name, subparser in sorted(action.choices.items()):
                subcommands[name] = parser_to_schema(subparser)
            continue
        if action.option_strings:
            options.append(_serialize_action(action))
        else:
            positionals.append(_serialize_action(action))

    return {
        "prog": parser.prog,
        "description": (parser.description or "").strip(),
        "options": options,
        "positionals": positionals,
        "subcommands": subcommands,
    }


def parser_to_json(parser: argparse.ArgumentParser, indent: int = 2) -> str:
    """Render an ``ArgumentParser`` schema as formatted JSON."""
    return json.dumps(parser_to_schema(parser), ensure_ascii=False, indent=indent, sort_keys=True)
