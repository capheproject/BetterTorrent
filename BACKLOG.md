# Backlog

## Fixed

### Inspector tabs didn't switch (Files, Peers, Trackers)
*Reported 2026-12-06 · fixed in 0.2.1*

Cause: since the layout fix in 0.1.0 the tab picker sat inside the Inspector's scroll view,
and the scroll view's content container covered it, so clicks never reached the tabs. The
name and tabs now sit above a scroll view that holds only the tab's content; the header's
height is bounded, so the window-height bug can't return. This also removed the extra gap
above the Inspector's title.

`BetterTorrent --ui-test [folder]` clicks each tab with real mouse events in an offscreen
window, replays the engine's once-a-second updates, and fails if a tab doesn't switch or
switches back.

### Choose your own accent colour (same as BetterFinder)
*Requested and done 2026-12-06*

Settings → General → Accent color: BetterTorrent's green (default), BetterFinder's nine
presets, or any colour from the colour picker. The window tint, progress bars and Downloading
status follow it straight away, and the app icon is redrawn in the accent (Dock straight
away; the .app's icon too, so Finder shows it after quitting). Custom colours are darkened
or lifted just enough to stay readable in light and dark mode. If the accent is blue,
Seeding turns green so the two never look the same. `--snapshot` renders the showcase in
four accents and the icon in every preset.

### Main list went blank with the Inspector open on a magnet that had no metadata yet
*Reported and fixed 2026-12-06 (v0.1.0)*

The Inspector's content asked for more height than the window had (header and tabs outside
the scroll view, long hash strings wrapping line by line), so SwiftUI pushed every column up.
Now the whole Inspector is one scroll view pinned to the window's height, long values
truncate in the middle with the full text in a tooltip, and a magnet without metadata shows
as "Magnet link 63ec4465…" instead of its raw hash.

Checked with `BetterTorrent --snapshot <folder>`: the case is rendered at the smallest window
(720×420 plus toolbar), medium and large sizes, and through live resizes in both directions;
it fails if the window ends up a different size than asked. In narrow lists the row now
shows just the name (status label as a tooltip) so names never get squeezed away.

## Ideas

- Developer ID signing and notarisation, so downloaded copies open without right-click → Open.
- Show the `dn=` name from a magnet link while its metadata is being fetched.
