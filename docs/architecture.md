# Architecture

How rifo works, part by part. For the keys, see [Keymap](./keymap.md).

Rifo is a small window manager of its own: it finds every window through the macOS
Accessibility API, lays the tabbed ones out under a tab bar on each screen, and leaves floating
ones alone. It needs no other window manager.

## Threads

Everything runs on the main thread: the Accessibility observers deliver there, AppKit draws
there, and Carbon hotkeys arrive there. Every app's Accessibility element gets a 0.5 s messaging
timeout (`AX.messagingTimeout`), so a hung app can delay rifo for at most that long.

## Finding windows

`Windows/WindowWatcher.swift` watches every app with a regular activation policy:

- **Apps:** found at start, then through `NSWorkspace`'s launch and terminate notifications.
  An app that has only just launched may not answer the Accessibility API yet, so watching it
  is retried every 0.5 s, up to 10 times, and again when it is activated or the space
  changes.
- **Per app,** one `AXObserver` on the main run loop, for windows being created, focus moving,
  and the app being hidden or shown.
- **Per window,** notifications for it being destroyed, moved, resized, retitled, minimised
  and restored. A window whose destruction cannot be observed is not tracked, or it could
  stay a tab forever.
- **Only standard windows** (`AXStandardWindow`) are tracked. Dialogs, sheets and palettes are
  never touched.
- **Spaces:** the Accessibility API only lists windows on spaces that are showing, so every
  space change scans all apps again.

Accessibility windows are matched to window-server windows with `_AXUIElementGetWindow`
(`Windows/AX.swift`). It is not in the public SDK, but every macOS window manager relies on it,
and there is no other way to make the match.

## Structure

Every rule about tabs lives in one plain value, `TabModel` (`Tabs/TabModel.swift`): the tab
order, splits, and which windows float, fill their screen or wait in the scratchpad, and each
tab's screen. Its state can only change through its methods, and each method keeps the model's
invariants: a window in a split is not floating and is in no other split, a scratchpad window
floats, and saved frames belong to floating windows. It holds no windows, so it is tested
without apps (`Tests/RifoTests/TabModelTests.swift`), and it is what rifo saves.

`TabController` puts the model on screen. It reads the world, asks the model to change, and
acts on windows. Its parts, one job each:

| Part | Job |
| :--- | :-- |
| `Windows/WindowRegistry.swift` | The windows followed now, with their apps and titles |
| `Tabs/FocusHistory.swift` | Current focus, the window before it for `⌥Tab`, and focus rifo has just asked for |
| `Controller/RestoreWait.swift` | Remembered windows still being found after a restart |
| `Layout/Placement.swift` | When a window needs moving, and when it refuses |
| `Controller/TabController+*.swift` | One extension per feature: layout, navigation, splits, the picker, floating, screens, scratchpad, app keys, saving |

Dependencies run one way: `Windows` and `Layout` know nothing of tabs, `Tabs` builds on them,
`Strip` draws `Tabs`, and `Controller` uses all of them.

## Refreshing

Any event schedules a refresh. Apps send bursts of events, so refreshes wait one display frame
(1/60 s) and fold together. A refresh (`TabController.refresh`):

1. Reads the screens (`Layout/Display.swift`), the window server's list of windows on the
   current space in front-to-back order (`Windows/WindowServer.swift`), and the focused
   window.
2. Gives each new tab the screen it is on, and gives tabs whose screen went away the screen
   macOS moved them to.
3. Brings the tab order in line with the windows that exist.
4. Lays out the windows (below), brings a focused split's other half forward, and redraws the
   bars if anything they show changed.

**Present windows.** The window server lists exactly the windows on the current space that are
not minimised and whose app is not hidden, including windows covered by other tabs. Only those
are laid out or shown as tabs. A minimised window keeps its place in the order and comes back
to it.

## Layout

`Controller/TabController+Layout.swift`, with the geometry in `Layout/`.

- **The tab area** of a screen is its visible frame (below the menu bar, clear of the Dock)
  minus `StripStyle.height` at the top, in CoreGraphics coordinates (origin at the top left of
  the primary screen). Rifo works this out from `NSScreen` on every refresh, so a display
  change can never leave windows laid out for the old screen.
- **A tab** fills the area. Every tab on a screen shares that frame, and the one in front is
  the one showing.
- **A split** (`Layout/Split.swift`) divides the area between its two windows at its ratio:
  left and right, or top and bottom.
- **Filled** (`⌥M`): the window takes the whole area, over everything else on that screen,
  until `⌥M` again. A floating window goes back to where it was.
- **Floating windows** are never moved, except by `⌥M` and by `⌥⇧Space` shrinking a window as
  it leaves the tabs. Apps in the `floatingApps` setting and windows that cannot be resized always
  float.

**Windows that refuse a size** (`Layout/Placement.swift`). Some apps round their size, such as
terminals to whole character cells. Rifo moves a window when it is more than 2 pt from where its
tab puts it. It then gives the app 0.5 s, and looks again itself, since an app that ignores a
move sends no event. A window still off is asked once more, and after that the frame counts as
refused and is left alone, so rifo never fights the app. If the window then moves anywhere
else, such as being dragged away, it is put back. Every key press and display change clears
these refusals and asks again.

**Native full screen.** A window in macOS's own full screen has a space of its own; rifo never
lays it out, and the tab bars stay off that space.

## Tabs

- **Grouping** (`Tabs/Tab.swift`): every window is its own tab, except that a split's two
  windows share one, in the split's own order, at the place of whichever comes first.
- **Order** (`Tabs/TabOrder.swift`): one order across all screens. Closed windows drop out, and
  new windows go right after the window that was focused before they opened. A window coming
  back from floating goes after the one focused before it.
- **Per screen** (`Tabs/ScreenTabs.swift`): tabs are grouped by the screen they were given. The
  selected tab is the focused window if it is on that screen, otherwise the frontmost.

## Scratchpad

`Controller/TabController+Scratchpad.swift`, after i3's. `⌥⇧-` floats the window and minimises
it into the scratchpad list. `⌥-` shows the oldest one centred on the focused screen and moves
it to the end of the list, so after hiding it again the next press shows the next window. If
a scratchpad window is already showing, `⌥-` hides it when it has focus and focuses it
otherwise. Floating a scratchpad window back into the tabs takes it out of the scratchpad.

Hidden windows are minimised rather than moved off screen, as AeroSpace does with its
workspaces: if rifo stops, they are in the Dock, not stranded where nothing can reach them.

## Remembering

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
windows that never came back is dropped. A remembered window keeps whether it floats, rather
than the rules for new windows deciding again.

## The tab bars

`Strip/TabStrip.swift` makes one `StripPanel` per screen, keyed by its index in
`NSScreen.screens` counted from 1. The bars are rebuilt when screens change.

Each `StripPanel` is:

- **A borderless, non-activating panel:** clicking a tab never takes focus from the window
  being switched to, and it is not a standard window, so rifo never makes a tab of it.
- **At normal window level, on the desktop's space only:** macOS keeps it off the spaces of
  full-screen apps, and a window covering the band, such as a filled window, covers it.
- **Placed exactly:** `constrainFrameRect` is overridden, or AppKit would push it away from
  the menu bar.
- **A Liquid Glass capsule** (`NSGlassEffectView`, or `NSVisualEffectView` before macOS 26)
  holding an `NSSegmentedControl` with one segment per tab. AppKit draws the tabs, so they
  follow the system's look.
- **Click-through on the first click:** `acceptsFirstMouse` returns true, because the panel
  never becomes key.
- **A mode label** (`Strip/StripContent.swift`): while resize mode is on, **Resize** shows at
  the right of every bar, in the accent colour, because its keys take plain letters from every
  app. The tabs and the label are laid out by hand, not with constraints.

**The bar's own height.** `StripContent` is constrained inside the glass view while `StripControl`
and `modeLabel` are laid out manually, so the segmented control's own 28 pt height cannot shrink
the panel to 34 pt; the control also gives up its vertical hugging so the panel keeps
`StripStyle.height`. `Tests/RifoTests/StripPanelTests` builds a bar on every connected screen,
with and without the mode label, and fails if that height changes.

## Navigation

- **Next and previous** (`Controller/TabController+Navigation.swift`): inside a split, the keys
  first move between its halves. Otherwise they go to the next tab, entering a split on the
  side they came from. At the first or last tab, focus goes on to the next screen that has
  tabs; only when there is none does it wrap around. Screens are ordered left to right, then
  top to bottom. From a floating window, the keys start at the tab showing.
- **Moving tabs:** only rifo's order changes; inside a split, the halves swap. Moving does not
  wrap.
- **Back to the last window:** `FocusHistory` keeps the window focused before the current one.
  `⌥Tab` focuses it, on any screen. A window that closes is forgotten there too.
- **Focusing a window** (`AXWindow.focus`): mark it main, raise it, then activate its app.

## Splits

`Controller/TabController+Split.swift` and `+Picker.swift`.

**The keys.** `⌥⇧B` and `⌥⇧V` do everything:

- **Outside a split:** open the picker, a menu dropped from the focused tab that lists the
  screen's other tabs with icons and titles.
- **On a split of the other orientation:** turn it.
- **On its own split:** undo it.

**Making a split** puts the chosen window with the focused one, takes it out of any split it
was in, and moves its tab right after the focused one.

**Resizing.** `⌥R` holds `H` `J` `K` `L`, `Enter` and `Esc` until `Enter`, `Esc`, `⌥R` again
or 8 s without a resize key. In a split,
they move the divider by 50 pt, never leaving either half under a tenth of the area; on a
floating window, they move its right or bottom edge.

**Both halves in front.** Every tab shares one frame and relies on z-order, so focusing one
half would leave the other behind whatever was on top before. When focus enters a split, rifo
focuses the other half first, then returns. `raisedSplit` stops the focus changes this causes
from triggering it again.

## Settings

`Settings/Settings.swift` holds everything a person may want different, with defaults that
work on any Mac; `App/Config.swift` holds only rifo's own constants. `SettingsFile` reads
`~/.config/rifo/config`, one setting per line after i3's, and `ConfigLine` splits each line
into words with shell-like quotes and `#` comments, so no library is needed. A wrong line is
reported with its number and changes nothing, so a typo never leaves rifo without its keys.
`KeyChord` turns names such as `alt-shift-h` into Carbon key codes; `bind` lines change the
defaults one key at a time, and a main key without a modifier is refused, since it could no
longer be typed. `reload-config` reads the file again and binds the keys afresh.
`docs/config.example` is tested to parse to exactly the defaults.

## Diagnostics

| Part | What it records |
| :--- | :-------------- |
| `System/Log.swift` | Levelled lines in `~/Library/Logs/rifo.log`, rotated at 1 MB. Debug lines only while `rifo debug-log` is on, remembered across restarts |
| `System/CrashReporter.swift` | On a fatal signal, the stack trace into the log, then the signal again, so macOS still writes its report. Only async-signal-safe calls in the handler |
| `System/SessionMarker.swift` | A file that exists while rifo runs; found at start, the last run did not quit, and the log says so |
| `Controller/TabController+Diagnostics.swift` | `rifo dump`: screens, order, splits and every window's state |

The launch agent sends stderr to the same file, so the Swift runtime's own message, such as
which exclusivity rule was broken, sits next to the trace. `./dev install` keeps the build's debug
symbols in `~/Library/Application Support/Rifo/rifo.dSYM`, and `./dev crash` uses
them to show file and line numbers. A stack overflow is caught only on the main thread, which
is the only one rifo uses.

## Keys and commands

- **Hotkeys** (`System/HotKeys.swift`): Carbon's `RegisterEventHotKey`, global and exclusive.
  `HotKeyCenter` passes itself to the Carbon callback as an unretained pointer, which stays
  valid because it lives as long as the event loop. Resize mode's plain-letter keys are
  registered only while it is on. The controller owns the mode, so `rifo resize` from a script
  turns the keys on as the hotkey does.
- **Commands from outside** (`App/Launch.swift`): `rifo <command>` posts a distributed
  notification that the running copy observes, then exits.
- **One copy at a time:** a `lockf` lock on `~/.cache/rifo.lock`. The file stays open for the
  life of the process, because closing it would release the lock.

## Installing and permission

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
