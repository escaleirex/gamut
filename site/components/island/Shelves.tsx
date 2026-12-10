"use client";

import { useEffect, useRef, useState } from "react";
import {
  AirDropMark,
  IconCheck,
  IconDoc,
  IconImage,
  IconLink,
  IconPin,
  IconSearch,
  IconTray,
  IconXCircle,
} from "./icons";

export type Staged = { id: string; name: string; thumb?: string };

export function stage(list: FileList | File[]): Staged[] {
  return [...list].map((f) => ({
    id: `${f.name}-${f.size}-${Math.random()}`,
    name: f.name,
    thumb: f.type.startsWith("image/") ? URL.createObjectURL(f) : undefined,
  }));
}

export function Files({ files, setFiles }: { files: Staged[]; setFiles: (f: Staged[]) => void }) {
  const [over, setOver] = useState<"shelf" | "air" | null>(null);
  const [air, setAir] = useState<"idle" | "sending" | "sent">("idle");
  const input = useRef<HTMLInputElement>(null);

  const send = (items: Staged[]) => {
    if (!items.length || air !== "idle") return;
    setAir("sending");
    setTimeout(() => setAir("sent"), 1400);
    setTimeout(() => {
      setAir("idle");
      setFiles([]);
    }, 3000);
  };
  const drop = (target: "shelf" | "air") => (e: React.DragEvent) => {
    e.preventDefault();
    e.stopPropagation();
    setOver(null);
    const added = stage(e.dataTransfer.files);
    if (!added.length) return;
    const all = [...files, ...added];
    setFiles(all);
    if (target === "air") send(all);
  };
  const dragOver = (target: "shelf" | "air") => (e: React.DragEvent) => {
    e.preventDefault();
    setOver(target);
  };

  return (
    <div className="pg-files">
      <section
        className="shelf"
        data-empty={!files.length}
        data-over={over === "shelf"}
        aria-label="File shelf"
        onDragOver={dragOver("shelf")}
        onDragLeave={() => setOver(null)}
        onDrop={drop("shelf")}
      >
        {files.length ? (
          <ul className="f-tiles">
            {files.map((f) => (
              <li key={f.id} className="f-tile">
                {f.thumb ? (
                  // biome-ignore lint/performance/noImgElement: a local blob preview, nothing to optimise
                  <img src={f.thumb} alt="" />
                ) : (
                  <IconDoc size={38} />
                )}
                <span className="f-tile-name">{f.name}</span>
                <button
                  type="button"
                  className="f-tile-x"
                  aria-label={`Remove ${f.name}`}
                  onClick={() => setFiles(files.filter((x) => x.id !== f.id))}
                >
                  <IconXCircle size={15} />
                </button>
              </li>
            ))}
          </ul>
        ) : (
          <div className="shelf-empty">
            <IconTray size={22} />
            <span>Drop files here</span>
            <button type="button" className="linkish" onClick={() => input.current?.click()}>
              or choose some
            </button>
          </div>
        )}
        <input
          ref={input}
          type="file"
          multiple
          hidden
          onChange={(e) => {
            if (e.target.files) setFiles([...files, ...stage(e.target.files)]);
            e.target.value = "";
          }}
        />
      </section>
      <button
        type="button"
        className="airdrop"
        data-over={over === "air"}
        onDragOver={dragOver("air")}
        onDragLeave={() => setOver(null)}
        onDrop={drop("air")}
        onClick={() => (files.length ? send(files) : input.current?.click())}
      >
        {air === "sent" ? <IconCheck size={40} style={{ color: "#30D158" }} /> : <AirDropMark size={44} />}
        <b>AirDrop</b>
        <span className="muted small" aria-live="polite">
          {air === "sending"
            ? "Looking for devices…"
            : air === "sent"
              ? "Sent"
              : files.length
                ? `Send ${files.length} item${files.length > 1 ? "s" : ""}`
                : "Drop files to send"}
        </span>
      </button>
    </div>
  );
}

export type Clip = {
  id: string;
  kind: "Text" | "Link" | "Color" | "Image" | "Code";
  text: string;
  at: number;
  pinned?: boolean;
};

export function demoClips(now: number): Clip[] {
  return [
    { id: "c1", kind: "Image", text: "Earthrise, NASA, 1920 × 1920", at: now - 20_000 },
    {
      id: "c2",
      kind: "Text",
      text: "Design review notes: move the launch checklist to Thursday",
      at: now - 90_000,
    },
    {
      id: "c3",
      kind: "Link",
      text: "https://github.com/escaleirex/gamut/releases",
      at: now - 300_000,
      pinned: true,
    },
    { id: "c4", kind: "Color", text: "#C4B5FD", at: now - 900_000 },
    {
      id: "c5",
      kind: "Code",
      text: "xattr -dr com.apple.quarantine /Applications/Gamut.app",
      at: now - 1_800_000,
    },
    { id: "c6", kind: "Link", text: "https://lrclib.net/docs", at: now - 3_600_000 },
  ];
}

const ago = (ms: number) => {
  const m = Math.floor(ms / 60_000);
  return m < 1 ? "now" : m < 60 ? `${m}m` : `${Math.floor(m / 60)}h`;
};

export function Clipboard({ clips, setClips }: { clips: Clip[]; setClips: (c: Clip[]) => void }) {
  const [q, setQ] = useState("");
  const [copied, setCopied] = useState<string | null>(null);
  const sorted = [...clips].sort((a, b) => Number(!!b.pinned) - Number(!!a.pinned) || b.at - a.at);
  const shown = sorted.filter((c) => c.text.toLowerCase().includes(q.toLowerCase()));

  const copy = (c: Clip) => {
    navigator.clipboard?.writeText(c.text).catch(() => {});
    setCopied(c.id);
    setTimeout(() => setCopied((id) => (id === c.id ? null : id)), 1200);
  };

  const ref = useRef({ shown, copy });
  ref.current = { shown, copy };
  useEffect(() => {
    // ⌘1 to ⌘9 paste in the app; here they copy. Plain digits work too, since browsers keep ⌘1 for tabs.
    const onKey = (e: KeyboardEvent) => {
      const typing = (e.target as HTMLElement).closest("input, textarea, [contenteditable]");
      const n = Number(e.key);
      if (typing || !n || e.altKey || e.shiftKey) return;
      const clip = ref.current.shown[n - 1];
      if (!clip) return;
      e.preventDefault();
      ref.current.copy(clip);
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, []);

  return (
    <div className="pg-clip">
      <header className="clip-head">
        <h3>
          Clipboard <span className="muted">{clips.length}</span>
        </h3>
        <label className="field">
          <IconSearch size={12} />
          <input
            value={q}
            onChange={(e) => setQ(e.target.value)}
            placeholder="Search"
            aria-label="Search clipboard"
          />
        </label>
        <button type="button" className="linkish" onClick={() => setClips(clips.filter((c) => c.pinned))}>
          Clear
        </button>
      </header>
      <ul className="clips">
        {shown.map((c, i) => {
          const url = c.kind === "Link" ? new URL(c.text) : null;
          return (
            <li
              key={c.id}
              className="clip"
              data-kind={c.kind}
              style={c.kind === "Color" ? { background: c.text } : undefined}
            >
              <button
                type="button"
                className="clip-body"
                onClick={() => copy(c)}
                aria-label={`Copy ${c.kind.toLowerCase()}: ${c.text}`}
              >
                {c.kind === "Image" && (
                  <span className="clip-img">
                    {/* biome-ignore lint/performance/noImgElement: static demo image */}
                    <img src="/media/art/earthrise.jpg" alt="" draggable={false} />
                  </span>
                )}
                {c.kind === "Text" && <span className="clip-text">{c.text}</span>}
                {c.kind === "Code" && <span className="clip-text mono">{c.text}</span>}
                {url && (
                  <span className="clip-link">
                    <IconLink size={14} />
                    <b>{url.host}</b>
                    <span className="muted">{url.pathname}</span>
                  </span>
                )}
                {c.kind === "Color" && <b className="clip-hex">{c.text}</b>}
                <span className="clip-foot">
                  <span>
                    {copied === c.id
                      ? "Copied"
                      : `${c.kind === "Image" ? "1920 × 1920" : c.kind} · ${ago(Date.now() - c.at)}`}
                  </span>
                  {i < 9 && <kbd>⌘{i + 1}</kbd>}
                </span>
              </button>
              <button
                type="button"
                className="clip-pin"
                data-on={!!c.pinned}
                aria-label={c.pinned ? "Unpin" : "Pin"}
                aria-pressed={!!c.pinned}
                onClick={() => setClips(clips.map((x) => (x.id === c.id ? { ...x, pinned: !x.pinned } : x)))}
              >
                <IconPin size={11} />
              </button>
            </li>
          );
        })}
        {!shown.length && (
          <li className="muted empty">
            <IconImage size={16} /> Nothing matches
          </li>
        )}
      </ul>
    </div>
  );
}
