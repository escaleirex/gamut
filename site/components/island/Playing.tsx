"use client";

import gsap from "gsap";
import { useEffect, useRef, useState, useSyncExternalStore } from "react";
import { Art } from "./Art";
import { IconBackward, IconForward, IconList, IconPause, IconPlay, IconSearch } from "./icons";
import { clock, emphasised, type Line, lift, player, position, swell, tracks } from "./player";

/** Runs `fn` on every display frame while the component is mounted. */
export function useFrame(fn: (t: number) => void) {
  const ref = useRef(fn);
  ref.current = fn;
  useEffect(() => {
    let raf = 0;
    const loop = () => {
      ref.current(position());
      raf = requestAnimationFrame(loop);
    };
    raf = requestAnimationFrame(loop);
    return () => cancelAnimationFrame(raf);
  }, []);
}

export const usePlayer = () => useSyncExternalStore(player.subscribe, player.snapshot, player.serverSnapshot);

const reduce = () => matchMedia("(prefers-reduced-motion: reduce)").matches;

export function Playing({ service, lyricsOn }: { service: string; lyricsOn: boolean }) {
  const p = usePlayer();
  const t = tracks[p.index];
  const [view, setView] = useState<"lyrics" | "queue" | "search">(lyricsOn ? "lyrics" : "queue");
  const shown = !lyricsOn && view === "lyrics" ? "queue" : view;
  const toggle = (v: "queue" | "search") => setView((cur) => (cur === v ? "lyrics" : v));

  return (
    <div className="pg-playing">
      <div className="pl-left">
        <div className="pl-art" style={{ boxShadow: `0 10px 34px -12px ${t.tint}` }}>
          <Art art={t.art} live={p.playing} />
        </div>
        <div className="pl-meta">
          <div className="pl-title">{t.title}</div>
          <div className="pl-artist">{t.artist}</div>
        </div>
        <Scrubber duration={t.duration} tint={t.tint} />
        <div className="pl-controls">
          <button type="button" className="ib" onClick={player.prev} aria-label="Previous track">
            <IconBackward size={22} />
          </button>
          <button
            type="button"
            className="ib ib-big"
            onClick={player.toggle}
            aria-label={p.playing ? "Pause" : "Play"}
          >
            {p.playing ? <IconPause size={26} /> : <IconPlay size={26} />}
          </button>
          <button type="button" className="ib" onClick={player.next} aria-label="Next track">
            <IconForward size={22} />
          </button>
        </div>
      </div>
      <div className="pl-right">
        <div className="pl-tools">
          <span className="pl-source">{service}</span>
          <button
            type="button"
            className="round"
            aria-pressed={shown === "queue"}
            aria-label="Up next"
            onClick={() => toggle("queue")}
          >
            <IconList size={13} />
          </button>
          <button
            type="button"
            className="round"
            aria-pressed={shown === "search"}
            aria-label="Search music"
            onClick={() => toggle("search")}
          >
            <IconSearch size={13} />
          </button>
        </div>
        {shown === "lyrics" && <Lyrics key={p.index} lines={t.lines} />}
        {shown === "queue" && <Queue current={p.index} />}
        {shown === "search" && <Search service={service} onPick={() => setView("lyrics")} />}
      </div>
    </div>
  );
}

function Scrubber({ duration, tint }: { duration: number; tint: string }) {
  const fill = useRef<HTMLDivElement>(null);
  const a = useRef<HTMLSpanElement>(null);
  const b = useRef<HTMLSpanElement>(null);
  const drag = useRef<number | null>(null);

  useFrame((pos) => {
    const at = drag.current ?? pos;
    fill.current?.style.setProperty("--x", String(at / duration));
    const left = clock(at);
    const right = `-${clock(duration - at)}`;
    if (a.current && a.current.textContent !== left) a.current.textContent = left;
    if (b.current && b.current.textContent !== right) b.current.textContent = right;
  });

  const at = (e: React.PointerEvent<HTMLDivElement>) => {
    const r = e.currentTarget.getBoundingClientRect();
    return Math.min(1, Math.max(0, (e.clientX - r.left) / r.width)) * duration;
  };

  return (
    <div className="pl-scrub">
      <span ref={a} className="pl-time" />
      <div
        className="pl-bar"
        role="slider"
        tabIndex={0}
        aria-label="Song position"
        aria-valuemin={0}
        aria-valuemax={Math.round(duration)}
        aria-valuenow={Math.round(position())}
        onKeyDown={(e) => {
          if (e.key === "ArrowRight") player.seek(position() + 5);
          if (e.key === "ArrowLeft") player.seek(position() - 5);
        }}
        onPointerDown={(e) => {
          e.currentTarget.setPointerCapture(e.pointerId);
          drag.current = at(e);
        }}
        onPointerMove={(e) => {
          if (drag.current !== null) drag.current = at(e);
        }}
        onPointerUp={(e) => {
          player.seek(at(e));
          drag.current = null;
        }}
        onPointerCancel={() => {
          drag.current = null;
        }}
      >
        <div ref={fill} className="pl-fill" style={{ background: tint }} />
      </div>
      <span ref={b} className="pl-time" />
    </div>
  );
}

// Word-by-word lyrics: the sung part of each word fills with white and the word floats up on a
// spring; long words swell letter by letter. Lines start at the top and end at the bottom.
function Lyrics({ lines }: { lines: Line[] }) {
  const box = useRef<HTMLDivElement>(null);
  const inner = useRef<HTMLDivElement>(null);
  const current = useRef(-2);
  const offset = useRef(Number.NaN);

  const scrollTo = (index: number, instant: boolean) => {
    const el = inner.current;
    const view = box.current;
    if (!el || !view) return;
    const rows = el.children;
    const h = view.clientHeight;
    const total = el.scrollHeight;
    let y = 0;
    if (index >= 0) {
      const row = rows[index] as HTMLElement;
      y = h * 0.42 - (row.offsetTop + row.offsetHeight / 2);
    } else if (index === lines.length) {
      y = h - total;
    }
    y = Math.round(Math.min(0, Math.max(Math.min(0, h - total), y)));
    if (y === offset.current) return;
    offset.current = y;
    gsap.to(el, { y, duration: instant || reduce() ? 0 : 0.75, ease: "power3.out", overwrite: true });
  };

  useFrame((t) => {
    const el = inner.current;
    if (!el) return;
    let idx = -1;
    for (let i = 0; i < lines.length; i++) if (lines[i].s <= t) idx = i;
    const last = lines[lines.length - 1];
    if (idx === lines.length - 1 && t > last.e + 2.5) idx = lines.length;

    const rows = el.children;
    if (idx !== current.current) {
      const was = current.current;
      if (rows[was]) {
        rows[was].classList.remove("now");
        for (const w of rows[was].querySelectorAll<HTMLElement>(".w, .g")) w.removeAttribute("style");
      }
      if (rows[idx]) rows[idx].classList.add("now");
      for (let i = 0; i < rows.length; i++) {
        (rows[i] as HTMLElement).style.setProperty("--d", String(Math.min(3, Math.abs(i - idx))));
      }
      scrollTo(idx, was === -2);
      current.current = idx;
    }

    const line = lines[idx];
    if (!line) return;
    const still = reduce();
    const words = rows[idx].children;
    line.words.forEach((w, i) => {
      const el = words[i] as HTMLElement;
      const p = Math.min(1, Math.max(0, (t - w.s) / (w.e - w.s)));
      el.style.setProperty("--p", p.toFixed(3));
      if (still) return;
      const up = lift(t - w.s);
      if (!emphasised(w)) {
        el.style.transform = `translateY(${(-up * 0.06).toFixed(4)}em)`;
        return;
      }
      el.style.transform = `translateY(${(-up * 0.06).toFixed(4)}em)`;
      const letters = el.children;
      const n = letters.length;
      for (let k = 0; k < n; k++) {
        const g = letters[k] as HTMLElement;
        const s = swell(w.e - w.s, k, n, t - w.s);
        g.style.setProperty("--p", Math.min(1, Math.max(0, p * n - k)).toFixed(3));
        g.style.transform = `translateY(${(-s.extra * 0.03).toFixed(4)}em) scale(${s.scale.toFixed(4)})`;
        g.style.textShadow = s.glow > 0.01 ? `0 0 10px rgba(255,255,255,${(s.glow * 0.7).toFixed(3)})` : "";
      }
    });
  });

  return (
    <div ref={box} className="lyrics">
      <div ref={inner} className="lyrics-in">
        {lines.map((line) => (
          <button
            type="button"
            key={line.s}
            className="ly"
            aria-label={line.words.map((w) => w.w).join(" ")}
            onClick={() => {
              player.seek(line.s);
              player.play();
            }}
          >
            {line.words.map((w) => (
              <span key={w.s} className="w">
                {emphasised(w)
                  ? [...w.w].map((ch, k) => (
                      // biome-ignore lint/suspicious/noArrayIndexKey: letters of a fixed word
                      <span key={k} className="g">
                        {ch}
                      </span>
                    ))
                  : w.w}
              </span>
            ))}
          </button>
        ))}
      </div>
    </div>
  );
}

function Queue({ current }: { current: number }) {
  return (
    <ol className="queue">
      {tracks.map((t, i) => (
        <li key={t.title}>
          <button
            type="button"
            className="q-row"
            aria-current={i === current}
            onClick={() => {
              player.go(i);
              player.play();
            }}
          >
            <Art art={t.art} size={34} />
            <span className="q-text">
              <span className="q-title">{t.title}</span>
              <span className="q-artist">{t.artist}</span>
            </span>
            <span className="q-time">{i === current ? "Now playing" : clock(t.duration)}</span>
          </button>
        </li>
      ))}
    </ol>
  );
}

function Search({ service, onPick }: { service: string; onPick: () => void }) {
  const [q, setQ] = useState("");
  const hits = tracks
    .map((t, i) => ({ t, i }))
    .filter(({ t }) => `${t.title} ${t.artist} ${t.album}`.toLowerCase().includes(q.toLowerCase()));
  const pick = (i: number) => {
    player.go(i);
    player.play();
    onPick();
  };
  return (
    <div className="search">
      <label className="field">
        <IconSearch size={12} />
        <input
          value={q}
          onChange={(e) => setQ(e.target.value)}
          placeholder={`Search ${service}`}
          aria-label={`Search ${service}`}
        />
      </label>
      <div className="s-label">{q ? `${hits.length} results` : "Played lately"}</div>
      <div className="s-grid">
        {hits.map(({ t, i }) => (
          <button type="button" key={t.title} className="s-card" onClick={() => pick(i)}>
            <Art art={t.art} />
            <span className="s-title">{t.title}</span>
            <span className="s-sub">{t.album}</span>
          </button>
        ))}
      </div>
    </div>
  );
}
