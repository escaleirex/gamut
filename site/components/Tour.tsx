"use client";

import { type ReactNode, useEffect, useRef, useState } from "react";
import { Dictation } from "./Dictation";
import { type Tab, tourIsland } from "./island/Island";

/** A supported app, linked to its own site in a new tab. */
function Ext({ href, children }: { href: string; children: ReactNode }) {
  return (
    <a className="ext" href={href} target="_blank" rel="noreferrer">
      {children}
      <svg width="12" height="12" viewBox="0 0 12 12" fill="none" aria-label="(opens in a new tab)">
        <path d="M4 2.5h5.5V8M9.5 2.5 3 9" stroke="currentColor" strokeWidth="1.4" strokeLinecap="round" />
      </svg>
    </a>
  );
}

// tab null: the island folds and the dictation demo takes its place.
const STEPS: {
  tab: Tab | null;
  id: string;
  label: string;
  title: ReactNode;
  text: ReactNode;
  statement?: boolean;
}[] = [
  {
    tab: "playing",
    id: "music",
    label: "Music",
    title: "Lyrics, word by word",
    text: (
      <>
        <Ext href="https://www.apple.com/apple-music/">Apple Music</Ext> and{" "}
        <Ext href="https://www.spotify.com/">Spotify</Ext> on the left ear, and{" "}
        <Ext href="https://cider.sh/">Cider</Ext> too. Songs timed by word light up as they are sung.
      </>
    ),
  },
  {
    tab: "sessions",
    id: "agents",
    label: "Agents",
    title: "Every agent, one glance up",
    text: (
      <>
        <Ext href="https://claude.com/claude-code">Claude Code</Ext>,{" "}
        <Ext href="https://openai.com/codex/">Codex</Ext>, <Ext href="https://cursor.com/">Cursor</Ext>,{" "}
        <Ext href="https://github.com/features/copilot">GitHub Copilot</Ext> and{" "}
        <Ext href="https://github.com/pingdotgg/t3code">T3 Code</Ext>, with{" "}
        <Ext href="https://antigravity.google/">Antigravity</Ext> through T3. Reply, allow or deny from the
        notch.
      </>
    ),
  },
  {
    tab: "home",
    id: "pages",
    label: "Home",
    title: "Your day on the notch",
    text: "Weather, a month calendar, a timer and live CPU and GPU. Drag the cards into your own order.",
  },
  {
    tab: "files",
    id: "files",
    label: "Files",
    title: "Drop it on the notch",
    text: "Files wait on a shelf until you drag them out. Let go on AirDrop to send them.",
  },
  {
    tab: "clipboard",
    id: "clipboard",
    label: "Clipboard",
    title: "The last 30 things you copied",
    text: "Search, pin, and paste with ⌘1 to ⌘9. Copies from password managers are never kept.",
  },
  {
    tab: "notes",
    id: "notes",
    label: "Notes",
    title: "Apple Notes, in rich text",
    text: "Titles, headings, lists and bold, saved back to Notes as you type.",
  },
  {
    tab: null,
    id: "dictation",
    label: "Dictation",
    title: (
      <>
        Hold <kbd className="big-kbd">Right ⌘</kbd> and talk
      </>
    ),
    text: "Words appear as you say them, get punctuation from a small model on your Mac, and are typed into your app.",
  },
  {
    tab: null,
    id: "under-the-hood",
    label: "Under the hood",
    statement: true,
    title: (
      <>
        <b>Under 1% CPU</b> while it waits, and nothing polled while it is closed. <b>No account</b>, no
        analytics. <b>Liquid Glass</b> on macOS 26. <b>Updates itself</b> from GitHub releases.
      </>
    ),
    text: "",
  },
];
const DICT = STEPS.findIndex((s) => s.tab === null);

// One desktop that stays put while you scroll; each step opens the real island on its page.
export function Tour({ hero }: { hero: ReactNode }) {
  const root = useRef<HTMLElement>(null);
  const [step, setStep] = useState(-1);

  useEffect(() => {
    const el = root.current;
    if (!el) return;
    const center = { rootMargin: "-50% 0px -50% 0px" };
    const steps = new IntersectionObserver((entries) => {
      for (const e of entries) {
        if (!e.isIntersecting) continue;
        const n = Number((e.target as HTMLElement).dataset.step);
        setStep(n);
        // The hero holds the player open too, unless a short phone has no room for it under the copy.
        const roomy = window.innerWidth > 720 || window.innerHeight >= 800;
        // The island may grow down to just above the copy on screen.
        const copy = n >= 0 ? el.querySelectorAll(".tour-cap")[n] : el.querySelector(".tour-hero");
        const room = (copy?.getBoundingClientRect().top ?? 0) - 48;
        tourIsland(n >= 0 ? STEPS[n].tab : roomy ? "playing" : null, room);
      }
    }, center);
    for (const m of el.querySelectorAll("[data-step]")) steps.observe(m);
    const away = new IntersectionObserver(([e]) => {
      if (!e.isIntersecting) tourIsland(null);
    }, center);
    away.observe(el);
    // Phones pin the caption just under the island, whatever its height.
    const island = document.querySelector(".island");
    const fit = new ResizeObserver(() => {
      if (island) el.style.setProperty("--island-bottom", `${island.getBoundingClientRect().bottom}px`);
    });
    if (island) fit.observe(island);
    // The sky behind the stage slides with the scroll, night to dawn.
    let frame = 0;
    const scroll = () => {
      cancelAnimationFrame(frame);
      frame = requestAnimationFrame(() => {
        const r = el.getBoundingClientRect();
        const p = Math.min(1, Math.max(0, -r.top / (r.height - window.innerHeight)));
        el.style.setProperty("--p", p.toFixed(4));
      });
    };
    scroll();
    window.addEventListener("scroll", scroll, { passive: true });
    return () => {
      cancelAnimationFrame(frame);
      window.removeEventListener("scroll", scroll);
      steps.disconnect();
      away.disconnect();
      fit.disconnect();
    };
  }, []);

  return (
    <section ref={root} className="tour" aria-labelledby="hero-title">
      <div className="tour-stage">
        <div className="tour-sky" aria-hidden="true" />
        <div className="tour-dict" data-on={step === DICT} inert={step !== DICT}>
          <Dictation active={step === DICT} />
        </div>
        <div className="wrap tour-copy">
          <div className="tour-hero" data-on={step < 0} inert={step >= 0}>
            {hero}
          </div>
          <nav className="tour-index" aria-label="Pages" data-on={step >= 0} inert={step < 0}>
            {STEPS.map((s, i) => (
              <a key={s.id} href={`#${s.id}`} aria-current={i === step ? "step" : undefined}>
                {s.label}
              </a>
            ))}
          </nav>
          <div className="tour-caps">
            {STEPS.map((s, i) => (
              <div key={s.id} className="tour-cap" data-on={i === step}>
                {s.statement ? (
                  <p className="tour-statement">{s.title}</p>
                ) : (
                  <>
                    <h2>{s.title}</h2>
                    <p className="lede">{s.text}</p>
                  </>
                )}
              </div>
            ))}
          </div>
        </div>
      </div>
      <div className="tour-marks" aria-hidden="true">
        <div data-step={-1} />
        {STEPS.map((s, i) => (
          <div key={s.id} id={s.id} data-step={i} />
        ))}
      </div>
    </section>
  );
}
