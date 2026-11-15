"""The settings of the project a command runs in: the file `.claude/heavy.json`
nearest to the working directory, in it or in a directory above it. A project
without that file has no settings, and its commands are gated only where they
call `run_heavy.py` themselves.

The file is a JSON object with these keys, each optional:

- `heavy`: for each heavy program, the list of subcommands that make a call
  heavy, or `null` where every call of it is heavy. A program is a command
  name such as `cargo`, a script name such as `pretrain.py`, or a Python
  module such as `pkg.convert`, which is heavy where Python code calls it.
- `thread_envs`: the names of environment variables that `run_heavy.py`
  sets to `--cpus`, in addition to `run_heavy.POOL_ENVS`.

Standard library only, Python 3.9."""

from __future__ import annotations

import json
import os
from typing import Any, Dict, FrozenSet, List, Optional

CONFIG = os.path.join(".claude", "heavy.json")


def config_path(start: str) -> Optional[str]:
    """The settings file nearest to `start`, or None."""
    directory = os.path.abspath(start)
    while True:
        path = os.path.join(directory, CONFIG)
        if os.path.isfile(path):
            return path
        parent = os.path.dirname(directory)
        if parent == directory:
            return None
        directory = parent


def settings(start: str) -> Dict[str, Any]:
    """The settings of the project of `start`, or an empty object where it has none. Raises
    `ValueError` where the file is no JSON object, and `OSError` where it cannot be read."""
    path = config_path(start)
    if path is None:
        return {}
    with open(path) as f:
        record = json.load(f)
    if not isinstance(record, dict):
        raise ValueError(f"{path} holds no JSON object")
    return record


def heavy_programs(record: Dict[str, Any]) -> Dict[str, Optional[FrozenSet[str]]]:
    """The `heavy` key of the settings `record`, with each list of subcommands as a set."""
    given = record.get("heavy") or {}
    return {program: None if subcommands is None else frozenset(subcommands)
            for program, subcommands in given.items()}


def thread_envs(record: Dict[str, Any]) -> List[str]:
    """The `thread_envs` key of the settings `record`."""
    return list(record.get("thread_envs") or [])
