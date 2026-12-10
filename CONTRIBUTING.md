# Contributing to Gamut

Pull requests are welcome, **features included**. Gamut is a small app with a clear shape, so the
rules below are about keeping it that way, not about keeping people out.

## What we accept

- **Bug fixes**: crashes, regressions, wrong behavior, energy or memory problems.
- **Features**: new Home cards, new players or agent providers, dictation improvements, settings,
  polish. Small and focused is easiest to review; for something big, open an issue or a
  discussion first so we agree on the shape before you write it.
- **Docs and tests**.

What will be closed:

- Telemetry, analytics or any network call that is not opt-in and explained in the README's
  Privacy section.
- Features that need an account or a service that only you run.
- Screenshots or demo data that contain real chats, files, calendars or windows.
- Large rewrites that mix refactoring with behavior changes.

## Set up

Requires Swift 6 (Xcode or Command Line Tools) on macOS 14 or later.

```sh
git clone https://github.com/escaleirex/gamut.git
cd gamut
swift build
.build/debug/Gamut                 # run without bundling
swift test                         # with Command Line Tools only, see the README
swift format --in-place --recursive Sources Tests Package.swift
swift format lint --strict --recursive Sources Tests Package.swift
```

`Gamut preview <dir>` renders every screen with demo data to PNG files, so you can check a UI
change without music, agents or a notch. `AGENTS.md` describes the code layout and conventions.

## Pull request rules

1. **One thing per PR.** Include everything that one change needs (code, tests, docs), and
   nothing else.
2. **Logic lives in `Sources/GamutCore`** and is covered by a test (Swift Testing, `@Test` and
   `#expect`). `Sources/Gamut` is only AppKit and SwiftUI.
3. **Show that it works.** Say how you checked it and what you saw. For UI changes attach before
   and after images from `Gamut preview` (demo data only); for motion, a short video or GIF.
   "Tests pass" is not enough on its own.
4. **Format and lint** with the commands above; a PR that fails `swift format lint --strict` is
   not reviewed yet.
5. **Add a line to `CHANGELOG.md`** under the next version, in the style of the entries there.
6. **Respect the product rules** in `AGENTS.md`: the island is invisible when nothing is
   playing and no panel is open, nothing polls while it is hidden, haptics only on open and
   close, nothing leaves the Mac without being listed in the README.
7. **Keep README claims true.** If you change what a feature does, update the README in the
   same PR.
8. **At most 5 open PRs per person.** A PR that conflicts with `main` and has no activity for
   14 days is closed; reopen it when you have rebased.

## Adding a Home card

The Home page is a grid of 3 columns by 2 rows; the user resizes cards by dragging their corner,
so a card has to adapt to the room it is given.

1. Add a case to `HomeWidget` in `Sources/GamutCore/HomeLayout.swift` (title, symbol,
   `defaultSize`).
2. Write the card in `Sources/Gamut/HomeView.swift` and add it to `HomeTileView.card`. Decide
   what it shows from `tile.columns` and `tile.rows`: small shows the essential, bigger shows
   more, never overflow.
3. Add a preview scene in `PreviewRenderer.swift` that shows it, check the PNG at 1×1, 2×1 and
   1×2, and update the snapshot reference with
   `Gamut preview-snapshots Tests/PreviewSnapshots.json --update` after reviewing the diff.
4. Extend `HomeLayoutTests` if you touched the placement rules.

## Using AI tools

Fine, and `AGENTS.md` and `CLAUDE.md` are there for them. You are still the author: you have run
the change, read every line and can explain it in review.

## Releases

Releases are built by the maintainer on a Mac (`scripts/bundle.sh <version>`) and uploaded to
GitHub releases. Please do not bump versions or tag in a PR.

## Forks and branding

Gamut is MIT licensed and a fork of [Spectrum](https://github.com/asykixd/spectrum). Forks should
use their own name and icon and say they are not the official Gamut.
