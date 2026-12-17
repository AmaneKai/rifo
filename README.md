<div align="center">
  <img src="./docs/logo.png" width="128" height="128" alt="Rifo logo: two pixel-art leaves" />
  <h1 align="center">Rifo</h1>
  <p> <i>leaf folio</i>: i3-style tabbed windows for macOS, drawn like part of macOS.</p>

<a href="https://www.apple.com/macos/"><img src="https://img.shields.io/badge/macOS-14%2B-000000?style=flat-square&logo=apple&logoColor=white" alt="macOS" /></a>
<a href="https://www.swift.org/"><img src="https://img.shields.io/badge/Swift-5.9%2B-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift" /></a>
<a href="https://developer.apple.com/documentation/appkit"><img src="https://img.shields.io/badge/AppKit-Liquid%20Glass-0A84FF?style=flat-square" alt="AppKit" /></a>
<a href="https://github.com/AmaneKai/rifo/actions/workflows/ci.yml"><img src="https://github.com/AmaneKai/rifo/actions/workflows/ci.yml/badge.svg" alt="CI" /></a>
<a href="./LICENSE"><img src="https://img.shields.io/badge/License-MIT-yellow?style=flat-square" alt="MIT License" /></a>

</div>

---

###### Updated 12-12-26

---

## What This Is

i3's tabbed layout, for macOS: every window full size under a tab bar, one tab per window, so
you always see what is open. Windows that need to overlap, such as a music app's mixer and
plugins, float freely instead.

1. Each screen gets a Liquid Glass tab bar along its top, and every window on that screen
   fills the space below it as a tab.
2. Keys and clicks move between tabs, reorder them, split two windows into one tab, and float
   a window out of the tabs.
3. Everything is drawn with the system's own controls, so it follows light and dark mode, the
   accent colour and future macOS styles.

Rifo is its own small window manager and needs no other.

**Status: new.** Rifo ran on top of AeroSpace until now; this version replaces it. Tested on
macOS 26.3.

## Design

```mermaid
flowchart LR
  keys([Hotkeys]) --> controller
  cli([rifo next, rifo refresh, …]) -->|distributed notification| controller
  apps[(Every app's windows)] -->|Accessibility events| controller[TabController]
  controller -->|move, resize, focus| apps
  controller --> bars["Tab bar per screen<br/>glass + system tabs"]
  bars -->|click| controller
```

- **Tabs by default, floating when you want:** new windows join their screen's tabs.
  `⌥⇧Space` floats one, to move and size freely, and back. Some apps always float.
- **Reads the screens itself:** the tab area comes from each screen's real size on every
  refresh, so plugging in or unplugging a display re-lays everything out correctly.
- **Leaves apps alone when they insist:** a window that rounds its size, like a terminal to
  whole lines, is asked once and then left as it chose.
- **One bar per screen:** bars on screens without focus fade a little, like an inactive menu
  bar.
- **Part of the desktop:** the bars stay off the spaces of full-screen apps, and a window that
  fills the screen covers them.
- **Splits as one tab:** a split shows as `Ghostty │ Discord`, and `⌥R` moves its divider.
- **A scratchpad, like i3's:** send a window away with `⌥⇧-` and call it back over everything
  with `⌥-`, for a quick terminal or a music player.
- **Remembers itself:** tabs, splits, floating and scratchpad windows survive restarting rifo,
  such as a reinstall.

How each part works is in [Architecture](./docs/architecture.md).

## Keys

The keys follow i3, and every key uses Option (⌥).

| Keys | Action |
| :--- | :----- |
| `⌥H` / `⌥L` | Previous / next tab; at either end, on to the next screen |
| `⌥⇧H` / `⌥⇧L` | Move the tab left / right |
| `⌥1` … `⌥9` | Tab 1–9 |
| `⌥Tab` | Back to the last window, on any screen |
| `⌥⇧B` / `⌥⇧V` | Split side by side / stacked; on a split, turn it or undo it |
| `⌥R` | Resize a split or a floating window (`H` `J` `K` `L`; `Esc` or 8 s idle to leave) |
| `⌥⇧Space` | Float the window, or put it back |
| `⌥⇧-` / `⌥-` | Send the window to the scratchpad / show or hide it there |
| `⌥M` | Fill the area under the tab bar; again to undo |
| `⌥,` / `⌥.` | Previous / next screen; with `⇧`, move the tab there |
| `⌥Enter` / `⌥Q` | New terminal / close the window |

All of them, and an optional ergonomic set based on research, are in
[Keymap](./docs/keymap.md).

## Configuration

Settings are in `~/.config/rifo/config`, one per line, in the manner of i3's. There is no need
for the file: without it, or for anything it leaves out, rifo uses the defaults. Start from
[`docs/config.example`](./docs/config.example):

```bash
mkdir -p ~/.config/rifo && cp docs/config.example ~/.config/rifo/config
```

| Line | Default | What it does |
| :--- | :------ | :----------- |
| `terminal <command …>` | opens Terminal | What `⌥Enter` runs |
| `float <bundle id>`, `unfloat <bundle id>` | GarageBand, FL Studio | Apps that never become tabs |
| `bind <key> <command>`, `unbind <key>` | the keys above | Change one key |
| `resize-bind <key> <command>`, `resize-unbind <key>` | `H` `J` `K` `L`, `Enter`, `Esc` | Keys held in resize mode |
| `float-scale <0.1–1>` | `0.7` | Share of the screen a floated window takes |
| `resize-step <points>` | `50` | How far one resize key press moves |
| `resize-timeout <seconds>` | `8` | When resize mode ends by itself |

`⌥⇧C` or `rifo reload-config` reads it again. A wrong line never stops rifo: it changes
nothing, and `~/Library/Logs/rifo.log` gives its number and what was wrong.

## Limitations

- Splits are two windows.
- No workspaces: macOS's own spaces work as usual, and rifo lays out the windows of whichever
  space is showing.
- Tabs are remembered across rifo restarts, but not across a reboot or logging out.
- Keys are named by their place on a US keyboard.
- With an ad hoc signature, Accessibility permission has to be granted again after each
  install (see below).
- Native macOS tabs (Finder, Terminal) appear as separate windows.

## Tech Stack

| Layer | Technology |
| :---- | :--------- |
| **Language** | Swift (Swift Package Manager, no dependencies; Swift 6+ / macOS 26 SDK to build, macOS 14+ at runtime) |
| **UI** | AppKit: `NSGlassEffectView` (Liquid Glass) holding an `NSSegmentedControl`; frosted `NSVisualEffectView` before macOS 26 |
| **Windows** | Accessibility API (`AXObserver`, `AXUIElement`), plus `CGWindowListCopyWindowInfo` for what is on screen |
| **Hotkeys** | Carbon `RegisterEventHotKey` |
| **Running** | `Rifo.app` in `~/Applications`, started at login by a launch agent |
| **Tooling** | `swift build`, Swift Testing, `swift format` (100-character lines) |

## Documentation Index

- [State machines](./docs/state-machines.typ): every implicit state machine in the code, drawn,
  with the weaknesses they expose (`typst compile docs/state-machines.typ`).
- [Architecture](./docs/architecture.md): how rifo finds and lays out windows, keeps tabs,
  draws the bars and makes splits.
- [Keymap](./docs/keymap.md): the default i3-style keys, and an optional ergonomic set with
  the research behind it.

## Project Structure

| Directory | Description |
| :-------- | :---------- |
| `Sources/Rifo/App/` | Entry point, commands, single-instance lock, configuration |
| `Sources/Rifo/Windows/` | Accessibility and the window server: finding, watching, moving and focusing windows |
| `Sources/Rifo/Layout/` | Screens, splits, and when a window needs moving |
| `Sources/Rifo/Tabs/` | The tab model and its rules, focus history, saving, and grouping tabs per screen |
| `Sources/Rifo/Controller/` | Puts the model on screen: one extension per feature |
| `Sources/Rifo/Strip/` | The tab bars: glass panel, system tabs, app icons, sizes |
| `Sources/Rifo/Settings/` | The config file: defaults, key names, reading and checking |
| `Sources/Rifo/System/` | Global hotkeys, logging, crash reports |
| `Sources/Rifo/Support/` | Small extensions |
| `Bundle/` | The app's `Info.plist`, icon (`Rifo.icns`) and the leaf it is drawn from |
| `Tests/RifoTests/` | Tab model rules, focus history, saving, bar size, splits, placement, screens (Swift Testing) |
| `dev`, `tools/` | `./dev`, the one command for checking, testing, packaging, installing and reading crashes |
| `.github/workflows/` | CI on every push and pull request; packages the app on `master` and releases it on `v*` tags |
| `docs/` | Architecture and keymap |

## Quick Setup

**Prerequisites:** macOS 14 or later at runtime (Liquid Glass needs macOS 26); building from
source requires Swift 6+ and the macOS 26 SDK (Xcode / Command Line Tools via
`xcode-select --install`). Quit any other tiling window manager first: two would fight over the
same windows and keys.

```bash
./dev install                    # build ~/Applications/Rifo.app, start it now and at login
swift build                      # debug build only
./dev check                      # what CI checks: standards, format, build, tests
./dev test                       # tests only; extra arguments go to swift test
./dev --help                     # every command
```

On first launch macOS asks for Accessibility permission: turn on **Rifo** in System Settings ›
Privacy & Security › Accessibility, and it starts by itself.

**Keeping the permission across builds.** An ad hoc signature changes with every build, so
macOS asks again after each install (remove the old Rifo entry with `−` and allow the new one).
To stop that, create a signing certificate once: Keychain Access › Certificate Assistant ›
Create a Certificate…, name `Rifo Local Signing`, type **Code Signing**. `./dev install` uses it
whenever it exists.

`rifo` with no argument starts the tabs; a second copy exits at once. With an argument it
sends that command to the running copy, for scripts and other launchers:

```
rifo refresh | next | prev | recent | move-next | move-prev | split-side-by-side | split-stacked
     tab-1 … tab-9 | toggle-float | toggle-zoom | screen-next | screen-prev | close | new-terminal
     move-to-screen-next | move-to-screen-prev | resize | resize-wider | resize-narrower
     resize-taller | resize-shorter | resize-done | scratchpad | move-to-scratchpad
     debug-log | dump | reload-config
```

Messages and errors go to `~/Library/Logs/rifo.log`; what rifo remembers is in
`~/Library/Application Support/Rifo/state.json`.

## Debugging

Everything goes to `~/Library/Logs/rifo.log`; at 1 MB it moves to `rifo.log.1`.

```bash
rifo debug-log            # trace every key, window event, focus change and move; again: off
rifo dump                 # write down what rifo currently believes, to compare with the screen
./dev crash               # the last crash, with names, files and line numbers
tail -f ~/Library/Logs/rifo.log
```

To report a problem: turn on `rifo debug-log`, make it happen, run `rifo dump`, then read the
end of the log. After a crash, rifo's next start says so, with the stack trace just above it;
macOS also keeps its own report in Console › Crash Reports. The log names apps, never window
titles.

## CI and Releases

Every push and pull request runs `.github/workflows/ci.yml` on macOS 26: the size limits
in the coding standards (`tools/standards.py`), `swift format lint --strict`, a build
with warnings as errors, and the tests. Run `./dev check` before pushing to see the same
result locally.

Every push to `master` also packages `Rifo.app` as a download on the run. To release, tag the
commit: `git tag v0.0.1 && git push origin v0.0.1` publishes `Rifo.zip` as a GitHub release.
The app is signed ad hoc, so macOS asks to confirm opening it the first time.

CI cannot drive real windows: it catches build failures and broken logic, not behaviour that
only shows with live apps. Try those on a desktop before tagging.

## License

[MIT](./LICENSE). Use it, change it, share it; keep the copyright notice.
