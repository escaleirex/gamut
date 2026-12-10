"use client";

import { useEffect, useLayoutEffect, useReducer, useRef, useState } from "react";
import { IconBullets, IconCompose, IconXCircle } from "./icons";

type Note = { id: string; html: string; folder: string; at: number };
// Kept outside React so edits survive switching tabs.
const store: { notes: Note[]; open: string } = {
  open: "launch",
  notes: [
    {
      id: "launch",
      folder: "Notes",
      at: Date.now() - 600_000,
      html: "<h1>Launch week</h1><p>Ship the <b>notes page</b> and move the <i>launch checklist</i> to the shared doc.</p><h2>Thursday</h2><ul><li>Record the demo</li><li>Swap in the new screenshots</li></ul>",
    },
    {
      id: "groceries",
      folder: "Notes",
      at: Date.now() - 7_200_000,
      html: "<h1>Groceries</h1><ul><li>Coffee beans</li><li>Oranges</li><li>Oat milk</li></ul>",
    },
    {
      id: "porto",
      folder: "Travel",
      at: Date.now() - 86_400_000,
      html: "<h1>Trip to Porto</h1><p>Train at 9:05. Lunch by the river, then the bookshop before it closes.</p>",
    },
    {
      id: "books",
      folder: "Notes",
      at: Date.now() - 345_600_000,
      html: "<h1>Book ideas</h1><p>A field guide to <u>small software</u>.</p>",
    },
  ],
};

const titleOf = (html: string) => {
  const div = document.createElement("div");
  div.innerHTML = html;
  return (div.firstElementChild?.textContent || div.textContent || "New note").trim() || "New note";
};
const ago = (ms: number) => {
  const m = Math.floor(ms / 60_000);
  if (m < 60) return `${Math.max(1, m)}m ago`;
  if (m < 1440) return `${Math.floor(m / 60)}h ago`;
  return `${Math.floor(m / 1440)}d ago`;
};

const marks = [
  ["bold", "B", "Bold"],
  ["italic", "I", "Italic"],
  ["underline", "U", "Underline"],
  ["strikeThrough", "S", "Strikethrough"],
] as const;

export function Notes() {
  const [, render] = useReducer((n: number) => n + 1, 0);
  const [styles, setStyles] = useState(false);
  const [active, setActive] = useState<Record<string, boolean>>({});
  const editor = useRef<HTMLDivElement>(null);
  const note = store.notes.find((n) => n.id === store.open) ?? store.notes[0];

  useLayoutEffect(() => {
    if (editor.current && note) editor.current.innerHTML = note.html;
  }, [note]);

  useEffect(() => {
    const onSel = () => {
      if (!editor.current?.contains(document.getSelection()?.anchorNode ?? null)) return;
      setActive(
        Object.fromEntries(
          [...marks.map((m) => m[0]), "insertUnorderedList"].map((c) => [c, document.queryCommandState(c)]),
        ),
      );
    };
    document.addEventListener("selectionchange", onSel);
    return () => document.removeEventListener("selectionchange", onSel);
  }, []);

  const exec = (cmd: string, value?: string) => {
    editor.current?.focus();
    document.execCommand(cmd, false, value);
    save();
  };
  const save = () => {
    if (!editor.current || !note) return;
    note.html = editor.current.innerHTML;
    note.at = Date.now();
    render();
  };
  const create = () => {
    const n = { id: `n${Date.now()}`, folder: "Notes", at: Date.now(), html: "<h1>New note</h1><p><br></p>" };
    store.notes.unshift(n);
    store.open = n.id;
    render();
    requestAnimationFrame(() => {
      const h = editor.current?.querySelector("h1");
      if (!h) return;
      editor.current?.focus();
      getSelection()?.selectAllChildren(h);
    });
  };

  return (
    <div className="pg-notes">
      <aside className="n-side">
        <header className="n-head">
          <h3>
            Notes <span className="muted">{store.notes.length}</span>
          </h3>
          <button type="button" className="ib" aria-label="New note" onClick={create}>
            <IconCompose size={15} />
          </button>
        </header>
        <ul>
          {store.notes.map((n) => (
            <li key={n.id} className="n-row" aria-current={n.id === note?.id}>
              <button
                type="button"
                onClick={() => {
                  store.open = n.id;
                  render();
                }}
              >
                <b>{titleOf(n.html)}</b>
                <span className="muted small">
                  {ago(Date.now() - n.at)} · {n.folder}
                </span>
              </button>
              <button
                type="button"
                className="n-del"
                aria-label={`Delete ${titleOf(n.html)}`}
                onClick={() => {
                  store.notes = store.notes.filter((x) => x.id !== n.id);
                  if (store.open === n.id) store.open = store.notes[0]?.id ?? "";
                  render();
                }}
              >
                <IconXCircle size={13} />
              </button>
            </li>
          ))}
        </ul>
      </aside>
      <div className="n-main">
        <div className="n-tools" role="toolbar" aria-label="Formatting">
          <div className="n-styles">
            <button
              type="button"
              className="tool"
              aria-expanded={styles}
              aria-label="Paragraph style"
              onMouseDown={(e) => e.preventDefault()}
              onClick={() => setStyles(!styles)}
            >
              Aa
            </button>
            {styles && (
              <div className="n-menu">
                {[
                  ["h1", "Title"],
                  ["h2", "Heading"],
                  ["p", "Body"],
                ].map(([tag, label]) => (
                  <button
                    type="button"
                    key={tag}
                    className={`n-menu-${tag}`}
                    onMouseDown={(e) => e.preventDefault()}
                    onClick={() => {
                      exec("formatBlock", tag);
                      setStyles(false);
                    }}
                  >
                    {label}
                  </button>
                ))}
              </div>
            )}
          </div>
          <span className="n-sep" />
          {marks.map(([cmd, glyph, label]) => (
            <button
              type="button"
              key={cmd}
              className={`tool tool-${cmd}`}
              aria-label={label}
              aria-pressed={!!active[cmd]}
              onMouseDown={(e) => e.preventDefault()}
              onClick={() => exec(cmd)}
            >
              {glyph}
            </button>
          ))}
          <span className="n-sep" />
          <button
            type="button"
            className="tool"
            aria-label="Bulleted list"
            aria-pressed={!!active.insertUnorderedList}
            onMouseDown={(e) => e.preventDefault()}
            onClick={() => exec("insertUnorderedList")}
          >
            <IconBullets size={15} />
          </button>
        </div>
        {note ? (
          // biome-ignore lint/a11y/useSemanticElements: rich text can't live in a textarea
          <div
            ref={editor}
            className="n-editor"
            contentEditable
            suppressContentEditableWarning
            role="textbox"
            tabIndex={0}
            aria-multiline="true"
            aria-label="Note"
            onInput={save}
          />
        ) : (
          <p className="muted empty">No notes. Make one with the pencil.</p>
        )}
      </div>
    </div>
  );
}

const accounts = [
  {
    name: "Claude",
    color: "#E8875B",
    five: [71, "#E8875B", "Resets in 2h 13m"],
    week: [26, "#FCD34D", "Resets Sat 14:27"],
  },
  {
    name: "Work",
    color: "#3B82F6",
    five: [8, "#F87171", "Resets in 24m"],
    week: [59, "#3B82F6", "Resets Mon 12:57"],
  },
] as const;

export function Usage() {
  const asOf = new Date().toLocaleTimeString("en-GB", { hour: "2-digit", minute: "2-digit" });
  return (
    <div className="pg-usage">
      {accounts.map((a) => (
        <section key={a.name} className="card u-card">
          <header className="c-head">
            <i className="dot" style={{ background: a.color }} />
            {a.name}
            <span className="muted small u-asof">as of {asOf}</span>
          </header>
          <div className="u-cols">
            {[
              ["5-hour", a.five],
              ["Weekly", a.week],
            ].map(([label, [left, color, reset]]) => (
              <div key={label as string} className="u-col">
                <div className="u-top">
                  <b className="muted">{label as string}</b>
                  <span>
                    <span className="u-big">{left as number}%</span> <span className="muted small">left</span>
                  </span>
                </div>
                <i
                  className="u-bar"
                  style={{ "--x": (left as number) / 100, "--c": color } as React.CSSProperties}
                />
                <span className="muted small">{reset as string}</span>
              </div>
            ))}
          </div>
        </section>
      ))}
    </div>
  );
}

export type Settings = {
  service: "Cider" | "Apple Music" | "Spotify";
  hoverOpens: boolean;
  counts: boolean;
  lyrics: boolean;
  covers: boolean;
};

export function SettingsPage({
  settings,
  set,
  version,
}: {
  settings: Settings;
  set: (s: Settings) => void;
  version: string;
}) {
  const toggles: [keyof Settings, string][] = [
    ["hoverOpens", "Open the panel when hovering the island"],
    ["counts", "Keep agent counts on the resting island"],
    ["lyrics", "Synced lyrics"],
    ["covers", "Animated album covers"],
  ];
  return (
    <div className="pg-settings">
      <div className="set-row">
        <span>Music service</span>
        <fieldset className="seg" aria-label="Music service">
          {(["Cider", "Apple Music", "Spotify"] as const).map((s) => (
            <button
              type="button"
              key={s}
              aria-pressed={settings.service === s}
              onClick={() => set({ ...settings, service: s })}
            >
              {s}
            </button>
          ))}
        </fieldset>
      </div>
      {toggles.map(([key, label]) => (
        <div className="set-row" key={key}>
          <span>{label}</span>
          <button
            type="button"
            role="switch"
            aria-checked={settings[key] as boolean}
            aria-label={label}
            className="switch"
            onClick={() => set({ ...settings, [key]: !settings[key] })}
          />
        </div>
      ))}
      <div className="set-foot muted small">Gamut {version} · updates itself from GitHub releases</div>
    </div>
  );
}
