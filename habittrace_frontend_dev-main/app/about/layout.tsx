import type { Metadata } from "next";
import CtaBand from "@/components/marketing/cta-band";
import ReviewBanner from "@/components/marketing/review-banner";
import SiteFooter from "@/components/marketing/site-footer";
import SiteHeader from "@/components/marketing/site-header";
import { site } from "@/lib/marketing/content";

/**
 * Absolute origin for share-preview URLs. Uses values that already exist:
 * the optional NEXT_PUBLIC_SITE_URL, then Vercel's built-in production host.
 */
function siteOrigin(): URL {
  const explicit = process.env.NEXT_PUBLIC_SITE_URL?.trim().replace(/\/+$/, "");
  const vercelHost = process.env.VERCEL_PROJECT_PRODUCTION_URL?.trim();
  try {
    if (explicit) return new URL(explicit);
    if (vercelHost) return new URL(`https://${vercelHost}`);
  } catch {
    // Fall through to the local default when a value is malformed.
  }
  return new URL("http://localhost:3000");
}

export const metadata: Metadata = {
  metadataBase: siteOrigin(),
  title: {
    default: `${site.name} — ${site.tagline}`,
    template: `%s · ${site.name}`,
  },
  description: site.description,
  // Keep unfinished content out of search results until it is approved.
  robots: site.inReview ? { index: false, follow: false } : undefined,
  openGraph: {
    type: "website",
    siteName: site.name,
    title: `${site.name} — ${site.tagline}`,
    description: site.description,
    url: "/about",
    images: [
      {
        url: "/icons/habittrace-512.png",
        width: 512,
        height: 512,
        alt: `${site.name} logo`,
      },
    ],
  },
  twitter: {
    card: "summary",
    title: `${site.name} — ${site.tagline}`,
    description: site.description,
    images: ["/icons/habittrace-512.png"],
  },
};

export default function AboutLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  return (
    <div className="flex min-h-dvh flex-col bg-white text-slate-950">
      <a
        href="#content"
        className="sr-only focus:not-sr-only focus:fixed focus:left-4 focus:top-4 focus:z-50 focus:rounded-lg focus:bg-white focus:px-4 focus:py-3 focus:text-sm focus:font-semibold focus:shadow-lg"
      >
        Skip to content
      </a>
      <ReviewBanner />
      <SiteHeader />
      {/* Not "main-content": the app's global CSS styles that id for the dashboard. */}
      <main id="content" className="flex-1">
        {children}
      </main>
      <CtaBand />
      <SiteFooter />
    </div>
  );
}
