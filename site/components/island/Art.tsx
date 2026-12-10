import { useId } from "react";

// Demo album covers. The group with class "m" moves slowly while the song plays
// (Gamut's animated covers); island.css stops it when paused or under reduced motion.
export function Art({ art, live = false, size }: { art: number; live?: boolean; size?: number }) {
  const id = useId().replace(/:/g, "");
  const g = (n: string) => `${id}${n}`;
  return (
    <svg
      className="art"
      data-live={live}
      viewBox="0 0 100 100"
      width={size}
      height={size}
      aria-hidden="true"
      preserveAspectRatio="xMidYMid slice"
    >
      {art === 0 && (
        <>
          <defs>
            <linearGradient id={g("s")} x1="0" y1="0" x2="0" y2="1">
              <stop offset="0" stopColor="#3B1A6E" />
              <stop offset=".55" stopColor="#B4307E" />
              <stop offset="1" stopColor="#F2994A" />
            </linearGradient>
            <linearGradient id={g("sun")} x1="0" y1="0" x2="0" y2="1">
              <stop offset="0" stopColor="#FFE3A3" />
              <stop offset="1" stopColor="#FF9A5A" />
            </linearGradient>
            <clipPath id={g("c")}>
              <rect width="100" height="72" />
            </clipPath>
          </defs>
          <rect width="100" height="100" fill={`url(#${g("s")})`} />
          <circle cx="50" cy="66" r="25" fill={`url(#${g("sun")})`} clipPath={`url(#${g("c")})`} />
          <g className="m m-down">
            {[0, 1, 2, 3, 4, 5, 6, 7].map((i) => (
              <rect key={i} x="0" y={52 + i * 7} width="100" height={1.2 + i * 0.35} fill="#5A1E63" />
            ))}
          </g>
          <rect y="72" width="100" height="28" fill="#F08C4E" opacity=".92" />
          {[0, 1, 2, 3].map((i) => (
            <rect key={i} y={76 + i * 6} width="100" height="1.6" fill="#B4307E" opacity=".6" />
          ))}
        </>
      )}
      {art === 1 && (
        <>
          <defs>
            <linearGradient id={g("s")} x1="0" y1="0" x2="0" y2="1">
              <stop offset="0" stopColor="#0B1F3A" />
              <stop offset="1" stopColor="#1B6B8F" />
            </linearGradient>
          </defs>
          <rect width="100" height="100" fill={`url(#${g("s")})`} />
          <circle cx="70" cy="30" r="10" fill="#E6F6FF" opacity=".9" />
          <g className="m m-side">
            {[0, 1, 2].map((i) => (
              <path
                key={i}
                d={`M-60 ${58 + i * 12} q 12.5 -8 25 0 t 25 0 t 25 0 t 25 0 t 25 0 t 25 0 t 25 0 t 25 0 v 60 h -200 z`}
                fill={["#2A8DB8", "#53B6DD", "#9FDDF5"][i]}
                opacity={0.55 + i * 0.15}
              />
            ))}
          </g>
        </>
      )}
      {art === 2 && (
        <>
          <rect width="100" height="100" fill="#0F2E22" />
          <g className="m m-float">
            <circle cx="64" cy="36" r="26" fill="#86EFAC" opacity=".55" />
          </g>
          <g stroke="#D7FBE4" strokeOpacity=".5" strokeWidth="1.2" fill="none">
            <path d="M10 92V40l40-26 40 26v52z" />
            <path d="M50 14v78M10 66h80M30 27v65M70 27v65" />
          </g>
        </>
      )}
      {art === 3 && (
        <>
          <defs>
            <linearGradient id={g("s")} x1="0" y1="0" x2="1" y2="1">
              <stop offset="0" stopColor="#F472B6" />
              <stop offset="1" stopColor="#FDBA74" />
            </linearGradient>
          </defs>
          <rect width="100" height="100" fill={`url(#${g("s")})`} />
          <g className="m m-spin" fill="none" stroke="#FFF1F7" strokeOpacity=".75">
            {[12, 22, 32, 42].map((r) => (
              <circle key={r} cx="50" cy="50" r={r} strokeWidth={1.6} strokeDasharray={`${r} ${r / 2}`} />
            ))}
          </g>
        </>
      )}
      {art === 4 && (
        <>
          <rect width="100" height="100" fill="#0D0D1F" />
          <g className="m m-side" opacity=".9">
            <path
              d="M-60 60 C -30 20, 0 70, 30 35 S 90 40, 140 20 L 140 50 C 90 70, 60 60, 30 70 S -30 80, -60 90 Z"
              fill="#C4B5FD"
              opacity=".55"
            />
            <path
              d="M-60 72 C -20 40, 10 85, 40 55 S 100 60, 140 40 L 140 60 C 100 80, 60 75, 40 80 S -20 95, -60 100 Z"
              fill="#7DD3FC"
              opacity=".45"
            />
          </g>
          {[
            [18, 14],
            [44, 9],
            [80, 18],
            [64, 26],
            [28, 30],
          ].map(([x, y]) => (
            <circle key={x} cx={x} cy={y} r=".9" fill="#fff" />
          ))}
        </>
      )}
    </svg>
  );
}
