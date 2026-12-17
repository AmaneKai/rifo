"""Checks the size limits in the coding standards that swift-format does not.

- Lines: at most 100 characters (swift-format checks this too, but only for code it formats).
- Functions: at most 100 lines.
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

# A declaration whose body follows: functions, initialisers, subscripts, deinitialisers.
DECLARATION = re.compile(
    r"(?<![`.])\b(?:"
    r"func\s+[^\s(){}\[\],:;]+"
    r"|init[?!]?\s*(?:<|\()"
    r"|subscript\s*(?:<|\()"
    r"|deinit(?=\s*(?:\{|$))"
    r")"
)
MEMBER_START = re.compile(
    r"^(?:@|(?:func|var|let|typealias|associatedtype|case|"
    r"public|internal|private|fileprivate|static|class|mutating|nonmutating|override)\s"
    r"|(?:init|subscript|deinit)\b)"
)


def code_lines(text: str) -> list[str]:
    """`text` split into lines, with strings and comments stripped and line count preserved."""
    text = text.replace("\r\n", "\n")
    out: list[str] = []
    scan_code(text, 0, len(text), out, stop_at_paren=False)
    return "".join(out).split("\n")


def scan_code(text: str, i: int, n: int, out: list[str], stop_at_paren: bool) -> int:
    paren_depth = 1 if stop_at_paren else 0
    while i < n:
        ch = text[i]
        if stop_at_paren:
            if ch == "(":
                paren_depth += 1
            elif ch == ")":
                paren_depth -= 1
                if paren_depth == 0:
                    out.append(ch)
                    return i + 1
        if ch == "/" and i + 1 < n:
            nxt = text[i + 1]
            if nxt == "/":
                end = text.find("\n", i + 2)
                i = n if end == -1 else end
                continue
            if nxt == "*":
                i = scan_block_comment(text, i + 2, n, out)
                continue
        if ch == '"' or ch == "#":
            hashes = 0
            j = i
            while j < n and text[j] == "#":
                hashes += 1
                j += 1
            if j < n and text[j] == '"':
                i = scan_string(text, j, n, hashes, out)
                continue
            if hashes > 0:
                out.append(text[i:j])
                i = j
                continue
        out.append(ch)
        i += 1
    return i


def scan_block_comment(text: str, i: int, n: int, out: list[str]) -> int:
    out.append(" ")
    depth = 1
    while i < n and depth > 0:
        if text[i] == "/" and i + 1 < n and text[i + 1] == "*":
            depth += 1
            i += 2
        elif text[i] == "*" and i + 1 < n and text[i + 1] == "/":
            depth -= 1
            i += 2
        else:
            if text[i] == "\n":
                out.append("\n")
            i += 1
    return i


def scan_string(text: str, quote_pos: int, n: int, hashes: int, out: list[str]) -> int:
    multiline = text.startswith('"""', quote_pos)
    i = quote_pos + (3 if multiline else 1)
    closing = ('"""' if multiline else '"') + ("#" * hashes)
    escape_hashes = "#" * hashes
    out.append('""')
    while i < n:
        if text.startswith(closing, i):
            return i + len(closing)
        ch = text[i]
        if ch == "\\" and (hashes == 0 or text.startswith(escape_hashes, i + 1)):
            esc_end = i + 1 + hashes
            if esc_end < n and text[esc_end] == "(":
                out.append("(")
                i = scan_code(text, esc_end + 1, n, out, stop_at_paren=True)
                continue
            if esc_end < n:
                if text[esc_end] == "\n":
                    out.append("\n")
                i = esc_end + 1
                continue
            return n
        if ch == "\n":
            if not multiline:
                return i
            out.append("\n")
        i += 1
    return i


def function_violations(path: pathlib.Path, lines: list[str], code: list[str]) -> list[str]:
    """Too-long and too-deep functions, each reported at its first line."""
    found = []
    index = 0
    while index < len(lines):
        if not DECLARATION.search(code[index]):
            index += 1
            continue
        end, deepest = measure_body(code, index, lines)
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


def measure_body(
    lines: list[str], start: int, raw_lines: list[str] | None = None
) -> tuple[int | None, int]:
    """The line where the body opened at `start` closes, and its deepest nesting inside it.
    None when no body opens, as for a protocol requirement."""
    depth = 0
    deepest = 0
    opened = False
    paren_depth = 0
    source = raw_lines if raw_lines is not None else lines
    for number in range(start, len(lines)):
        if not opened and number > start and paren_depth == 0:
            if source[number].strip() == "" or MEMBER_START.match(lines[number].lstrip()):
                return None, 0
        for character in lines[number]:
            if not opened:
                if character == "(":
                    paren_depth += 1
                elif character == ")":
                    if paren_depth == 0:
                        return None, 0
                    paren_depth -= 1
                elif character == "{" and paren_depth == 0:
                    depth = 1
                    opened = True
                elif character == "}" and paren_depth == 0:
                    return None, 0
            elif character == "{":
                depth += 1
                deepest = max(deepest, depth - 1)
            elif character == "}":
                depth -= 1
                if depth == 0:
                    return number, deepest
    return None, 0


def file_violations(path: pathlib.Path) -> list[str]:
    text = path.read_text(encoding="utf-8").replace("\r\n", "\n")
    lines = [line.removesuffix("\r") for line in text.split("\n")]
    found = [
        f"{path}:{number}: {len(line)} characters (max {MAX_LINE_LENGTH})"
        for number, line in enumerate(lines, start=1)
        if len(line) > MAX_LINE_LENGTH
    ]
    return found + function_violations(path, lines, code_lines(text))


def check(root: pathlib.Path) -> int:
    files = sorted(file for name in ROOTS for file in (root / name).rglob("*.swift"))
    if not files:
        print(f"no Swift files found under {root}", file=sys.stderr)
        return 1
    violations = [violation for file in files for violation in file_violations(file)]
    for violation in violations:
        print(violation)
    return 1 if violations else 0
