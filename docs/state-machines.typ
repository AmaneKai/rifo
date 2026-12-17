// Build: typst compile docs/state-machines.typ
#import "@preview/basic-report:0.5.0": *
#import "@preview/fletcher:0.6.0" as fletcher: diagram, edge, node

#show: it => basic-report(
  doc-category: "Design Notes",
  doc-title: "Rifo's Implicit State Machines",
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

= About this document

Rifo has no type called "state machine", but much of its behaviour is one: a few stored values
that decide what the next event does. This document writes each of them down: where the state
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

= Life cycle

#together[
== The process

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
== Watching an app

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
== Refresh scheduling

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
== Restore after a restart

`Controller/RestoreWait.swift`, with the model loaded from `state.json`.

#machine(
  state((0, 0), [nothing to\ restore], <none>, initial: true),
  state((1, 0), [waiting\ (10 s)], <waiting>),
  state((2, 0), [done], <done>),
  go(<none>, <waiting>, [model loaded]),
  loop(<waiting>, [remembered window\ found]),
  go(<waiting>, <done>, [deadline: forget\ the missing]),
)

The file records the boot and login it was written in, and is ignored in any other: window
ids start over in each, so the saved ids would belong to other windows.

While waiting, a remembered window that has not appeared keeps its place in the order and in
its split, and a remembered window that does appear is not re-judged by the float rules.
]

= Windows

#together[
== Tabbed, floating, scratchpad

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
== Filling the screen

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
== On screen or not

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

= Splits

#together[
== Life cycle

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
]

#together[
== Bringing a split forward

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

= Input and output

#together[
== Focus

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
== Placing a window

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
== Resize mode

#machine(
  state((0, 0), [normal], <normal>, initial: true),
  state((1, 0), [resize mode:\ H J K L held], <resize>),
  go(<normal>, <resize>, [⌥R], bend: 25deg),
  go(<resize>, <normal>, [Enter, Esc, ⌥R, split picker,\ reload config, or 8 s idle], bend: 25deg),
  loop(<resize>, [H J K L: resize,\ restart the 8 s], angle: 0deg),
)

In resize mode the plain letters are taken from every app, so the bar shows *Resize*, and the
mode ends by itself when left alone. `TabController` owns the mode and `HotKeyCenter` follows
it, so `rifo resize` behaves like the key.
]

#together[
== Debug logging

#machine(
  state((0, 0), [quiet], <quiet>, initial: true),
  state((1, 0), [verbose], <verbose>),
  go(<quiet>, <verbose>, [`rifo debug-log`], bend: 25deg),
  go(<verbose>, <quiet>, [`rifo debug-log`], bend: 25deg),
)

The state is kept in user defaults, so it survives the crash or restart being investigated.
]

#together[
= Findings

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
  [It ends after 8 s without a resize key, and ⌥R again leaves it.],
)
]
