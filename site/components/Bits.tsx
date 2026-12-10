"use client";

import { type ReactNode, useState } from "react";
import { openIsland, type Tab } from "./island/Island";

/** A button that opens the island at the top of the window on a given page. */
export function TryIt({ tab, children }: { tab: Tab; children: ReactNode }) {
  return (
    <button
      type="button"
      className="try"
      onClick={(e) => {
        e.stopPropagation();
        openIsland(tab);
      }}
    >
      {children}
      <svg width="12" height="12" viewBox="0 0 12 12" aria-hidden="true">
        <path
          d="M6 10V2M2.5 5.5 6 2l3.5 3.5"
          fill="none"
          stroke="currentColor"
          strokeWidth="1.6"
          strokeLinecap="round"
          strokeLinejoin="round"
        />
      </svg>
    </button>
  );
}

export function CopyCommand({ command }: { command: string }) {
  const [done, setDone] = useState(false);
  return (
    <div className="cmd">
      <code>{command}</code>
      <button
        type="button"
        onClick={() => {
          navigator.clipboard?.writeText(command).then(
            () => {
              setDone(true);
              setTimeout(() => setDone(false), 1500);
            },
            () => {},
          );
        }}
      >
        {done ? "Copied" : "Copy"}
      </button>
    </div>
  );
}
