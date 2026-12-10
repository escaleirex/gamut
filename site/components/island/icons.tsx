import type { ReactNode, SVGProps } from "react";

// Small glyphs in the spirit of the SF Symbols the app uses (SF Symbols can't ship on the web).
type P = SVGProps<SVGSVGElement> & { size?: number };

function svg(children: ReactNode, fill = true) {
  return function Icon({ size = 14, ...rest }: P) {
    return (
      <svg
        width={size}
        height={size}
        viewBox="0 0 24 24"
        fill={fill ? "currentColor" : "none"}
        stroke={fill ? "none" : "currentColor"}
        strokeWidth={2.2}
        strokeLinecap="round"
        strokeLinejoin="round"
        aria-hidden="true"
        {...rest}
      >
        {children}
      </svg>
    );
  };
}

// A cog: eight teeth around a ring, drawn once.
const gear = (() => {
  const pts: string[] = [];
  for (let i = 0; i < 16; i++) {
    const a0 = (i / 16) * Math.PI * 2 - Math.PI / 32;
    const r = i % 2 === 0 ? 11 : 8.6;
    for (const k of [0, 1]) {
      const a = a0 + (k * Math.PI) / 16;
      pts.push(`${(12 + r * Math.cos(a)).toFixed(2)},${(12 + r * Math.sin(a)).toFixed(2)}`);
    }
  }
  return `M${pts.join("L")}Z`;
})();

export const IconHome = svg(
  <path d="M12 3.2 2.6 11.1c-.6.5-.2 1.4.5 1.4H5v7.6c0 .5.4.9.9.9H10v-5.6h4V21h4.1c.5 0 .9-.4.9-.9v-7.6h1.9c.7 0 1.1-.9.5-1.4z" />,
);
export const IconNote = svg(
  <path d="M19 3.4v12.4a3.2 3.2 0 1 1-2-3V7.6l-7 1.6v8.6a3.2 3.2 0 1 1-2-3V6.2c0-.5.3-.9.8-1l9.4-2.3c.4-.1.8.2.8.6z" />,
);
export const IconBox = svg(
  <path d="M12 2.5 3.4 6.4 12 10.3l8.6-3.9zM2.6 7.9v9.3c0 .4.2.7.6.9l7.8 3.6V11.8zm18.8 0L13 11.8v9.9l7.8-3.6c.4-.2.6-.5.6-.9z" />,
);
export const IconClipboard = svg(
  <path d="M9 2.5h6c.6 0 1 .4 1 1V4h1.5C18.9 4 20 5.1 20 6.5v13c0 1.4-1.1 2.5-2.5 2.5h-11A2.5 2.5 0 0 1 4 19.5v-13C4 5.1 5.1 4 6.5 4H8v-.5c0-.6.4-1 1-1zm0 1.6v1.6h6V4.1zM7.5 10.2v1.6h1.6v-1.6zm3.2 0v1.6h5.8v-1.6zm-3.2 3.6v1.6h1.6v-1.6zm3.2 0v1.6h5.8v-1.6zm-3.2 3.6V19h1.6v-1.6zm3.2 0V19h5.8v-1.6z" />,
);
export const IconNotes = svg(
  <path d="M5.5 3h13A2.5 2.5 0 0 1 21 5.5v13a2.5 2.5 0 0 1-2.5 2.5h-13A2.5 2.5 0 0 1 3 18.5v-13A2.5 2.5 0 0 1 5.5 3zM5 8v10.5c0 .3.2.5.5.5h13c.3 0 .5-.2.5-.5V8zm2 2.5h10v1.6H7zm0 3.4h10v1.6H7zm0 3.4h6v1.6H7z" />,
);
export const IconGauge = svg(
  <path d="M12 3a9 9 0 1 1 0 18 9 9 0 0 1 0-18zm0 2a7 7 0 1 0 0 14 7 7 0 0 0 0-14zm3.9 3.1c.3-.3.8.1.6.5l-2.7 4.6a2 2 0 1 1-1.9-1.8zM7.5 11.2a.9.9 0 1 1 0 1.8.9.9 0 0 1 0-1.8zm1.3-3.4a.9.9 0 1 1 0 1.8.9.9 0 0 1 0-1.8zM12 6.4a.9.9 0 1 1 0 1.8.9.9 0 0 1 0-1.8z" />,
);
export const IconGear = svg(
  <path fillRule="evenodd" d={`${gear}M12 8.6a3.4 3.4 0 1 0 0 6.8 3.4 3.4 0 0 0 0-6.8z`} />,
);
export const IconPlus = svg(<path d="M12 5v14M5 12h14" />, false);
export const IconMinus = svg(<path d="M6 12h12" />, false);
export const IconPlay = svg(
  <path d="M7 4.6v14.8c0 .8.9 1.3 1.6.8l11.3-7.4c.6-.4.6-1.2 0-1.6L8.6 3.8C7.9 3.3 7 3.8 7 4.6z" />,
);
export const IconPause = svg(
  <path d="M6.5 4h3c.6 0 1 .4 1 1v14c0 .6-.4 1-1 1h-3c-.6 0-1-.4-1-1V5c0-.6.4-1 1-1zm8 0h3c.6 0 1 .4 1 1v14c0 .6-.4 1-1 1h-3c-.6 0-1-.4-1-1V5c0-.6.4-1 1-1z" />,
);
export const IconForward = svg(
  <path d="M2.5 6.3v11.4c0 .7.8 1.2 1.4.8l8.1-5.7c.5-.4.5-1.2 0-1.6L3.9 5.5c-.6-.4-1.4 0-1.4.8zm10 0v11.4c0 .7.8 1.2 1.4.8l8.1-5.7c.5-.4.5-1.2 0-1.6l-8.1-5.7c-.6-.4-1.4 0-1.4.8z" />,
);
export const IconBackward = svg(
  <path d="M21.5 6.3v11.4c0 .7-.8 1.2-1.4.8L12 12.8c-.5-.4-.5-1.2 0-1.6l8.1-5.7c.6-.4 1.4 0 1.4.8zm-10 0v11.4c0 .7-.8 1.2-1.4.8L2 12.8c-.5-.4-.5-1.2 0-1.6l8.1-5.7c.6-.4 1.4 0 1.4.8z" />,
);
export const IconList = svg(<path d="M9 6h11M9 12h11M9 18h11M4.5 6h.01M4.5 12h.01M4.5 18h.01" />, false);
export const IconSearch = svg(
  <path d="M10.5 4a6.5 6.5 0 1 1 0 13 6.5 6.5 0 0 1 0-13zM20 20l-4.6-4.6" />,
  false,
);
export const IconPin = svg(
  <path d="M15.4 2.6 21.4 8.6c.4.4.3 1-.2 1.3l-2.6 1.4-2.8 4.4.4 3.3c.1.6-.7 1-1.1.5L4.5 8.9c-.4-.4 0-1.2.5-1.1l3.3.4 4.4-2.8 1.4-2.6c.3-.5.9-.6 1.3-.2zM7.6 14.9 3 19.6c-.4.4-.4 1 0 1.4.4.4 1 .4 1.4 0l4.6-4.7z" />,
);
export const IconLink = svg(
  <path d="M10 14a4.5 4.5 0 0 0 6.4 0l3.3-3.3a4.5 4.5 0 0 0-6.4-6.4l-1 1M14 10a4.5 4.5 0 0 0-6.4 0l-3.3 3.3a4.5 4.5 0 0 0 6.4 6.4l1-1" />,
  false,
);
export const IconImage = svg(
  <path d="M5 4h14a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V6c0-1.1.9-2 2-2zm0 2v9.6l3.6-3.6c.4-.4 1-.4 1.4 0l2.5 2.5 1.6-1.6c.4-.4 1-.4 1.4 0L19 15.4V6zm9.5 1.5a2 2 0 1 1 0 4 2 2 0 0 1 0-4z" />,
);
export const IconXCircle = svg(
  <path d="M12 2.5a9.5 9.5 0 1 1 0 19 9.5 9.5 0 0 1 0-19zm-3 5.1L7.6 9l3 3-3 3L9 16.4l3-3 3 3 1.4-1.4-3-3 3-3L15 7.6l-3 3z" />,
);
export const IconBack = svg(<path d="M15 5l-7 7 7 7" />, false);
export const IconChevronDown = svg(<path d="M6 9l6 6 6-6" />, false);
export const IconArrowUp = svg(<path d="M12 19V5M6 11l6-6 6 6" />, false);
export const IconCheck = svg(
  <path d="M12 2.5a9.5 9.5 0 1 1 0 19 9.5 9.5 0 0 1 0-19zm4.3 5.9-5.6 6.2-3-2.7-1.4 1.5 4.5 4.1 7-7.7z" />,
);
export const IconWarning = svg(
  <path d="M10.3 3.4c.8-1.3 2.6-1.3 3.4 0l8.1 14.2c.8 1.3-.2 2.9-1.7 2.9H3.9c-1.5 0-2.5-1.6-1.7-2.9zM11 9v5h2V9zm0 6.6v2h2v-2z" />,
);
export const IconMic = svg(
  <path d="M12 2.5a3.5 3.5 0 0 1 3.5 3.5v6a3.5 3.5 0 1 1-7 0V6A3.5 3.5 0 0 1 12 2.5zM6 11c.6 0 1 .4 1 1a5 5 0 0 0 10 0c0-.6.4-1 1-1s1 .4 1 1a7 7 0 0 1-6 6.9V21h-2v-2.1A7 7 0 0 1 5 12c0-.6.4-1 1-1z" />,
);
export const IconDoc = svg(
  <path d="M6.5 2h7.3c.4 0 .8.2 1.1.5l4.6 4.6c.3.3.5.7.5 1.1v12.3c0 .8-.7 1.5-1.5 1.5h-12C5.7 22 5 21.3 5 20.5v-17C5 2.7 5.7 2 6.5 2zM13.5 3.6V8c0 .3.2.5.5.5h4.4z" />,
);
export const IconTray = svg(
  <path d="M12 3v10M8 9l4 4 4-4M4 14v4c0 1.1.9 2 2 2h12a2 2 0 0 0 2-2v-4h-4.5a3.5 3.5 0 0 1-7 0z" />,
  false,
);
export const IconCompose = svg(
  <path d="M12 4H6.5A2.5 2.5 0 0 0 4 6.5v11A2.5 2.5 0 0 0 6.5 20h11a2.5 2.5 0 0 0 2.5-2.5V12M18.4 3.6a2 2 0 0 1 2.9 2.9L13 14.8l-3.8.9.9-3.8z" />,
  false,
);
export const IconGrid = svg(<path d="M4 4h7v7H4zm9 0h7v7h-7zM4 13h7v7H4zm9 0h7v7h-7z" />, false);
export const IconCalendar = svg(
  <path d="M6 3.5h12A2.5 2.5 0 0 1 20.5 6v12a2.5 2.5 0 0 1-2.5 2.5H6A2.5 2.5 0 0 1 3.5 18V6A2.5 2.5 0 0 1 6 3.5zM5.5 8.5v9.4c0 .3.3.6.6.6h11.8c.3 0 .6-.3.6-.6V8.5zm2 2h2v2h-2zm3.5 0h2v2h-2zm3.5 0h2v2h-2zm-7 3.5h2v2h-2zm3.5 0h2v2h-2z" />,
);
export const IconTimer = svg(
  <path d="M12 6a8 8 0 1 1 0 16 8 8 0 0 1 0-16zm0 4v4.5M9.5 2h5M19 6.5l1.2-1.2" />,
  false,
);
export const IconCpu = svg(<path d="M12 3a9 9 0 1 1 0 18 9 9 0 0 1 0-18zm0 4v5l3 2" />, false);
export const IconVideo = svg(
  <path d="M3.5 6.5h10a2 2 0 0 1 2 2v7a2 2 0 0 1-2 2h-10a2 2 0 0 1-2-2v-7c0-1.1.9-2 2-2zm13.5 4 4.2-2.8c.6-.4 1.3 0 1.3.7v7.2c0 .7-.8 1.1-1.3.7L17 13.5z" />,
);
export const IconCollapse = svg(<path d="M4 14h6v6M20 10h-6V4M14 10l7-7M3 21l7-7" />, false);
export const IconExpand = svg(<path d="M15 3h6v6M9 21H3v-6M21 3l-7 7M3 21l7-7" />, false);
export const IconBullets = svg(<path d="M10 6h10M10 12h10M10 18h10M5 6h.01M5 12h.01M5 18h.01" />, false);
export const IconStop = svg(<rect x="6" y="6" width="12" height="12" rx="2" />);
export const IconTerminal = svg(
  <path d="M4 4h16a1 1 0 0 1 1 1v14a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V5a1 1 0 0 1 1-1zm3 5 3 3-3 3m5 0h5" />,
  false,
);

// The robot head from Sources/Gamut/RobotIcon.swift (SF Symbols has none), flipped to SVG space.
export function IconRobot({ size = 14 }: { size?: number }) {
  return (
    <svg width={size} height={size} viewBox="0 0 14 14" aria-hidden="true">
      <path
        fill="currentColor"
        fillRule="evenodd"
        d="M7 .2a1.2 1.2 0 1 1 0 2.4A1.2 1.2 0 0 1 7 .2zM6.5 2.4h1V4h-1zM4.4 3.9h5.2a2.6 2.6 0 0 1 2.6 2.6v3.4a2.6 2.6 0 0 1-2.6 2.6H4.4a2.6 2.6 0 0 1-2.6-2.6V6.5a2.6 2.6 0 0 1 2.6-2.6zM.7 6.4c.4 0 .7.3.7.7v2c0 .4-.3.7-.7.7S0 9.5 0 9.1v-2c0-.4.3-.7.7-.7zm12.6 0c.4 0 .7.3.7.7v2c0 .4-.3.7-.7.7s-.7-.3-.7-.7v-2c0-.4.3-.7.7-.7zM4.95 6a1.05 1.05 0 1 0 0 2.1 1.05 1.05 0 0 0 0-2.1zm4.1 0a1.05 1.05 0 1 0 0 2.1 1.05 1.05 0 0 0 0-2.1zM5.3 9.8a.5.5 0 0 0 0 1h3.4a.5.5 0 0 0 0-1z"
      />
    </svg>
  );
}

// AirDrop, as Sources/Gamut/FilesView.swift draws it: a dot inside three rings open at the bottom.
export function AirDropMark({ size = 44 }: { size?: number }) {
  const r = 12;
  const line = r * 0.1;
  const arcs = [0.36, 0.64, 0.92].map((k) => {
    const rr = r * k - line / 2;
    const a0 = (128 * Math.PI) / 180;
    const a1 = (52 * Math.PI) / 180;
    const p = (a: number) => `${(12 + rr * Math.cos(a)).toFixed(2)} ${(12 + rr * Math.sin(a)).toFixed(2)}`;
    return `M${p(a0)}A${rr.toFixed(2)} ${rr.toFixed(2)} 0 1 1 ${p(a1)}`;
  });
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" aria-hidden="true">
      <g fill="none" stroke="#0A84FF" strokeWidth={line} strokeLinecap="round">
        {arcs.map((d) => (
          <path key={d} d={d} />
        ))}
      </g>
      <circle cx="12" cy="12" r={r * 0.15} fill="#0A84FF" />
    </svg>
  );
}
