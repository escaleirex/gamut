"use client";

import { type FormEvent, useEffect, useReducer, useState } from "react";
import { IconArrowUp, IconBack, IconChevronDown, IconTerminal } from "./icons";

export type Status = "working" | "waiting" | "done";
type Msg = { from: "you" | "agent" | "tools"; text: string };
export type Thread = {
  id: string;
  project: "Hopper" | "Gamut" | "Giz";
  title: string;
  status: Status;
  detail: string;
  machine: string;
  model: string;
  effort: string;
  provider: string;
  since: number;
  msgs: Msg[];
  ask?: string;
};

export const statusColor: Record<Status, string> = {
  working: "#64D2FF",
  waiting: "#FFD60A",
  done: "#30D158",
};
const projects = { Hopper: "#7DD3FC", Gamut: "#C4B5FD", Giz: "#FCD34D" } as const;

export function demoThreads(now: number): Thread[] {
  const base = (id: string, rest: Partial<Thread>): Thread => ({
    id,
    project: "Gamut",
    title: "",
    status: "working",
    detail: "Thinking…",
    machine: "Studio MacBook",
    model: "Fable 5.2",
    effort: "High",
    provider: "#E8875B",
    since: now,
    msgs: [],
    ...rest,
  });
  return [
    base("onboarding", {
      project: "Hopper",
      title: "Fix the onboarding flow",
      msgs: [
        { from: "you", text: "The second onboarding step skips the permissions screen. Fix it." },
        {
          from: "agent",
          text: "The step index is read before the screen list loads. I'll wait for the list.",
        },
        { from: "tools", text: "Used 2 tools" },
      ],
    }),
    base("tabs", {
      title: "Smooth the tab transitions",
      detail: "Running Bash",
      model: "Gemini 4 Neon",
      provider: "#8E8CF8",
      since: now - 61_000,
      msgs: [
        { from: "you", text: "Make the tab highlight slide instead of jumping." },
        {
          from: "agent",
          text: "I'll put the highlight in one matched shape and animate it with a snappy spring.",
        },
        { from: "tools", text: "Used 4 tools" },
      ],
    }),
    base("privacy", {
      title: "Review clipboard privacy",
      status: "done",
      detail: "Done",
      since: now - 3_600_000,
      msgs: [
        { from: "you", text: "Check that concealed copies never reach the history." },
        {
          from: "agent",
          text: "Done: concealed and transient types are skipped, and password managers are ignored. Tests pass.",
        },
      ],
    }),
    base("tokens", {
      project: "Giz",
      title: "Add dark mode tokens",
      detail: "Running Edit",
      machine: "Work Mac",
      model: "Opus 5.5",
      effort: "Medium",
      since: now - 70_000,
      msgs: [
        { from: "you", text: "Add dark mode tokens for the surfaces and text." },
        { from: "agent", text: "Adding a neutral ramp and three text roles to tokens.css." },
        { from: "tools", text: "Used 3 tools" },
      ],
    }),
    base("notes", {
      project: "Giz",
      title: "Draft the release notes",
      detail: "Writing CHANGELOG.md",
      machine: "Work Mac",
      model: "GPT 6.2 Astra",
      provider: "#4FBF9F",
      since: now - 120_000,
      msgs: [
        { from: "you", text: "Draft the release notes for 1.10 and check the build." },
        { from: "agent", text: "Notes drafted. I need to run the build to check the bundle." },
      ],
    }),
  ];
}

const ago = (ms: number) => {
  const s = Math.max(0, Math.floor(ms / 1000));
  if (s < 60) return `${s}s`;
  if (s < 3600) return `${Math.floor(s / 60)}m`;
  return `${Math.floor(s / 3600)}h`;
};

type Props = {
  threads: Thread[];
  update: (id: string, fn: (t: Thread) => Thread) => void;
  add: (t: Thread) => void;
  composing: boolean;
  setComposing: (v: boolean) => void;
};

export function Sessions({ threads, update, add, composing, setComposing }: Props) {
  const [filter, setFilter] = useState<"all" | Status>("all");
  const [openId, setOpenId] = useState<string | null>(null);
  const [, tick] = useReducer((n: number) => n + 1, 0);
  useEffect(() => {
    const t = setInterval(tick, 1000);
    return () => clearInterval(t);
  }, []);

  const open = threads.find((t) => t.id === openId);
  if (composing) return <NewThread add={add} close={() => setComposing(false)} />;
  if (open) return <Conversation thread={open} update={update} back={() => setOpenId(null)} />;

  const shown = threads.filter((t) => filter === "all" || t.status === filter);
  return (
    <div className="pg-sessions">
      <fieldset className="chips" aria-label="Filter threads">
        {(["all", "working", "waiting", "done"] as const).map((f) => (
          <button
            type="button"
            key={f}
            className="chip"
            aria-pressed={filter === f}
            onClick={() => setFilter(f)}
          >
            {f[0].toUpperCase() + f.slice(1)}
          </button>
        ))}
      </fieldset>
      {(Object.keys(projects) as Thread["project"][]).map((p) => {
        const rows = shown.filter((t) => t.project === p);
        if (!rows.length) return null;
        return (
          <section key={p} className="proj">
            <header className="proj-head">
              <span className="proj-mark" style={{ color: projects[p] }}>
                {p[0]}
              </span>
              {p}
              <span className="muted">{rows.length}</span>
              <IconChevronDown size={12} className="proj-chev" />
            </header>
            {rows.map((t) => (
              <button
                type="button"
                key={t.id}
                className="row"
                data-status={t.status}
                onClick={() => setOpenId(t.id)}
              >
                <span className="proj-mark big" style={{ color: projects[p] }}>
                  {p[0]}
                </span>
                <span className="row-main">
                  <span className="row-title">{t.title}</span>
                  <span
                    className="row-status"
                    style={{ color: t.status === "waiting" ? statusColor.waiting : undefined }}
                  >
                    <i style={{ background: statusColor[t.status] }} />
                    {t.status === "waiting"
                      ? "Waiting for you"
                      : t.status === "done"
                        ? ago(Date.now() - t.since)
                        : t.detail}
                  </span>
                </span>
                <span className="row-meta">
                  <span className="mono muted">{t.machine}</span>
                  <span>
                    <i style={{ background: t.provider }} />
                    {t.model} · {t.effort}
                  </span>
                </span>
                <span className="row-age">{ago(Date.now() - t.since)}</span>
              </button>
            ))}
          </section>
        );
      })}
      {!shown.length && <p className="muted empty">No threads here</p>}
    </div>
  );
}

function Conversation({
  thread,
  update,
  back,
}: {
  thread: Thread;
  update: Props["update"];
  back: () => void;
}) {
  const [text, setText] = useState("");
  const send = (e: FormEvent) => {
    e.preventDefault();
    const words = text.trim();
    if (!words) return;
    setText("");
    update(thread.id, (t) => ({
      ...t,
      status: "working",
      detail: "Thinking…",
      since: Date.now(),
      msgs: [...t.msgs, { from: "you", text: words }],
    }));
    setTimeout(() => {
      update(thread.id, (t) => ({
        ...t,
        status: "done",
        detail: "Done",
        msgs: [
          ...t.msgs,
          { from: "tools", text: "Used 2 tools" },
          { from: "agent", text: "Done. Two files changed and the tests pass." },
        ],
      }));
    }, 2200);
  };
  const answer = (allow: boolean) => {
    const cmd = thread.ask ?? "";
    update(thread.id, (t) => ({
      ...t,
      ask: undefined,
      status: allow ? "working" : "done",
      detail: allow ? "Running Bash" : "Done",
      msgs: [...t.msgs, { from: "tools", text: allow ? `Allowed once: ${cmd}` : `Denied: ${cmd}` }],
    }));
    if (allow)
      setTimeout(() => {
        update(thread.id, (t) => ({
          ...t,
          status: "done",
          detail: "Done",
          msgs: [
            ...t.msgs,
            { from: "agent", text: "The build passes. The release notes are in CHANGELOG.md." },
          ],
        }));
      }, 2400);
  };

  return (
    <div className="pg-convo">
      <header className="cv-head">
        <button type="button" className="round" onClick={back} aria-label="Back to threads">
          <IconBack size={13} />
        </button>
        <span className="proj-mark big" style={{ color: projects[thread.project] }}>
          {thread.project[0]}
        </span>
        <span className="row-main">
          <span className="row-title">{thread.title}</span>
          <span className="row-status">
            <i style={{ background: statusColor[thread.status] }} />
            {thread.status === "waiting" ? "Waiting for you" : thread.detail}
            <span className="muted">
              {" "}
              · {thread.model} · {thread.effort}
            </span>
          </span>
        </span>
      </header>
      <div className="msgs">
        {thread.msgs.map((m, i) => (
          // biome-ignore lint/suspicious/noArrayIndexKey: messages only append
          <div key={i} className={`msg msg-${m.from}`}>
            {m.from === "tools" && <IconChevronDown size={11} className="rot" />}
            {m.text}
          </div>
        ))}
      </div>
      {thread.ask ? (
        <div className="perm">
          <IconTerminal size={16} />
          <div>
            <div>
              <b>{thread.model}</b> <span className="muted">wants to run</span>
            </div>
            <code>{thread.ask}</code>
          </div>
          <div className="perm-actions">
            <button type="button" className="btn-allow" onClick={() => answer(true)}>
              Allow once
            </button>
            <button type="button" className="btn-deny" onClick={() => answer(false)}>
              Deny
            </button>
          </div>
        </div>
      ) : (
        <form className="composer" onSubmit={send}>
          <input
            value={text}
            onChange={(e) => setText(e.target.value)}
            placeholder={thread.status === "working" ? "Reply when it stops, or now to queue" : "Reply"}
            aria-label={`Reply to ${thread.title}`}
          />
          <button type="submit" className="send" aria-label="Send reply" disabled={!text.trim()}>
            <IconArrowUp size={14} />
          </button>
        </form>
      )}
    </div>
  );
}

function NewThread({ add, close }: { add: (t: Thread) => void; close: () => void }) {
  const [project, setProject] = useState<Thread["project"]>("Gamut");
  const [text, setText] = useState("");
  const start = (e: FormEvent) => {
    e.preventDefault();
    const title = text.trim();
    if (!title) return;
    add({
      id: `t${Date.now()}`,
      project,
      title: title.length > 40 ? `${title.slice(0, 40)}…` : title,
      status: "working",
      detail: "Thinking…",
      machine: "Studio MacBook",
      model: "Fable 5.2",
      effort: "High",
      provider: "#E8875B",
      since: Date.now(),
      msgs: [{ from: "you", text: title }],
    });
    close();
  };
  return (
    <form className="pg-new" onSubmit={start}>
      <header className="cv-head">
        <button type="button" className="round" onClick={close} aria-label="Back to threads">
          <IconBack size={13} />
        </button>
        <span className="row-title">New thread</span>
      </header>
      <fieldset className="chips" aria-label="Project">
        {(Object.keys(projects) as Thread["project"][]).map((p) => (
          <button
            type="button"
            key={p}
            className="chip"
            aria-pressed={project === p}
            onClick={() => setProject(p)}
          >
            {p}
          </button>
        ))}
      </fieldset>
      <textarea
        value={text}
        onChange={(e) => setText(e.target.value)}
        placeholder="What should the agent do?"
        aria-label="First message"
        rows={3}
      />
      <div className="new-foot">
        <span className="muted small">
          <i className="dot" style={{ background: "#E8875B" }} /> Fable 5.2 · High · Full access
        </span>
        <button type="submit" className="btn-light" disabled={!text.trim()}>
          Start thread
        </button>
      </div>
    </form>
  );
}
