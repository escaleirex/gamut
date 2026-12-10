// Every picture on the page, in one place. Files live in public/media/; to swap one, replace the
// file and update its size here.
type Shot = { src: string; width: number; height: number; alt: string };
const shot = (name: string, width: number, height: number, alt: string): Shot => ({
  src: `/media/${name}`,
  width,
  height,
  alt,
});

export const media = {
  icon: shot("AppIcon.png", 256, 256, "Gamut app icon"),
  home: shot(
    "page-home.png",
    1680,
    807,
    "Home page: weather, a month calendar, a timer, and CPU and GPU charts",
  ),
  homeEdit: shot(
    "page-home-edit.png",
    1680,
    807,
    "Home in edit mode: cards with resize and remove buttons, and an Add column",
  ),
  homeToday: shot("page-home-today.png", 1680, 807, "Home with the calendar showing today's meetings"),
  playing: shot(
    "page-playing.png",
    1680,
    671,
    "Playing page with album art, controls and word-synced lyrics",
  ),
  queue: shot("page-music-queue.png", 1680, 807, "Up next: the queue from Cider"),
  browser: shot("page-music-browser.png", 1680, 807, "Music search and recently played albums"),
  files: shot("page-files.png", 1680, 527, "Files shelf with three files and the AirDrop card"),
  clipboard: shot(
    "page-clipboard.png",
    1680,
    543,
    "Clipboard shelf: an image, text, a pinned link and a colour",
  ),
  notes: shot("page-notes.png", 1680, 807, "Notes page with the notes list and a rich text note"),
  threads: shot(
    "agents-t3-projects.png",
    1680,
    923,
    "T3 Code threads grouped by project, with model and status",
  ),
  conversation: shot("agents-conversation.png", 1680, 807, "Reading and answering an agent thread"),
  usage: shot("agents-usage.png", 1680, 663, "Usage: five-hour and weekly limits for two accounts"),
  permission: shot("permission.png", 976, 319, "A permission request on the island with Allow Once and Deny"),
  dictating: shot("dictating.png", 976, 231, "Dictation: the island shows the words as they are spoken"),
  dictationSettings: shot(
    "settings-dictation.png",
    1560,
    1200,
    "Dictation settings with speech model and hold delay",
  ),
} as const;
