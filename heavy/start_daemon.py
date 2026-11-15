#!/usr/bin/python3
"""SessionStart hook: starts the resource daemon where none runs, so that the
daemon watches the machine's memory from the start of every session, whether
or not any command runs through `run_heavy.py`.

The hook prints nothing on success. Where the daemon cannot be started, it
prints the reason on stderr and exits 0, so the session starts anyway.

Standard library only, Python 3.9."""

from __future__ import annotations

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import heavy_client  # noqa: E402
import heavy_protocol  # noqa: E402
from heavy_protocol import Refusal  # noqa: E402


def main() -> int:
    try:
        conn = heavy_client.connect(heavy_protocol.heavy_dir(), start=True)
        if conn is not None:
            conn.close()
    except Refusal as refusal:
        print(f"start_daemon.py: {refusal}", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
