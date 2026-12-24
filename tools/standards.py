"""Checks the coding standards that swift-format does not.

- Lines: at most 100 characters (swift-format checks this too, but only for code it formats).
- Functions: at most 100 lines.
- Asking other apps: only through AX.swift, which copes with one that does not answer.
- Nesting: at most 3 levels of braces inside a function body. Closures count, which is
  stricter than the standard asks, so a pass here is a pass there.

`check` lists every violation and returns 1, or returns 0 silently.
"""

from __future__ import annotations

import pathlib
import re
import sys

MAX_LINE_LENGTH = 100
MAX_FUNCTION_LINES = 100
MAX_NESTING = 3
ROOTS = ("Sources", "Tests")
# The one file that may ask another app anything, and the calls that do, each of which can wait
# on that app. Creating elements and setting timeouts stay inside rifo.
APP_CALLS_FILE = "AX.swift"
APP_CALL = re.compile(
    r"\b(AXUIElement(?:Copy|SetAttribute|Perform|IsAttribute|GetAttribute|Post)\w*"
    r"|AXObserver(?:Add|Remove)Notification\w*)")

# A declaration whose body follows: functions and operators, initialisers, deinitialisers,
# subscripts and computed properties. `.init(` is a call, not a declaration.
DECLARATION = re.compile(
    r"(?<!\.)\b(func\s+[^\s(<]+|init[?!]?\s*[(<]|deinit\b|subscript\s*[(<]"
    r"|var\s+\w+\s*:[^={}]*\{)")
# What may hide a brace: comments and string literals. Strings may be raw and span lines.
HIDDEN_START = re.compile(r'//|/\*|(#*)("""|")')


def code_only(text: str) -> list[str]:
    """Each line of the file with comments and the insides of strings blanked out."""
    out: list[str] = []
    index = 0
    while index < len(text):
        start = HIDDEN_START.search(text, index)
        if not start:
            break
        out.append(text[index:start.start()])
        if start[0] == "//":
            end = text.find("\n", start.end())
            end = len(text) if end < 0 else end
        elif start[0] == "/*":
            end = comment_end(text, start.end())
        else:
            end = string_end(text, start.end(), start[2], start[1])
        out.append("\n" * text.count("\n", start.start(), end))
        index = end
    out.append(text[index:])
    return "".join(out).split("\n")


def comment_end(text: str, index: int) -> int:
    """After the `*/` closing a block comment, which may hold others."""
    depth = 1
    for mark in re.compile(r"/\*|\*/").finditer(text, index):
        depth += 1 if mark[0] == "/*" else -1
        if depth == 0:
            return mark.end()
    return len(text)


def string_end(text: str, index: int, quote: str, hashes: str) -> int:
    """After the quote closing a string. Code inside an interpolation is skipped with it."""
    escape = "\\" + hashes
    interpolations = 0
    while index < len(text):
        if text.startswith(escape, index):
            after = index + len(escape)
            if text.startswith("(", after):
                interpolations += 1
            index = after + 1
        elif interpolations and text[index] in "()":
            interpolations += 1 if text[index] == "(" else -1
            index += 1
        elif interpolations and text[index] == '"':
            index = string_end(text, index + 1, '"', "")
        elif not interpolations and text.startswith(quote + hashes, index):
            return index + len(quote + hashes)
        else:
            index += 1
    return len(text)


def function_violations(path: pathlib.Path, lines: list[str]) -> list[str]:
    """Too-long and too-deep functions, each reported at its first line."""
    found = []
    code = code_only("\n".join(lines))
    index = 0
    while index < len(lines):
        if not DECLARATION.search(code[index]):
            index += 1
            continue
        end, deepest = measure_body(code, index)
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


def measure_body(code: list[str], start: int) -> tuple[int | None, int]:
    """The line where the body opened at `start` closes, and its deepest nesting inside it.
    None when no body opens, as for a protocol requirement."""
    depth = 0
    deepest = 0
    # Braces inside parentheses before the body, as in a default closure, are not the body's.
    parentheses = 0
    for number in range(start, len(code)):
        for character in code[number]:
            if depth == 0 and character in "()":
                parentheses += 1 if character == "(" else -1
            elif character == "{" and (depth or parentheses == 0):
                depth += 1
                deepest = max(deepest, depth - 1)
            elif character == "}" and depth:
                depth -= 1
                if depth == 0:
                    return number, deepest
        if depth == 0 and parentheses == 0 and number > start and not code[number].strip():
            return None, 0
    return None, 0


def app_call_violations(path: pathlib.Path, lines: list[str]) -> list[str]:
    """Calls that wait on another app without AX.swift's protection against a hung one."""
    if path.name == APP_CALLS_FILE:
        return []
    code = code_only("\n".join(lines))
    return [
        f"{path}:{number}: {call[0]} outside {APP_CALLS_FILE}, which guards against hung apps"
        for number, line in enumerate(code, start=1)
        for call in APP_CALL.finditer(line)
    ]


def file_violations(path: pathlib.Path) -> list[str]:
    lines = path.read_text(encoding="utf-8").split("\n")
    found = [
        f"{path}:{number}: {len(line)} characters (max {MAX_LINE_LENGTH})"
        for number, line in enumerate(lines, start=1)
        if len(line) > MAX_LINE_LENGTH
    ]
    return found + function_violations(path, lines) + app_call_violations(path, lines)


def check(root: pathlib.Path) -> int:
    files = sorted(file for name in ROOTS for file in (root / name).rglob("*.swift"))
    if not files:
        print(f"no Swift files found under {root}", file=sys.stderr)
        return 1
    violations = [violation for file in files for violation in file_violations(file)]
    for violation in violations:
        print(violation)
    return 1 if violations else 0
