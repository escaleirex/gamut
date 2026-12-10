import type { Metadata, Viewport } from "next";
import { Inter_Tight } from "next/font/google";
import "./globals.css";

// Apple devices use SF Pro from the system; everyone else gets Inter Tight.
const inter = Inter_Tight({ variable: "--font-sans", subsets: ["latin"], preload: false });

const site = process.env.SITE_URL ?? "http://localhost:3000";
const title = "Gamut: the Mac notch, turned into a Dynamic Island";
const description =
  "A free, open source macOS app that puts your music with synced lyrics, your AI coding agents, your calendar, clipboard, files and notes one hover away on the notch.";

export const metadata: Metadata = {
  metadataBase: new URL(site),
  title,
  description,
  applicationName: "Gamut",
  keywords: [
    "macOS",
    "notch",
    "Dynamic Island",
    "MacBook",
    "now playing",
    "lyrics",
    "AI agents",
    "T3 Code",
    "Claude Code",
    "clipboard manager",
  ],
  alternates: { canonical: "/" },
  openGraph: { title, description, type: "website", siteName: "Gamut", url: "/" },
  twitter: { card: "summary_large_image", title, description },
};

export const viewport: Viewport = { themeColor: "#09090F", colorScheme: "dark" };

export default function RootLayout({ children }: LayoutProps<"/">) {
  return (
    <html lang="en" className={inter.variable}>
      <body>{children}</body>
    </html>
  );
}
