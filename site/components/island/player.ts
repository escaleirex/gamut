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

export const tracks: Track[] = [
  {
    title: "Midnight Drive",
    artist: "Neon Coast, Lumen",
    album: "Two A.M. Radio",
    duration: 104,
    tint: "#FDBA74",
    art: 0,
    lines: lyrics(104, [
      [3, "Headlights on the empty road"],
      [8.5, "Neon lights are fading into the rain"],
      [14, "Like a diamond in the sky"],
      [19.5, "Chasing the skyline until the morning comes"],
      [25.5, "Hold on to the night"],
      [30, "One more mile"],
      [34, "Radio low and the windows down"],
      [39.5, "Every city sounds the same at two"],
      [45, "Your hand out in the cooler air"],
      [50.5, "Counting exits like they were stars"],
      [56, "Hold on to the night"],
      [60.5, "One more mile"],
      [64.5, "If the sun comes up too soon"],
      [70, "We keep driving into blue"],
      [75.5, "Like a diamond in the sky"],
      [81, "Burning slow and burning true"],
      [86.5, "Hold on to the night"],
      [91, "One more mile"],
    ]),
  },
  {
    title: "Low Tide",
    artist: "Harbor Lights",
    album: "Salt",
    duration: 80,
    tint: "#7DD3FC",
    art: 1,
    lines: lyrics(80, [
      [3, "Salt on the window"],
      [8, "Bells across the bay"],
      [13, "I left the porch light burning"],
      [18.5, "In case you found your way"],
      [24, "Low tide, low tide"],
      [29, "Show me what the water hides"],
      [35, "Shells and old receipts"],
      [40, "Letters never sent"],
      [45.5, "Every wave says sorry"],
      [51, "Every wave says when"],
      [57, "Low tide, low tide"],
      [62, "Show me what the water hides"],
    ]),
  },
  {
    title: "Glasshouse",
    artist: "Ivy & the Static",
    album: "Greenroom",
    duration: 62,
    tint: "#86EFAC",
    art: 2,
    lines: lyrics(62, [
      [3, "Green light through the ceiling"],
      [8.5, "Rain that never lands"],
      [14, "We grew up in a glasshouse"],
      [19.5, "Throwing paper planes"],
      [25, "Don't break, don't break"],
      [30, "The sky is only glass"],
      [36, "Don't break, don't break"],
      [41, "Let the summer pass"],
    ]),
  },
  {
    title: "Afterglow Avenue",
    artist: "Saint Mira",
    album: "Avenue",
    duration: 56,
    tint: "#F9A8D4",
    art: 3,
    lines: lyrics(56, [
      [3, "Pink sky over the parking lot"],
      [8.5, "Somebody's song through a door"],
      [14, "We were young for a minute"],
      [19.5, "Now we're young for a little more"],
      [25.5, "Afterglow, afterglow"],
      [30.5, "Walk me home the long way"],
      [36.5, "Afterglow, afterglow"],
      [41.5, "Stay a little, stay"],
    ]),
  },
  {
    title: "Northern Static",
    artist: "Polar Room",
    album: "Frequencies",
    duration: 58,
    tint: "#C4B5FD",
    art: 4,
    lines: lyrics(58, [
      [4, "Snow on the antenna"],
      [9, "Voices in the hum"],
      [14.5, "Somewhere up the frequency"],
      [20, "Someone says come"],
      [26, "Northern static"],
      [31, "Hold the line"],
      [36.5, "Northern static"],
      [41.5, "Every light is mine"],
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
