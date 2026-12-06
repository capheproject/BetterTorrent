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

## Features

### Choose your own accent colour (same as BetterFinder)
*Requested 2026-12-06 · not started*

Copy how BetterFinder does it (`capheproject/BetterFinder`):
- **Setting:** `accentHex` saved in UserDefaults, plus `Color(hex:)` and `NSColor(hex:)` /
  `hexString` helpers (`Model/Settings.swift`, `Model/Theme.swift`).
- **Settings → Appearance:** a row of preset swatches (Bloom #E8546A, Tangerine #F2884B,
  Sun #E0A82E, Fern #3FAE77, Lagoon #21A9B8, Ocean #3478F6, Iris #6E5CE6, Orchid #B05CD6,
  Graphite #7D7D85), each a 26pt circle with a ring on the selected one and its name as a
  tooltip, plus "Custom color" (`ColorPicker`, no opacity) (`Views/Panels.swift`,
  `AppearanceSettings`).
- **Applied app-wide:** `.tint(accent)` on the main window, and the accent wherever it
  marks selection or highlights.
- **App icon follows the accent** (`Services/AppIconController.swift` + `AppIconRenderer`):
  the Dock icon updates straight away and the .app gets a matching custom icon, debounced
  0.25s while dragging the colour picker. The default accent clears the custom icon.

For BetterTorrent:
- Add to General settings next to Appearance. The default stays BetterTorrent's green
  (#2E7D5B light / #4FB286 dark), so add it as the first preset.
- Replace the fixed `Color.btAccent` (8 uses: tint, progress bars, drop zone,
  Downloading/Fetching info status) with the chosen colour. Keep a light/dark pair for the
  default, and pick readable shades for custom colours.
- Seeding stays blue and Finished/Error keep their colours, so status stays readable. If
  the accent is close to the Seeding blue (Ocean), check the two still look different.
- Optional, as in BetterFinder: draw the droplet icon in the accent colour (needs
  `scripts/make-icon.swift` turned into a renderer the app can call). The Dock speed badge
  keeps working on a custom icon.
- Snapshot check: render the showcase in two or three accents.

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
