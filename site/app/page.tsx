import Image from "next/image";
import { CopyCommand } from "@/components/Bits";
import { Dictation } from "@/components/Dictation";
import { Island } from "@/components/island/Island";
import { Tour } from "@/components/Tour";
import { media } from "./media";
import { getRelease, REPO } from "./release";

type Shot = (typeof media)[keyof typeof media];
function Still({ shot, sizes, priority }: { shot: Shot; sizes: string; priority?: boolean }) {
  return (
    <figure className="still">
      <Image
        src={shot.src}
        width={shot.width}
        height={shot.height}
        alt={shot.alt}
        sizes={sizes}
        priority={priority}
      />
    </figure>
  );
}

function Mark({ size = 22 }: { size?: number }) {
  return <Image src={media.icon.src} width={size} height={size} alt="" className="mark" />;
}

export default async function Page() {
  const release = await getRelease();
  const version = release.version ?? "latest";
  const date = release.date
    ? new Date(release.date).toLocaleDateString("en-GB", { day: "numeric", month: "long", year: "numeric" })
    : null;

  const jsonLd = {
    "@context": "https://schema.org",
    "@type": "SoftwareApplication",
    name: "Gamut",
    applicationCategory: "UtilitiesApplication",
    operatingSystem: "macOS 14 or later",
    softwareVersion: release.version ?? undefined,
    downloadUrl: release.dmg,
    license: "https://opensource.org/licenses/MIT",
    offers: { "@type": "Offer", price: "0", priceCurrency: "USD" },
    description:
      "Gamut turns the Mac notch into a Dynamic Island for music with synced lyrics, AI coding agents, calendar, clipboard, files and notes.",
  };

  return (
    <>
      <a className="skip" href="#music">
        Skip to content
      </a>
      <Island version={version} />

      <header className="menubar">
        <a href="/" className="brand" aria-label="Gamut home">
          <Mark />
          <span className="brand-word">Gamut</span>
        </a>
        <div className="menu-right">
          <a href={REPO} className="menu-gh">
            GitHub
          </a>
          <a href="#download" className="menu-dl">
            Download
          </a>
        </div>
      </header>

      <main>
        <Tour
          hero={
            <div className="hero-grid enter">
              <div>
                <p className="kicker">Free and open source, for macOS 14 and later</p>
                <h1 id="hero-title">
                  <span>Your notch,</span> <span>now a Dynamic Island</span>
                </h1>
              </div>
              <div className="hero-side">
                <p className="lede">
                  Music with word-synced lyrics, your coding agents, your calendar, clipboard, files and
                  notes. Point at the notch and it opens.
                </p>
                <div className="actions">
                  <a className="btn btn-primary" href={release.dmg}>
                    Download for Mac
                  </a>
                  <a className="btn btn-quiet" href={REPO}>
                    View the source
                  </a>
                </div>
                <p className="fine">
                  {release.version ? `Version ${release.version}` : "Latest release"} · Apple silicon and
                  Intel{release.size ? ` · ${release.size}` : ""}
                </p>
                <p className="hint hint-pointer">
                  The island above is live. Point at it, press <kbd>⌘</kbd> twice, or scroll.
                </p>
                <p className="hint hint-touch">The island at the top is live. Tap it, or scroll.</p>
              </div>
            </div>
          }
        />

        <section id="dictation" className="sec" aria-labelledby="dictation-title">
          <div className="wrap">
            <header className="sec-head">
              <h2 id="dictation-title">
                Hold <kbd className="big-kbd">Right ⌘</kbd> and talk
              </h2>
              <p className="lede">
                Your words appear as you say them, get punctuation from a small model on your Mac, and are
                typed into the app you were in.
              </p>
            </header>
            <div className="dict-row">
              <Dictation />
              <Still shot={media.dictationSettings} sizes="(max-width: 960px) 100vw, 480px" />
            </div>
          </div>
        </section>

        <section className="sec statement" aria-label="Under the hood">
          <div className="wrap">
            <p>
              <b>Under 1% CPU</b> while it waits, and nothing polled while it is closed. <b>No account</b>, no
              analytics. <b>Liquid Glass</b> on macOS 26. <b>Updates itself</b> from GitHub releases.
            </p>
          </div>
        </section>

        <section id="download" className="sec dl" aria-labelledby="download-title">
          <div className="wrap dl-row">
            <div>
              <Image src={media.icon.src} width={72} height={72} alt="" className="dl-icon" />
              <h2 id="download-title">Download Gamut</h2>
              <p className="fine">
                {release.version ? `Version ${release.version}` : "Latest release"}
                {date ? ` · ${date}` : ""}
                {release.size ? ` · ${release.size}` : ""} · macOS 14 or later
              </p>
              <div className="actions">
                <a className="btn btn-primary" href={release.dmg}>
                  Download for Mac
                </a>
                {release.zip && (
                  <a className="btn btn-quiet" href={release.zip}>
                    .zip
                  </a>
                )}
                <a className="btn btn-quiet" href={`${REPO}/blob/main/CHANGELOG.md`}>
                  What&rsquo;s new
                </a>
              </div>
            </div>
            <div className="dl-notes">
              <p>
                Gamut is not notarized yet, so macOS stops the first launch. Click Open Anyway in Privacy and
                Security, or clear the flag:
              </p>
              <CopyCommand command="xattr -dr com.apple.quarantine /Applications/Gamut.app" />
              <p>
                There is no Dock icon. Point at the notch or press ⌘ twice, then connect T3 Code from the
                gear.
              </p>
              <p className="win">
                <b>Windows</b> <span className="soon">Coming soon</span> Watch the{" "}
                <a href={REPO}>repository</a>.
              </p>
            </div>
          </div>
        </section>
      </main>

      <footer className="foot">
        <div className="wrap foot-row">
          <span className="brand">
            <Mark size={18} />
            Gamut
          </span>
          <p>
            MIT licensed. A fork of <a href="https://github.com/asykixd/spectrum">Spectrum</a> by asykixd. The
            screens on this page are drawn by Gamut from demo data.
          </p>
          <nav aria-label="Project links" className="foot-links">
            <a href={REPO}>GitHub</a>
            <a href={`${REPO}/releases`}>Releases</a>
            <a href={`${REPO}/blob/main/CHANGELOG.md`}>Changelog</a>
            <a href={`${REPO}/blob/main/LICENSE`}>License</a>
          </nav>
        </div>
      </footer>
      <script
        type="application/ld+json"
        // biome-ignore lint/security/noDangerouslySetInnerHtml: static JSON-LD built on the server
        dangerouslySetInnerHTML={{ __html: JSON.stringify(jsonLd).replace(/</g, "\\u003c") }}
      />
    </>
  );
}
