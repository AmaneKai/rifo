"""Building, signing and installing Rifo.app."""

from __future__ import annotations

import os
import pathlib
import plistlib
import shutil
import subprocess
import time

from tools import shell

LABEL = "dev.rifo"
# Accessibility permission belongs to the signature. Ad hoc, it changes with every build and
# must be granted again; a certificate of this name, if present, keeps it across builds.
SIGNING_IDENTITY = "Rifo Local Signing"

HOME = pathlib.Path.home()
PACKAGE_DIRECTORY = shell.ROOT / ".build" / "package"
APP = HOME / "Applications" / "Rifo.app"
BINARY = APP / "Contents" / "MacOS" / "rifo"
LINK = HOME / ".local" / "bin" / "rifo"
AGENT = HOME / "Library" / "LaunchAgents" / f"{LABEL}.plist"
LOG = HOME / "Library" / "Logs" / "rifo.log"
SYMBOLS = HOME / "Library" / "Application Support" / "Rifo" / "rifo.dSYM"
SYMBOLS_BINARY = SYMBOLS / "Contents" / "Resources" / "DWARF" / "rifo"

# How long the old copy is given to exit before failing the restart.
EXIT_WAIT_STEPS = 50
EXIT_WAIT_STEP = 0.1


def package(output: pathlib.Path = PACKAGE_DIRECTORY) -> None:
    """Builds and signs Rifo.app in `output`, with the debug symbols for that very build."""
    output = output.resolve()
    release = shell.ROOT / ".build" / "release"
    shell.run("swift", "build", "--configuration", "release")
    app = output / "Rifo.app"
    if app.exists():
        shutil.rmtree(app)
    (app / "Contents" / "MacOS").mkdir(parents=True)
    shutil.copy(shell.ROOT / "Bundle" / "Info.plist", app / "Contents" / "Info.plist")
    shutil.copy(release / "rifo", app / "Contents" / "MacOS" / "rifo")
    (app / "Contents" / "Resources").mkdir()
    shutil.copy(shell.ROOT / "Bundle" / "Rifo.icns", app / "Contents" / "Resources" / "Rifo.icns")
    replace_tree(release / "rifo.dSYM", output / "rifo.dSYM")
    sign(app)
    print(app)


def install() -> None:
    """Installs in ~/Applications, starts it now and at login, and links ~/.local/bin/rifo."""
    package(PACKAGE_DIRECTORY)
    stop()
    try:
        replace_tree(PACKAGE_DIRECTORY / "Rifo.app", APP)
        replace_tree(PACKAGE_DIRECTORY / "rifo.dSYM", SYMBOLS)
        link_command()
        write_agent()
    except BaseException:
        # A failed update must not leave nothing running.
        if AGENT.exists() and BINARY.exists():
            start()
        raise
    start()
    print(f"installed {APP} and started it")


def sign(app: pathlib.Path) -> None:
    identities = shell.output("security", "find-identity", "-v", "-p", "codesigning")
    identity = SIGNING_IDENTITY if f'"{SIGNING_IDENTITY}"' in identities else "-"
    # The hardened runtime refuses DYLD_INSERT_LIBRARIES, by which any program could otherwise
    # run its own code inside rifo and use its Accessibility permission.
    shell.run(
        "codesign", "--force", "--options", "runtime", "--sign", identity,
        "--identifier", LABEL, app)
    shell.run("codesign", "--verify", "--strict", app)
    print("signed ad hoc" if identity == "-" else f"signed with {identity}")


def replace_tree(source: pathlib.Path, destination: pathlib.Path) -> None:
    """`ditto` rather than a copy in Python: it keeps what a signed bundle needs."""
    destination.parent.mkdir(parents=True, exist_ok=True)
    # Copied beside the old one first, so a failed copy leaves the old one whole.
    copy = destination.with_name(destination.name + ".new")
    if copy.exists():
        shutil.rmtree(copy)
    shell.run("ditto", source, copy)
    if destination.exists():
        shutil.rmtree(destination)
    copy.rename(destination)


def link_command() -> None:
    """So that `rifo <command>` works from a shell."""
    LINK.parent.mkdir(parents=True, exist_ok=True)
    if LINK.is_symlink() or LINK.exists():
        LINK.unlink()
    LINK.symlink_to(BINARY)


def agent() -> dict:
    """Started at login and restarted if it crashes. Its stderr goes to the log, so the Swift
    runtime's reason for a crash is kept."""
    return {
        "Label": LABEL,
        "ProgramArguments": [str(BINARY)],
        "RunAtLoad": True,
        "KeepAlive": {"SuccessfulExit": False},
        "ProcessType": "Interactive",
        "StandardErrorPath": str(LOG),
    }


def write_agent() -> None:
    AGENT.parent.mkdir(parents=True, exist_ok=True)
    LOG.parent.mkdir(parents=True, exist_ok=True)
    with AGENT.open("wb") as file:
        plistlib.dump(agent(), file)


def stop() -> None:
    uid = str(os.getuid())
    domain = f"gui/{uid}"
    # Both fail harmlessly when nothing is running.
    subprocess.run(["launchctl", "bootout", f"{domain}/{LABEL}"], capture_output=True)
    subprocess.run(["pkill", "-u", uid, "-x", "rifo"], capture_output=True)
    wait_for_exit()


def start() -> None:
    domain = f"gui/{os.getuid()}"
    shell.run("launchctl", "bootstrap", domain, AGENT)


def restart() -> None:
    stop()
    start()


def wait_for_exit() -> None:
    """The old copy holds the lock the new one needs until it has gone."""
    uid = str(os.getuid())
    for _ in range(EXIT_WAIT_STEPS):
        if not shell.output("pgrep", "-u", uid, "-x", "rifo"):
            return
        time.sleep(EXIT_WAIT_STEP)
    pids = shell.output("pgrep", "-u", uid, "-x", "rifo").strip().replace("\n", ", ")
    if pids:
        timeout = EXIT_WAIT_STEPS * EXIT_WAIT_STEP
        raise RuntimeError(
            f"existing rifo process ({pids}) did not exit within {timeout:.1f}s")
