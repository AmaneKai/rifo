#!/usr/bin/env python3
"""Checks the size limits in the coding standards that swift-format does not.

- Lines: at most 100 characters (swift-format checks this too, but only for code it formats).
- Functions: at most 100 lines.
- Nesting: at most 3 levels of braces inside a function body. Closures count, which is
  stricter than the standard asks, so a pass here is a pass there.

Exits 1 and lists every violation, or exits 0 silently.
"""

import pathlib
import re
import sys

MAX_LINE_LENGTH = 100
MAX_FUNCTION_LINES = 100
MAX_NESTING = 3
ROOTS = ("Sources", "Tests")

# A declaration whose body follows: functions, initialisers, subscripts.
DECLARATION = re.compile(r"\b(func\s+\w+|init[?!]?\s*\(|subscript\s*\()")
# String literals, raw ones first, so braces inside text are not counted.
RAW_STRING = re.compile(r'#".*?"#')
STRING = re.compile(r'"(?:\\.|[^"\\])*"')
COMMENT = re.compile(r"//.*")


def code_only(line: str) -> str:
    """The line without strings or comments, which may hold braces that are not code."""
    line = RAW_STRING.sub('""', line)
    line = STRING.sub('""', line)
    return COMMENT.sub("", line)


def function_violations(path: pathlib.Path, lines: list[str]) -> list[str]:
    """Too-long and too-deep functions, each reported at its first line."""
    found = []
    index = 0
    while index < len(lines):
        if not DECLARATION.search(code_only(lines[index])):
            index += 1
            continue
        end, deepest = measure_body(lines, index)
        if end is None:
            index += 1
            continue
        length = end - index + 1
        name = lines[index].strip()[:60]
        if length > MAX_FUNCTION_LINES:
            found.append(f"{path}:{index + 1}: {length} lines (max {MAX_FUNCTION_LINES}): {name}")
        if deepest > MAX_NESTING:
            found.append(f"{path}:{index + 1}: nesting {deepest} (max {MAX_NESTING}): {name}")
        index = end + 1
    return found


def measure_body(lines: list[str], start: int) -> tuple[int | None, int]:
    """The line where the body opened at `start` closes, and its deepest nesting inside it.
    None when no body opens, as for a protocol requirement."""
    depth = 0
    deepest = 0
    opened = False
    for number in range(start, len(lines)):
        for character in code_only(lines[number]):
            if character == "{":
                depth += 1
                opened = True
                deepest = max(deepest, depth - 1)
            elif character == "}":
                depth -= 1
                if opened and depth == 0:
                    return number, deepest
        if not opened and number > start and lines[number].strip() == "":
            return None, 0
    return None, 0


def check(path: pathlib.Path) -> list[str]:
    lines = path.read_text(encoding="utf-8").split("\n")
    found = [
        f"{path}:{number}: {len(line)} characters (max {MAX_LINE_LENGTH})"
        for number, line in enumerate(lines, start=1)
        if len(line) > MAX_LINE_LENGTH
    ]
    return found + function_violations(path, lines)


def main() -> int:
    files = sorted(file for root in ROOTS for file in pathlib.Path(root).rglob("*.swift"))
    if not files:
        print("no Swift files found: run from the repository root", file=sys.stderr)
        return 1
    violations = [violation for file in files for violation in check(file)]
    for violation in violations:
        print(violation)
    return 1 if violations else 0


if __name__ == "__main__":
    sys.exit(main())
