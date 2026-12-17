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
    lines = read_last_trace(log)
    if not lines:
        print(f"no crash in {log}")
        return 0
    addresses = symbol_addresses(symbols)
    annotated = annotate_all(lines, symbols, addresses)
    text = "\n".join(annotated) + "\n"
    print(shell.output("xcrun", "swift-demangle", stdin=text) or text, end="")
    return 0


def read_last_trace(log: pathlib.Path) -> list[str]:
    for candidate in (log, log.with_name(f"{log.name}.1")):
        if candidate.is_file():
            lines = last_trace(candidate.read_text(errors="replace").splitlines())
            if lines:
                return lines
    return []


def last_trace(lines: list[str]) -> list[str]:
    starts = [index for index, line in enumerate(lines) if line.startswith(HEADER)]
    if not starts:
        return []
    start = starts[-1]
    end = next((i for i in range(start, len(lines)) if lines[i] == FOOTER), len(lines) - 1)
    return lines[max(start - CONTEXT_LINES, 0):end + 1]


def resolve_symbols(symbols: pathlib.Path) -> pathlib.Path:
    """Finds the DWARF binary inside a `.dSYM` bundle directory, or returns `symbols` as-is."""
    if not symbols.is_dir():
        return symbols
    dwarf = symbols / "Contents" / "Resources" / "DWARF"
    named = dwarf / symbols.stem
    if named.is_file():
        return named
    if dwarf.is_dir():
        for entry in sorted(dwarf.iterdir()):
            if entry.is_file():
                return entry
    return symbols


def symbol_addresses(symbols: pathlib.Path) -> dict[str, int]:
    """Each text symbol's address in the file. `nm` prefixes names with an underscore."""
    binary = resolve_symbols(symbols)
    if not binary.is_file():
        return {}
    result: dict[str, int] = {}
    for line in shell.output("nm", binary).splitlines():
        row = line.split()
        if len(row) != 3 or row[1] not in ("t", "T"):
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
    if len(rows) == len(unique):
        return {
            address: match[0]
            for address, row in zip(unique, rows)
            if (match := SOURCE.search(row))
        }
    if len(unique) == 1:
        for row in rows:
            if match := SOURCE.search(row):
                return {unique[0]: match[0]}
        return {}
    result: dict[str, str] = {}
    for address in unique:
        for row in shell.output("atos", "-o", symbols, "-l", hex(LOAD_ADDRESS), address).splitlines():
            if match := SOURCE.search(row):
                result[address] = match[0]
                break
    return result


def annotate_all(lines: list[str], symbols: pathlib.Path, addresses: dict[str, int]) -> list[str]:
    frame_addresses = [frame_address(line, addresses) for line in lines]
    targets = [address for address in frame_addresses if address is not None]
    sources = lookup_sources(symbols, targets)
    return [
        f"{line} {sources[address]}" if address is not None and address in sources else line
        for line, address in zip(lines, frame_addresses)
    ]
