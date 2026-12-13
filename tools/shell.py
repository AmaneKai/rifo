"""Running other programs from the repository root."""

from __future__ import annotations

import pathlib
import subprocess

ROOT = pathlib.Path(__file__).resolve().parent.parent


def run(*command: object) -> None:
    """Runs a command, showing its output; a failure raises CalledProcessError."""
    subprocess.run([str(part) for part in command], cwd=ROOT, check=True)


def output(*command: object, stdin: str | None = None) -> str:
    """What a command prints, or nothing if it fails."""
    result = subprocess.run(
        [str(part) for part in command], cwd=ROOT, input=stdin, capture_output=True, text=True)
    return result.stdout if result.returncode == 0 else ""
