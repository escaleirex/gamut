# Changelog

All notable changes to this project are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses
[Semantic Versioning](https://semver.org/).

## Unreleased

- Displays: on external monitors without a hardware notch, the resting, music and dictation pills now size tightly to their content instead of leaving an empty notch-sized gap in the middle.
- Usage: merges accounts that share the same provider and display name across this computer and linked computers into a single card, showing a `+ <computer>` badge instead of duplicating them.

## 1.18.2

- Usage: shows all enabled T3 Code accounts, not just Claude — reads live Codex limits (`codex app-server`), Antigravity quotas (`agy usage`), and lists active accounts from linked computers (with a machine badge; remote limits remain unavailable until T3 Code exposes them over MCP). Any enabled local account can also be picked for the island's ring.
- Island: without music, a waiting agent or a finished task no longer opens a warning pill on the notch (it blocked hover); the warning and checkmark stay on the artwork while music plays.

## 1.18.1

- Settings: redesigned to match the island: Liquid Glass sidebar and cards, the island's type and corners, shorter descriptions.

## 1.18.0

- Lyrics: the line now changes on time. The player's position was stamped after the AppleScript read returned, so every slow read (Spotify especially) delayed the lyrics by that latency; it is now stamped in the middle of the read.
- Displays: with the MacBook and external displays both allowed, the island now shows on all of them at once instead of following the pointer. Music, agents and permissions look the same everywhere; opening the player, the panel or a permission request happens on the display the pointer is on, and the others stay at rest.
- T3 Code: while Gamut isn't connected, the list says that connecting also brings the threads of your other computers.

## 1.17.1

- Settings: the Updates section shows the installed version, and hovering it or the "Check for updates" button shows the release notes from GitHub (installed and latest).

## 1.17.0

- T3 Code: threads from the other computers linked to this one now show in the list (read through T3 Code's MCP tools, so Gamut must be connected). Projects are grouped per computer, rows and headers name it, and stop, steer and send work on them. Opening a remote thread shows its messages (tool calls are not included).

## 1.16.0

- Home: a grid of three columns by two rows. Drag a card's corner to resize it; what it shows adapts to the room it has. Five new cards: Clock, Playing, Agents, Usage and Clipboard. The Calendar shows the month and today side by side when it is wide.
- Dictation: a Vocabulary setting for the names and terms you use; the cleanup model and Whisper use it, and the words around a mis-heard name pick the right one (Claude, not cloud).
- CONTRIBUTING.md, AGENTS.md and CLAUDE.md for contributors and coding agents.

## 1.15.0

- Dictation: Rewrite mode (like Google's Rambler) works out what you meant and writes it clearly; use it every time instead of the plain cleanup, or hold its own key (Right ⌥ by default).
- Dictation keys: fn now works in combinations (fn⌥, fn⌥N) as well as alone.
- Cleanup keeps the language you spoke, keeps foreign words, product names and technical terms as said, and writes units and symbols the usual short way.
- The speech and cleanup models stop after 2 minutes without dictating (1, 2, 5 or 15 min in Settings → Dictation → Memory), freeing about 1.3 GB.

## 1.14.2

- Dictation: the island shows the notch with the microphone and waveform only again; the music and agent ears no longer stay on screen while you dictate.
- Gear opens Settings in one click instead of a menu.
- Lyrics: the line being sung sits in the middle of the column, and the interlude dots breathe from rest.
- Keep Liquid Glass active while the island isn't the key window.
- Antigravity provider.
- Home: the Memory and Battery meters keep a gap between name and value, and stack when they do not fit side by side.

## 1.14.1

- Dictation cleanup: when the model answers with the original and a labelled cleaned copy ("Cleaned up text: …"), only the cleaned text is typed.

## 1.14.0

- Dictation: pick the microphone in Settings → Dictation, or keep the system default. If the chosen one is unplugged, Gamut falls back to the default.

## 1.13.3

- Clipboard: a hovered card no longer gets its top cut off.

## 1.13.2

- The speech and cleanup engines install themselves: Gamut fetches them quietly on first launch (38 MB, from its own GitHub release), and starting a cleanup model or downloading one makes sure they are there. OpenWhispr is never needed; errors no longer tell you to install it.

## 1.13.1

- Dictation asks for the microphone once: during first-time setup, and presses made while macOS is still asking wait for that answer instead of asking again. A second press while a dictation is starting no longer starts another one.

## 1.13.0

- Dictation can transcribe with Apple's on-device speech model (macOS 26): Settings → Dictation → Speech model lists "Apple on-device" for each of your languages that it supports. It runs inside Gamut, with no engine to download; macOS fetches each language's model once.
- Cleanup with Apple's on-device model (Apple Intelligence) stays available as "Apple on-device model".

## 1.12.0

- Settings → Island → Displays: choose whether the island shows on the MacBook display, on external displays, or on all of them. With more than one, it moves to the display the pointer is on (an open island closes before it moves).

## 1.11.1

- Smoother lyrics. The line being sung is one text drawn glyph by glyph (macOS 15+) instead of a view per letter, with real kerning and no layout work per frame.
- Lines are laid out once at the large size and scaled on the GPU, so a line grows and shrinks without re-wrapping, and the column scrolls continuously by measured line heights instead of jumping a row and animating.
- The playback position runs on the display clock and eases toward the player's reports, so late or early updates from Cider or Music no longer make the letters stutter.
- Lines fade at the top and bottom edges of the lyrics.

## 1.11.0

- Instrumental breaks in the lyrics show Apple Music's three dots: they light one by one as the break goes on, breathe while it lasts and shrink away just before the next line. They appear in the intro and wherever nothing is sung for 4 seconds or more.

## 1.10.5

- Clipboard cards are Liquid Glass frames: the preview sits inset with corners concentric to the card's rounder ones, instead of being cut flush at the top.

## 1.10.4

- The selected-tab highlight keeps its lavender tint when the island opens; macOS greyed tinted glass out until the panel was clicked.
- Every segmented choice in the island now works like the main tab bar, Liquid Glass and drag included: the agents filter (All · Working · Waiting · Done), the calendar's Month/Today and the new-session agent picker.

## 1.10.3

- Dragging across the tab bar is smooth: the highlight lifts and follows the pointer continuously, stretching between tab widths, and the page under it opens when you let go instead of the pages and the bar jumping on every tab crossed.

## 1.10.2

- The T3 Code "settled" count moved from the bottom of the agents list to the header, next to working and waiting.

## 1.10.1

- With music playing, hovering the middle of the island (the notch itself) opens Home; the left ear still opens the music and the right ear the agents.

## 1.10.0

- Home is yours to arrange: the grid button in the header turns on edit mode, where cards can be dragged onto each other to swap places, switched between full and half height, removed and added back. Reset brings the standard layout back.
- The calendar card shows the month by default, with today circled and a dot on days that have events, and switches to today's list.
- CPU and GPU are sampled every second all the time, so the charts are full when Home opens, and they scroll at the display's refresh rate instead of jumping.
- Dictation: a "Hold before it starts" slider sets how long the key must be held before recording, so quick presses for shortcuts or special characters never pause the music or open the island.
- Dictation no longer types the text twice when the cleanup model repeats its answer; a cut-off answer falls back to the raw transcript too.

## 1.9.1

- Files: the AirDrop button is now a card with the real AirDrop mark that says how many items it will send, and you can drop files straight onto it to AirDrop them. The shelf only shows its dashed outline while it is empty.

## [Unreleased]

## [1.9.0] - 2026-12-10

### Changed

- The Notes page is the macOS Notes app: a sidebar lists every note (except the bin), with a
  button to create one and Rename / Delete on each (deleted notes go to Notes' Recently
  Deleted). The open note is rich text with Notes' styles (title, heading, body), bold, italic,
  underline, strikethrough and bulleted lists, plus ⌘B / ⌘I / ⌘U, and it is saved back to
  Notes shortly after you stop typing. Notes with pictures, drawings or tables open read-only,
  so nothing in them is lost. Replaces the old scratchpad.

## [1.8.0] - 2026-12-10

### Changed

- The Clipboard page is a shelf of cards: images show the image, colours a swatch, links the
  site and path, text its first lines. Each card says what it is, when it was copied and its
  ⌘ shortcut; the pin shows on hover. No glass on this page, and the island only grows to fit
  the one row.

## [1.7.3] - 2026-12-10

### Changed

- The highlight on the open tab is a lavender-tinted Liquid Glass pill, and you can drag along
  the tab bar to change tab.

## [1.7.2] - 2026-12-10

### Fixed

- Dictating started the music instead of pausing it when the player was already paused: the
  play key was pressed because some app had the audio output open. A paused player is now left
  alone, and the key is only used for apps Gamut does not know, undoing itself if it started
  something.
- Hovering the right half of the compact island (music and agents) opened whichever tab was
  last used, often the music one; it now opens the agents list.

## [1.7.1] - 2026-12-10

### Added

- Liquid Glass on macOS 26 and later: the tab bar, buttons, search fields and cards inside the
  island are glass; older systems keep the flat fill.

### Fixed

- Word-by-word lyrics and the change from one line to the next run at the display's refresh
  rate (120 Hz on ProMotion) instead of 30 fps; the line being sung grows and the one before
  it shrinks smoothly.

- Lyrics start at the top of the page and end at the bottom, instead of leaving empty rows
  before the first line and after the last one; the line being sung moves down (or up) to the
  middle as the song goes on.

## [1.7.0] - 2026-12-10

### Added

- Animated album covers: with Cider, albums that Apple Music has motion artwork for play it on
  the Playing page, the expanded player and the small cover in the compact island. Turn it off
  in Settings → Animated album covers.

### Changed

- The tab bar slides its highlight to the tab you pick, and the page fades in as it changes.
- The Sessions tab has a robot icon.
- The "working / waiting" summary and the + button only show on the Sessions tab.

## [1.6.2] - 2026-12-10

### Changed

- The Playing page is shorter: the island no longer leaves empty space under the player. It
  still grows for the search and the queue.

## [1.6.1] - 2026-12-10

### Added

- Letter-by-letter lyrics animation, as in Apple Music: letters light up as they are sung, each
  word floats up on a spring when it starts, and long words swell and glow one letter after
  another.

## [1.6.0] - 2026-12-10

### Added

- Word-by-word lyrics: with Cider, songs that Apple times by word or syllable light up as they
  are sung, like in Apple Music. Other songs keep line-by-line lyrics (Apple's own through
  Cider, otherwise lrclib.net).
- Settings → Music service: pick Cider, Apple Music or Spotify. The Playing page's search and
  recents work with that service, so the switch between the three is gone.
- The queue also works with the Music app (the rest of the playlist it is playing from).
  Spotify does not let other apps read its queue.

### Changed

- The line being sung is larger on the Playing page.

## [1.5.2] - 2026-12-10

### Changed

- Hovering the left half of the compact island (music playing) now opens the panel on the
  Playing tab instead of the mini player; the right half still opens the agents. The mini
  player remains when "Open the panel when hovering" is off.

## [1.5.1] - 2026-12-10

### Fixed

- With music and agents in the compact island, the done / needs-you icon sat on top of the album
  cover; it now goes on the right ear, next to the agent counts.

## [1.5.0] - 2026-12-10

### Added

- Scrub the song: drag or click the progress bar on the Playing page and the Now card to jump
  to that point (Cider, the Music app and Spotify).
- Cider's queue: the list button on the Playing page shows what is playing and what comes next;
  click a track to jump to it.

## [1.4.2] - 2026-12-10

### Fixed

- The music browser showed "Nothing played lately" for Cider: Apple's API caps recents at 20
  and it was asking for 25. Errors from the API are now shown instead of an empty page.

## [1.4.1] - 2026-12-10

### Fixed

- The live dictation text no longer has a large empty gap under it: the island is sized to the
  lines of text it really shows.

## [1.4.0] - 2026-12-10

### Added

- A music browser on the Playing page: search and recents (playlists, albums, singles, songs,
  stations) in Cider, with one click to play. The Music app searches your library; Spotify plays a
  pasted link or opens its own search, since it has no search without signing in.

## [1.3.2] - 2026-12-10

### Added

- Dictation pauses whatever is playing (music, video, any app) while you hold the key and
  resumes it when you let go. Settings → Dictation → "Pause music and video while dictating".

## [1.3.1] - 2026-12-10

### Fixed

- With seven pages the tab bar ran under the hardware notch. It now drops the open page's
  title and shows icons only when the space beside the notch is too narrow.

## [1.3.0] - 2026-12-09

### Added

- A Notes page: a scratchpad that saves as you type (`~/Library/Application Support/Gamut/notes.txt`).
- Battery on the Home page's System card: level, and the time to full or to empty.

## [1.2.5] - 2026-12-09

### Changed

- The Home page's System card has separate CPU and GPU history charts (smooth filled curves
  with the current load) and a memory bar, instead of one unlabeled line and two rings.
- The Timer card is less empty: a bigger readout, a progress bar while it runs, and 5/15/25/45 minute
  presets.

## [1.2.4] - 2026-12-09

### Fixed

- Releases are signed with one fixed certificate instead of ad hoc, so macOS keeps Gamut's
  Accessibility permission across updates. Allow it once more after installing this version.
- Dictation that cannot type (no Accessibility) says so, leaves the text on the pasteboard and
  opens the permission prompt, instead of dropping the text silently.

## [1.2.3] - 2026-12-09

### Changed

- Usage, Clipboard and Files size themselves to their content, up to a maximum, instead of
  leaving an empty panel.

### Fixed

- Hovering the notch is easier to hit: the target is wider and reaches below it, which helps with
  another display above the MacBook.

## [1.2.2] - 2026-12-09

### Fixed

- Automatic updates also install while music plays or the resting counts show, not only when
  the island is fully hidden.

## [1.2.1] - 2026-12-09

### Fixed

- Dictation no longer needs OpenWhispr: Gamut downloads its own speech engine. A failed download
  also left the Download buttons greyed out for good.
- Cider's play/pause, next and previous work (Cider answered 415 to commands without a JSON body).
- Synced lyrics keep up with Cider: it is now polled every two seconds, since it sends no
  notifications, and its whole-second clock is compensated.
- Hovering the notch opens the panel even when no agent is running.
- With music playing, hover on the left half of the island opens the player and hover on the
  right half opens the agents.

## [1.2.0] - 2026-12-09

### Added

- Automatic updates from GitHub releases (Settings → Updates): checks at launch and every six
  hours, installs while the island is idle and reopens.
- The island is rounder, and its top corners flare out into the screen edge.

### Fixed

- Connecting T3 Code: the sign-in code Gamut makes now carries T3's standard scopes, so the
  approval page can grant **Full access**. With the old narrower code, threads running in
  full-access mode kept failing with "Reconnect with Full access".

## [1.1.0] - 2026-12-09

### Added

- Pages in the panel, in the style of a notch launcher: **Home** (weather, next meetings with a
  Join button, a timer, CPU / GPU / memory), **Playing** (player with synced lyrics), **Files**
  (a drop shelf with AirDrop) and **Clipboard** (history with pins, search and <kbd>⌘1</kbd> to
  <kbd>⌘9</kbd> paste; password managers and concealed copies are skipped; can be turned off).
- Location, Calendars and Microphone entitlements with usage descriptions.
- Gemini provider mark in the T3 lists.
- README rewritten for Gamut, with 30 fps GIFs rendered by `Gamut preview-gifs` from demo data
  in a fake workspace, including AI dictation.
- Release downloads: a drag-to-install DMG and a ZIP.

### Changed

- The agents panel is wider (800 pt) to fit the tabs. The Boss tab is now **Usage**.

### Fixed

- Buttons in the island show a hand cursor, also while another app is in front.
- Changing a T3 thread's reasoning or model when Gamut's access is too low no longer shows a raw
  `runtime_mode_escalation_denied`: it explains the problem and offers **Reconnect**.

### Added

- T3 chat reads like T3 Code: answers as plain text, tool calls folded into one line once the
  agent moves on, and a robot button listing the thread's subagents (read-only). Rows and the chat
  header show the model with its reasoning effort. Status colours follow T3 Code's. The resting
  island fits its content and opens faster on hover.
- Typing in the reply field makes Gamut frontmost, so dictation and paste tools reach it.
- Renamed from Spectrum to Gamut. Settings carry over; the bundle id changed, so macOS asks for
  Accessibility and Automation again once.
- The resting island shows how many agents run (left ear) and how many wait for you (right ear).
  Hovering it opens the agents panel; both can be turned off in Settings.
- Gamut starts at login the first time it runs.
- Cider (Apple Music) now-playing through Cider's local REST API, with its API token in Settings.
  No MediaRemote involved.
- T3 Code threads in the sessions list, read from the `t3` CLI: working, waiting on you and
  recent ones. Read and answer a thread in the island, or open it in the T3 Code app.
- Markdown and a safe HTML subset in conversation bubbles.
- The new-session form asks where to start: Claude Code, Codex (both in Terminal) or T3 Code.

### Fixed

- The transparent panel no longer swallows clicks meant for other apps while the island is idle.

## [1.0.9] - 2026-11-12

### Added

- Allow or deny Claude Code permission requests from the island: hover the warning to see the
  command, file or URL. Without an answer the terminal asks after a minute. Hooks from an older
  version are updated on launch.
- Task progress in the sessions list: a ring around the avatar and "2/4 Writing the view", from
  the agent's `TodoWrite` list or the newer `TaskCreate` / `TaskUpdate` tools.
- What an agent changed since your last prompt, "2 files +22 −33", in its session row.
- Office monitors show what the tool does: a page of text while reading, a terminal for
  commands, a browser for web search, code for edits.
- Subagents appear as small interns on their agent's desk.
- Synced lyrics in the expanded player, from lrclib.net; can be turned off in Settings.
- Start a new Claude Code session from the panel: pick a recent folder, type an optional first
  prompt, and it opens in Terminal.
- Boss tab: today's cost at API prices, tokens, time agents worked and the current five-hour
  window, with a row per project showing its time, cost and last prompt.
- Track local Codex, Cursor and GitHub Copilot sessions in the list and office. Cursor and Copilot
  report activity and do not handle approvals in Gamut.
- Jump to the original Terminal tab from a session and reply to the currently open Claude desktop
  chat from the panel.
- Navigate the focused agent panel with the keyboard, answer permission requests, and allow an
  exact Claude Code command for one project when Claude offers a local rule.
- Get one follow-up reminder for acknowledged requests and see the waiting-agent count in the
  expanded player.
- Set daily and five-hour cost warnings and see estimated Claude Code cost per session.
- Enable playback controls for supported Safari, Chrome and QuickTime media, or drive the compact
  waveform from system audio on macOS 14.2 or later.
- Open Gamut at login, hide agent details manually, and use a floating island on displays
  without a hardware notch.
- Run `Gamut diag` to check hook installation, the agent socket and recent event types.
- Download a universal disk image or ZIP from GitHub Releases.

### Changed

- Only the open tab in the agents panel shows its title; the others show an icon.
- Quieter island signals: a small warning icon with a thin blinking outline when an agent needs
  you, and a small checkmark that stays for three seconds instead of 1.6.
- Agent signals no longer hide the playing music: the icon rides on the artwork as a badge and
  the outline blinks around the live activity.
- Read appended transcript records on demand, cache usage reports and bound artwork and lyrics
  caches.
- Reduce background polling and pause office animation when the room is empty or Reduce Motion
  is enabled.

### Fixed

- Avoid accidental double-tap shortcut triggers and keep AppleScript objects on their script queue.
- Bound hook wait times when the app is unavailable or unresponsive and handle malformed or
  out-of-range event values.

## [1.0.0] - 2026-10-27

First release.

### Added

- Dynamic Island–style notch: invisible when idle, compact live activity while music plays,
  expanded player on hover with progress and controls.
- Now playing from Spotify and Apple Music, including every featured artist on Spotify tracks;
  two-finger swipe across the player changes the track.
- Agents panel on a double tap of ⌘ (or ⌥ / ⌃): Claude Code sessions, Claude app chats and AFK
  agents, grouped in a list and in a pixel-art office.
- Pixel office with Clawd mascots (or people), a meeting room for chats, a lounge for idle
  agents, day/night lighting from the Mac's clock; hover and click agents to open them.
- Conversation view from Claude Code transcripts and replies to idle sessions through a
  background `claude -p --resume`.
- The island pulses when an agent needs permission or an answer and flashes a checkmark when a
  task finishes.
- One-click Claude Code hook installer that keeps existing hooks and follows the app when it
  moves.
- Settings window: shortcut, music, chats and their retention, battery behaviour, alerts,
  haptics, character style, replies, hooks.
- Universal `Gamut.app` (Apple silicon and Intel) with a Clawd icon, built by
  `scripts/bundle.sh` and attached to GitHub releases by CI.

[Unreleased]: https://github.com/asykixd/spectrum/compare/v1.0.9...HEAD
[1.0.9]: https://github.com/asykixd/spectrum/compare/v1.0.0...v1.0.9
[1.0.0]: https://github.com/asykixd/spectrum/releases/tag/v1.0.0
