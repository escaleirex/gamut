"use client";

import { useEffect, useRef, useState } from "react";
import {
  IconCalendar,
  IconCollapse,
  IconCpu,
  IconExpand,
  IconMinus,
  IconPlus,
  IconTimer,
  IconVideo,
} from "./icons";

export type CardId = "weather" | "calendar" | "timer" | "system";
export type HomeCard = { id: CardId; full: boolean };
export const defaultHome: HomeCard[] = [
  { id: "weather", full: true },
  { id: "calendar", full: false },
  { id: "timer", full: false },
  { id: "system", full: true },
];
const titles: Record<CardId, string> = {
  weather: "Weather",
  calendar: "Calendar",
  timer: "Timer",
  system: "System",
};

// CPU and GPU are sampled every second from the moment the island mounts, like the app,
// so the charts are already full when Home opens.
const N = 40;
const samples = { cpu: [] as number[], gpu: [] as number[], at: 0 };
let sampler: ReturnType<typeof setInterval> | undefined;
const walk = (v: number, lo: number, hi: number) => Math.min(hi, Math.max(lo, v + (Math.random() - 0.5) * 9));
function sample() {
  const c = samples.cpu.at(-1) ?? 70;
  const g = samples.gpu.at(-1) ?? 36;
  samples.cpu = [...samples.cpu, walk(c, 48, 92)].slice(-N - 1);
  samples.gpu = [...samples.gpu, walk(g, 18, 62)].slice(-N - 1);
  samples.at = performance.now();
}
export function startSampler() {
  if (sampler) return;
  for (let i = 0; i <= N; i++) sample();
  sampler = setInterval(sample, 1000);
}

/** Columns: a full card stands alone, two half cards stack. */
function columns(cards: HomeCard[]) {
  const cols: HomeCard[][] = [];
  for (const c of cards) {
    const last = cols.at(-1);
    if (!c.full && last && last.length === 1 && !last[0].full) last.push(c);
    else cols.push([c]);
  }
  return cols;
}

export function Home({
  cards,
  setCards,
  edit,
}: {
  cards: HomeCard[];
  setCards: (c: HomeCard[]) => void;
  edit: boolean;
}) {
  const dragged = useRef<CardId | null>(null);
  const removed = defaultHome.filter((d) => !cards.some((c) => c.id === d.id));

  const swap = (a: CardId, b: CardId) => {
    if (a === b) return;
    const next = [...cards];
    const i = next.findIndex((c) => c.id === a);
    const j = next.findIndex((c) => c.id === b);
    [next[i], next[j]] = [next[j], next[i]];
    setCards(next);
  };

  return (
    <div className="pg-home" data-edit={edit}>
      {columns(cards).map((col) => (
        <div className="h-col" key={col.map((c) => c.id).join()}>
          {col.map((c) => (
            <section
              key={c.id}
              className="card h-card"
              data-full={c.full}
              data-card={c.id}
              draggable={edit}
              aria-label={titles[c.id]}
              onDragStart={(e) => {
                dragged.current = c.id;
                e.dataTransfer.effectAllowed = "move";
              }}
              onDragOver={(e) => edit && dragged.current && e.preventDefault()}
              onDrop={(e) => {
                e.preventDefault();
                if (dragged.current) swap(dragged.current, c.id);
                dragged.current = null;
              }}
            >
              {edit && (
                <div className="h-edit">
                  <button
                    type="button"
                    className="round"
                    aria-label={
                      c.full ? `Make ${titles[c.id]} half height` : `Make ${titles[c.id]} full height`
                    }
                    onClick={() => setCards(cards.map((x) => (x.id === c.id ? { ...x, full: !x.full } : x)))}
                  >
                    {c.full ? <IconCollapse size={11} /> : <IconExpand size={11} />}
                  </button>
                  <button
                    type="button"
                    className="round"
                    aria-label={`Remove ${titles[c.id]}`}
                    onClick={() => setCards(cards.filter((x) => x.id !== c.id))}
                  >
                    <IconMinus size={11} />
                  </button>
                </div>
              )}
              {c.id === "weather" && <Weather full={c.full} />}
              {c.id === "calendar" && <Calendar full={c.full} />}
              {c.id === "timer" && <Timer full={c.full} />}
              {c.id === "system" && <SystemCard full={c.full} />}
            </section>
          ))}
        </div>
      ))}
      {edit && (
        <div className="h-col h-add">
          <div className="h-add-title">Add</div>
          {removed.length === 0 && <div className="muted small">Every card is on Home</div>}
          {removed.map((c) => (
            <button
              type="button"
              key={c.id}
              className="h-add-row"
              onClick={() => setCards([...cards, { ...c }])}
            >
              {titles[c.id]}
              <IconPlus size={12} />
            </button>
          ))}
        </div>
      )}
    </div>
  );
}

function Sky({ kind, size = 16 }: { kind: "sun" | "partly" | "cloud" | "rain"; size?: number }) {
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" aria-hidden="true">
      {(kind === "sun" || kind === "partly") && (
        <circle cx={kind === "sun" ? 12 : 9} cy={kind === "sun" ? 12 : 9} r="4.5" fill="#FCD34D" />
      )}
      {kind !== "sun" && (
        <path
          d="M8 19h9a4 4 0 0 0 .4-8 5.5 5.5 0 0 0-10.6 1.6A3.2 3.2 0 0 0 8 19z"
          fill={kind === "partly" ? "#E8E8EE" : "#C9CBD6"}
        />
      )}
      {kind === "rain" && (
        <path d="M9 21l-1 2M13 21l-1 2M17 21l-1 2" stroke="#7DD3FC" strokeWidth="1.6" strokeLinecap="round" />
      )}
    </svg>
  );
}

function Weather({ full }: { full: boolean }) {
  const hours: [string, "sun" | "partly" | "cloud" | "rain", number][] = [
    ["Now", "partly", 17],
    ["15", "partly", 18],
    ["16", "sun", 18],
    ["17", "cloud", 16],
  ];
  const days: [string, "sun" | "partly" | "cloud" | "rain", number, number][] = [
    ["Today", "partly", 19, 12],
    ["Fri", "rain", 16, 11],
    ["Sat", "cloud", 17, 12],
    ["Sun", "sun", 19, 13],
  ];
  return (
    <>
      <header className="c-head">
        <Sky kind="partly" />
        Weather
      </header>
      <div className="w-now">
        <div>
          <div className="w-temp">17°</div>
          <div className="w-desc">Partly cloudy</div>
          <div className="muted small">H:19° L:12°</div>
          <div className="muted small">Lisbon</div>
        </div>
        <Sky kind="partly" size={34} />
      </div>
      {full && (
        <div className="w-grid">
          {hours.map(([h, k, t]) => (
            <div key={h}>
              <span className="muted">{h}</span>
              <Sky kind={k} size={14} />
              <b>{t}°</b>
            </div>
          ))}
          {days.map(([d, k, hi, lo]) => (
            <div key={d}>
              <span className="muted">{d}</span>
              <Sky kind={k} size={14} />
              <b>{hi}°</b>
              <span className="muted">{lo}°</span>
            </div>
          ))}
        </div>
      )}
    </>
  );
}

function Calendar({ full }: { full: boolean }) {
  const [mode, setMode] = useState<"month" | "today">("month");
  const now = new Date();
  const y = now.getFullYear();
  const m = now.getMonth();
  const first = new Date(y, m, 1).getDay();
  const days = new Date(y, m + 1, 0).getDate();
  const busy = (d: number) => (d * 7 + m) % 5 === 0 || d === now.getDate();
  const cells: (number | null)[] = [
    ...Array(first).fill(null),
    ...Array.from({ length: days }, (_, i) => i + 1),
  ];
  return (
    <>
      <header className="c-head">
        <IconCalendar size={14} />
        {now.toLocaleString("en", { month: "long" })}
        <fieldset className="seg" aria-label="Calendar view">
          {(["month", "today"] as const).map((v) => (
            <button type="button" key={v} aria-pressed={mode === v} onClick={() => setMode(v)}>
              {v === "month" ? "Month" : "Today"}
            </button>
          ))}
        </fieldset>
      </header>
      {mode === "month" ? (
        <div className="cal" data-full={full}>
          {["S", "M", "T", "W", "T", "F", "S"].map((d, i) => (
            // biome-ignore lint/suspicious/noArrayIndexKey: weekday letters repeat
            <span key={i} className="cal-dow">
              {d}
            </span>
          ))}
          {cells.map((d, i) => (
            <span
              // biome-ignore lint/suspicious/noArrayIndexKey: blank leading cells
              key={i}
              className="cal-day"
              data-today={d === now.getDate()}
              data-busy={d !== null && busy(d)}
              data-weekend={i % 7 === 0 || i % 7 === 6}
            >
              {d}
            </span>
          ))}
        </div>
      ) : (
        <ul className="agenda">
          <li>
            <span className="a-bar" />
            <span>
              <b>Design review</b>
              <span className="muted small">14:00 to 14:45</span>
            </span>
            <button type="button" className="join">
              <IconVideo size={13} />
              Join
            </button>
          </li>
          <li>
            <span className="a-bar" style={{ background: "#7DD3FC" }} />
            <span>
              <b>1:1 with Sam</b>
              <span className="muted small">16:30 to 17:00</span>
            </span>
          </li>
          <li>
            <span className="a-bar" style={{ background: "#FCD34D" }} />
            <span>
              <b>Release 1.10</b>
              <span className="muted small">All day</span>
            </span>
          </li>
        </ul>
      )}
    </>
  );
}

function Timer({ full }: { full: boolean }) {
  const [end, setEnd] = useState<number | null>(null);
  const [total, setTotal] = useState(0);
  const [left, setLeft] = useState(0);
  const [paused, setPaused] = useState<number | null>(null);
  const bar = useRef<HTMLDivElement>(null);

  useEffect(() => {
    if (end === null || paused !== null) return;
    let raf = 0;
    const tick = () => {
      const ms = Math.max(0, end - Date.now());
      setLeft(Math.ceil(ms / 1000));
      bar.current?.style.setProperty("--x", String(1 - ms / total));
      if (ms > 0) raf = requestAnimationFrame(tick);
      else setEnd(null);
    };
    raf = requestAnimationFrame(tick);
    return () => cancelAnimationFrame(raf);
  }, [end, paused, total]);

  const start = (min: number) => {
    setTotal(min * 60_000);
    setPaused(null);
    setEnd(Date.now() + min * 60_000);
  };
  const running = end !== null;
  const readout = running
    ? `${Math.floor(left / 60)}:${String(left % 60).padStart(2, "0")}`
    : total
      ? "Done"
      : "--:--";

  return (
    <>
      <header className="c-head">
        <IconTimer size={14} />
        Timer
      </header>
      <button
        type="button"
        className="t-read"
        data-full={full}
        disabled={!running}
        aria-label={paused !== null ? "Resume timer" : "Pause timer"}
        onClick={() => {
          if (end === null) return;
          if (paused === null) setPaused(end - Date.now());
          else {
            setEnd(Date.now() + paused);
            setPaused(null);
          }
        }}
      >
        {readout}
        {paused !== null && <span className="muted small"> paused</span>}
      </button>
      <div ref={bar} className="t-bar" />
      <div className="t-presets">
        {[5, 15, 25, 45].map((m) => (
          <button type="button" key={m} className="chip" onClick={() => start(m)}>
            {m} min
          </button>
        ))}
      </div>
    </>
  );
}

function Chart({ data, color, label }: { data: "cpu" | "gpu"; color: string; label: string }) {
  const g = useRef<SVGGElement>(null);
  const line = useRef<SVGPathElement>(null);
  const area = useRef<SVGPathElement>(null);
  const value = useRef<HTMLSpanElement>(null);
  const seen = useRef(0);
  const W = 200;
  const H = 56;
  const dx = W / (N - 1);

  useEffect(() => {
    let raf = 0;
    const loop = () => {
      if (seen.current !== samples.at) {
        seen.current = samples.at;
        const pts = samples[data].map((v, i) => [i * dx, H - (v / 100) * H] as const);
        // Catmull-Rom to Bézier: a smooth line through every sample.
        let d = `M${pts[0][0]},${pts[0][1]}`;
        for (let i = 1; i < pts.length; i++) {
          const p0 = pts[i - 2] ?? pts[i - 1];
          const p1 = pts[i - 1];
          const p2 = pts[i];
          const p3 = pts[i + 1] ?? p2;
          d += `C${p1[0] + (p2[0] - p0[0]) / 6},${p1[1] + (p2[1] - p0[1]) / 6} ${p2[0] - (p3[0] - p1[0]) / 6},${p2[1] - (p3[1] - p1[1]) / 6} ${p2[0]},${p2[1]}`;
        }
        line.current?.setAttribute("d", d);
        area.current?.setAttribute("d", `${d}L${pts.at(-1)?.[0]},${H}L0,${H}Z`);
        if (value.current) value.current.textContent = `${Math.round(samples[data].at(-1) ?? 0)}%`;
      }
      // Scroll by the time since the last sample, so the line moves every frame.
      const k = Math.min(1, (performance.now() - samples.at) / 1000);
      g.current?.setAttribute("transform", `translate(${(-k * dx).toFixed(2)} 0)`);
      raf = requestAnimationFrame(loop);
    };
    raf = requestAnimationFrame(loop);
    return () => cancelAnimationFrame(raf);
  }, [data, dx]);

  return (
    <div className="chart">
      <div className="chart-head">
        <span className="muted small">{label}</span>
        <span ref={value} className="chart-val" style={{ color }} />
      </div>
      <svg viewBox={`0 0 ${W} ${H}`} preserveAspectRatio="none" aria-hidden="true">
        <defs>
          <linearGradient id={`fill-${data}`} x1="0" y1="0" x2="0" y2="1">
            <stop offset="0" stopColor={color} stopOpacity=".35" />
            <stop offset="1" stopColor={color} stopOpacity="0" />
          </linearGradient>
        </defs>
        <line x1="0" x2={W} y1={H / 2} y2={H / 2} stroke="rgba(255,255,255,.08)" />
        <g ref={g}>
          <path ref={area} fill={`url(#fill-${data})`} />
          <path ref={line} fill="none" stroke={color} strokeWidth="1.6" vectorEffect="non-scaling-stroke" />
        </g>
      </svg>
    </div>
  );
}

function SystemCard({ full }: { full: boolean }) {
  return (
    <>
      <header className="c-head">
        <IconCpu size={14} />
        System
      </header>
      <Chart data="cpu" color="#FCD34D" label="CPU" />
      {full && <Chart data="gpu" color="#C4B5FD" label="GPU" />}
      <div className="sys-bars">
        <div>
          <span className="muted small">Memory</span>
          <span className="small">9.6 / 16 GB</span>
          <i style={{ "--x": 0.6, "--c": "#7DD3FC" } as React.CSSProperties} />
        </div>
        {full && (
          <div>
            <span className="muted small">Battery</span>
            <span className="small">82% · 38m to full</span>
            <i style={{ "--x": 0.82, "--c": "#34D399" } as React.CSSProperties} />
          </div>
        )}
      </div>
    </>
  );
}
