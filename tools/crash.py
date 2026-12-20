"""Rifo's last crash from its log, made readable."""

from __future__ import annotations

import pathlib
import re

from tools import shell
from tools.app import LOG

__all__ = ["LOG", "show"]

# Written around each trace by System/CrashReporter.swift.
HEADER = "=== rifo crashed"
FOOTER = "=== end of stack trace ==="
# Log lines before the trace, which say what rifo was doing.
CONTEXT_LINES = 15
LOAD_ADDRESS = 0x100000000
# A frame of rifo's own: number, image, address, mangled symbol and offset into it.
FRAME = re.compile(r"^\d+\s+rifo\s+0x[0-9a-f]+\s(\S+)\s\+\s(\d+)$")
SOURCE = re.compile(r"\([^()]*\.swift:\d+\)")


def show(log: pathlib.Path, symbols: pathlib.Path) -> int:
    # Full paths, as tools run from the repository root rather than where this was typed.
    log, symbols = log.resolve(), symbols.resolve()
    if symbols.is_dir():
        symbols = symbols / "Contents" / "Resources" / "DWARF" / "rifo"
    lines = last_trace(log.read_text(errors="replace").splitlines()) if log.is_file() else []
    if not lines:
        print(f"no crash in {log}")
        return 0
    addresses = symbol_addresses(symbols)
    annotated = [annotate(line, symbols, addresses) for line in lines]
    text = "\n".join(annotated) + "\n"
    print(shell.output("xcrun", "swift-demangle", stdin=text) or text, end="")
    return 0


def last_trace(lines: list[str]) -> list[str]:
    starts = [index for index, line in enumerate(lines) if line.startswith(HEADER)]
    if not starts:
        return []
    start = starts[-1]
    end = next((i for i in range(start, len(lines)) if lines[i] == FOOTER), len(lines) - 1)
    return lines[max(start - CONTEXT_LINES, 0):end + 1]


def symbol_addresses(symbols: pathlib.Path) -> dict[str, int]:
    """Each symbol's address in the file. `nm` prefixes names with an underscore."""
    if not symbols.is_file():
        return {}
    rows = (line.split() for line in shell.output("nm", symbols).splitlines())
    return {row[2][1:]: int(row[0], 16) for row in rows if len(row) == 3}


def annotate(line: str, symbols: pathlib.Path, addresses: dict[str, int]) -> str:
    frame = FRAME.match(line)
    if not frame or frame[1] not in addresses:
        return line
    # One back from the return address, so it names the calling line, not the one after.
    address = hex(addresses[frame[1]] + int(frame[2]) - 1)
    source = SOURCE.search(
        shell.output("atos", "-o", symbols, "-l", hex(LOAD_ADDRESS), address))
    return f"{line} {source[0]}" if source else line
