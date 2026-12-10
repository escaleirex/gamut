// Album covers: public-domain paintings from Wikimedia Commons (see player.ts for credits).
const covers = ["wanderer", "pearl", "starry", "wave", "sunrise"];

export function Art({ art, size }: { art: number; live?: boolean; size?: number }) {
  return (
    // biome-ignore lint/performance/noImgElement: tiny static covers, no optimizer needed
    <img
      className="art"
      src={`/media/art/${covers[art]}.jpg`}
      width={size}
      height={size}
      alt=""
      draggable={false}
    />
  );
}
