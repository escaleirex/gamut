"use client";

import { type ReactNode, useEffect, useRef, useState } from "react";
import { type Tab, tourIsland } from "./island/Island";

const STEPS: { tab: Tab; id: string; label: string; title: string; text: string }[] = [
  {
    tab: "playing",
    id: "music",
    label: "Music",
    title: "Lyrics, word by word",
    text: "Cider, Apple Music or Spotify on the left ear. Songs that Apple times by word light up as they are sung.",
  },
  {
    tab: "sessions",
    id: "agents",
    label: "Agents",
    title: "Every agent, one glance up",
    text: "T3 Code threads from every Mac, grouped by project. Read them, reply, allow or deny a command.",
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
];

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
        tourIsland(n >= 0 ? STEPS[n].tab : roomy ? "playing" : null);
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
    return () => {
      steps.disconnect();
      away.disconnect();
      fit.disconnect();
    };
  }, []);

  return (
    <section ref={root} className="tour" aria-labelledby="hero-title">
      <div className="tour-stage">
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
                <h2>{s.title}</h2>
                <p className="lede">{s.text}</p>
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
