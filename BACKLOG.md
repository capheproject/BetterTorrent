# Backlog

## Fixed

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
