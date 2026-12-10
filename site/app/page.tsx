import Image from "next/image";
import { CopyCommand, TryIt } from "@/components/Bits";
import { Dictation } from "@/components/Dictation";
import { Island } from "@/components/island/Island";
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
        <nav aria-label="Sections" className="menu-links">
          <a href="#music">Music</a>
          <a href="#agents">Agents</a>
          <a href="#dictation">Dictation</a>
          <a href="#pages">Pages</a>
        </nav>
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
        <section className="hero" aria-labelledby="hero-title">
          <div className="wrap hero-grid enter">
            <div>
              <p className="kicker">Free and open source, for macOS 14 and later</p>
              <h1 id="hero-title">Your Mac&rsquo;s notch, turned into a Dynamic Island</h1>
            </div>
            <div className="hero-side">
              <p className="lede">
                Music with word-synced lyrics, your T3 Code and Claude Code agents, today&rsquo;s calendar,
                your clipboard, files and notes. They live on the notch and open when you point at it.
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
                {release.version ? `Version ${release.version}` : "Latest release"} · Apple silicon and Intel
                {release.size ? ` · ${release.size}` : ""}
              </p>
              <p className="hint hint-pointer">
                The island above is live. Point at its left ear for music, the middle for Home, the right ear
                for agents, or press <kbd>⌘</kbd> twice.
              </p>
              <p className="hint hint-touch">The island at the top of the screen is live. Tap it.</p>
            </div>
          </div>
        </section>

        <section id="music" className="sec" aria-labelledby="music-title">
          <div className="wrap split">
            <div className="copy">
              <h2 id="music-title">Music on the notch, lyrics word by word</h2>
              <p className="lede">
                While Cider, Apple Music or Spotify plays, a small live activity shows the cover and a
                waveform tinted by it. Point at the left ear for the player.
              </p>
              <dl className="feats">
                <div>
                  <dt>Lyrics as they are sung</dt>
                  <dd>
                    With Cider, songs that Apple times by word light up letter by letter, as in Apple Music.
                    Other songs use synced lines from lrclib.net.
                  </dd>
                </div>
                <div>
                  <dt>Up next and scrubbing</dt>
                  <dd>
                    See the queue and jump to any track. Drag the progress bar to move through the song.
                  </dd>
                </div>
                <div>
                  <dt>Search and recents</dt>
                  <dd>Search the service you pick in Settings and start a song, album or playlist.</dd>
                </div>
                <div>
                  <dt>Animated covers</dt>
                  <dd>
                    Albums with motion artwork play it on the island, in the player and on the tiny cover.
                  </dd>
                </div>
              </dl>
              <TryIt tab="playing">Open the player</TryIt>
            </div>
            <Still shot={media.queue} sizes="(max-width: 900px) 100vw, 640px" />
          </div>
        </section>

        <section id="agents" className="sec" aria-labelledby="agents-title">
          <div className="wrap split split-rev">
            <div className="copy">
              <h2 id="agents-title">Every agent thread, one glance up</h2>
              <p className="lede">
                Gamut talks to T3 Code over its MCP server: every thread from every connected Mac, grouped by
                project, with what it is doing, the model and the reasoning effort.
              </p>
              <dl className="feats">
                <div>
                  <dt>Read, reply, start</dt>
                  <dd>
                    Open a thread and answer it, attach files, change its model, or start a new one in any
                    project.
                  </dd>
                </div>
                <div>
                  <dt>Approve from the island</dt>
                  <dd>When an agent asks to run a command, read it on the island and allow or deny it.</dd>
                </div>
                <div>
                  <dt>Quiet signals</dt>
                  <dd>
                    Counts rest on the right ear. A finished task shows a check for three seconds; a waiting
                    one blinks.
                  </dd>
                </div>
                <div>
                  <dt>Claude Code, Codex, Cursor, Copilot</dt>
                  <dd>
                    Local sessions arrive through hooks Gamut installs, next to Claude app chats. Usage shows
                    your five-hour and weekly limits.
                  </dd>
                </div>
              </dl>
              <TryIt tab="sessions">Open Sessions</TryIt>
            </div>
            <div className="stack">
              <Still shot={media.threads} sizes="(max-width: 900px) 100vw, 640px" />
              <div className="pair">
                <Still shot={media.permission} sizes="(max-width: 900px) 50vw, 320px" />
                <Still shot={media.usage} sizes="(max-width: 900px) 50vw, 320px" />
              </div>
            </div>
          </div>
        </section>

        <section id="dictation" className="sec" aria-labelledby="dictation-title">
          <div className="wrap split">
            <div className="copy">
              <h2 id="dictation-title">
                Hold <kbd className="big-kbd">Right ⌘</kbd> and talk
              </h2>
              <p className="lede">
                The island opens and shows your words as you say them. A small local model adds punctuation
                and capitals, and the text is typed into whatever app has focus.
              </p>
              <ul className="facts">
                <li>Speech and cleanup run on your Mac, only while you dictate. Nothing leaves it.</li>
                <li>Music and video pause while you talk and pick up when you let go.</li>
                <li>A hold delay keeps quick ⌘ shortcuts from starting a recording.</li>
                <li>Apple silicon. The engine is about 38 MB, downloaded once.</li>
              </ul>
            </div>
            <Dictation />
          </div>
        </section>

        <section id="pages" className="sec" aria-labelledby="pages-title">
          <div className="wrap">
            <h2 id="pages-title" className="center-h">
              The rest of your day, in the same hover
            </h2>
            <div className="tiles">
              {(
                [
                  [
                    "home",
                    "Home, arranged your way",
                    "Weather, a month calendar with Join for calls, a timer, and CPU and GPU charts that keep running. Drag cards to swap them, make them half height, remove them, add them back.",
                    media.home,
                  ],
                  [
                    "files",
                    "Files and AirDrop",
                    "Drop files on the shelf and drag them out anywhere, or drop them on the AirDrop card to send them.",
                    media.files,
                  ],
                  [
                    "clipboard",
                    "Clipboard history",
                    "The last 30 things you copied. Search, pin, paste with ⌘1 to ⌘9. Password managers and concealed copies are never kept.",
                    media.clipboard,
                  ],
                  [
                    "notes",
                    "Apple Notes",
                    "Your notes in a list, the open one in rich text: title, heading, bold, italic, lists. Saved back to Notes as you type.",
                    media.notes,
                  ],
                ] as const
              ).map(([tab, title, text, shot]) => (
                <article key={tab} className="tile">
                  <Still shot={shot} sizes="(max-width: 900px) 100vw, 560px" />
                  <div className="tile-copy">
                    <h3>{title}</h3>
                    <p>{text}</p>
                    <TryIt tab={tab}>Try it</TryIt>
                  </div>
                </article>
              ))}
            </div>
          </div>
        </section>

        <section className="sec sec-facts" aria-labelledby="facts-title">
          <div className="wrap">
            <h2 id="facts-title" className="center-h">
              Light on your Mac, private by default
            </h2>
            <ul className="fact-grid">
              <li>
                <b>Under 1% CPU</b>
                <span>About 40 MB while hidden. Nothing is polled when the island is closed.</span>
              </li>
              <li>
                <b>No account</b>
                <span>
                  No analytics, no telemetry. The clipboard lives in memory and is gone when Gamut quits.
                </span>
              </li>
              <li>
                <b>Liquid Glass</b>
                <span>
                  On macOS 26 the tab bar, buttons and cards turn to glass. Older systems keep the flat fill.
                </span>
              </li>
              <li>
                <b>Updates itself</b>
                <span>Gamut checks GitHub releases and swaps itself in while the island is idle.</span>
              </li>
            </ul>
          </div>
        </section>

        <section id="download" className="sec" aria-labelledby="download-title">
          <div className="wrap">
            <div className="dl">
              <div className="dl-main">
                <Image src={media.icon.src} width={96} height={96} alt="" className="dl-icon" />
                <h2 id="download-title">Download Gamut</h2>
                <p className="fine">
                  {release.version ? `Version ${release.version}` : "Latest release"}
                  {date ? ` · ${date}` : ""}
                  {release.size ? ` · ${release.size}` : ""}
                </p>
                <p className="fine">
                  macOS 14 or later · Apple silicon and Intel · Macs without a notch get a floating pill
                </p>
                <div className="actions actions-center">
                  <a className="btn btn-primary" href={release.dmg}>
                    Download for Mac
                  </a>
                  {release.zip && (
                    <a className="btn btn-quiet" href={release.zip}>
                      Download the .zip
                    </a>
                  )}
                </div>
                <a className="textlink" href={`${REPO}/blob/main/CHANGELOG.md`}>
                  What&rsquo;s new
                </a>
              </div>
              <ol className="steps">
                <li>
                  <b>Install</b>
                  <span>Open the disk image and drag Gamut onto Applications.</span>
                </li>
                <li>
                  <b>Open it once</b>
                  <span>
                    Gamut is not notarized, so macOS stops the first launch. Click Open Anyway in System
                    Settings, Privacy and Security, or clear the flag:
                  </span>
                  <CopyCommand command="xattr -dr com.apple.quarantine /Applications/Gamut.app" />
                </li>
                <li>
                  <b>Point at the notch</b>
                  <span>
                    Gamut has no Dock icon. Hover the notch or press ⌘ twice, then connect T3 Code from the
                    gear.
                  </span>
                </li>
              </ol>
              <div className="win">
                <b>Windows</b>
                <span className="soon">Coming soon</span>
                <span className="fine">
                  Watch the <a href={REPO}>repository</a> to hear when it lands.
                </span>
              </div>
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
