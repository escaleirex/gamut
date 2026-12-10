import { cacheLife } from "next/cache";

export const REPO = "https://github.com/escaleirex/gamut";
const LATEST = `${REPO}/releases/latest`;

export type Release = {
  version: string | null;
  date: string | null;
  dmg: string;
  zip: string | null;
  size: string | null;
};

type Asset = { name: string; browser_download_url: string; size: number };

/** The newest GitHub release, refreshed at most once an hour. Never throws: the button always works. */
export async function getRelease(): Promise<Release> {
  "use cache";
  cacheLife("hours");
  const fallback: Release = { version: null, date: null, dmg: LATEST, zip: null, size: null };
  try {
    const res = await fetch("https://api.github.com/repos/escaleirex/gamut/releases/latest", {
      headers: { Accept: "application/vnd.github+json", "User-Agent": "gamut-site" },
    });
    if (!res.ok) return fallback;
    const data = (await res.json()) as { tag_name?: string; published_at?: string; assets?: Asset[] };
    const assets = data.assets ?? [];
    const dmg = assets.find((a) => a.name.endsWith(".dmg"));
    const zip = assets.find((a) => a.name.endsWith(".zip"));
    return {
      version: data.tag_name?.replace(/^v/, "") ?? null,
      date: data.published_at ?? null,
      dmg: dmg?.browser_download_url ?? LATEST,
      zip: zip?.browser_download_url ?? null,
      size: dmg ? `${(dmg.size / 1_000_000).toFixed(1)} MB` : null,
    };
  } catch {
    return fallback;
  }
}
