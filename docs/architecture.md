# Architecture

How rifo works, part by part. For the keys, see [Keymap](./keymap.md).

## Threads

| Thread | Runs | Why |
| :----- | :--- | :-- |
| Main | The tab bars, hotkeys, clicks, the split picker | AppKit only works on the main thread |
| Controller queue (`TabController.queue`) | Every AeroSpace command and all tab state | Calls block until AeroSpace answers; one serial queue keeps state consistent |
| Event thread (`AeroSpaceEvents`) | Reading AeroSpace's event stream | The stream blocks forever between events |

The controller queue never touches a view: it builds a snapshot (`ScreenTabs`) and hands it to
the main thread.

## Talking to AeroSpace

Rifo uses the socket protocol from the *Socket protocol* section of AeroSpace's guide, the same
one the `aerospace` command uses (`AeroSpace/AeroSpaceSocket.swift`).

1. Connect to `/tmp/bobko.aerospace-$USER.sock`.
2. Handshake: send the protocol version (`1`) as a 4-byte little-endian integer; the server
   answers with its own.
3. Every message after that is a 4-byte little-endian length followed by that many bytes of
   JSON. A request is `{"args": [...], "stdin": "", "windowId": null, "workspace": null}`; the
   answer carries `exitCode` and `stdout`.

One connection stays open for all commands. If a request fails, the connection is reopened and
the request tried once more, which covers AeroSpace restarting. Answers time out after 2
seconds, so a hung AeroSpace cannot freeze rifo. Writes use `SO_NOSIGPIPE`, so a closed
connection is an error rather than a crash.

A second connection runs `subscribe` for `focus-changed`, `focused-monitor-changed`,
`focused-workspace-changed`, `window-detected` and `binding-triggered`. Any event schedules a
refresh. One key press sends several events, so refreshes wait one display frame (1/60 s) and
fold together. When the stream ends, it is reopened after 2 seconds.

`focus-changed` names the newly focused window, so a refresh triggered by events asks AeroSpace
only for the window list. When no event reported a change and the last focused window still
exists, rifo keeps it. Rifo asks for focus separately only after its own commands, or when the
focused window has gone. Each request costs about 10 ms, so this halves an event refresh.

The tab bar redraws only when what it shows has changed. Most refreshes change nothing, and a
redraw costs a few milliseconds on the main thread.

Compared with starting the `aerospace` command twice per refresh (about 35 ms), the socket takes
about 9 ms and starts no processes.

### The window list

`list-windows --all` is asked for these fields, separated by tab characters
(`AeroSpace/AeroSpace.swift`):

```
window-id  window-layout  workspace-is-focused  workspace-is-visible
monitor-appkit-nsscreen-screens-id  app-bundle-id  app-name  window-title
```

A tab cannot appear in an app name. The window title is free text and goes last, where the
parser keeps any extra separators as part of it. Windows in macOS's own full screen,
minimised windows and windows of hidden apps have layouts rifo does not know, so they fail to
parse and are left out.

## Tabs

- **Grouping** (`Tabs/Tab.swift`): every window is its own tab, except that all tiled windows in
  a workspace form one split tab. AeroSpace does not say which container a window is in, so
  rifo allows one split per workspace.
- **Order** (`Tabs/TabOrder.swift`): AeroSpace hides the order of its tree (its window list is
  sorted by app name), so rifo keeps its own. Closed windows drop out, and new windows go right
  after the window that was focused before they opened. The order lives in memory.
- **Per screen** (`Tabs/ScreenTabs.swift`): visible workspaces are grouped by screen number.
  The selected tab is the focused window on the focused screen. On other screens it is the
  frontmost of that workspace's windows by z-order, since the accordion stacks them all in
  one frame and only the top one shows.

## The tab bars

`Strip/TabStrip.swift` makes one `StripPanel` per screen. AeroSpace's
`monitor-appkit-nsscreen-screens-id` is an index into `NSScreen.screens` counted from 1, which
matches each window to its bar. The bars are rebuilt when screens change.

Each `StripPanel` is:

- **A borderless, non-activating panel:** clicking a tab never takes focus from the window
  being switched to, and AeroSpace does not tile it.
- **At normal window level, on the desktop's space only:** macOS keeps it off the spaces of
  full-screen apps, and a window covering the band, such as a full-screen video, covers it.
- **Placed exactly:** `constrainFrameRect` is overridden, or AppKit would push it away from
  the menu bar.
- **A Liquid Glass capsule** (`NSGlassEffectView`, or `NSVisualEffectView` before macOS 26)
  holding an `NSSegmentedControl` with one segment per tab. AppKit draws the tabs, so they
  follow the system's look.
- **Click-through on the first click:** `acceptsFirstMouse` returns true, because the panel
  never becomes key.

AeroSpace's top gap (`gaps.outer.top`) must equal `StripStyle.height` (36 pt), so windows start
below the bar.

**Checking the fit.** The two numbers are set apart, and AeroSpace can lay windows out for a
screen that is no longer there for a while after a display change. So after each redraw
`TabStrip.checkFit` compares the top of the tiled windows on each screen with the bottom of
its bar (`Strip/BarFit.swift`). Floating windows and AeroSpace's fullscreen are left out. A
misfit seen on two refreshes in a row is logged once, with what to fix, to
`~/Library/Logs/rifo.log`; one alone is a relayout in progress.

**The bar's own height.** Inside a glass view the tabs are laid out with constraints, and the
segmented control's own 28 pt height would shrink the panel to 34 pt. The control gives up its
vertical hugging so the panel keeps `StripStyle.height`. `Tests/RifoTests/StripPanelTests`
builds a bar on every connected screen and fails if that height changes.

## Navigation

- **Next and previous** (`Controller/TabController+Navigation.swift`): inside a split, the keys
  first move between its halves. Otherwise they go to the next tab, entering a split on the
  side they came from. At the first or last tab, rifo tries `focus-monitor next` or `prev`;
  only when there is no screen that way does it wrap around the workspace. Screen order is
  AeroSpace's, so screens stacked above each other are crossed too.
- **Moving tabs:** only rifo's order changes, except inside a split, where AeroSpace moves the
  window. Moving does not wrap.
- **Back to the last window:** rifo records each settled focus change (`noteFocus`) and keeps
  the one before. `⌥Tab` focuses it, and AeroSpace switches workspace or screen as needed.

## Splits

`Controller/TabController+Split.swift` and `+Picker.swift`.

**The keys.** `⌥⇧B` and `⌥⇧V` do everything:

- **Outside a split:** open the picker, a menu dropped from the focused tab that lists the
  workspace's other non-floating windows with icons and titles.
- **On a split of the other orientation:** turn it.
- **On its own split:** undo it (flatten the workspace and go back to the accordion).

**Making a split.** AeroSpace's `join-with` only pairs neighbours in its tree, and the tree
order is hidden, so:

1. Flatten the workspace and set it to the accordion layout.
2. Swap the chosen window toward the front of the tree until it is first, then the focused
   window, so the two are neighbours.
3. `join-with right`, then set the new container to `h_tiles` or `v_tiles`.

**Halves in screen order.** While a split is focused, its halves are sorted by their positions
on screen (`CGWindowListCopyWindowInfo`, which needs no screen recording permission). Then the
tab keys move left to right, or top to bottom.

**Both halves in front.** The accordion keeps every window in one frame and relies on z-order,
so focusing one half would leave the other behind whatever was on top before. When focus
enters a split, rifo briefly focuses the other halves first, then returns. `raisedSplit` stops
the focus changes this causes from triggering it again.

## Keys and commands

- **Hotkeys** (`System/HotKeys.swift`): Carbon's `RegisterEventHotKey`, global and exclusive.
  `HotKeyCenter` passes itself to the Carbon callback as an unretained pointer, which stays
  valid because it lives as long as the event loop.
- **Commands from outside** (`App/Launch.swift`): `rifo <command>` posts a distributed
  notification that the running copy observes, then exits.
- **One copy at a time:** a `lockf` lock on `~/.cache/rifo.lock`. The file stays open for the
  life of the process, because closing it would release the lock.
