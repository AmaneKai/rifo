# Rifo

**Rī**fu **Fo**rio, *leaf folio*: i3-style tabs for
[AeroSpace](https://github.com/nikitabobko/AeroSpace), shown in the macOS menu bar.

Every window in the focused workspace is one tab in the menu bar, styled like the
system's own items. The focused tab is highlighted. A split shows up as one tab
(`Brave Browser │ Discord`).

## Keys

| Key | Action |
| --- | --- |
| `alt+h` / `alt+l` | Focus the previous / next tab, wrapping around; steps through split halves |
| `alt+shift+h` / `alt+shift+l` | Move the tab left / right |
| `alt+shift+b` | Pick a window to split side by side with |
| `alt+shift+v` | Pick a window to split stacked with |

Rifo owns these keys globally, so leave them unbound in AeroSpace.

## Install

Requires macOS 14+, Swift 5.9+ and AeroSpace at `/opt/homebrew/bin/aerospace`
(tested with 0.22.1-Beta).

```sh
scripts/install.sh   # builds, installs to ~/.local/bin/rifo and restarts it
```

Then add to `~/.config/aerospace/aerospace.toml`:

```toml
default-root-container-layout = 'accordion'
accordion-padding = 0

after-startup-command = ['exec-and-forget ~/.local/bin/rifo']
on-focus-changed = ['exec-and-forget ~/.local/bin/rifo refresh']
exec-on-workspace-change = ['/bin/bash', '-c', '~/.local/bin/rifo refresh']
```

Bindings that change the layout without moving focus should also end with
`'exec-and-forget ~/.local/bin/rifo refresh'`:

```toml
alt-shift-f = [
    'flatten-workspace-tree',
    'layout h_accordion',
    'exec-and-forget ~/.local/bin/rifo refresh',
]
```

## Commands

`rifo` with no argument starts the menu bar app (one instance at a time). With an
argument it sends that command to the running instance:

```
rifo refresh | next | prev | move-next | move-prev | split-side-by-side | split-stacked
```

## Layout

```
Sources/Rifo/
  App/        entry point, commands, launch and config
  AeroSpace/  the aerospace CLI wrapper and its window model
  Tabs/       grouping windows into tabs and keeping their order
  MenuBar/    the status items, navigation, splits and the split picker
  System/     global hotkeys, window positions, logging
  Support/    small extensions
```
