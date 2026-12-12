<div align="center">
  <h1 align="center">Rifo</h1>
  <p> <i>leaf folio</i>: i3-style tabs for AeroSpace, drawn like part of macOS.</p>

<a href="https://www.apple.com/macos/"><img src="https://img.shields.io/badge/macOS-14%2B-000000?style=flat-square&logo=apple&logoColor=white" alt="macOS" /></a>
<a href="https://www.swift.org/"><img src="https://img.shields.io/badge/Swift-5.9%2B-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift" /></a>
<a href="https://github.com/nikitabobko/AeroSpace"><img src="https://img.shields.io/badge/AeroSpace-0.22-5A5A5A?style=flat-square" alt="AeroSpace" /></a>
<a href="https://developer.apple.com/documentation/appkit"><img src="https://img.shields.io/badge/AppKit-Liquid%20Glass-0A84FF?style=flat-square" alt="AppKit" /></a>
<a href="./LICENSE"><img src="https://img.shields.io/badge/License-MIT-yellow?style=flat-square" alt="MIT License" /></a>

</div>

---

###### Updated 12-12-26

---

## What This Is

[AeroSpace](https://github.com/nikitabobko/AeroSpace) is an i3-like tiling window manager for
macOS. Its accordion layout works like i3's tabbed layout, with every window full size and one
on top, but it shows no tabs, so you cannot see what is open. Rifo adds the tabs.

1. Each screen gets a Liquid Glass tab bar along its top: one tab per window in the workspace
   on that screen, with the showing window selected.
2. Keys and clicks move between tabs, reorder them, split two windows and undo the split.
3. Everything is drawn with the system's own controls, so it follows light and dark mode, the
   accent colour and future macOS styles.

**Status: in daily use.** Tested on macOS 26.3 with AeroSpace 0.22.1-Beta, on one and two
screens.

## Design

```mermaid
flowchart LR
  keys([Hotkeys]) --> controller
  cli([rifo next, rifo refresh, …]) -->|distributed notification| controller
  aerospace[(AeroSpace)] <-->|socket: commands| controller[TabController]
  aerospace -->|socket: event stream| controller
  controller --> bars["Tab bar per screen<br/>glass + system tabs"]
  bars -->|click| controller
```

- **Talks to AeroSpace directly:** rifo uses AeroSpace's documented socket protocol, with one
  open connection for commands and one for its event stream. It needs no hooks in
  `aerospace.toml` and starts no `aerospace` processes, so a refresh takes about 9 ms instead
  of 35 ms.
- **Keeps its own tab order:** AeroSpace does not report the order of its window tree, so rifo
  keeps one. New windows open next to the window that was focused.
- **One bar per screen:** each bar shows the workspace on its own screen. Bars on screens without
  focus fade a little, like an inactive menu bar.
- **Part of the desktop:** the bars stay off the separate spaces of full-screen apps, and a
  window that fills the screen covers them.
- **Splits as one tab:** a split shows as `Ghostty │ Discord`. Clicking it again, or pressing
  the tab keys, moves between its halves in screen order.

How each part works is in [Architecture](./docs/architecture.md).

## Keys

The keys follow i3, and every key uses Option (⌥).

| Keys | Action |
| :--- | :----- |
| `⌥H` / `⌥L` | Previous / next tab; at either end, on to the next screen |
| `⌥⇧H` / `⌥⇧L` | Move the tab left / right |
| `⌥Tab` | Back to the last window, on any workspace or screen |
| `⌥⇧B` / `⌥⇧V` | Split side by side / stacked; on a split, turn it or undo it |

Rifo owns these keys, so leave them unbound in AeroSpace. The AeroSpace keys that go with them,
and an optional ergonomic set based on research, are in [Keymap](./docs/keymap.md).

## Limitations

- One split per workspace. AeroSpace does not report which container a window is in, so all
  tiled windows count as the split.
- The tab order lives in memory and resets when rifo restarts.
- Entering a split briefly focuses its other half, to bring both halves to the front.
- Keys and sizes are set in code. There is no config file yet.
- Rifo is a plain program, not an app bundle. AeroSpace starts it at login.
- The bar is 36 pt tall, and AeroSpace's top gap must match it by hand. Rifo checks: when
  windows cover a bar or leave desktop showing under it, it writes a warning saying what to
  fix to `~/Library/Logs/rifo.log`.
- Native macOS tabs (Finder, Terminal) appear as separate windows, as they do in AeroSpace.

## Tech Stack

| Layer | Technology |
| :---- | :--------- |
| **Language** | Swift 5.9 (Swift Package Manager), no dependencies |
| **UI** | AppKit: `NSGlassEffectView` (Liquid Glass) holding an `NSSegmentedControl`; frosted `NSVisualEffectView` before macOS 26 |
| **Window manager** | AeroSpace, over its Unix socket (protocol version 1) |
| **Hotkeys** | Carbon `RegisterEventHotKey` |
| **Window positions** | CoreGraphics `CGWindowListCopyWindowInfo` (no screen recording needed) |
| **Tooling** | `swift build`, Swift Testing, `swift format` (100-character lines) |

## Documentation Index

- [Architecture](./docs/architecture.md): how rifo talks to AeroSpace, keeps tabs, draws the
  bars and makes splits.
- [Keymap](./docs/keymap.md): the default i3-style keys, and an optional ergonomic set with
  the research behind it.

## Project Structure

| Directory | Description |
| :-------- | :---------- |
| `Sources/Rifo/App/` | Entry point, commands, single-instance lock, configuration |
| `Sources/Rifo/AeroSpace/` | Socket client, event stream, AeroSpace commands, window model |
| `Sources/Rifo/Tabs/` | Grouping windows into tabs, per screen, and keeping their order |
| `Sources/Rifo/Controller/` | Navigation, splits, the split picker and focus history |
| `Sources/Rifo/Strip/` | The tab bars: glass panel, system tabs, app icons, sizes |
| `Sources/Rifo/System/` | Global hotkeys, window positions, logging |
| `Sources/Rifo/Support/` | Small extensions |
| `Tests/RifoTests/` | Bar size and fit checks (Swift Testing) |
| `scripts/` | `install.sh`: build, install and restart; `test.sh`: run the tests |
| `docs/` | Architecture and keymap |

## Quick Setup

**Prerequisites:** macOS 14 or later (Liquid Glass needs macOS 26), the Xcode Command Line
Tools (`xcode-select --install`) and [AeroSpace](https://github.com/nikitabobko/AeroSpace).

```bash
scripts/install.sh               # build, install to ~/.local/bin/rifo and restart it
swift build                      # debug build only
scripts/test.sh                  # tests, also with only the Command Line Tools
swift format lint -r Sources     # style check
```

Then add to `~/.config/aerospace/aerospace.toml`:

```toml
after-startup-command = ['exec-and-forget ~/.local/bin/rifo']
default-root-container-layout = 'accordion'
accordion-padding = 0

[gaps]
outer.top = 36   # room for the tab bar; must match StripStyle.height
```

AeroSpace starts rifo each time AeroSpace launches; `install.sh` has already started it this
time.

`rifo` with no argument starts the tab bars; a second copy exits at once. With an argument it
sends that command to the running copy, for scripts and other launchers:

```
rifo refresh | next | prev | recent | move-next | move-prev | split-side-by-side | split-stacked
```

## License

[MIT](./LICENSE). Use it, change it, share it; keep the copyright notice.
