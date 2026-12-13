# Keymap

Rifo's default keys follow i3, as people coming from it already know them. Every key uses
Option (⌥).

## Default keys

| Keys | Action |
| --- | --- |
| `⌥H` / `⌥L` | Previous / next tab; at either end, on to the next screen |
| `⌥⇧H` / `⌥⇧L` | Move the tab left / right; in a split, swap its halves |
| `⌥1` … `⌥9` | Tab 1–9 on this screen |
| `⌥Tab` | Back to the last window, on any screen; again to return |
| `⌥⇧B` / `⌥⇧V` | Split side by side / stacked (pick the window); on a split, turn it or undo it |
| `⌥R` | Resize mode, shown as **Resize** in the tab bar: `H` `L` narrower / wider, `K` `J` shorter / taller, `Enter`, `Esc` or `⌥R` to leave; it also ends after 8 s without one of its keys. Moves a split's divider, or a floating window's edge |
| `⌥⇧Space` | Float the window, or put it back into the tabs |
| `⌥⇧-` | Send the window to the scratchpad: it floats and hides in the Dock |
| `⌥-` | Show a scratchpad window in the middle of the screen, or hide it again; with several, each press shows the next |
| `⌥M` | Fill the area below the tab bar, over everything else; again to undo |
| `⌥,` / `⌥.` | Previous / next screen |
| `⌥⇧,` / `⌥⇧.` | Move the tab to the previous / next screen |
| `⌥Enter` | New terminal window (Terminal unless the config says otherwise) |
| `⌥⇧C` | Read the config file again |
| `⌥Q` | Close the window |

There are no workspaces: macOS's own spaces, and its full screen, work as usual.

## An ergonomic alternative

A second set, designed from ergonomics research, is below. It moves the busiest actions onto
the strongest fingers, but it changes most of the i3 keys, so it is not the default. Using it
means a `bind` line for each in `~/.config/rifo/config`. It was designed when
AeroSpace still provided workspaces; rifo has none now, so its workspace keys would go to
tabs 1–9 instead.

### Cheat sheet

| Keys | Action | Owner |
| --- | --- | --- |
| `⌥J` / `⌥K` | Previous / next tab; at either end, on to the next screen | rifo |
| `⌥⇧J` / `⌥⇧K` | Move the tab left / right | rifo |
| `⌥H` / `⌥L` | Previous / next screen | AeroSpace |
| `⌥⇧H` / `⌥⇧L` | Move the workspace to the previous / next screen | AeroSpace |
| `⌥Tab` | Back to the last window, on any workspace or screen; again to return | rifo |
| `⌥A` `⌥S` `⌥D` `⌥F` `⌥G` | Workspace 1–5 | AeroSpace |
| `⌥⇧A` … `⌥⇧G` | Move the window to workspace 1–5 | AeroSpace |
| `⌥1` … `⌥0` / `⌥⇧1` … `⌥⇧0` | Workspace 1–10 / move the window there | AeroSpace |
| `⌥B` | Split side by side (pick the window); on a split: side by side, or undo | rifo |
| `⌥V` | Split stacked (pick the window); on a split: stacked, or undo | rifo |
| `⌥Enter` | New terminal window | AeroSpace |
| `⌥W` | Close the window | AeroSpace |
| `⌥M` | Fill the screen, covering the tab bar | AeroSpace |
| `⌥R` | Adjust mode for rare actions (below) | AeroSpace |

In adjust mode: `H` `J` `K` `L` resize, `F` floats the window, `R` resets the layout to
tabs, `C` reloads the config, and `Esc` or `Enter` leaves.

Five rules generate all of it:

1. **⌥ goes, ⌥⇧ carries.** The same key with Shift takes the window (or workspace) along.
2. **Inner keys step, outer keys jump.** `J` `K` move one tab; `H` `L` around them move one
   screen. Left keys go left, right keys go right.
3. **The left home row is places.** `A` to `G` are workspaces 1 to 5.
4. **A split key undoes itself.** Press `⌥B` or `⌥V` again on the same split to undo it.
5. **Rare things live behind `⌥R`.** They need no chord of their own.

### Why these keys

The research on shortcut chords specifically is thin; most layout guidance is practitioner
consensus. These are the parts with evidence behind them, and what follows from each.

**Fingers are not equal.** In keystroke studies the index finger is fastest and most
accurate, followed by the middle, little and ring fingers, and the ring and little fingers
are more variable ([Li et al.](https://sites.pitt.edu/~msrc/publications/2001/li_140.html)).
Peak key force is lowest on the ring finger
([PubMed 8976628](https://pubmed.ncbi.nlm.nih.gov/8976628/)).
→ The most frequent action, changing tab, is on `J` and `K`: the index and middle fingers,
resting on the home row, with no reach.

**More fingers at once cost more.** Pressing with several fingers produces far less force
than the fingers alone: the deficit is about 13% for one finger, 38% for two and over 50% for
three or four ([PMC2851460](https://pmc.ncbi.nlm.nih.gov/articles/PMC2851460)).
→ Frequent actions are two-key chords. Three-key chords (with Shift) are kept for less
frequent ones: moving tabs, windows and workspaces.

**Hold modifiers with the thumb, not the pinky.** Pinky strain is its own kind of RSI, and
holding modifiers with the pinky is a common cause
([Kuperberg](https://www.math.ucdavis.edu/~greg/pinky-rsi.html),
[cmdcolin](https://cmdcolin.github.io/posts/2022-07-08-pinky)). Thumb-held modifiers are the
basis of ergonomic layouts such as Miryoku ([Arsenik](https://github.com/OneDeadKey/arsenik)).
→ Option sits beside Command under each thumb. Control, a pinky key on Mac keyboards, is
never used.

**Opposite hands.** Touch typing teaches holding Shift with the hand opposite the letter, to
avoid contorting one hand and to share the load between both
([UniversalClass][shift-keys],
[Hackaday](https://hackaday.com/2025/02/13/tiny-typing-tutor-tuts-at-your-incorrect-shift-usage)).
→ Navigation is on the right hand, for the left thumb on left Option. Workspaces and window
actions are on the left hand, for the right thumb on right Option.

**Left means left.** Responses are fastest when the layout of the controls matches the layout
of what they act on: stimulus–response compatibility
([Fitts & Seeger 1953](https://en.wikipedia.org/wiki/Stimulus%E2%80%93response_compatibility),
[Fitts & Deininger 1954][fitts-deininger],
[NN/g on natural mappings](https://www.nngroup.com/articles/natural-mappings/)).
→ The strip runs left to right, so the left key of each pair (`J`, `H`) goes left, and the
right key (`K`, `L`) goes right. That is why `J` is the *previous* tab here, unlike vim.

**Leave macOS alone.** Apple asks apps not to repurpose standard Command shortcuts
([HIG: Keyboards](https://developer.apple.com/design/human-interface-guidelines/keyboards.md)).
Option with `E`, `I`, `N`, `U` or `` ` `` types accents as dead keys
([Apple](https://support.apple.com/guide/mac-help/mh27474), [IU](https://kb.iu.edu/d/anhf)),
so binding them would take accent typing away.
→ No Command keys, and none of the dead keys. `W` closes a window as `⌘W` does.

**Frequent keys get the best positions.** Keyboard layout optimisers weigh each key's
effort by how often it is used ([carpalx](https://mkweb.bcgsc.ca/carpalx?dvorak)); the same
idea assigns these keys. Estimated order for a tabbed workflow: changing tab, changing
workspace, moving a window, opening a terminal, closing a window, changing screen, then
splits, then everything else.
→ `⌥Tab` covers the most common pattern of all, flipping between two windows, in one press
however far apart they are. Rare actions go behind `⌥R`, a key sequence rather than a chord.

### Coming from the i3-style keys

| Action | Before | Now |
| --- | --- | --- |
| Previous / next tab | `⌥H` / `⌥L` | `⌥J` / `⌥K` |
| Move tab | `⌥⇧H` / `⌥⇧L` | `⌥⇧J` / `⌥⇧K` |
| Previous / next screen | `⌥,` / `⌥.` | `⌥H` / `⌥L` |
| Move workspace to screen | `⌥⇧,` / `⌥⇧.` | `⌥⇧H` / `⌥⇧L` |
| Split | `⌥⇧B` / `⌥⇧V` | `⌥B` / `⌥V` |
| Undo a split | `⌥⇧F` | `⌥B` / `⌥V` again, or `⌥R` `R` |
| Turn a split | `⌥E` | the other split key |
| Close window | `⌥Q` | `⌥W` |
| Fullscreen | `⌥M` | `⌥M` |
| Float | `⌥⇧Space` | `⌥R` `F` |
| Reload config | `⌥⇧C` | `⌥R` `C` |
| Resize | `⌥R` | `⌥R` (now the adjust mode) |

[shift-keys]:
    https://www.universalclass.com/articles/self-help/typewriting-and-keyboarding-shift-keys.htm
[fitts-deininger]:
    https://www2.psychology.uiowa.edu/faculty/mordkoff/InfoProc/pdfs/Fitts%20&%20Deininger%201954.pdf
