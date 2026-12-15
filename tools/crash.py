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
    lines = last_trace(log.read_text(errors="replace").splitlines()) if log.is_file() else []
    if not lines:
        print(f"no crash in {log}")
        return 0
    addresses = symbol_addresses(symbols)
    annotated = annotate_all(lines, symbols, addresses)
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
    result: dict[str, int] = {}
    for line in shell.output("nm", symbols).splitlines():
        row = line.split()
        if len(row) != 3:
            continue
        try:
            address = int(row[0], 16)
        except ValueError:
            continue
        result[row[2].removeprefix("_")] = address
    return result


def frame_address(line: str, addresses: dict[str, int]) -> str | None:
    frame = FRAME.match(line)
    if not frame or frame[1] not in addresses:
        return None
    offset = int(frame[2])
    # One back from the return address, so it names the calling line, not the one after.
    adjusted = offset - 1 if offset > 0 else 0
    return hex(addresses[frame[1]] + adjusted)


def lookup_sources(symbols: pathlib.Path, targets: list[str]) -> dict[str, str]:
    unique = list(dict.fromkeys(targets))
    if not unique:
        return {}
    rows = shell.output("atos", "-o", symbols, "-l", hex(LOAD_ADDRESS), *unique).splitlines()
    if len(rows) != len(unique):
        return {}
    return {
        address: match[0]
        for address, row in zip(unique, rows)
        if (match := SOURCE.search(row))
    }


def annotate_all(lines: list[str], symbols: pathlib.Path, addresses: dict[str, int]) -> list[str]:
    frame_addresses = [frame_address(line, addresses) for line in lines]
    targets = [address for address in frame_addresses if address is not None]
    sources = lookup_sources(symbols, targets)
    return [
        f"{line} {sources[address]}" if address is not None and address in sources else line
        for line, address in zip(lines, frame_addresses)
    ]
