"use client";

import gsap from "gsap";
import { Flip } from "gsap/Flip";
import { type ComponentType, useCallback, useEffect, useLayoutEffect, useRef, useState } from "react";
import { Art } from "./Art";
import { defaultHome, Home, type HomeCard, startSampler } from "./Home";
import {
  IconBox,
  IconCheck,
  IconClipboard,
  IconGauge,
  IconGear,
  IconGrid,
  IconHome,
  IconNote,
  IconNotes,
  IconPlus,
  IconRobot,
  IconWarning,
} from "./icons";
import { Notes, type Settings, SettingsPage, Usage } from "./Misc";
import { Playing, usePlayer } from "./Playing";
import { player, tracks } from "./player";
import { demoThreads, Sessions, statusColor, type Thread } from "./Sessions";
import { type Clip, Clipboard, demoClips, Files, type Staged } from "./Shelves";
import "./island.css";

gsap.registerPlugin(Flip);

export type Tab = "home" | "playing" | "sessions" | "files" | "clipboard" | "notes" | "usage" | "settings";
const TABS: { id: Tab; title: string; Icon: ComponentType<{ size?: number }> }[] = [
  { id: "home", title: "Home", Icon: IconHome },
  { id: "playing", title: "Playing", Icon: IconNote },
  { id: "sessions", title: "Sessions", Icon: IconRobot },
  { id: "files", title: "Files", Icon: IconBox },
  { id: "clipboard", title: "Clipboard", Icon: IconClipboard },
  { id: "notes", title: "Notes", Icon: IconNotes },
  { id: "usage", title: "Usage", Icon: IconGauge },
];

/** Open the island from anywhere on the page: `openIsland("clipboard")`. */
export const openIsland = (tab: Tab) => window.dispatchEvent(new CustomEvent("gamut:open", { detail: tab }));
/** The scroll tour drives the island: a tab holds it open there, null hands it back.
 *  `room` is the free height under the screen edge; the open island grows into it. */
export const tourIsland = (tab: Tab | null, room = 0) =>
  window.dispatchEvent(new CustomEvent("gamut:tour", { detail: { tab, room } }));

const NOTCH = 188;
const BAR = 32;
const EAR = 74;

export function Island({ version }: { version: string }) {
  const p = usePlayer();
  const shell = useRef<HTMLDivElement>(null);
  const panel = useRef<HTMLDivElement>(null);
  const page = useRef<HTMLDivElement>(null);
  const flip = useRef<Flip.FlipState | null>(null);
  const motion = useRef(true);
  const pinned = useRef(false);
  const touched = useRef(false);
  const touring = useRef(false);
  const hoverTimer = useRef<ReturnType<typeof setTimeout>>(undefined);

  const [booted, setBooted] = useState(false);
  const [room, setRoom] = useState(0);
  const [open, setOpen] = useState(false);
  const [ever, setEver] = useState(false);
  const [tab, setTab] = useState<Tab>("home");
  const [float, setFloat] = useState(false);
  const [vw, setVw] = useState(1440);
  const [threads, setThreads] = useState<Thread[]>(() => demoThreads(0));
  const [signal, setSignal] = useState(false);
  const [files, setFiles] = useState<Staged[]>([]);
  const [clips, setClips] = useState<Clip[]>(() => demoClips(0));
  const [home, setHome] = useState<HomeCard[]>(defaultHome);
  const [homeEdit, setHomeEdit] = useState(false);
  const [composing, setComposing] = useState(false);
  const [settings, setSettings] = useState<Settings>({
    service: "Cider",
    hoverOpens: true,
    counts: true,
    lyrics: true,
    covers: true,
  });

  const working = threads.filter((t) => t.status === "working").length;
  const waiting = threads.filter((t) => t.status === "waiting").length;
  const restingCounts = settings.counts && working + waiting > 0;
  const mode = !booted
    ? "idle"
    : open
      ? "open"
      : p.playing || signal || waiting > 0 || restingCounts
        ? "compact"
        : "idle";
  const openW = float ? vw - 16 : Math.min(800, vw - 24);

  // ---- open / close -------------------------------------------------------
  const wasOpen = useRef(false);
  const show = useCallback((t?: Tab, pin = false) => {
    clearTimeout(hoverTimer.current);
    if (pin) pinned.current = true;
    touched.current = true;
    if (t) setTab(t);
    setEver(true);
    setOpen(true);
  }, []);
  const hide = useCallback(() => {
    clearTimeout(hoverTimer.current);
    pinned.current = false;
    setOpen(false);
    setHomeEdit(false);
  }, []);

  // ---- the morph ------------------------------------------------------------
  const morph = useCallback(
    (instant = false) => {
      const el = shell.current;
      if (!el) return;
      const content = panel.current?.offsetHeight ?? 300;
      // Desktop tour: one fixed scale and a floor on the height, so tabs do not resize the island.
      const grow = mode === "open" && !float && room > 0 ? 1.1 : 1;
      const size =
        mode === "open"
          ? { width: openW, height: content, r: float ? 30 : 32 }
          : mode === "compact"
            ? float
              ? { width: 210, height: 36, r: 18 }
              : { width: NOTCH + EAR * 2, height: BAR, r: 12 }
            : float
              ? { width: 120, height: 36, r: 18 }
              : { width: NOTCH, height: BAR, r: 10 };
      const opening = mode === "open";
      const settled = wasOpen.current && opening;
      wasOpen.current = opening;
      const d = instant || !motion.current ? 0 : settled ? 0.4 : opening ? 0.56 : 0.42;
      gsap.to(el, {
        width: size.width,
        height: size.height,
        "--r": `${size.r}px`,
        scale: grow,
        transformOrigin: "50% 0%",
        duration: d,
        ease: settled ? "power2.inOut" : opening ? "back.out(1.15)" : "power3.out",
        overwrite: "auto",
      });
      gsap.to(el, {
        opacity: float && mode === "idle" ? 0 : 1,
        duration: d * 0.6,
        overwrite: "auto",
      });
    },
    [mode, openW, float, room],
  );
  useLayoutEffect(() => morph(), [morph]);

  // Content fades: the compact ears leave fast, the panel arrives after the shape starts.
  useLayoutEffect(() => {
    const m = motion.current;
    const ears = shell.current?.querySelector(".i-compact");
    if (ears)
      gsap.to(ears, {
        opacity: mode === "compact" ? 1 : 0,
        duration: m ? (mode === "compact" ? 0.25 : 0.1) : 0,
        delay: mode === "compact" && m ? 0.12 : 0,
      });
    if (panel.current)
      gsap.to(panel.current, {
        opacity: open ? 1 : 0,
        scale: open ? 1 : 0.96,
        duration: m ? (open ? 0.3 : 0.12) : 0,
        delay: open && m ? 0.08 : 0,
        ease: "power2.out",
      });
  }, [mode, open]);

  // The panel follows its page's height.
  useEffect(() => {
    const el = panel.current;
    if (!el) return;
    let last = el.offsetHeight;
    const ro = new ResizeObserver(() => {
      if (el.offsetHeight === last) return;
      last = el.offsetHeight;
      morph();
    });
    ro.observe(el);
    return () => ro.disconnect();
  }, [morph]);

  // ---- tabs -------------------------------------------------------------------
  const select = (t: Tab) => {
    if (t === tab) return;
    flip.current = Flip.getState(".i-tab, .i-pill");
    setComposing(false);
    setHomeEdit(false);
    setTab(t);
  };
  const selectRef = useRef(select);
  selectRef.current = select;
  // biome-ignore lint/correctness/useExhaustiveDependencies: runs after each tab change to animate it
  useLayoutEffect(() => {
    if (flip.current) {
      Flip.from(flip.current, { duration: motion.current ? 0.3 : 0, ease: "power3.out", nested: true });
      flip.current = null;
    }
    if (page.current && motion.current)
      gsap.fromTo(
        page.current,
        { opacity: 0, y: 6 },
        { opacity: 1, y: 0, duration: 0.28, ease: "power2.out" },
      );
  }, [tab]);

  const dragTab = useRef<number | null>(null);
  const onBarMove = (e: React.PointerEvent) => {
    if (dragTab.current === null || Math.abs(e.clientX - dragTab.current) < 6) return;
    const hit = document
      .elementsFromPoint(e.clientX, e.clientY)
      .find((n) => n instanceof HTMLElement && n.dataset.tab) as HTMLElement | undefined;
    if (hit?.dataset.tab) select(hit.dataset.tab as Tab);
  };

  const update = useCallback(
    (id: string, fn: (t: Thread) => Thread) => setThreads((all) => all.map((t) => (t.id === id ? fn(t) : t))),
    [],
  );

  // ---- boot, environment and global input -----------------------------------
  useEffect(() => {
    const mm = gsap.matchMedia();
    mm.add(
      { reduce: "(prefers-reduced-motion: reduce)", ok: "(prefers-reduced-motion: no-preference)" },
      (ctx) => {
        motion.current = !ctx.conditions?.reduce;
      },
    );
    const narrow = matchMedia("(max-width: 720px)");
    const size = () => {
      setFloat(narrow.matches);
      setVw(document.documentElement.clientWidth);
    };
    size();
    window.addEventListener("resize", size);
    // Demo timestamps are set here, not during the prerender.
    setThreads(demoThreads(Date.now()));
    setClips(demoClips(Date.now()));
    startSampler();

    // The entrance: the notch sits empty, then the music starts and the ears grow out.
    const t1 = setTimeout(() => {
      setBooted(true);
      player.play();
    }, 1100);
    // An agent finishes, then another needs you.
    const t2 = setTimeout(
      () =>
        update("tabs", (t) => ({
          ...t,
          status: "done",
          detail: "Done",
          since: Date.now(),
          msgs: [
            ...t.msgs,
            {
              from: "agent",
              text: "Done: the highlight slides between tabs and the page fades in. Tests pass.",
            },
          ],
        })),
      7000,
    );
    const t3 = setTimeout(
      () => update("notes", (t) => ({ ...t, status: "waiting", since: Date.now(), ask: "bun run build" })),
      15000,
    );
    return () => {
      mm.revert();
      window.removeEventListener("resize", size);
      [t1, t2, t3].forEach(clearTimeout);
    };
  }, [update]);

  useEffect(() => {
    const onOpen = (e: Event) => show((e as CustomEvent<Tab>).detail, true);
    const onTour = (e: Event) => {
      const { tab: t, room: r } = (e as CustomEvent<{ tab: Tab | null; room: number }>).detail;
      touring.current = t !== null;
      setRoom(t ? r : 0);
      if (t) {
        if (open) selectRef.current(t);
        else show(t);
      } else hide(); // leaving the tour always folds it, even if a tab click pinned it
    };
    const outside = (e: PointerEvent) => {
      if (open && !touring.current && !shell.current?.contains(e.target as Node)) hide();
    };
    let lastMeta = 0;
    let clean = true;
    const keydown = (e: KeyboardEvent) => {
      if (e.key === "Escape" && open) hide();
      if (e.key !== "Meta" && e.key !== "Control") clean = false;
    };
    const keyup = (e: KeyboardEvent) => {
      if (e.key !== "Meta" && e.key !== "Control") return;
      const now = performance.now();
      if (clean && now - lastMeta < 380) {
        if (open) hide();
        else show(undefined, true);
        lastMeta = 0;
      } else lastMeta = now;
      clean = true;
    };
    const scroll = () => {
      if (open && !pinned.current && !touring.current && window.scrollY > 160) setOpen(false);
    };
    const hasFiles = (e: DragEvent) => e.dataTransfer?.types.includes("Files");
    const dragenter = (e: DragEvent) => {
      if (hasFiles(e)) show("files", true);
    };
    const dragover = (e: DragEvent) => hasFiles(e) && e.preventDefault();
    const drop = (e: DragEvent) => hasFiles(e) && e.preventDefault();
    const copy = () => {
      const text = document.getSelection()?.toString().trim();
      if (!text || shell.current?.contains(document.getSelection()?.anchorNode ?? null)) return;
      const kind: Clip["kind"] = /^https?:\/\/\S+$/.test(text)
        ? "Link"
        : /^#[0-9a-f]{6}$/i.test(text)
          ? "Color"
          : "Text";
      setClips((c) =>
        [
          { id: `u${Date.now()}`, kind, text: text.slice(0, 280), at: Date.now() },
          ...c.filter((x) => x.text !== text),
        ].slice(0, 30),
      );
    };
    window.addEventListener("gamut:open", onOpen);
    window.addEventListener("gamut:tour", onTour);
    document.addEventListener("pointerdown", outside);
    window.addEventListener("keydown", keydown);
    window.addEventListener("keyup", keyup);
    window.addEventListener("dragenter", dragenter);
    window.addEventListener("dragover", dragover);
    window.addEventListener("drop", drop);
    document.addEventListener("copy", copy);
    window.addEventListener("scroll", scroll, { passive: true });
    return () => {
      window.removeEventListener("scroll", scroll);
      window.removeEventListener("gamut:open", onOpen);
      window.removeEventListener("gamut:tour", onTour);
      document.removeEventListener("pointerdown", outside);
      window.removeEventListener("keydown", keydown);
      window.removeEventListener("keyup", keyup);
      window.removeEventListener("dragenter", dragenter);
      window.removeEventListener("dragover", dragover);
      window.removeEventListener("drop", drop);
      document.removeEventListener("copy", copy);
    };
  }, [open, show, hide]);

  // ---- agents -----------------------------------------------------------------
  const doneCount = useRef(threads.filter((t) => t.status === "done").length);
  useEffect(() => {
    const done = threads.filter((t) => t.status === "done").length;
    if (done > doneCount.current) {
      setSignal(true);
      const t = setTimeout(() => setSignal(false), 3000);
      doneCount.current = done;
      return () => clearTimeout(t);
    }
    doneCount.current = done;
  }, [threads]);
  const add = (t: Thread) => {
    setThreads((all) => [t, ...all]);
    setTimeout(
      () =>
        update(t.id, (x) => ({
          ...x,
          status: "done",
          detail: "Done",
          msgs: [
            ...x.msgs,
            { from: "tools", text: "Used 5 tools" },
            { from: "agent", text: "Done. I opened a branch with the change and the checks pass." },
          ],
        })),
      4500,
    );
  };

  // ---- hover zones ----------------------------------------------------------------
  const hover = (t: Tab) => (e: React.PointerEvent) => {
    if (e.pointerType !== "mouse" || !settings.hoverOpens || open) return;
    clearTimeout(hoverTimer.current);
    hoverTimer.current = setTimeout(() => show(t), 70);
  };
  const leave = (e: React.PointerEvent) => {
    if (e.pointerType !== "mouse") return;
    clearTimeout(hoverTimer.current);
    if (!pinned.current && !touring.current) hoverTimer.current = setTimeout(() => setOpen(false), 320);
  };

  const track = tracks[p.index];
  const titled = !float;
  const counts = (id: Tab) => (id === "sessions" ? threads.length : id === "files" ? files.length : 0);

  return (
    <div
      ref={shell}
      className="island"
      data-mode={mode}
      data-float={float}
      onPointerLeave={leave}
      onPointerEnter={() => clearTimeout(hoverTimer.current)}
      onPointerDown={() => {
        if (open) pinned.current = true;
      }}
    >
      <div className="i-clip">
        <div className="i-compact" aria-hidden={mode === "open"}>
          <button
            type="button"
            className="i-zone i-left"
            aria-label={`Open Playing: ${track.title} by ${track.artist}`}
            tabIndex={mode === "open" ? -1 : 0}
            onPointerEnter={hover("playing")}
            onClick={() => show("playing", true)}
          >
            <span className="i-mini-art">
              <Art art={track.art} live={p.playing && settings.covers} />
            </span>
            <span className="bars" data-on={p.playing} style={{ color: track.tint }}>
              <i />
              <i />
              <i />
              <i />
            </span>
          </button>
          <button
            type="button"
            className="i-zone i-mid"
            aria-label="Open Home"
            tabIndex={mode === "open" ? -1 : 0}
            onPointerEnter={hover("home")}
            onClick={() => show("home", true)}
          />
          <button
            type="button"
            className="i-zone i-right"
            aria-label={`Open Sessions: ${working} working, ${waiting} waiting`}
            tabIndex={mode === "open" ? -1 : 0}
            onPointerEnter={hover("sessions")}
            onClick={() => show("sessions", true)}
          >
            {signal ? (
              <IconCheck size={15} style={{ color: statusColor.done }} />
            ) : (
              <>
                {settings.counts && working > 0 && (
                  <span className="count">
                    <i style={{ background: statusColor.working }} />
                    {working}
                  </span>
                )}
                {waiting > 0 && (
                  <span className="count blink">
                    <IconWarning size={12} style={{ color: statusColor.waiting }} />
                    {waiting}
                  </span>
                )}
              </>
            )}
          </button>
        </div>

        <svg width="0" height="0" aria-hidden="true" style={{ position: "absolute" }}>
          <filter id="gamut-glass" x="0" y="0" width="100%" height="100%" colorInterpolationFilters="sRGB">
            <feImage
              href="data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 200 40' preserveAspectRatio='none'%3E%3Cdefs%3E%3ClinearGradient id='r'%3E%3Cstop offset='0' stop-color='%23f00'/%3E%3Cstop offset='1' stop-color='%23000'/%3E%3C/linearGradient%3E%3ClinearGradient id='b' x2='0' y2='1'%3E%3Cstop offset='0' stop-color='%2300f'/%3E%3Cstop offset='1' stop-color='%23000'/%3E%3C/linearGradient%3E%3Cfilter id='f'%3E%3CfeGaussianBlur stdDeviation='5'/%3E%3C/filter%3E%3C/defs%3E%3Crect width='200' height='40' fill='%23808080'/%3E%3Crect width='200' height='40' fill='url(%23r)'/%3E%3Crect width='200' height='40' fill='url(%23b)' style='mix-blend-mode:difference'/%3E%3Crect x='7' y='7' width='186' height='26' rx='13' fill='%23808080' filter='url(%23f)'/%3E%3C/svg%3E"
              width="100%"
              height="100%"
              preserveAspectRatio="none"
              result="map"
            />
            <feGaussianBlur in="SourceGraphic" stdDeviation="0.6" result="b" />
            <feDisplacementMap in="b" in2="map" scale="14" xChannelSelector="R" yChannelSelector="B" />
          </filter>
        </svg>
        {ever && (
          <div ref={panel} className="i-panel" style={{ width: openW }} inert={!open}>
            <div className="i-top">
              <div
                className="i-tabs"
                role="tablist"
                aria-label="Pages"
                onPointerDown={(e) => {
                  dragTab.current = e.clientX;
                }}
                onPointerMove={onBarMove}
                onPointerUp={() => {
                  dragTab.current = null;
                }}
                onPointerLeave={() => {
                  dragTab.current = null;
                }}
              >
                {TABS.map(({ id, title, Icon }) => {
                  const on = tab === id;
                  const n = counts(id);
                  return (
                    <button
                      type="button"
                      role="tab"
                      key={id}
                      data-tab={id}
                      data-flip-id={id}
                      className="i-tab"
                      aria-selected={on}
                      aria-label={title}
                      title={title}
                      onClick={() => select(id)}
                    >
                      {on && <span className="i-pill" data-flip-id="pill" />}
                      <Icon size={13} />
                      {on && titled && <span className="i-tab-title">{title}</span>}
                      {n > 0 && <span className="i-tab-n">{n}</span>}
                    </button>
                  );
                })}
              </div>
              {!float && <div className="i-notch" style={{ width: NOTCH - 20 }} />}
              <div className="i-right">
                {tab === "sessions" && (
                  <>
                    {waiting > 0 && (
                      <span className="sum">
                        <i style={{ background: statusColor.waiting }} />
                        {waiting} waiting
                      </span>
                    )}
                    <span className="sum">
                      <i style={{ background: statusColor.working }} />
                      {working} working
                    </span>
                    <button
                      type="button"
                      className="ib"
                      aria-label="New thread"
                      onClick={() => setComposing(true)}
                    >
                      <IconPlus size={15} />
                    </button>
                  </>
                )}
                {tab === "home" &&
                  (homeEdit ? (
                    <>
                      <button type="button" className="linkish" onClick={() => setHome(defaultHome)}>
                        Reset
                      </button>
                      <button type="button" className="btn-lav" onClick={() => setHomeEdit(false)}>
                        Done
                      </button>
                    </>
                  ) : (
                    <button
                      type="button"
                      className="ib"
                      aria-label="Arrange Home"
                      onClick={() => setHomeEdit(true)}
                    >
                      <IconGrid size={14} />
                    </button>
                  ))}
                <button
                  type="button"
                  className="ib"
                  aria-label="Settings"
                  aria-pressed={tab === "settings"}
                  onClick={() => select(tab === "settings" ? "home" : "settings")}
                >
                  <IconGear size={15} />
                </button>
              </div>
            </div>
            <div ref={page} className="i-page">
              {tab === "home" && <Home cards={home} setCards={setHome} edit={homeEdit} />}
              {tab === "playing" && <Playing service={settings.service} lyricsOn={settings.lyrics} />}
              {tab === "sessions" && (
                <Sessions
                  threads={threads}
                  update={update}
                  add={add}
                  composing={composing}
                  setComposing={setComposing}
                />
              )}
              {tab === "files" && <Files files={files} setFiles={setFiles} />}
              {tab === "clipboard" && <Clipboard clips={clips} setClips={setClips} />}
              {tab === "notes" && <Notes />}
              {tab === "usage" && <Usage />}
              {tab === "settings" && <SettingsPage settings={settings} set={setSettings} version={version} />}
            </div>
          </div>
        )}
      </div>
    </div>
  );
}
