// All of rifo's documentation. Build: typst compile docs/rifo.typ
#import "@preview/basic-report:0.5.0": *
#import "@preview/fletcher:0.6.0" as fletcher: diagram, edge, node

#show: it => basic-report(
  doc-category: "Documentation",
  doc-title: "Rifo",
  author: "Rifo",
  affiliation: "github.com/AmaneKai/rifo",
  language: "en",
  heading-font: "Avenir Next",
  body-font: "Charter",
  datetime-fmt: "[day].[month].[year]",
  it,
)

// A section is kept on one page, so no diagram or table is cut off from its explanation.
#let together(body) = block(breakable: false, width: 100%, body)

// A state. `initial` states have a thicker border.
#let state(pos, label, name, initial: false) = node(
  pos, align(center, text(size: 8.5pt, label)), name: name,
  stroke: if initial { 1.6pt } else { 0.7pt }, corner-radius: 4pt, inset: 6pt,
)

// A transition from one named state to another. `bend` separates a pair of opposite ones.
#let go(from, to, label, bend: 0deg, pos: 0.5) = edge(
  from, to, "-|>", text(size: 7.5pt, label), bend: bend, label-pos: pos, label-sep: 2pt,
)

#let loop(at, label, angle: 90deg) = edge(
  at, "-|>", text(size: 7.5pt, label), loop: angle,
)

#let machine(..parts) = align(center, diagram(
  spacing: (32mm, 20mm), node-outset: 1pt, ..parts,
))

#show link: set text(fill: rgb("#0a58ca"))
#show raw.where(block: true): set text(size: 7.5pt)

= Overview

#align(center, image("logo.png", width: 32mm, alt: "Rifo logo: two pixel-art leaves"))

_leaf folio_: i3-style tabbed windows for macOS, drawn like part of macOS.

i3's tabbed layout, for macOS: every window full size under a tab bar, one tab per window, so
you always see what is open. Windows that need to overlap, such as a music app's mixer and
plugins, float freely instead.

+ Each screen gets a Liquid Glass tab bar along its top, and every window on that screen fills the space below it as a tab.
+ Keys and clicks move between tabs, reorder them, split two windows into one tab, and float a window out of the tabs.
+ Everything is drawn with the system's own controls, so it follows light and dark mode, the accent colour and future macOS styles.

Rifo is its own small window manager and needs no other.

*Status: new.* Rifo ran on top of AeroSpace until now; this version replaces it. Tested on
macOS 26.3.


== Design

#align(center, diagram(
  spacing: (30mm, 14mm), node-stroke: 0.7pt, node-corner-radius: 4pt, node-inset: 7pt,
  node((0, 0), [Hotkeys], name: <keys>),
  node((0, 1), [`rifo next`,\ `rifo refresh`, …], name: <cli>),
  node((1, 0.5), [`TabController`], name: <controller>),
  node((2, 0), [Every app's\ windows], name: <apps>),
  node((2, 1), [Tab bar per screen\ glass + system tabs], name: <bars>),
  edge(<keys>, <controller>, "-|>"),
  edge(<cli>, <controller>, "-|>", text(size: 7.5pt)[local socket]),
  edge(<apps>, <controller>, "-|>", text(size: 7.5pt)[Accessibility events], bend: 18deg),
  edge(<controller>, <apps>, "-|>", text(size: 7.5pt)[move, resize, focus], bend: 18deg),
  edge(<controller>, <bars>, "-|>", bend: 18deg),
  edge(<bars>, <controller>, "-|>", text(size: 7.5pt)[click], bend: 18deg),
))

- *Tabs by default, floating when you want:* new windows join their screen's tabs. `⌥⇧Space` floats one, to move and size freely, and back. Some apps always float.
- *Reads the screens itself:* the tab area comes from each screen's real size on every refresh, so plugging in or unplugging a display re-lays everything out correctly.
- *Leaves apps alone when they insist:* a window that rounds its size, like a terminal to whole lines, is asked once and then left as it chose.
- *One bar per screen:* bars on screens without focus fade a little, like an inactive menu bar.
- *Part of the desktop:* the bars stay off the spaces of full-screen apps, and a window that is moved over them covers them.
- *Splits as one tab:* a split shows as `Ghostty │ Discord`, and `⌥R` moves its divider.
- *A scratchpad, like i3's:* send a window away with `⌥⇧-` and call it back over everything with `⌥-`, for a quick terminal or a music player.
- *Remembers itself:* tabs, splits, floating and scratchpad windows survive restarting rifo, such as a reinstall.


== Limitations

- Splits are two windows.
- No workspaces: macOS's own spaces work as usual, and rifo lays out the windows of whichever space is showing.
- Tabs are remembered across rifo restarts, but not across a reboot or logging out.
- Keys are named by their place on a US keyboard.
- With an ad hoc signature, Accessibility permission has to be granted again after each install (see below).
- Native macOS tabs (Finder, Terminal) appear as separate windows.


== Tech stack

#table(
  columns: (auto, 1fr),
  inset: 6pt,
  stroke: 0.5pt + gray,
  table.header([*Layer*], [*Technology*]),
  [*Language*], [Swift (Swift Package Manager, no dependencies; Swift 6+ / macOS 26 SDK to build, macOS 14+ at runtime)],
  [*UI*], [AppKit: `NSGlassEffectView` (Liquid Glass) holding an `NSSegmentedControl`; frosted `NSVisualEffectView` before macOS 26],
  [*Windows*], [Accessibility API (`AXObserver`, `AXUIElement`), plus `CGWindowListCopyWindowInfo` for what is on screen],
  [*Hotkeys*], [Carbon `RegisterEventHotKey`],
  [*Running*], [`Rifo.app` in `~/Applications`, started at login by a launch agent],
  [*Tooling*], [`swift build`, Swift Testing, `swift format` (100-character lines)],
)


= Using rifo

== Setup

*Prerequisites:* macOS 14 or later at runtime (Liquid Glass needs macOS 26); building from
source requires Swift 6+ and the macOS 26 SDK (Xcode / Command Line Tools via
`xcode-select --install`). Quit any other tiling window manager first: two would fight over the
same windows and keys.

```bash
./dev install  # build ~/Applications/Rifo.app, start it now and at login
swift build    # debug build only
./dev check    # what CI checks: standards, format, build, tests
./dev test     # tests only; extra arguments go to swift test
./dev --help   # every command
```

On first launch macOS asks for Accessibility permission: turn on *Rifo* in System Settings ›
Privacy & Security › Accessibility, and it starts by itself.

*Keeping the permission across builds.* An ad hoc signature changes with every build, so
macOS asks again after each install (remove the old Rifo entry with `−` and allow the new one).
To stop that, create a signing certificate once: Keychain Access › Certificate Assistant ›
Create a Certificate…, name `Rifo Local Signing`, type *Code Signing*. `./dev install` uses it
whenever it exists.

`rifo` with no argument starts the tabs; a second copy exits at once. With an argument it
sends that command to the running copy, for scripts and other launchers:

```
rifo refresh | next | prev | recent | move-next | move-prev
     split-side-by-side | split-stacked | tab-1 … tab-9 | toggle-float
     toggle-zoom | screen-next | screen-prev | close | new-terminal
     move-to-screen-next | move-to-screen-prev | resize | resize-wider
     resize-narrower | resize-taller | resize-shorter | resize-done
     scratchpad | move-to-scratchpad | debug-log | dump | reload-config
```

Messages and errors go to `~/Library/Logs/rifo.log`; what rifo remembers is in
`~/Library/Application Support/Rifo/state.json`.


== Keys

Rifo's default keys follow i3, as people coming from it already know them. Every key uses
Option (⌥).


#table(
  columns: (auto, 1fr),
  inset: 6pt,
  stroke: 0.5pt + gray,
  table.header([*Keys*], [*Action*]),
  [`⌥H` / `⌥L`], [Previous / next tab; at either end, on to the next screen],
  [`⌥⇧H` / `⌥⇧L`], [Move the tab left / right; in a split, swap its halves],
  [`⌥1` … `⌥9`], [Tab 1–9 on this screen],
  [`⌥Tab`], [Back to the last window, on any screen; again to return],
  [`⌥⇧B` / `⌥⇧V`], [Split side by side / stacked (pick the window); on a split, turn it or undo it],
  [`⌥R`], [Resize mode, shown as *Resize* in the tab bar: `H` `L` narrower / wider, `K` `J` shorter / taller, `Enter`, `Esc` or `⌥R` to leave; it also ends after 8 s without one of its keys. Moves a split's divider, or a floating window's edge],
  [`⌥⇧Space`], [Float the window, or put it back into the tabs],
  [`⌥⇧-`], [Send the window to the scratchpad: it floats and hides in the Dock],
  [`⌥-`], [Show a scratchpad window in the middle of the screen, or hide it again; with several, each press shows the next],
  [`⌥M`], [Fill the area below the tab bar, over everything else; again to undo],
  [`⌥,` / `⌥.`], [Previous / next screen],
  [`⌥⇧,` / `⌥⇧.`], [Move the tab to the previous / next screen],
  [`⌥Enter`], [New terminal window (Terminal unless the config says otherwise)],
  [`⌥⇧C`], [Read the config file again],
  [`⌥Q`], [Close the window],
)

There are no workspaces: macOS's own spaces, and its full screen, work as usual.


An optional ergonomic set is described in @ergonomic.

== Configuration

Settings are in `~/.config/rifo/config`, one per line, in the manner of i3's. There is no need
for the file: without it, or for anything it leaves out, rifo uses the defaults. Start from
`docs/config.example`:

```bash
mkdir -p ~/.config/rifo && cp docs/config.example ~/.config/rifo/config
```

#table(
  columns: (2fr, 1.2fr, 2fr),
  inset: 6pt,
  stroke: 0.5pt + gray,
  table.header([*Line*], [*Default*], [*What it does*]),
  [`terminal <command …>`], [opens Terminal], [What `⌥Enter` runs],
  [`float <bundle id>`, `unfloat <bundle id>`], [GarageBand, FL Studio], [Apps that never become tabs],
  [`bind <key> <command>`, `unbind <key>`], [the keys above], [Change one key],
  [`resize-bind <key> <command>`, `resize-unbind <key>`], [`H` `J` `K` `L`, `Enter`, `Esc`], [Keys held in resize mode],
  [`float-scale <0.1–1>`], [`0.7`], [Share of the screen a floated window takes],
  [`resize-step <points>`], [`50`], [How far one resize key press moves],
  [`resize-timeout <seconds>`], [`8`], [When resize mode ends by itself],
)

`⌥⇧C` or `rifo reload-config` reads it again. A wrong line never stops rifo: it changes
nothing, and `~/Library/Logs/rifo.log` gives its number and what was wrong.


== Debugging

Everything goes to `~/Library/Logs/rifo.log`; at 1 MB it moves to `rifo.log.1`.

```bash
rifo debug-log  # trace every key, window event, focus change and move; again: off
rifo dump       # write down what rifo currently believes, to compare with the screen
./dev crash     # the last crash, with names, files and line numbers
tail -f ~/Library/Logs/rifo.log
```

To report a problem: turn on `rifo debug-log`, make it happen, run `rifo dump`, then read the
end of the log. After a crash, rifo's next start says so, with the stack trace just above it;
macOS also keeps its own report in Console › Crash Reports. The log names apps, never window
titles.


= Architecture

How rifo works, part by part.

Rifo is a small window manager of its own: it finds every window through the macOS
Accessibility API, lays the tabbed ones out under a tab bar on each screen, and leaves floating
ones alone. It needs no other window manager.

== Threads

Everything runs on the main thread: the Accessibility observers deliver there, AppKit draws
there, and Carbon hotkeys arrive there. Every app's Accessibility element gets a 0.5 s messaging
timeout (`AX.messagingTimeout`), so a hung app can delay rifo for at most that long.

== Finding windows

`Windows/WindowWatcher.swift` watches every app with a regular activation policy:

- *Apps:* found at start, then through `NSWorkspace`'s launch and terminate notifications. An app that has only just launched may not answer the Accessibility API yet, so watching it is retried every 0.5 s, up to 10 times, and again when it is activated or the space changes.
- *Per app,* one `AXObserver` on the main run loop, for windows being created, focus moving, and the app being hidden or shown.
- *Per window,* notifications for it being destroyed, moved, resized, retitled, minimised and restored. A window whose destruction cannot be observed is not tracked, or it could stay a tab forever.
- *Only standard windows* (`AXStandardWindow`) are tracked. Dialogs, sheets and palettes are never touched.
- *Spaces:* the Accessibility API only lists windows on spaces that are showing, so every space change scans all apps again.

Accessibility windows are matched to window-server windows with `_AXUIElementGetWindow`
(`Windows/AX.swift`). It is not in the public SDK, but every macOS window manager relies on it,
and there is no other way to make the match.

== Structure

Every rule about tabs lives in one plain value, `TabModel` (`Tabs/TabModel.swift`): the tab
order, splits, and which windows float, fill their screen or wait in the scratchpad, and each
tab's screen. Its state can only change through its methods, and each method keeps the model's
invariants: a window in a split is not floating and is in no other split, a scratchpad window
floats, and saved frames belong to floating windows. It holds no windows, so it is tested
without apps (`Tests/RifoTests/TabModelTests.swift`), and it is what rifo saves.

`TabController` puts the model on screen. It reads the world, asks the model to change, and
acts on windows. Its parts, one job each:

#table(
  columns: (auto, 1fr),
  inset: 6pt,
  stroke: 0.5pt + gray,
  table.header([*Part*], [*Job*]),
  [`Windows/WindowRegistry.swift`], [The windows followed now, with their apps and titles],
  [`Tabs/FocusHistory.swift`], [Current focus, the window before it for `⌥Tab`, and focus rifo has just asked for],
  [`Controller/RestoreWait.swift`], [Remembered windows still being found after a restart],
  [`Layout/Placement.swift`], [When a window needs moving, and when it refuses],
  [`Controller/TabController+*.swift`], [One extension per feature: layout, navigation, splits, the picker, floating, screens, scratchpad, app keys, saving],
)

Dependencies run one way: `Windows` and `Layout` know nothing of tabs, `Tabs` builds on them,
`Strip` draws `Tabs`, and `Controller` uses all of them.

== Refreshing

Any event schedules a refresh. Apps send bursts of events, so refreshes wait one display frame
(1/60 s) and fold together. A refresh (`TabController.refresh`):

+ Reads the screens (`Layout/Display.swift`), the window server's list of windows on the current space in front-to-back order (`Windows/WindowServer.swift`), and the focused window.
+ Gives each new tab the screen it is on, and gives tabs whose screen went away the screen macOS moved them to.
+ Brings the tab order in line with the windows that exist.
+ Lays out the windows (below), brings a focused split's other half forward, and redraws the bars if anything they show changed.

*Present windows.* The window server lists exactly the windows on the current space that are
not minimised and whose app is not hidden, including windows covered by other tabs. Only those
are laid out or shown as tabs. A minimised window keeps its place in the order and comes back
to it.

== Layout

`Controller/TabController+Layout.swift`, with the geometry in `Layout/`.

- *The tab area* of a screen is its visible frame (below the menu bar, clear of the Dock) minus `StripStyle.height` at the top, in CoreGraphics coordinates (origin at the top left of the primary screen). Rifo works this out from `NSScreen` on every refresh, so a display change can never leave windows laid out for the old screen.
- *A tab* fills the area. Every tab on a screen shares that frame, and the one in front is the one showing.
- *A split* (`Layout/Split.swift`) divides the area between its two windows at its ratio: left and right, or top and bottom.
- *Filled* (`⌥M`): the window takes the whole area, over everything else on that screen, until `⌥M` again. A floating window goes back to where it was.
- *Floating windows* are never moved, except by `⌥M` and by `⌥⇧Space` shrinking a window as it leaves the tabs. Apps in the `floatingApps` setting and windows that cannot be resized always float.

*Windows that refuse a size* (`Layout/Placement.swift`). Some apps round their size, such as
terminals to whole character cells. Rifo moves a window when it is more than 2 pt from where its
tab puts it. It then gives the app 0.5 s, and looks again itself, since an app that ignores a
move sends no event. A window still off is asked once more, and after that the frame counts as
refused and is left alone, so rifo never fights the app. If the window then moves anywhere
else, such as being dragged away, it is put back. Every key press and display change clears
these refusals and asks again.

*Native full screen.* A window in macOS's own full screen has a space of its own; rifo never
lays it out, and hides the tab bar on the screen showing it.

== Tabs

- *Grouping* (`Tabs/Tab.swift`): every window is its own tab, except that a split's two windows share one, in the split's own order, at the place of whichever comes first.
- *Order* (`Tabs/TabOrder.swift`): one order across all screens. Closed windows drop out, and new windows go right after the window that was focused before they opened. A window coming back from floating goes after the one focused before it.
- *Per screen* (`Tabs/ScreenTabs.swift`): tabs are grouped by the screen they were given. The selected tab is the focused window if it is on that screen, otherwise the frontmost.

== Scratchpad

`Controller/TabController+Scratchpad.swift`, after i3's. `⌥⇧-` floats the window and minimises
it into the scratchpad list. `⌥-` shows the oldest one centred on the focused screen and moves
it to the end of the list, so after hiding it again the next press shows the next window. If
a scratchpad window is already showing, `⌥-` hides it when it has focus and focuses it
otherwise. Floating a scratchpad window back into the tabs takes it out of the scratchpad.

Hidden windows are minimised rather than moved off screen, as AeroSpace does with its
workspaces: if rifo stops, they are in the Dock, not stranded where nothing can reach them.

== Remembering

`Controller/TabController+State.swift` and `Tabs/ModelStore.swift`. After each refresh that
changed the model, rifo writes it to `~/Library/Application Support/Rifo/state.json`, by window
id, with the boot and login session (`System/LoginSession.swift`). Window ids start over in
each, so a file from another session is ignored. The file is written atomically, and a file that cannot be read, or holds a split that is
not two different windows, is ignored rather than trusted. A window
keeps its id until it closes, so after rifo restarts, such as for a reinstall, every window
gets its place back. After a reboot every id is new and the file matches nothing.

The state is loaded before the first scan. Apps that are slow to answer at launch are retried
for a few seconds, so for 10 s (`Config.restoreGrace`) a remembered window that has not been
found yet keeps its place in the order and its split. After that, what was remembered of
windows that no longer exist is dropped; one that still exists, such as on another space, keeps
its place until it is found. A remembered window keeps whether it floats, rather than the rules
for new windows deciding again.

== The tab bars

`Strip/TabStrip.swift` makes one `StripPanel` per screen, keyed by its index in
`NSScreen.screens` counted from 1. The bars are rebuilt when screens change.

Each `StripPanel` is:

- *A borderless, non-activating panel:* clicking a tab never takes focus from the window being switched to, and it is not a standard window, so rifo never makes a tab of it.
- *At normal window level:* a window covering the band covers it. A filled window stops below the bar. On a native full-screen space rifo hides the bar itself.
- *Placed exactly:* `constrainFrameRect` is overridden, or AppKit would push it away from the menu bar.
- *A Liquid Glass capsule* (`NSGlassEffectView`, or `NSVisualEffectView` before macOS 26) holding an `NSSegmentedControl` with one segment per tab. AppKit draws the tabs, so they follow the system's look.
- *Click-through on the first click:* `acceptsFirstMouse` returns true, because the panel never becomes key.
- *A mode label* (`Strip/StripContent.swift`): while resize mode is on, *Resize* shows at the right of every bar, in the accent colour, because its keys take plain letters from every app. The tabs and the label are laid out by hand, not with constraints.

*The bar's own height.* `StripContent` is constrained inside the glass view while `StripControl`
and `modeLabel` are laid out manually, so the segmented control's own 28 pt height cannot shrink
the panel to 34 pt; the control also gives up its vertical hugging so the panel keeps
`StripStyle.height`. `Tests/RifoTests/StripPanelTests` builds a bar on every connected screen,
with and without the mode label, and fails if that height changes.

== Navigation

- *Next and previous* (`Controller/TabController+Navigation.swift`): inside a split, the keys first move between its halves. Otherwise they go to the next tab, entering a split on the side they came from. At the first or last tab, focus goes on to the next screen that has tabs; only when there is none does it wrap around. Screens are ordered left to right, then top to bottom. From a floating window, the keys start at the tab showing.
- *Moving tabs:* only rifo's order changes; inside a split, the halves swap. Moving does not wrap.
- *Back to the last window:* `FocusHistory` keeps the window focused before the current one. `⌥Tab` focuses it, on any screen. A window that closes is forgotten there too.
- *Focusing a window* (`AXWindow.focus`): mark it main, raise it, then activate its app.

== Splits

`Controller/TabController+Split.swift` and `+Picker.swift`.

*The keys.* `⌥⇧B` and `⌥⇧V` do everything:

- *Outside a split:* open the picker, a menu dropped from the focused tab that lists the screen's other tabs with icons and titles.
- *On a split of the other orientation:* turn it.
- *On its own split:* undo it.

*Making a split* puts the chosen window with the focused one, takes it out of any split it
was in, and moves its tab right after the focused one.

*Resizing.* `⌥R` holds `H` `J` `K` `L`, `Enter` and `Esc` until `Enter`, `Esc`, `⌥R` again
or 8 s without a resize key. In a split,
they move the divider by 50 pt, never leaving either half under a tenth of the area; on a
floating window, they move its right or bottom edge.

*Both halves in front.* Every tab shares one frame and relies on z-order, so focusing one
half would leave the other behind whatever was on top before. When focus enters a split, rifo
focuses the other half first, then returns. `raisedSplit` stops the focus changes this causes
from triggering it again.

== Settings

`Settings/Settings.swift` holds everything a person may want different, with defaults that
work on any Mac; `App/Config.swift` holds only rifo's own constants. `SettingsFile` reads
`~/.config/rifo/config`, one setting per line after i3's, and `ConfigLine` splits each line
into words with shell-like quotes and `#` comments, so no library is needed. A wrong line is
reported with its number and changes nothing, so a typo never leaves rifo without its keys.
`KeyChord` turns names such as `alt-shift-h` into Carbon key codes; `bind` lines change the
defaults one key at a time, and a main key without Option, Control or Command is refused,
since it could no longer be typed. The file names a program to run, so one that others can
change is not used. `reload-config` reads the file again and binds the keys afresh.
`docs/config.example` is tested to parse to exactly the defaults.

== Diagnostics

#table(
  columns: (auto, 1fr),
  inset: 6pt,
  stroke: 0.5pt + gray,
  table.header([*Part*], [*What it records*]),
  [`System/Log.swift`], [Levelled lines in `~/Library/Logs/rifo.log`, rotated at 1 MB. Debug lines only while `rifo debug-log` is on, remembered across restarts],
  [`System/CrashReporter.swift`], [On a fatal signal, the stack trace into the log, then the signal again, so macOS still writes its report. An alarm ends a handler that hangs reading symbols],
  [`System/SessionMarker.swift`], [A file that exists while rifo runs; found at start, the last run did not quit, and the log says so],
  [`Controller/TabController+Diagnostics.swift`], [`rifo dump`: screens, order, splits and every window's state],
)

The launch agent sends stderr to the same file, so the Swift runtime's own message, such as
which exclusivity rule was broken, sits next to the trace. `./dev install` keeps the build's debug
symbols in `~/Library/Application Support/Rifo/rifo.dSYM`, and `./dev crash` uses
them to show file and line numbers. A stack overflow is caught only on the main thread, which
is the only one rifo uses.

== Keys and commands

- *Hotkeys* (`System/HotKeys.swift`): Carbon's `RegisterEventHotKey`, global and exclusive. `HotKeyCenter` passes itself to the Carbon callback as an unretained pointer, which stays valid because it lives as long as the event loop. Resize mode's plain-letter keys are registered only while it is on. The controller owns the mode, so `rifo resize` from a script turns the keys on as the hotkey does.
- *Commands from outside* (`App/CommandSocket.swift`): `rifo <command>` sends one line over a socket in `~/Library/Application Support/Rifo` that only this user can open, waits for the answer, and fails when nothing answers. Sandboxed apps cannot reach it.
- *One copy at a time:* a `lockf` lock on `~/.cache/rifo.lock`. The file stays open for the life of the process, because closing it would release the lock.

== Other programs

Accessibility permission lets rifo drive every app, so nothing else should borrow it:

- The app is signed with the hardened runtime, which refuses libraries injected through `DYLD_INSERT_LIBRARIES`.
- What ⌥Enter starts is made responsible for itself (`System/Spawn.swift`), so a terminal and what runs in it do not inherit rifo's permission.
- Commands arrive only over the user's own socket, and the config and state files are checked before use.

A program already running as the same user, outside a sandbox, can still send commands.

== Installing and permission

`./dev install` builds `~/Applications/Rifo.app` (a menu-bar-less app, `LSUIElement`),
links `~/.local/bin/rifo` to its binary for `rifo <command>`, and installs a launch agent,
`dev.rifo`, that starts it at login and restarts it if it crashes.

Moving other apps' windows needs Accessibility permission. Rifo asks for it on first launch and
starts as soon as it is granted. macOS ties the permission to the app's signature: with an ad
hoc signature, which changes with every build, it has to be granted again after each install.
A code-signing certificate named `Rifo Local Signing` in the login keychain, if present, is used
instead and keeps the permission across builds.

Messages go to `~/Library/Logs/rifo.log` (and to stderr when running in a terminal;
`System/Log.swift`), and the launch agent sends stderr to `~/Library/Logs/rifo.log` as well.


= State machines

Rifo has no type called "state machine", but much of its behaviour is one: a few stored values
that decide what the next event does. This chapter writes each of them down: where the state
is kept, its states and transitions, and the rules that must hold. A thick border marks the
starting state. The last section lists the weaknesses that drawing them exposed.

#table(
  columns: (1fr, auto),
  inset: 6pt,
  stroke: 0.5pt + gray,
  [*Machine*], [*State lives in*],
  [Process: launch, permission, running, stop], [`RifoApp`, `SessionMarker`],
  [Watching an app], [`WindowWatcher`],
  [Refresh scheduling], [`TabController`],
  [Restore after a restart], [`RestoreWait`],
  [A window: tabbed, floating, scratchpad], [`TabModel`],
  [A window filling the screen (⌥M)], [`TabModel`],
  [A window on screen or not], [window server list],
  [Split life cycle], [`TabModel`, the picker menu],
  [Bringing a split forward], [`raisedSplit`],
  [Focus and ⌥Tab history], [`FocusHistory`],
  [Placing a window], [`Placement`],
  [Resize mode], [`resizeMode`, `HotKeyCenter`],
  [Debug logging], [`Log.isVerbose`, user defaults],
)

== Life cycle

#together[
=== The process

`App/RifoApp.swift`, `App/Launch.swift`, `System/SessionMarker.swift`.

#machine(
  state((0, 0), [launching], <start>, initial: true),
  state((1, 0), [waiting for\ permission], <wait>),
  state((2, 0), [running], <run>),
  state((0, 1), [exited\ quietly], <dup>),
  state((2, 1), [stopped\ cleanly], <stopped>),
  state((1, 1), [crashed or\ killed], <crash>),
  go(<start>, <dup>, [lock is held]),
  go(<start>, <wait>, [not trusted]),
  go(<start>, <run>, [trusted], bend: 40deg),
  go(<wait>, <run>, [granted\ (polled 1 s)]),
  go(<run>, <stopped>, [SIGTERM or\ quit]),
  go(<run>, <crash>, [fatal signal]),
  go(<crash>, <start>, [launchd restarts], bend: 15deg),
)

- The `lockf` lock on `~/.cache/rifo.lock` is held for the whole life of the process.
- `~/.cache/rifo.running` exists exactly while a run has not ended cleanly. Finding it at
  start logs a warning. A forced kill or power loss looks the same as a crash.
- `launchd` restarts only an unsuccessful exit, so a clean stop stays stopped.
]

#together[
=== Watching an app

`Windows/WindowWatcher.swift`, one per regular app.

#machine(
  state((0, 0), [unwatched], <none>, initial: true),
  state((1, 0), [retrying\ (attempt n)], <retry>),
  state((2, 0), [watched], <watched>),
  state((1, 1), [given up], <gave>),
  go(<none>, <retry>, [launched, no answer], bend: 20deg),
  go(<none>, <watched>, [launched, answers], bend: 50deg),
  loop(<retry>, [0.5 s later,\ n < 10]),
  go(<retry>, <watched>, [answers]),
  go(<retry>, <gave>, [n = 10]),
  go(<gave>, <retry>, [activated or\ space change], bend: 35deg),
  go(<watched>, <none>, [terminated:\ windows are gone], bend: 60deg),
)

- While watched, a space change rescans the app's windows.
- A window is tracked only if it is standard and its destruction can be observed.
- _Given up_ is not final: switching to the app, or to another space, tries again.
]

#together[
=== Refresh scheduling

`TabController.scheduleRefresh`: a burst of events becomes one refresh.

#machine(
  state((0, 0), [idle], <idle>, initial: true),
  state((1, 0), [pending], <pending>),
  go(<idle>, <pending>, [event: start 1/60 s timer], bend: 25deg),
  go(<pending>, <idle>, [timer fires: refresh], bend: 25deg),
  loop(<pending>, [more events:\ ignored], angle: 0deg),
)

Commands, tab clicks, a picked split and three timers (`restoreGrace`, `newWindowDelay`,
`scheduleRecheck`) call `refresh` directly, without passing through this machine, so a pending
refresh may run again just after one of them. A refresh is safe to repeat.
]

#together[
=== Restore after a restart

`Controller/RestoreWait.swift`, with the model loaded from `state.json`.

#machine(
  state((0, 0), [nothing to\ restore], <none>, initial: true),
  state((1, 0), [waiting\ (10 s)], <waiting>),
  state((2, 0), [done], <done>),
  go(<none>, <waiting>, [model loaded]),
  loop(<waiting>, [remembered window\ found]),
  go(<waiting>, <done>, [deadline: forget\ the closed]),
)

The file records the boot and login it was written in, and is ignored in any other: window
ids start over in each, so the saved ids would belong to other windows.

While waiting, a remembered window that has not appeared keeps its place in the order and in
its split, and a remembered window that does appear is not re-judged by the float rules. After
the deadline, a window that still exists but has not been found, such as one on another space,
keeps its place.
]

== Windows

#together[
=== Tabbed, floating, scratchpad

`Tabs/TabModel.swift`. A new window starts floating if its app is in `floatingApps` or it
cannot be resized.

#machine(
  state((0, 0), [tabbed], <tab>, initial: true),
  state((2, 0), [floating], <float>),
  state((2, 1), [in scratchpad,\ hidden], <hidden>),
  state((0, 1), [in scratchpad,\ showing], <shown>),
  go(<tab>, <float>, [⌥⇧Space], bend: 14deg),
  go(<float>, <tab>, [⌥⇧Space], bend: 14deg),
  go(<tab>, <hidden>, [⌥⇧-], pos: 0.3),
  go(<float>, <hidden>, [⌥⇧-], bend: 14deg),
  go(<hidden>, <shown>, [⌥-], bend: 14deg),
  go(<shown>, <hidden>, [⌥- while focused,\ or ⌥⇧-], bend: 14deg),
  go(<shown>, <tab>, [⌥⇧Space]),
)

Rules `TabModel` keeps: a floating window is in no split; a scratchpad window floats;
floating clears "filled". "Hidden" and "showing" are not stored: they are read from whether
the window is on screen, so restoring from the Dock by hand counts as showing it. With several
scratchpad windows, each ⌥- after hiding shows the next in turn.
]

#together[
=== Filling the screen

#machine(
  state((0, 0), [normal], <normal>, initial: true),
  state((1, 0), [filled], <filled>),
  go(<normal>, <filled>, [⌥M: remember a floating\ window's frame], bend: 25deg),
  go(<filled>, <normal>, [⌥M: put it back], bend: 25deg),
)

This is independent of whether the window floats, except that floating, sinking, making a split and
the scratchpad all reset it to normal. A frame is remembered only for floating windows.
]

#together[
=== On screen or not

The window server lists what is on the current space.

#machine(
  state((0, 0), [present], <present>, initial: true),
  state((1, 0), [absent], <absent>),
  state((2, 0), [gone], <gone>),
  go(<present>, <absent>, [minimised, app hidden,\ other space], bend: 25deg),
  go(<absent>, <present>, [restored], bend: 25deg),
  go(<absent>, <gone>, [destroyed]),
  go(<present>, <gone>, [destroyed], bend: -45deg),
)

Only present windows are laid out or shown as tabs. An absent window keeps its model state
and returns to it. A gone window is forgotten by the model, focus history and placement.
]

== Splits

#together[
=== Life cycle

#machine(
  state((0, 0), [no split], <none>, initial: true),
  state((1, 0), [picker open], <pick>),
  state((2, 0), [side by side], <side>),
  state((2, 1), [stacked], <stack>),
  go(<none>, <pick>, [⌥⇧B or ⌥⇧V], bend: 14deg),
  go(<pick>, <none>, [dismissed], bend: 14deg),
  go(<pick>, <side>, [picked (B)]),
  go(<pick>, <stack>, [picked (V)]),
  go(<side>, <stack>, [⌥⇧V], bend: 20deg),
  go(<stack>, <side>, [⌥⇧B], bend: 20deg),
  go(<side>, <none>, [⌥⇧B, float,\ close], bend: -45deg),
  go(<stack>, <none>, [⌥⇧V, float, close], bend: 30deg),
)

- A split is exactly two different windows with a ratio from 0.1 to 0.9; the initialiser and
  the decoder refuse anything else.
- A window is in at most one split: a new split removes its windows from old ones.
- "Picker open" is not stored. It is the menu's own tracking loop. If a window closes while
  it is open, picking it does nothing.
- Within a split, ⌥⇧H and ⌥⇧L swap the halves, and ⌥R moves the divider.
- While a half is out of sight, the divider stays put, and ⌥⇧B and ⌥⇧V offer a new split.
]

#together[
=== Bringing a split forward

Both halves share the screen with every other tab, so focusing one must also raise the other.

#machine(
  state((0, 0), [nothing\ raised], <none>, initial: true),
  state((1, 0), [split S\ raised], <raised>),
  go(<none>, <raised>, [focus enters S:\ focus other half, then back], bend: 25deg),
  go(<raised>, <none>, [focus leaves splits], bend: 25deg),
  loop(<raised>, [focus stays in S:\ do nothing], angle: 0deg),
)

Without the _raised_ state, the focus changes made here would raise the split again, forever.
]

== Input and output

#together[
=== Focus

`Tabs/FocusHistory.swift`. macOS reports the old focus for a moment after rifo asks for a new
one.

#machine(
  state((0, 0), [settled], <settled>, initial: true),
  state((1, 0), [awaiting\ macOS], <await>),
  go(<settled>, <await>, [rifo focuses a window], bend: 25deg),
  go(<await>, <settled>, [report matches, 0.5 s pass,\ or window closed], bend: 25deg),
  loop(<await>, [other report:\ ignored], angle: 0deg),
  loop(<settled>, [report: update\ current, previous], angle: 180deg),
)

`previous`, which ⌥Tab returns to, changes only when `last` changes, and `last` never becomes
empty just because nothing has focus.
]

#together[
=== Placing a window

`Layout/Placement.swift`, per window. "Matches" means within 2 pt.

#machine(
  state((0, 0), [untried], <clean>, initial: true),
  state((1, 0), [asked once], <once>),
  state((2, 0), [asked twice], <twice>),
  state((2, 1), [refused T\ at frame F], <refused>),
  go(<clean>, <once>, [off T: move], bend: 20deg),
  go(<once>, <clean>, [matches T], bend: 20deg),
  loop(<once>, [within 0.5 s: wait]),
  go(<once>, <twice>, [still off:\ move again]),
  go(<twice>, <refused>, [still off\ after 0.5 s]),
  loop(<refused>, [still at F: leave it], angle: -90deg),
  go(<refused>, <once>, [moved from F,\ or new target], bend: 20deg),
  go(<refused>, <clean>, [key press or\ display change], bend: 40deg),
)

A window that matches its target goes back to _untried_ from any state. After asking for a
move, `TabController` looks again 0.5 s later, because an app that ignores a move sends no
event.
]

#together[
=== Resize mode

#machine(
  state((0, 0), [normal], <normal>, initial: true),
  state((1, 0), [resize mode:\ H J K L held], <resize>),
  go(<normal>, <resize>, [⌥R], bend: 25deg),
  go(<resize>, <normal>, [Enter, Esc, ⌥R, split picker,\ reload config, full screen,\ space change, or 8 s idle], bend: 25deg),
  loop(<resize>, [H J K L that resizes:\ restart the 8 s], angle: 0deg),
)

In resize mode the plain letters are taken from every app, so the bar shows *Resize*, and the
mode ends by itself when left alone. `TabController` owns the mode and `HotKeyCenter` follows
it, so `rifo resize` behaves like the key.
]

#together[
=== Debug logging

#machine(
  state((0, 0), [quiet], <quiet>, initial: true),
  state((1, 0), [verbose], <verbose>),
  go(<quiet>, <verbose>, [`rifo debug-log`], bend: 25deg),
  go(<verbose>, <quiet>, [`rifo debug-log`], bend: 25deg),
)

The state is kept in user defaults, so it survives the crash or restart being investigated.
]

#together[
== Findings

Drawing the machines exposed four weaknesses. All are fixed; the diagrams above show the
behaviour now.

#table(
  columns: (auto, 1fr, 1fr),
  inset: 6pt,
  stroke: 0.5pt + gray,
  [], [*Weakness*], [*Fix*],
  [*F1*],
  [After a reboot or a new login, window ids start over, so saved splits and floating flags
    could land on other windows.],
  [The saved file records the boot and login session, and is ignored in any other.],
  [*F2*],
  [An app that did not answer within about 5 s of launching was never watched.],
  [It is tried again when the app is activated and on every space change.],
  [*F3*],
  [A second look 1/60 s after a move could mark a merely slow app as refusing.],
  [A window has 0.5 s to move and is asked twice before it counts as refusing.],
  [*F4*],
  [Resize mode had no timeout, so H J K L could stay taken.],
  [It ends after 8 s without a key that resizes, and ⌥R again leaves it.],
)
]



= An ergonomic keymap <ergonomic>

A second set, designed from ergonomics research, is below. It moves the busiest actions onto
the strongest fingers, but it changes most of the i3 keys, so it is not the default. Using it
means a `bind` line for each in `~/.config/rifo/config`. It was designed when
AeroSpace still provided workspaces; rifo has none now, so its workspace keys would go to
tabs 1–9 instead.

== Cheat sheet

#table(
  columns: (auto, 1fr, auto),
  inset: 6pt,
  stroke: 0.5pt + gray,
  table.header([*Keys*], [*Action*], [*Owner*]),
  [`⌥J` / `⌥K`], [Previous / next tab; at either end, on to the next screen], [rifo],
  [`⌥⇧J` / `⌥⇧K`], [Move the tab left / right], [rifo],
  [`⌥H` / `⌥L`], [Previous / next screen], [AeroSpace],
  [`⌥⇧H` / `⌥⇧L`], [Move the workspace to the previous / next screen], [AeroSpace],
  [`⌥Tab`], [Back to the last window, on any workspace or screen; again to return], [rifo],
  [`⌥A` `⌥S` `⌥D` `⌥F` `⌥G`], [Workspace 1–5], [AeroSpace],
  [`⌥⇧A` … `⌥⇧G`], [Move the window to workspace 1–5], [AeroSpace],
  [`⌥1` … `⌥0` / `⌥⇧1` … `⌥⇧0`], [Workspace 1–10 / move the window there], [AeroSpace],
  [`⌥B`], [Split side by side (pick the window); on a split: side by side, or undo], [rifo],
  [`⌥V`], [Split stacked (pick the window); on a split: stacked, or undo], [rifo],
  [`⌥Enter`], [New terminal window], [AeroSpace],
  [`⌥W`], [Close the window], [AeroSpace],
  [`⌥M`], [Fill the screen, covering the tab bar], [AeroSpace],
  [`⌥R`], [Adjust mode for rare actions (below)], [AeroSpace],
)

In adjust mode: `H` `J` `K` `L` resize, `F` floats the window, `R` resets the layout to
tabs, `C` reloads the config, and `Esc` or `Enter` leaves.

Five rules generate all of it:

+ *⌥ goes, ⌥⇧ carries.* The same key with Shift takes the window (or workspace) along.
+ *Inner keys step, outer keys jump.* `J` `K` move one tab; `H` `L` around them move one screen. Left keys go left, right keys go right.
+ *The left home row is places.* `A` to `G` are workspaces 1 to 5.
+ *A split key undoes itself.* Press `⌥B` or `⌥V` again on the same split to undo it.
+ *Rare things live behind `⌥R`.* They need no chord of their own.

== Why these keys

The research on shortcut chords specifically is thin; most layout guidance is practitioner
consensus. These are the parts with evidence behind them, and what follows from each.

*Fingers are not equal.* In keystroke studies the index finger is fastest and most
accurate, followed by the middle, little and ring fingers, and the ring and little fingers
are more variable (#link("https://sites.pitt.edu/~msrc/publications/2001/li_140.html")[Li et al.]).
Peak key force is lowest on the ring finger
(#link("https://pubmed.ncbi.nlm.nih.gov/8976628/")[PubMed 8976628]).
→ The most frequent action, changing tab, is on `J` and `K`: the index and middle fingers,
resting on the home row, with no reach.

*More fingers at once cost more.* Pressing with several fingers produces far less force
than the fingers alone: the deficit is about 13% for one finger, 38% for two and over 50% for
three or four (#link("https://pmc.ncbi.nlm.nih.gov/articles/PMC2851460")[PMC2851460]).
→ Frequent actions are two-key chords. Three-key chords (with Shift) are kept for less
frequent ones: moving tabs, windows and workspaces.

*Hold modifiers with the thumb, not the pinky.* Pinky strain is its own kind of RSI, and
holding modifiers with the pinky is a common cause
(#link("https://www.math.ucdavis.edu/~greg/pinky-rsi.html")[Kuperberg],
#link("https://cmdcolin.github.io/posts/2022-07-08-pinky")[cmdcolin]). Thumb-held modifiers are the
basis of ergonomic layouts such as Miryoku (#link("https://github.com/OneDeadKey/arsenik")[Arsenik]).
→ Option sits beside Command under each thumb. Control, a pinky key on Mac keyboards, is
never used.

*Opposite hands.* Touch typing teaches holding Shift with the hand opposite the letter, to
avoid contorting one hand and to share the load between both
(#link("https://www.universalclass.com/articles/self-help/typewriting-and-keyboarding-shift-keys.htm")[UniversalClass],
#link("https://hackaday.com/2025/02/13/tiny-typing-tutor-tuts-at-your-incorrect-shift-usage")[Hackaday]).
→ Navigation is on the right hand, for the left thumb on left Option. Workspaces and window
actions are on the left hand, for the right thumb on right Option.

*Left means left.* Responses are fastest when the layout of the controls matches the layout
of what they act on: stimulus–response compatibility
(#link("https://en.wikipedia.org/wiki/Stimulus%E2%80%93response_compatibility")[Fitts & Seeger 1953],
#link("https://www2.psychology.uiowa.edu/faculty/mordkoff/InfoProc/pdfs/Fitts%20&%20Deininger%201954.pdf")[Fitts & Deininger 1954],
#link("https://www.nngroup.com/articles/natural-mappings/")[NN/g on natural mappings]).
→ The strip runs left to right, so the left key of each pair (`J`, `H`) goes left, and the
right key (`K`, `L`) goes right. That is why `J` is the \*previous\* tab here, unlike vim.

*Leave macOS alone.* Apple asks apps not to repurpose standard Command shortcuts
(#link("https://developer.apple.com/design/human-interface-guidelines/keyboards.md")[HIG: Keyboards]).
Option with `E`, `I`, `N`, `U` or #raw("`") types accents as dead keys
(#link("https://support.apple.com/guide/mac-help/mh27474")[Apple], #link("https://kb.iu.edu/d/anhf")[IU]),
so binding them would take accent typing away.
→ No Command keys, and none of the dead keys. `W` closes a window as `⌘W` does.

*Frequent keys get the best positions.* Keyboard layout optimisers weigh each key's
effort by how often it is used (#link("https://mkweb.bcgsc.ca/carpalx?dvorak")[carpalx]); the same
idea assigns these keys. Estimated order for a tabbed workflow: changing tab, changing
workspace, moving a window, opening a terminal, closing a window, changing screen, then
splits, then everything else.
→ `⌥Tab` covers the most common pattern of all, flipping between two windows, in one press
however far apart they are. Rare actions go behind `⌥R`, a key sequence rather than a chord.

== Coming from the i3-style keys

#table(
  columns: (auto, 1fr, auto),
  inset: 6pt,
  stroke: 0.5pt + gray,
  table.header([*Action*], [*Before*], [*Now*]),
  [Previous / next tab], [`⌥H` / `⌥L`], [`⌥J` / `⌥K`],
  [Move tab], [`⌥⇧H` / `⌥⇧L`], [`⌥⇧J` / `⌥⇧K`],
  [Previous / next screen], [`⌥,` / `⌥.`], [`⌥H` / `⌥L`],
  [Move workspace to screen], [`⌥⇧,` / `⌥⇧.`], [`⌥⇧H` / `⌥⇧L`],
  [Split], [`⌥⇧B` / `⌥⇧V`], [`⌥B` / `⌥V`],
  [Undo a split], [`⌥⇧F`], [`⌥B` / `⌥V` again, or `⌥R` `R`],
  [Turn a split], [`⌥E`], [the other split key],
  [Close window], [`⌥Q`], [`⌥W`],
  [Fullscreen], [`⌥M`], [`⌥M`],
  [Float], [`⌥⇧Space`], [`⌥R` `F`],
  [Reload config], [`⌥⇧C`], [`⌥R` `C`],
  [Resize], [`⌥R`], [`⌥R` (now the adjust mode)],
)


= Development

== Project structure

#table(
  columns: (auto, 1fr),
  inset: 6pt,
  stroke: 0.5pt + gray,
  table.header([*Directory*], [*Description*]),
  [`Sources/Rifo/App/`], [Entry point, commands, single-instance lock, configuration],
  [`Sources/Rifo/Windows/`], [Accessibility and the window server: finding, watching, moving and focusing windows],
  [`Sources/Rifo/Layout/`], [Screens, splits, and when a window needs moving],
  [`Sources/Rifo/Tabs/`], [The tab model and its rules, focus history, saving, and grouping tabs per screen],
  [`Sources/Rifo/Controller/`], [Puts the model on screen: one extension per feature],
  [`Sources/Rifo/Strip/`], [The tab bars: glass panel, system tabs, app icons, sizes],
  [`Sources/Rifo/Settings/`], [The config file: defaults, key names, reading and checking],
  [`Sources/Rifo/System/`], [Global hotkeys, logging, crash reports],
  [`Sources/Rifo/Support/`], [Small extensions],
  [`Bundle/`], [The app's `Info.plist`, icon (`Rifo.icns`) and the leaf it is drawn from],
  [`Tests/RifoTests/`], [Tab model rules, focus history, saving, bar size, splits, placement, screens (Swift Testing)],
  [`dev`, `tools/`], [`./dev`, the one command for checking, testing, packaging, installing and reading crashes],
  [`.github/workflows/`], [CI on every push and pull request; packages the app on `master` and releases it on `v*` tags],
  [`docs/`], [This document, its Typst source, the logo and the example config],
)


== CI and releases

Every push and pull request runs `.github/workflows/ci.yml` on macOS 26: the size limits
in the coding standards (`tools/standards.py`), `swift format lint --strict`, a build
with warnings as errors, and the tests. Run `./dev check` before pushing to see the same
result locally.

Every push to `master` also packages `Rifo.app` as a download on the run. To release, tag the
commit: `git tag v0.0.1 && git push origin v0.0.1` publishes `Rifo.zip` as a GitHub release.
The app is signed ad hoc, so macOS asks to confirm opening it the first time.

CI cannot drive real windows: it catches build failures and broken logic, not behaviour that
only shows with live apps. Try those on a desktop before tagging.


== License

MIT, in `LICENSE`. Use it, change it, share it; keep the copyright notice.

