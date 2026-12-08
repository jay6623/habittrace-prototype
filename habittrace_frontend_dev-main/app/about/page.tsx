import type { Metadata } from "next";
import Link from "next/link";
import FeedbackLoop from "@/components/marketing/feedback-loop";
import ScreenshotFrame from "@/components/marketing/screenshot-frame";
import {
  ButtonLink,
  Container,
  Kicker,
  Qualifier,
  SectionHeading,
} from "@/components/marketing/ui";
import {
  abstract,
  features,
  featureGroups,
  hero,
  loopSteps,
  overviewScreenshotIds,
  screenshots,
  site,
  technology,
  valuePoints,
} from "@/lib/marketing/content";

export const metadata: Metadata = {
  alternates: { canonical: "/about" },
};

const textLink =
  "inline-flex min-h-11 items-center gap-1.5 text-sm font-semibold text-slate-950 underline decoration-slate-300 decoration-2 underline-offset-4 hover:decoration-emerald-500";

export default function AboutPage() {
  const overviewShots = screenshots.filter((shot) =>
    overviewScreenshotIds.includes(shot.id),
  );

  return (
    <>
      {/* Hero */}
      <section aria-labelledby="hero-heading">
        <Container className="grid items-center gap-x-12 gap-y-14 pb-20 pt-14 sm:pt-20 lg:grid-cols-[1.15fr_1fr] lg:pb-28 lg:pt-24">
          <div>
            <Kicker>{site.affiliation}</Kicker>
            <h1
              id="hero-heading"
              className="mt-5 text-[2.75rem] font-semibold leading-[1.04] tracking-tight text-slate-950 sm:text-6xl lg:text-7xl"
            >
              {hero.headline}
            </h1>
            <p className="mt-7 max-w-xl text-lg leading-8 text-slate-600 sm:text-xl sm:leading-9">
              {hero.body}
            </p>
            <div className="mt-9 flex flex-wrap gap-3">
              <ButtonLink href={site.launchHref}>Launch HabitTrace</ButtonLink>
              <ButtonLink href="/about/features" variant="secondary">
                Explore features
              </ButtonLink>
            </div>
          </div>
          <FeedbackLoop className="mx-auto w-full max-w-md lg:max-w-none" />
        </Container>
      </section>

      {/* Abstract */}
      <section aria-labelledby="abstract-heading" className="border-t border-slate-200">
        <Container className="grid gap-x-16 gap-y-8 py-20 sm:py-28 lg:grid-cols-[1fr_1.4fr]">
          <div>
            <Kicker>Project abstract</Kicker>
            <h2
              id="abstract-heading"
              className="mt-3 text-3xl font-semibold leading-tight tracking-tight text-slate-950 sm:text-4xl"
            >
              {abstract.heading}
            </h2>
          </div>
          <div className="space-y-5 text-lg leading-8 text-slate-600">
            {abstract.paragraphs.map((paragraph) => (
              <p key={paragraph}>{paragraph}</p>
            ))}
          </div>
        </Container>
        <Container className="pb-20 sm:pb-28">
          <ul className="grid gap-x-10 gap-y-10 md:grid-cols-3">
            {valuePoints.map((point) => (
              <li key={point.title} className="border-t-2 border-slate-950 pt-5">
                <h3 className="text-lg font-semibold text-slate-950">
                  {point.title}
                </h3>
                <p className="mt-2 leading-7 text-slate-600">{point.body}</p>
              </li>
            ))}
          </ul>
        </Container>
      </section>

      {/* Feedback loop */}
      <section aria-labelledby="loop-heading" className="bg-slate-50">
        <Container className="py-20 sm:py-28">
          <SectionHeading
            id="loop-heading"
            kicker="How it works"
            title="A continuous feedback loop"
          >
            Four steps that repeat. Each time around, the next plan starts with
            more of your own evidence behind it.
          </SectionHeading>
          <ol className="mt-14 grid gap-x-8 gap-y-10 sm:grid-cols-2 lg:grid-cols-4">
            {loopSteps.map((step, index) => (
              <li key={step.title} className="relative">
                <div className="flex items-center gap-3">
                  <span
                    aria-hidden="true"
                    className="grid h-9 w-9 shrink-0 place-items-center rounded-full bg-slate-950 text-sm font-semibold text-white"
                  >
                    {index + 1}
                  </span>
                  <span aria-hidden="true" className="h-px flex-1 bg-slate-300" />
                </div>
                <h3 className="mt-5 text-lg font-semibold text-slate-950">
                  {step.title}
                </h3>
                <p className="mt-1 font-medium text-slate-700">{step.summary}</p>
                <p className="mt-3 text-[0.95rem] leading-7 text-slate-600">
                  {step.detail}
                </p>
              </li>
            ))}
          </ol>
        </Container>
      </section>

      {/* Feature highlights */}
      <section aria-labelledby="features-heading">
        <Container className="py-20 sm:py-28">
          <div className="flex flex-wrap items-end justify-between gap-6">
            <SectionHeading
              id="features-heading"
              kicker="Product"
              title="Explore every part of HabitTrace"
            />
            <Link href="/about/features" className={textLink}>
              See all features <span aria-hidden="true">→</span>
            </Link>
          </div>
          <ul className="mt-12 grid gap-6 lg:grid-cols-2">
            {featureGroups.map((group) => (
              <li key={group.id} className="rounded-3xl border border-slate-200 p-6 sm:p-8">
                <h3 className="text-xl font-semibold text-slate-950">{group.title}</h3>
                <p className="mt-2 leading-7 text-slate-500">{group.description}</p>
                <ul className="mt-5 divide-y divide-slate-100">
                  {features.filter((feature) => feature.group === group.id).map((feature) => (
                    <li key={feature.id} className="py-4">
                      <h4 className="flex flex-wrap items-center gap-2 font-semibold text-slate-950">
                        <Link href={`/about/features#${feature.id}`} className="rounded-md underline decoration-slate-300 underline-offset-4 hover:decoration-emerald-500">{feature.title}</Link>
                        {feature.qualifier && <Qualifier>{feature.qualifier}</Qualifier>}
                      </h4>
                      <p className="mt-2 leading-7 text-slate-600">{feature.summary}</p>
                    </li>
                  ))}
                </ul>
              </li>
            ))}
          </ul>
        </Container>
      </section>

      {/* Screenshots */}
      <section aria-labelledby="screens-heading" className="border-t border-slate-200">
        <Container className="py-20 sm:py-28">
          <SectionHeading
            id="screens-heading"
            kicker="In the app"
            title="One account on desktop and phone"
          >
            The desktop app is built for planning and review. The phone app is
            built for adding plans and recording outcomes on the go.
          </SectionHeading>
          <div className="mt-14 grid items-end gap-x-8 gap-y-12 md:grid-cols-2 lg:grid-cols-[1fr_1fr_15rem]">
            {overviewShots.map((shot) => (
              <ScreenshotFrame key={shot.id} shot={shot} />
            ))}
          </div>
        </Container>
      </section>

      {/* Technology */}
      <section aria-labelledby="tech-heading" className="bg-slate-50">
        <Container className="py-20 sm:py-28">
          <div className="flex flex-wrap items-end justify-between gap-6">
            <SectionHeading
              id="tech-heading"
              kicker="Technology"
              title="How HabitTrace is built"
            />
            <Link href="/about/features#architecture" className={textLink}>
              Read the architecture <span aria-hidden="true">→</span>
            </Link>
          </div>
          <dl className="mt-12">
            {technology.map((item) => (
              <div
                key={item.layer}
                className="grid gap-x-10 gap-y-1 border-t border-slate-200 py-6 md:grid-cols-[12rem_1fr_1.4fr]"
              >
                <dt className="text-sm font-medium text-slate-500">
                  {item.layer}
                </dt>
                <dd className="font-semibold text-slate-950">{item.name}</dd>
                <dd className="leading-7 text-slate-600">{item.detail}</dd>
              </div>
            ))}
          </dl>
        </Container>
      </section>
    </>
  );
}
