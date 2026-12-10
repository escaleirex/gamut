"use client";

import gsap from "gsap";
import { useEffect, useRef, useState } from "react";

const RAW =
  "so the thing i want to change is how the island opens when i hold the key and the words show up while i am still talking";
const CLEAN =
  "So the thing I want to change is how the island opens when I hold the key, and the words show up while I'm still talking.";

// Plays once when scrolled into view: words appear as spoken, get tidied, then are typed.
export function Dictation() {
  const root = useRef<HTMLDivElement>(null);
  const tl = useRef<gsap.core.Timeline | null>(null);
  const [phase, setPhase] = useState<"listen" | "tidy" | "typed">("listen");

  useEffect(() => {
    const el = root.current;
    if (!el) return;
    const words = el.querySelectorAll(".d-raw span");
    const clean = el.querySelector(".d-clean");
    const field = el.querySelector(".d-typed");
    const island = el.querySelector(".d-island");
    const out = { n: 0 };
    const mm = gsap.matchMedia();
    mm.add({ reduce: "(prefers-reduced-motion: reduce)" }, (ctx) => {
      if (ctx.conditions?.reduce) {
        setPhase("typed");
        gsap.set(words, { opacity: 0 });
        gsap.set(clean, { opacity: 1 });
        if (field) field.textContent = CLEAN;
        return;
      }
      const t = gsap.timeline({ paused: true });
      t.set(words, { opacity: 0, y: 4 })
        .set(clean, { opacity: 0 })
        .set(island, { opacity: 1, scale: 1 })
        .call(() => setPhase("listen"))
        .call(() => {
          if (field) field.textContent = "";
        })
        .to(words, { opacity: 1, y: 0, duration: 0.22, stagger: 0.13, ease: "power2.out" }, 0.3)
        .call(() => setPhase("tidy"), [], "+=0.3")
        .to(words, { opacity: 0, duration: 0.25 }, "+=0.7")
        .to(clean, { opacity: 1, duration: 0.3 }, "<0.1")
        .to(island, { opacity: 0, scale: 0.94, duration: 0.35, ease: "power2.in" }, "+=1.2")
        .call(() => setPhase("typed"))
        .to(out, {
          n: CLEAN.length,
          duration: 1.6,
          ease: "none",
          onUpdate: () => {
            if (field) field.textContent = CLEAN.slice(0, Math.round(out.n));
          },
        });
      tl.current = t;
      const io = new IntersectionObserver(
        ([e]) => {
          if (e.isIntersecting) {
            t.play(0);
            io.disconnect();
          }
        },
        { threshold: 0.5 },
      );
      io.observe(el);
      return () => io.disconnect();
    });
    return () => mm.revert();
  }, []);

  return (
    <div ref={root} className="dict">
      <div className="d-island" data-phase={phase}>
        <div className="d-top">
          <svg width="14" height="14" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">
            <path d="M12 2.5a3.5 3.5 0 0 1 3.5 3.5v6a3.5 3.5 0 1 1-7 0V6A3.5 3.5 0 0 1 12 2.5zM6 11c.6 0 1 .4 1 1a5 5 0 0 0 10 0c0-.6.4-1 1-1s1 .4 1 1a7 7 0 0 1-6 6.9V21h-2v-2.1A7 7 0 0 1 5 12c0-.6.4-1 1-1z" />
          </svg>
          <span className="d-state">{phase === "tidy" ? "Tidying" : "Listening"}</span>
          <span className="d-wave" data-on={phase === "listen"}>
            {[0, 1, 2, 3, 4, 5, 6].map((i) => (
              <i key={i} />
            ))}
          </span>
        </div>
        <p className="d-text">
          <span className="d-raw">
            {RAW.split(" ").map((w, i) => (
              // biome-ignore lint/suspicious/noArrayIndexKey: fixed sentence
              <span key={i}>{w} </span>
            ))}
          </span>
          <span className="d-clean">{CLEAN}</span>
        </p>
      </div>
      <div className="d-app">
        <div className="d-app-bar">
          <i />
          <i />
          <i />
          <span>Messages</span>
        </div>
        <div className="d-bubble">Can you write up what you want changed?</div>
        <div className="d-input">
          <span className="d-typed" />
          <span className="d-caret" data-on={phase === "typed"} />
        </div>
      </div>
      <button type="button" className="d-replay" onClick={() => tl.current?.play(0)}>
        Play again
      </button>
    </div>
  );
}
