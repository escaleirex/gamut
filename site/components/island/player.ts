// Demo playback: a clock that only runs while "playing", plus word-timed lyrics.
// Position is computed from an anchor, so nothing ticks while no one is looking.

export type Word = { w: string; s: number; e: number };
export type Line = { s: number; e: number; words: Word[] };
export type Track = {
  title: string;
  artist: string;
  album: string;
  duration: number;
  tint: string;
  art: 0 | 1 | 2 | 3 | 4;
  lines: Line[];
};

// Word timings are spread over each line by letter count, like a singer would.
function lyrics(duration: number, raw: [number, string][]): Line[] {
  return raw.map(([s, text], i) => {
    const next = raw[i + 1]?.[0] ?? duration;
    const e = Math.min(next - 0.4, s + 1.1 + text.length * 0.1);
    const parts = text.split(" ");
    const weight = parts.reduce((n, w) => n + w.length + 1.5, 0);
    let t = s;
    const words = parts.map((w) => {
      const d = ((w.length + 1.5) / weight) * (e - s);
      const word = { w, s: t, e: t + d };
      t += d;
      return word;
    });
    return { s, e, words };
  });
}

// Public-domain songs (lyrics by Newton, Burns and tradition) with public-domain paintings from
// Wikimedia Commons as covers: Friedrich, Vermeer, van Gogh, Hokusai, Monet.
export const tracks: Track[] = [
  {
    title: "Amazing Grace",
    artist: "John Newton",
    album: "Olney Hymns",
    duration: 80,
    tint: "#FDBA74",
    art: 0,
    lines: lyrics(80, [
      [3, "Amazing grace! how sweet the sound,"],
      [9, "That saved a wretch like me!"],
      [15, "I once was lost, but now am found,"],
      [21, "Was blind, but now I see."],
      [28, "'Twas grace that taught my heart to fear,"],
      [34, "And grace my fears relieved;"],
      [40, "How precious did that grace appear"],
      [46, "The hour I first believed."],
      [54, "Through many dangers, toils and snares,"],
      [60, "I have already come;"],
      [66, "'Tis grace hath brought me safe thus far,"],
      [72, "And grace will lead me home."],
    ]),
  },
  {
    title: "Greensleeves",
    artist: "Traditional",
    album: "Songs of Old England",
    duration: 62,
    tint: "#7DD3FC",
    art: 1,
    lines: lyrics(62, [
      [3, "Alas, my love, you do me wrong,"],
      [9, "To cast me off discourteously."],
      [15, "For I have loved you well and long,"],
      [21, "Delighting in your company."],
      [28, "Greensleeves was all my joy,"],
      [34, "Greensleeves was my delight,"],
      [40, "Greensleeves was my heart of gold,"],
      [46, "And who but my lady Greensleeves."],
    ]),
  },
  {
    title: "Auld Lang Syne",
    artist: "Robert Burns",
    album: "The Scots Musical Museum",
    duration: 68,
    tint: "#86EFAC",
    art: 2,
    lines: lyrics(68, [
      [3, "Should auld acquaintance be forgot,"],
      [9, "And never brought to mind?"],
      [15, "Should auld acquaintance be forgot,"],
      [21, "And auld lang syne?"],
      [28, "For auld lang syne, my dear,"],
      [34, "For auld lang syne,"],
      [40, "We'll tak a cup o' kindness yet,"],
      [46, "For auld lang syne."],
    ]),
  },
  {
    title: "Swing Low, Sweet Chariot",
    artist: "Wallace Willis",
    album: "Spirituals",
    duration: 62,
    tint: "#F9A8D4",
    art: 3,
    lines: lyrics(62, [
      [3, "Swing low, sweet chariot,"],
      [9, "Coming for to carry me home,"],
      [15, "Swing low, sweet chariot,"],
      [21, "Coming for to carry me home."],
      [28, "I looked over Jordan, and what did I see,"],
      [34, "Coming for to carry me home?"],
      [40, "A band of angels coming after me,"],
      [46, "Coming for to carry me home."],
    ]),
  },
  {
    title: "Scarborough Fair",
    artist: "Traditional",
    album: "English Folk Songs",
    duration: 64,
    tint: "#C4B5FD",
    art: 4,
    lines: lyrics(64, [
      [3, "Are you going to Scarborough Fair?"],
      [9, "Parsley, sage, rosemary and thyme."],
      [15, "Remember me to one who lives there,"],
      [21, "She once was a true love of mine."],
      [28, "Tell her to make me a cambric shirt,"],
      [34, "Parsley, sage, rosemary and thyme;"],
      [40, "Without no seams nor needlework,"],
      [46, "Then she'll be a true love of mine."],
    ]),
  },
];

type State = { index: number; playing: boolean; at: number; since: number };
const listeners = new Set<() => void>();
let state: State = { index: 0, playing: false, at: 0, since: 0 };
let endTimer: ReturnType<typeof setTimeout> | undefined;

const now = () => performance.now() / 1000;
export const track = () => tracks[state.index];
export const position = () =>
  Math.min(track().duration, state.at + (state.playing ? now() - state.since : 0));

function set(next: Partial<State>) {
  state = { ...state, ...next };
  clearTimeout(endTimer);
  if (state.playing) {
    endTimer = setTimeout(() => go(state.index + 1), (track().duration - state.at) * 1000);
  }
  for (const l of listeners) l();
}

export const player = {
  subscribe(fn: () => void) {
    listeners.add(fn);
    return () => listeners.delete(fn);
  },
  snapshot: () => state,
  serverSnapshot: () => state,
  play: () => !state.playing && set({ playing: true, since: now() }),
  pause: () => state.playing && set({ playing: false, at: position() }),
  toggle: () => (state.playing ? player.pause() : player.play()),
  seek: (sec: number) => set({ at: Math.max(0, Math.min(track().duration - 0.2, sec)), since: now() }),
  next: () => go(state.index + 1),
  prev: () => (position() > 3 ? player.seek(0) : go(state.index - 1)),
  go: (i: number) => go(i),
};

function go(i: number) {
  set({ index: (i + tracks.length) % tracks.length, at: 0, since: now() });
}

export const clock = (sec: number) => {
  const s = Math.max(0, Math.floor(sec));
  return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`;
};

// Ported from GamutCore/KaraokeMotion.swift: a damped spring that never overshoots.
const OMEGA = 3.65;
const DAMPING = 0.9;
const LIFT_SECONDS = 1.4;
const spring = (t: number) => {
  const decay = DAMPING * OMEGA;
  const damped = OMEGA * Math.sqrt(1 - DAMPING * DAMPING);
  return 1 - Math.exp(-decay * t) * (Math.cos(damped * t) + (decay / damped) * Math.sin(damped * t));
};
export const lift = (elapsed: number) =>
  elapsed <= 0 ? 0 : elapsed >= LIFT_SECONDS ? 1 : spring(elapsed) / spring(LIFT_SECONDS);

const smooth = (lo: number, hi: number, v: number) => {
  const k = Math.min(1, Math.max(0, (v - lo) / (hi - lo)));
  return k * k * (3 - 2 * k);
};
export const emphasised = (w: Word) => {
  const letters = w.w.replace(/[^\p{L}]/gu, "").length;
  return w.e - w.s >= 1 && letters >= 2 && letters <= 7;
};
/** The swell of one letter of a long word: scale, glow and extra float. */
export function swell(duration: number, glyph: number, count: number, elapsed: number) {
  const steps = Math.max(count - 1, 0);
  const step = steps > 0 ? duration * Math.min(0.125, 0.5 / steps) : 0;
  const x = (elapsed - glyph * step) / (duration - step * steps);
  if (x <= 0 || x >= 1) return { scale: 1, glow: 0, extra: 0 };
  const peak = Math.min(0.07, 0.02 + 0.011 * duration);
  return {
    scale: 1 + peak * smooth(0, 0.55, x) * (1 - smooth(0.7, 1, x)),
    glow: 0.55 * smooth(0.05, 0.8, x) * (1 - smooth(0.85, 1, x)),
    extra: Math.sin(Math.PI * x),
  };
}
