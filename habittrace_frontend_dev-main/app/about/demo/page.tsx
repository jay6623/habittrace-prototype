import type { Metadata } from "next";
import Link from "next/link";
import ScreenshotFrame from "@/components/marketing/screenshot-frame";
import {
  ButtonLink,
  Container,
  PageIntro,
  PendingTag,
  SectionHeading,
} from "@/components/marketing/ui";
import {
  demo,
  screenshots,
  site,
  type Resource,
} from "@/lib/marketing/content";

export const metadata: Metadata = {
  title: "Demo",
  description:
    "Try the live HabitTrace application, watch the walkthrough and find the project resources.",
  alternates: { canonical: "/about/demo" },
};

function ResourceRow({ resource }: { resource: Resource }) {
  const body = (
    <>
      <span className="block">
        <span className="block font-semibold text-slate-950">
          {resource.title}
        </span>
        <span className="mt-1 block leading-7 text-slate-600">
          {resource.description}
        </span>
      </span>
      {resource.href ? (
        <span aria-hidden="true" className="text-slate-400 transition-colors group-hover:text-slate-950">
          {resource.external ? "↗" : "→"}
        </span>
      ) : (
        <PendingTag>Pending</PendingTag>
      )}
    </>
  );
  const rowClass =
    "flex items-center justify-between gap-6 border-t border-slate-200 py-6";

  // A resource without a verified URL is never rendered as a link.
  if (!resource.href) return <li className={rowClass}>{body}</li>;

  return (
    <li>
      {resource.external ? (
        <a
          href={resource.href}
          target="_blank"
          rel="noopener noreferrer"
          className={`group ${rowClass}`}
        >
          {body}
        </a>
      ) : (
        <Link href={resource.href} className={`group ${rowClass}`}>
          {body}
        </Link>
      )}
    </li>
  );
}

export default function DemoPage() {
  const desktopShots = screenshots.filter((shot) => shot.shape === "desktop");
  const mobileShots = screenshots.filter((shot) => shot.shape === "mobile");

  return (
    <>
      <PageIntro kicker="Demo" title="See HabitTrace in action">
        {demo.intro}
      </PageIntro>

      {/* Live access */}
      <section aria-labelledby="access-heading">
        <Container className="pb-20 sm:pb-28">
          <div className="grid items-center gap-x-16 gap-y-8 rounded-3xl bg-slate-50 p-7 sm:p-12 lg:grid-cols-[1.4fr_1fr]">
            <div>
              <h2
                id="access-heading"
                className="text-2xl font-semibold tracking-tight text-slate-950 sm:text-3xl"
              >
                {demo.access.heading}
              </h2>
              <p className="mt-4 max-w-xl text-lg leading-8 text-slate-600">
                {demo.access.body}
              </p>
            </div>
            <div className="flex flex-wrap gap-3 lg:justify-end">
              <ButtonLink href={site.launchHref}>Launch HabitTrace</ButtonLink>
              <ButtonLink href={site.signupHref} variant="secondary">
                Create an account
              </ButtonLink>
            </div>
          </div>
        </Container>
      </section>

      {/* Video */}
      <section aria-labelledby="video-heading" className="border-t border-slate-200">
        <Container className="py-20 sm:py-28">
          <SectionHeading
            id="video-heading"
            kicker="Demo video"
            title={demo.video.title}
          />
          <div className="mt-10">
            <div className="relative aspect-video w-full overflow-hidden rounded-3xl bg-slate-950">
              <iframe
                src={demo.video.embedUrl}
                title={`${demo.video.title} (video, ${demo.video.duration})`}
                loading="lazy"
                allow="accelerometer; clipboard-write; encrypted-media; gyroscope; picture-in-picture; web-share; fullscreen"
                allowFullScreen
                referrerPolicy="strict-origin-when-cross-origin"
                className="absolute inset-0 h-full w-full border-0"
              />
            </div>
            <p className="mt-4 text-sm text-slate-500">
              <a
                href={demo.video.watchUrl}
                target="_blank"
                rel="noopener noreferrer"
                className="inline-flex min-h-11 items-center gap-1.5 rounded-lg font-medium text-slate-600 underline decoration-slate-300 underline-offset-4 hover:text-slate-950 hover:decoration-slate-500 focus-visible:outline-2 focus-visible:outline-emerald-700"
              >
                Watch on YouTube
                <span aria-hidden="true">↗</span>
                <span className="sr-only">(opens in a new tab)</span>
              </a>
              <span className="ml-2">· {demo.video.duration}</span>
            </p>
          </div>
        </Container>
      </section>

      {/* Screenshots */}
      <section aria-labelledby="gallery-heading" className="bg-slate-50">
        <Container className="py-20 sm:py-28">
          <SectionHeading
            id="gallery-heading"
            kicker="Screenshots"
            title="A closer look at the product"
          />
          <div className="mt-12 grid gap-x-8 gap-y-12 md:grid-cols-2">
            {desktopShots.map((shot) => (
              <ScreenshotFrame key={shot.id} shot={shot} />
            ))}
          </div>
          <div className="mx-auto mt-14 grid max-w-xl gap-x-8 gap-y-12 sm:grid-cols-2">
            {mobileShots.map((shot) => (
              <ScreenshotFrame key={shot.id} shot={shot} />
            ))}
          </div>
        </Container>
      </section>

      {/* Resources */}
      <section aria-labelledby="resources-heading">
        <Container className="grid gap-x-16 gap-y-10 py-20 sm:py-28 lg:grid-cols-[1fr_1.4fr]">
          <SectionHeading
            id="resources-heading"
            kicker="Resources"
            title="Project materials"
          />
          <ul className="border-b border-slate-200">
            {demo.resources.map((resource) => (
              <ResourceRow key={resource.title} resource={resource} />
            ))}
          </ul>
        </Container>
      </section>
    </>
  );
}
