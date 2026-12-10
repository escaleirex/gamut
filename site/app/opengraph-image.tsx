import { ImageResponse } from "next/og";

export const alt = "Gamut: the Mac notch, turned into a Dynamic Island";
export const size = { width: 1200, height: 630 };
export const contentType = "image/png";

export default function Image() {
  return new ImageResponse(
    <div
      style={{
        width: "100%",
        height: "100%",
        display: "flex",
        flexDirection: "column",
        alignItems: "center",
        background:
          "radial-gradient(60% 60% at 50% 120%, rgba(196,181,253,.45), transparent 70%), radial-gradient(50% 50% at 8% 110%, rgba(125,211,252,.35), transparent 70%), radial-gradient(45% 45% at 95% 110%, rgba(252,211,77,.25), transparent 70%), linear-gradient(180deg, #1B1B2E, #09090F)",
        color: "#F4F3F8",
        fontFamily: "sans-serif",
      }}
    >
      <div
        style={{
          display: "flex",
          alignItems: "center",
          justifyContent: "space-between",
          width: 420,
          height: 64,
          padding: "0 22px",
          background: "#000",
          borderRadius: "0 0 26px 26px",
        }}
      >
        <div
          style={{
            width: 36,
            height: 36,
            borderRadius: 9,
            background: "linear-gradient(180deg, #3B1A6E, #B4307E 55%, #F2994A)",
          }}
        />
        <div style={{ display: "flex", alignItems: "center", gap: 5 }}>
          {[16, 28, 20, 30].map((h) => (
            <div key={h} style={{ width: 6, height: h, borderRadius: 3, background: "#FDBA74" }} />
          ))}
        </div>
      </div>
      <div style={{ display: "flex", fontSize: 110, fontWeight: 700, letterSpacing: -4, marginTop: 120 }}>
        Gamut
      </div>
      <div style={{ display: "flex", fontSize: 40, color: "rgba(244,243,248,.72)", marginTop: 8 }}>
        The Mac notch, turned into a Dynamic Island
      </div>
    </div>,
    size,
  );
}
