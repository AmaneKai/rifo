"""What CI checks, in the order it checks it."""

from __future__ import annotations

from tools import shell, standards

# With only the Command Line Tools installed, swift test cannot find Swift Testing on its own.
COMMAND_LINE_TOOLS = "/Library/Developer/CommandLineTools"
TESTING_FRAMEWORKS = f"{COMMAND_LINE_TOOLS}/Library/Developer/Frameworks"


def check() -> int:
    step("Coding standards")
    if standards.check(shell.ROOT) != 0:
        return 1
    step("Format")
    shell.run("swift", "format", "lint", "--strict", "--recursive", "Sources", "Tests")
    step("Build")
    shell.run("swift", "build", "-Xswiftc", "-warnings-as-errors")
    step("Test")
    test(["-Xswiftc", "-warnings-as-errors"])
    print("\nAll checks passed.")
    return 0


def test(swift_arguments: list[str]) -> None:
    flags: list[str] = []
    if shell.output("xcode-select", "-p").startswith(COMMAND_LINE_TOOLS):
        flags = ["-Xswiftc", "-F", "-Xswiftc", TESTING_FRAMEWORKS]
        flags += ["-Xlinker", "-rpath", "-Xlinker", TESTING_FRAMEWORKS]
    shell.run("swift", "test", *flags, *swift_arguments)


def step(name: str) -> None:
    # Flushed, so headings stay above the output of the command that follows.
    print(f"\n== {name}", flush=True)
