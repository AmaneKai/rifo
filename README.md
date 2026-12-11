# Rifo

**Rī**fu **Fo**rio, *leaf folio*: i3-style tabs for
[AeroSpace](https://github.com/nikitabobko/AeroSpace), shown in the macOS menu bar.

Each screen gets a Liquid Glass tab bar along its top, like i3's tabbed layout but
drawn with the system's own controls: one tab per window in the workspace on that
screen, sharing the width equally, with the showing window selected. A split is one
tab; clicking it again switches halves.

## Keys

| Key | Action |
| --- | --- |
| `alt+h` / `alt+l` | Focus the previous / next tab, wrapping around; steps through split halves |
| `alt+shift+h` / `alt+shift+l` | Move the tab left / right |
| `alt+shift+b` | Pick a window to split side by side with |
| `alt+shift+v` | Pick a window to split stacked with |

Rifo owns these keys globally, so leave them unbound in AeroSpace.

## Install

Requires macOS 14+ (Liquid Glass on macOS 26), Swift 5.9+ and AeroSpace
(tested with 0.22.1-Beta).

```sh
scripts/install.sh   # builds, installs to ~/.local/bin/rifo and restarts it
```

Then add to `~/.config/aerospace/aerospace.toml`:

```toml
after-startup-command = ['exec-and-forget ~/.local/bin/rifo']
default-root-container-layout = 'accordion'
accordion-padding = 0

[gaps]
outer.top = 36   # room for the strip; must match StripStyle.height
```

Rifo talks to AeroSpace directly over its documented socket protocol, including its
event stream, so no other hooks are needed and no `aerospace` processes are started.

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
  AeroSpace/  the socket client, commands, event stream and window model
  Tabs/       grouping windows into tabs, per screen, and keeping their order
  Controller/ the tab order, navigation, splits and the split picker
  Strip/      the per-screen tab strips
  System/     global hotkeys, window positions, logging
  Support/    small extensions
```
