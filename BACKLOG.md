# Backlog

## Bugs

### Inspector tabs don't switch (Files, Peers, Trackers)
*Reported 2026-12-06 · not yet fixed*

**Steps:** select a downloading torrent, Inspector open, click Files, Peers or Trackers.

**What happens:** nothing. General stays selected and its content stays on screen
(seen with a torrent downloading at 20%).

**Suspects** (`Views/InspectorView.swift`):
- since the layout fix, the segmented picker sits *inside* the Inspector's `ScrollView`; the
  scroll view may be taking the click before the picker gets it;
- the `tab` state may be reset whenever the view is rebuilt: the list refreshes every second,
  so a click could register and then snap back to General;
- `.task(id:)` restarts polling on every tab change; check that it doesn't also reset `tab`.

**Fix ideas:** move the header and picker back outside the scroll view, giving them a fixed
height so the window-height bug can't return; keep the selected tab per torrent in the
model rather than in view state. Check with a test that clicks the picker, because the
offscreen snapshots only cover layout.

## Fixed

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

- Inspector content starts a little low under the toolbar in offscreen snapshots; check in
  the real window.
- Developer ID signing and notarisation, so downloaded copies open without right-click → Open.
- Show the `dn=` name from a magnet link while its metadata is being fetched.
