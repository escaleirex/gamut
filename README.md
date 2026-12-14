<div align="center">

<img src="docs/screenshots/icon.png" width="128" alt="Gamut icon">

# Gamut

**The Mac notch, turned into a Dynamic Island: your music, your T3 Code agents, your day and your clipboard, one hover away.**

[![Release](https://img.shields.io/github/v/release/escaleirex/gamut?style=flat-square)](https://github.com/escaleirex/gamut/releases/latest)
[![CI](https://img.shields.io/github/actions/workflow/status/escaleirex/gamut/ci.yml?branch=main&style=flat-square&label=CI)](https://github.com/escaleirex/gamut/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue?style=flat-square)](LICENSE)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-blue?style=flat-square&logo=apple)](#install)
[![Swift 6](https://img.shields.io/badge/Swift-6-orange?style=flat-square&logo=swift&logoColor=white)](Package.swift)

[**Download for Mac**](https://github.com/escaleirex/gamut/releases/latest) · [Install](#install) · [What it does](#what-it-does)

<img src="docs/gifs/tour.gif" width="840" alt="Gamut's pages: Home, Playing, Sessions, Files and Clipboard">

</div>

Gamut is a native macOS app, written in Swift and SwiftUI, that lives on the notch. Hover it, or
double-tap <kbd>⌘</kbd>, and it opens into a small control center. Close it and it shrinks back to
two numbers on the notch's ears: agents running, agents waiting for you.

It is a fork of [Spectrum](https://github.com/asykixd/spectrum) by asykixd (MIT), rebuilt around
**T3 Code**, **Cider** and a handful of everyday pages.

> The images and GIFs in this README are drawn by Gamut's own views from demo data, in a fake
> workspace (`Gamut preview-gifs`). No real chat, file, calendar or window is in them.

## What it does

### Pages

One hover opens the panel. Switch pages from the tab bar on top.

| | |
| --- | --- |
| **Home**: weather for where you are, your next meetings with a one-click **Join** for video calls, a timer with presets, live CPU and GPU charts, memory and battery. | <img src="docs/screenshots/page-home.png" alt="Home page"> |
| **Make it yours**: Home is a grid of cards. Press the grid button, drag a card onto another to move it, drag its corner to resize it, remove it with the minus, add more from the list: Weather, Calendar, Timer, System, Clock, Playing, Agents, Usage and Clipboard. A card shows more the more room you give it and hides what no longer fits. | <img src="docs/screenshots/page-home-custom.png" alt="A customized Home page"> |
| **Playing**: artwork, scrubber and controls, with the line being sung next to them. | <img src="docs/screenshots/page-playing.png" alt="Playing page with synced lyrics"> |
| **Up next and scrub**: with Cider or the Music app, the list button on the Playing page shows the queue and jumps to any track; drag the progress bar to scrub the song in Cider, Apple Music and Spotify. | <img src="docs/screenshots/page-music-queue.png" alt="Cider queue"> |
| **Pick music**: press the search button on the Playing page to search the service you pick in Settings (Cider, Apple Music or Spotify) and start a song, album, single or playlist, or choose from what you played lately. Cider has the full search and recents; the Music app searches your library; Spotify plays a pasted link or opens its own search. | <img src="docs/screenshots/page-music-browser.png" alt="Music browser"> |
| **Files**: drop files on the shelf, drag them out again anywhere, or send them with AirDrop. | <img src="docs/screenshots/page-files.png" alt="Files page"> |
| **Clipboard**: the last 30 things you copied. Search, pin, and paste one with <kbd>⌘1</kbd> to <kbd>⌘9</kbd>. Password managers and "concealed" copies are never stored. | <img src="docs/screenshots/page-clipboard.png" alt="Clipboard page"> |
| **Notes**: your macOS Notes, one hover away. The list on the left (create, rename, delete), the open note on the right in rich text: title, heading, bold, italic, underline, strikethrough and bullets, saved back to Notes as you type. Notes with pictures or tables open read-only. | <img src="docs/screenshots/page-notes.png" alt="Notes page"> |

### T3 Code, straight from the notch

Gamut talks to T3 Code directly, over its MCP server, instead of scraping the
terminal.

- Every thread from every connected computer, grouped by project, with what it is doing right
  now, the model and the reasoning effort.
- Read a thread, answer it, and change its model, reasoning or access without leaving what you
  were doing. Attach files and images to a reply.
- Start a new thread in any project.
- Works next to local **Claude Code**, **Codex**, **Cursor**, **GitHub Copilot** and
  **Antigravity** sessions, and **Claude app** chats.

<img src="docs/screenshots/agents-sessions.png" width="840" alt="Threads grouped by project">

<img src="docs/screenshots/agents-conversation.png" width="840" alt="Reading and answering a thread">

> **Connecting.** Choose **Full access** on T3's approval page. With less, T3 refuses to change a
> thread's model or reasoning and Gamut says so; the **Reconnect** button next to the message
> starts the sign-in again.

The **Usage** tab shows how much of each subscription's limits is left, the 5-hour and the weekly
window, and when they reset, as the provider last reported it with a reply.

<img src="docs/screenshots/agents-usage.png" width="840" alt="Usage">

### Music

<img src="docs/gifs/music.gif" width="544" alt="Compact live activity that expands into the player with synced lyrics">

- Invisible when idle. While music plays, a compact live activity shows the artwork and a waveform
  tinted by the cover.
- Hover the left half to open the Playing tab (the mini player when open-on-hover is off): title, every featured artist, progress, controls and the line being sung when
  [lrclib.net](https://lrclib.net) has synced lyrics. A two-finger swipe changes the track.
- **Cider** through its local REST API (paste its token in Settings), plus Spotify and Apple
  Music. Safari, Chrome and QuickTime are opt-in.

### Dictation with AI

Hold <kbd>Right ⌘</kbd>, talk, let go. The island opens, shows your words as you say them, a small
local model tidies them (punctuation and capitals) and they are typed into whatever
app has focus.

<img src="docs/gifs/dictation.gif" width="584" alt="Dictating: the words appear, then are cleaned up and typed">

Turn on **Rewrite** (like Google's Rambler) and the model also works out what you meant: it drops
the rambling and writes it clearly, in the language you spoke. Use it every time instead of the
plain tidy-up, or hold its own key (<kbd>Right ⌥</kbd> by default). Keys can be a modifier alone
(including <kbd>fn</kbd>), several together, or a key with modifiers, such as <kbd>fn ⌥ N</kbd>.

Speech recognition sometimes hears a name as an everyday word (Claude as "cloud"). Put the names
and terms you use in **Settings → Dictation → Vocabulary**; the cleanup model uses them and the
words around them to pick the right one, and keeps foreign words and units as you said them.

Speech and cleanup models run on your Mac, on loopback, only while you dictate. Nothing leaves
the machine. Pick the speech and cleanup models in **Settings → Dictation** (**Dictate with
Gamut** on); the engine (about 38 MB) and the models are downloaded the first time, and
[OpenWhispr](https://openwhispr.com) is not needed. Apple silicon only.

### Signals

While music plays, the island calls you when it matters: a waiting agent blinks a small warning on
the artwork; a finished task shows a checkmark for three seconds. Hover the warning to read what
the agent asks and allow or deny it from the island. Without music the island stays quiet; open
the panel with a double tap of ⌘.

<img src="docs/gifs/signals.gif" width="544" alt="Resting counts, a waiting agent, a finished task">

**Hide agent details** before you share your screen: alerts are suppressed and approvals go back
to the agent.

## Install

1. Download `Gamut-<version>.dmg` from the
   [latest release](https://github.com/escaleirex/gamut/releases/latest) and open it. (A `.zip` is
   attached too.)
2. Drag **Gamut** onto **Applications**.
3. Gamut is not notarized by Apple, so macOS says "Gamut was not opened" the
   first time. Either:
   - open **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next
     to Gamut (right after the first attempt), or
   - clear the quarantine flag once in Terminal:

     ```sh
     xattr -dr com.apple.quarantine /Applications/Gamut.app
     ```

4. Open Gamut. It has no Dock icon: hover the notch, or double-tap <kbd>⌘</kbd>.
5. Click the gear, then **Connect** T3 Code (choose Full access) and install the hooks for the
   agents you use.

Requires macOS 14 or later, Apple silicon or Intel. A Mac without a notch gets a floating pill.

**Updates** are automatic: Gamut checks GitHub releases at launch and every few hours, and when
the island is idle it downloads the new version, swaps itself in `/Applications` and reopens.
Turn it off, or check now, in **Settings → Updates**. (Releases are signed with a fixed certificate, so macOS keeps
Accessibility across updates; it is not an Apple Developer ID, so the first launch still needs the step above.)

<details>
<summary>Build from source</summary>

Requires Swift 6 (Xcode or Command Line Tools).

```sh
git clone https://github.com/escaleirex/gamut.git
cd gamut
scripts/bundle.sh 1.2.0      # dist/Gamut.app, Gamut-1.2.0.zip and Gamut-1.2.0.dmg
```

</details>

## Permissions

macOS asks the first time a feature needs one. Everything works without the ones you decline.

| Permission | Why |
| --- | --- |
| Location | The weather on the Home page. Only coordinates reach the forecast service ([Open-Meteo](https://open-meteo.com)), and the city name is looked up on your Mac |
| Calendars | The next meetings on the Home page. Read only, never leaves the Mac |
| Accessibility | The <kbd>⌘</kbd> double-tap and <kbd>Esc</kbd> everywhere, pasting a clip or dictated text, reading chats from the Claude app |
| Microphone | Dictation |
| Automation → Spotify / Music | The current track, play, pause, next, previous |
| Automation → Safari / Chrome / QuickTime | Playback from those, when enabled |
| Automation → Terminal | Starting Claude Code and focusing a session's tab |

Releases from 1.2.4 on are signed with a fixed certificate, so these stay granted across updates.

## Settings

The gear in the panel opens Settings, installs or removes the hooks and quits Gamut.

| Setting | Default |
| --- | --- |
| Launch at login | On |
| Update automatically from GitHub releases | On |
| Keep agent counts on the resting island | On |
| Open the panel when hovering the island | On |
| Panel shortcut | Double-tap ⌘ |
| Show music while it plays / synced lyrics | On |
| Playback from browsers and QuickTime | Off |
| Real audio for the waveform (macOS 14.2+) | Off |
| Show T3 Code threads | On |
| Blink when an agent needs permission or an answer | On |
| Allow or deny permission requests from the island | On |
| Flash a checkmark when a task finishes | On |
| Trackpad haptics | On |
| Remember what I copy (clipboard history) | On |
| Dictate with Gamut / tidy the text | Off / On |
| Rewrite what I meant (Off, always, or its own key) | Off |
| Free the dictation models after | 2 min |
| Show chats from the Claude app | On |

## Privacy

- No account, no analytics, no telemetry.
- The clipboard history lives in memory only (it is gone when Gamut quits), skips password
  managers and "concealed" or temporary copies, and can be turned off in Settings → Privacy.
- Weather sends coordinates only; lyrics send the track and artist to lrclib.net. That is all.
- T3 Code, Claude Code and Codex talk to Gamut through a local socket or your own T3 sign-in.

## How it works

```mermaid
flowchart LR
    T3[T3 Code MCP] --> Agents
    CC[Claude Code / Codex] -- hook JSON --> Hook[Gamut hook]
    Hook -- unix socket --> Agents[Agent monitors]
    Cider[Cider local API] --> Music[Now playing]
    Players[Spotify / Music] -- AppleScript --> Music
    OS[EventKit, CoreLocation, IOKit, pasteboard] --> Home[Home and Clipboard monitors]
    Agents --> Model[NotchModel]
    Music --> Model
    Home --> Model
    Model --> UI[Notch panel]
```

`Sources/GamutCore` holds the UI-free, unit-tested logic; `Sources/Gamut` is the AppKit and
SwiftUI app.

Hidden, Gamut stays under 1% CPU and about 100 MB: nothing is polled while the island is hidden. The dictation models (about 1.3 GB while loaded) are stopped after two quiet minutes.

## Commands

The app binary doubles as a small CLI:

| Command | Description |
| --- | --- |
| `Gamut install-hooks [claude\|codex\|cursor\|copilot\|antigravity]` | Add Gamut's hooks for an agent |
| `Gamut uninstall-hooks [claude\|codex\|cursor\|copilot\|antigravity]` | Remove only Gamut's hooks |
| `Gamut hook` | Called by the hooks; forwards the event to the app |
| `Gamut preview <dir>` | Render every state with demo data to PNG files |
| `Gamut preview-gifs <dir>` | Render this README's 30 fps GIFs and stills in a fake workspace |
| `Gamut preview-snapshots Tests/PreviewSnapshots.json` | Check the demo views against visual references (`--update` after reviewing a change) |
| `Gamut diag` | Show installed hooks, socket reachability and Accessibility |

## Development

```sh
swift format lint --strict --recursive Sources Tests Package.swift
swift build
swift test
.build/debug/Gamut            # run without bundling
```

<details>
<summary>Testing with Command Line Tools only (no Xcode)</summary>

```sh
swift test -Xswiftc -plugin-path -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing
```

</details>

Releases are built on a Mac, not in CI: `scripts/bundle.sh <version>`, then attach
`dist/Gamut-<version>.dmg` and `.zip` to a GitHub release with `gh release`. See [CHANGELOG.md](CHANGELOG.md) and [ROADMAP.md](ROADMAP.md).

## Contributing

Pull requests are welcome, features included. Read [CONTRIBUTING.md](CONTRIBUTING.md) for the
rules and [AGENTS.md](AGENTS.md) for the layout and conventions; both are written for people and
for coding agents.

1. Fork, then `swift build` and run `.build/debug/Gamut`.
2. Keep logic in `Sources/GamutCore` with a test; `Sources/Gamut` is only the AppKit and SwiftUI layer.
3. Check a UI change with `Gamut preview <dir>` (demo data only) and attach before and after images.
4. Run `swift format lint --strict --recursive Sources Tests Package.swift` and `swift test`.
5. Add a line to [CHANGELOG.md](CHANGELOG.md) and open one pull request per change.

Adding a Home card, a player or an agent provider is a good first feature; the steps for a Home
card are in CONTRIBUTING.md.

## License

[MIT](LICENSE). Gamut is a fork of [Spectrum](https://github.com/asykixd/spectrum) by asykixd.
Provider marks are from [LobeHub Icons](https://github.com/lobehub/lobe-icons) (MIT).
