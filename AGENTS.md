# Gamut

Rules for any coding agent (Claude Code, Codex, Cursor, Copilot…) and for human contributors; `CLAUDE.md` imports this file. See also `CONTRIBUTING.md`.

macOS notch app combining two ideas: NotchNook-style now-playing music (Dynamic Island look)
and Lumio-style pixel office showing AI coding agents' live activity. Plus the NotchNook pages listed below (Home, Files, Clipboard).

## Product behavior (source of truth)
- Behaves like iPhone Dynamic Island: when no music is playing and the agents panel is closed, Gamut is invisible — nothing outside the hardware notch.
- Music playing → compact live activity on the notch ears; hover expands it.
- Agents are shown only on demand: double-tap ⌘ opens a panel with tabs: Home (weather, calendar, timer, system load), Playing (player + synced lyrics), Sessions, Files (drop shelf + AirDrop), Clipboard (history, pin, search, ⌘1–9 paste) and Usage. Home and Clipboard are NotchNook-style pages the user asked for; the pixel office is no longer a tab.

## Commands
- Format: `swift format --in-place --recursive Sources Tests Package.swift`
- Lint: `swift format lint --strict --recursive Sources Tests Package.swift`
- Build / run: `swift build`, `.build/debug/Gamut`
- UI check without music/agents: `.build/debug/Gamut preview <dir>` renders every mode to PNG
- README screenshots: render with `preview`, crop into `docs/screenshots/` (demo data only, never real sessions)
- App bundle: `scripts/bundle.sh <version>` → `dist/Gamut.app` + zip; icon: `scripts/make-icon.sh`
- Test: `swift test` (Swift Testing, `@Test` / `#expect`)
  - With Command Line Tools only (no Xcode), the Testing macro plugin isn't found by default:
    `swift test -Xswiftc -plugin-path -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing`

## Layout
- `Sources/GamutCore` — UI-free logic: hook events, `SessionStore`, `AgentSocket`, `HookInstaller`, `NowPlaying`, `DoubleTapDetector`, `NotchMode`, `NotchGeometry`, `Permission`, `TaskProgress`, `BossReport` + `UsageScanner` + `ModelPrice` (spend from transcripts). All tests target this.
- `Sources/Gamut` — AppKit/SwiftUI app: `main.swift` (CLI subcommands), `AppDelegate` (wiring, hover polling), monitors (`NowPlayingMonitor`, `AgentMonitor`, `ShortcutMonitor`, `BossMonitor`), `NotchModel` + `NotchLayout`, views (`NotchRootView`, `MusicViews`, `SignalView`, `PermissionView`, `AgentsPanelView`, `OfficeView`, `BossView`, `PixelArt`).
- `Tests/GamutCoreTests` — unit tests.

## Conventions
- Keep logic in `GamutCore` so it's testable without a window server.
- Agents are tracked via Claude Code hooks (stdin JSON: `session_id`, `hook_event_name`, `tool_name`, ...). `Gamut hook` forwards it over `~/Library/Application Support/Gamut/agent.sock`; it must stay silent on stdout and exit 0. The one exception: `PermissionRequest` waits up to `HookInstaller.permissionWait` for the island's answer and prints the decision JSON.
- Claude app chats come from its accessibility tree (`ClaudeChatMonitor`, `ClaudeChatSnapshot`); keep chats for 15 minutes after last seen.
- Sessions are grouped by `SessionGroups` (code / chats / AFK); the office has matching zones.
- `@State` and other SwiftUI macros fail to build with Command Line Tools only; keep view state in `NotchModel`.
- `ImageRenderer` (preview command) can't draw `ScrollView`, `Form` or `Menu`; those show blank or 🚫 in previews.
- Energy matters: no polling while the island is hidden, timers get `tolerance`, the Claude AX walk uses `AXUIElementCopyMultipleAttributeValues` and `ChatPollPolicy`. Measure with `top -pid` before/after perf changes.
- `ModelPrice` holds API list prices; update it when Anthropic's pricing changes.
- Haptics only on island open/close. The user explicitly does not want them on player controls or tab switches.
- Now playing uses Spotify / Music AppleScript. Don't use MediaRemote or inject code into Apple binaries to bypass its entitlement check.
- Permissions: users grant whatever is needed (Accessibility, Automation, media/private APIs like MediaRemote). Don't design around missing permissions; just request them.
- Not sandboxed / not App Store — private frameworks are acceptable.

## Home page
- The Home page is a grid of `HomeLayout.columns` × `HomeLayout.rows` (3 × 2). `HomeTile` carries the cells a card spans; placement, resizing and adding live in `HomeLayout` (GamutCore, tested), the cards in `HomeView`.
- A card decides what it shows from its `tile.columns` / `tile.rows`: small shows the essential, bigger adds more, nothing may overflow (each card is clipped to its frame).
- Saved layouts from before resizing used `tall`; keep decoding them (`HomeTile.init(from:)`).
- New card: `HomeWidget` case, `defaultSize`, card in `HomeTileView.card`, a scene in `PreviewRenderer`, then `Gamut preview-snapshots Tests/PreviewSnapshots.json --update` after looking at the images.

## Dictation
- Prompts in `Dictation` are generic: describe a behavior (keep the spoken language, keep foreign words and technical terms, write units in their usual short form), never list specific words or products. Specific words belong in the user's vocabulary setting (`dictationVocabulary`).
- Speech recognition mishears names as everyday words (Claude as cloud); the cleanup prompt tells the model to use context, and the vocabulary breaks ties. Whisper also gets the vocabulary as its `prompt`.
- Rewrite mode (`rewriteMode`: off / always / hotkey) uses `Dictation.rewritePrompt`; the plain cleanup stays the default.
- Hotkeys: a modifier alone (fn included), several modifiers, or a key with modifiers; fn counts in combinations except on keys macOS flags with fn itself (`DictationKey.modifiers(of:keyCode:)`).
- The speech and cleanup servers stop after `engineIdleSeconds` of quiet; the clock starts when a request ends. Measure memory with `ps -axo pid,rss,command | grep -i gamut` before and after.
- Test cleanup with `Gamut transcribe <16 kHz mono float32 .wav> [speech ids] [cleanup ids]` (`say -o x.wav --data-format=LEF32@16000 "…"` makes one).

## Releases and docs
- Build releases on this Mac: `scripts/bundle.sh <version>`, then `gh release create` or `gh release upload --clobber` with `dist/Gamut-<version>.zip` and `.dmg`. **Never run or dispatch GitHub Actions workflows** (`gh workflow run`) to build: the maintainer does not want to spend Actions minutes. Pushing to `main` and a `vX.Y.Z` tag is fine.
- Every user-visible change gets a `CHANGELOG.md` line under the version it ships in.
- The app updates itself from the latest GitHub release (`UpdateController`, looks for `Gamut-<version>.zip`).
- README screenshots and GIFs come from `Gamut preview` / `preview-gifs` with demo data; refresh them when the UI changes. Every README claim must match the code (the Usage tab shows subscription limits, not API cost; check before writing a number or a feature).

## Working style
- The maintainer writes Portuguese; answer in the language of the question, keep replies short and lead with the result. Code, comments, commits and docs are in English.
- Keep changes small: one concern, tests for new logic, no speculative options or abstractions. Fix the root cause in shared code and update every caller.
- Run `swift format lint --strict` and `swift test` before committing; commit messages are short and imperative ("Home: …", "Dictation: …").
- Before anything outward-facing or hard to undo (push, tag, release, deleting files, overwriting release assets) do exactly what was asked and no more; report what was and was not verified.
