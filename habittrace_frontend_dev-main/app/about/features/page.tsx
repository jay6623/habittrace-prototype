import type { Metadata } from "next";
import Link from "next/link";
import {
  Container,
  PageIntro,
  Qualifier,
  SectionHeading,
} from "@/components/marketing/ui";
import {
  architecture,
  comparison,
  features,
  featureGroups,
  limitations,
} from "@/lib/marketing/content";

export const metadata: Metadata = {
  title: "Features",
  description:
    "A complete HabitTrace feature guide: planning, time previews, generated schedules, outcomes, insights, AI Coach, team projects, levels, calendar connections and account tools.",
  alternates: { canonical: "/about/features" },
};

function Check() {
  return (
    <svg
      viewBox="0 0 16 16"
      aria-hidden="true"
      className="mt-1.5 h-4 w-4 shrink-0 text-emerald-600"
    >
      <path
        d="m3 8.5 3.2 3.2L13 4.8"
        fill="none"
        stroke="currentColor"
        strokeWidth="2"
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </svg>
  );
}

function ArchitectureBox({ name, role }: { name: string; role: string }) {
  return (
    <div className="rounded-xl border border-slate-300 bg-white p-5 shadow-none">
      <h3 className="font-semibold text-slate-950">{name}</h3>
      <p className="mt-1.5 text-sm leading-6 text-slate-600">{role}</p>
    </div>
  );
}

function DownArrow() {
  return (
    <svg
      viewBox="0 0 16 28"
      aria-hidden="true"
      className="mx-auto my-2 h-7 w-4 text-slate-400"
    >
      <path
        d="M8 1v24m-5-5 5 5 5-5"
        fill="none"
        stroke="currentColor"
        strokeWidth="1.6"
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </svg>
  );
}

export default function FeaturesPage() {
  return (
    <>
      <PageIntro kicker="Complete feature guide" title="Everything you can do with HabitTrace">
        Explore planning, progress, AI guidance, teamwork and account tools.
        Each section explains what the feature does, where to find it and how
        to try it. Experimental estimates and optional connections are labelled.
      </PageIntro>

      <Container className="pb-12 sm:pb-16">
        <nav aria-labelledby="feature-directory-title" className="rounded-3xl border border-slate-200 bg-slate-50 p-6 sm:p-8">
          <h2 id="feature-directory-title" className="scroll-mt-28 text-xl font-semibold text-slate-950">Find a feature</h2>
          <p className="mt-2 leading-7 text-slate-600">Jump to any of the {features.length} feature areas below. For a first visit, start with the <Link href="/about/tutorial" className="font-semibold text-emerald-800 underline underline-offset-4">five-step tutorial</Link>.</p>
          <div className="mt-6 grid gap-7 sm:grid-cols-2 lg:grid-cols-3">
            {featureGroups.map((group) => (
              <div key={group.id}>
                <h3 className="font-semibold text-slate-950">{group.title}</h3>
                <ul className="mt-2 space-y-1">
                  {features.filter((feature) => feature.group === group.id).map((feature) => (
                    <li key={feature.id}><a href={`#${feature.id}`} className="inline-flex min-h-11 items-center rounded-lg py-1 text-sm leading-6 text-slate-600 underline decoration-slate-300 underline-offset-4 hover:text-emerald-800 focus-visible:outline-2 focus-visible:outline-emerald-700">{feature.title}</a></li>
                  ))}
                </ul>
              </div>
            ))}
          </div>
        </nav>
      </Container>

      {/* Feature list */}
      <section aria-label="Feature list">
        <Container className="pb-20 sm:pb-28">
          {features.map((feature) => (
            <article
              key={feature.id}
              id={feature.id}
              aria-labelledby={`${feature.id}-title`}
              className="grid scroll-mt-28 gap-x-16 gap-y-5 border-t border-slate-200 py-12 lg:grid-cols-[1fr_1.4fr] lg:py-16"
            >
              <div>
                <p className="text-sm font-semibold text-emerald-700">
                  {featureGroups.find((group) => group.id === feature.group)?.title}
                </p>
                <h2
                  id={`${feature.id}-title`}
                  className="mt-2 flex flex-wrap items-center gap-x-3 gap-y-2 text-2xl font-semibold tracking-tight text-slate-950 sm:text-3xl"
                >
                  {feature.title}
                  {feature.qualifier && (
                    <Qualifier>{feature.qualifier}</Qualifier>
                  )}
                </h2>
                <div className="mt-5 rounded-2xl bg-slate-50 p-4">
                  <h3 className="text-sm font-semibold text-slate-950">Where to find it</h3>
                  <p className="mt-2 text-sm leading-6 text-slate-600">{feature.location}</p>
                </div>
              </div>
              <div>
                <p className="text-lg leading-8 text-slate-600">
                  {feature.description}
                </p>
                <ul className="mt-6 space-y-3">
                  {feature.points.map((point) => (
                    <li key={point} className="flex gap-3 leading-7 text-slate-700">
                      <Check />
                      <span>{point}</span>
                    </li>
                  ))}
                </ul>
                <div className="mt-6 rounded-2xl border border-emerald-100 bg-emerald-50/60 p-5">
                  <h3 className="font-semibold text-emerald-950">Try it</h3>
                  <p className="mt-2 leading-7 text-emerald-950">{feature.tryIt}</p>
                </div>
                <a href="#feature-directory-title" className="mt-5 inline-flex min-h-11 items-center rounded-lg text-sm font-medium text-slate-600 underline underline-offset-4 hover:text-emerald-800">Back to feature directory</a>
              </div>
            </article>
          ))}
        </Container>
      </section>

      {/* Comparison */}
      <section aria-labelledby="comparison-heading" className="bg-slate-50">
        <Container className="py-20 sm:py-28">
          <SectionHeading
            id="comparison-heading"
            kicker="Why it is different"
            title="More than a calendar"
          >
            A calendar records what you meant to do. HabitTrace also records
            what happened, and puts that record to work.
          </SectionHeading>

          <table className="mt-12 w-full border-collapse text-left">
            <caption className="sr-only">
              How a traditional calendar and HabitTrace differ
            </caption>
            <thead className="hidden md:table-header-group">
              <tr className="border-b border-slate-300 text-sm">
                <th scope="col" className="w-1/4 py-4 pr-6 font-medium text-slate-500">
                  <span className="sr-only">Topic</span>
                </th>
                <th scope="col" className="py-4 pr-6 font-medium text-slate-500">
                  A traditional calendar
                </th>
                <th scope="col" className="py-4 font-semibold text-slate-950">
                  HabitTrace
                </th>
              </tr>
            </thead>
            <tbody>
              {comparison.map((row) => (
                <tr
                  key={row.topic}
                  className="block border-b border-slate-200 py-6 md:table-row md:py-0"
                >
                  <th
                    scope="row"
                    className="block pb-3 align-top font-semibold text-slate-950 md:table-cell md:py-6 md:pr-6"
                  >
                    {row.topic}
                  </th>
                  <td className="block pb-3 align-top leading-7 text-slate-500 md:table-cell md:py-6 md:pr-6">
                    <span className="block text-xs font-medium text-slate-500 md:hidden">
                      A traditional calendar
                    </span>
                    {row.calendar}
                  </td>
                  <td className="block align-top leading-7 text-slate-900 md:table-cell md:py-6">
                    <span className="block text-xs font-semibold text-emerald-700 md:hidden">
                      HabitTrace
                    </span>
                    {row.habittrace}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </Container>
      </section>

      {/* Architecture */}
      <section
        id="architecture"
        aria-labelledby="architecture-heading"
        className="scroll-mt-24"
      >
        <Container className="py-20 sm:py-28">
          <SectionHeading
            id="architecture-heading"
            kicker="Architecture"
            title="How the pieces fit together"
          >
            A web client, one API, and the services behind it.
          </SectionHeading>

          <div className="mt-12 grid gap-x-16 gap-y-12 lg:grid-cols-[1.3fr_1fr]">
            <div>
              <div className="mx-auto max-w-md lg:mx-0 lg:max-w-none">
                <ArchitectureBox {...architecture.client} />
                <DownArrow />
                <ArchitectureBox {...architecture.api} />
                <DownArrow />
              </div>
              <ul className="grid gap-3 sm:grid-cols-2">
                {architecture.services.map((service) => (
                  <li key={service.name} className="flex">
                    <ArchitectureBox {...service} />
                  </li>
                ))}
              </ul>
            </div>

            <div>
              <h3 className="text-lg font-semibold text-slate-950">
                What the AI does and does not do
              </h3>
              <ul className="mt-4 space-y-4">
                {architecture.notes.map((note) => (
                  <li
                    key={note}
                    className="border-l-2 border-emerald-500 pl-4 leading-7 text-slate-700"
                  >
                    {note}
                  </li>
                ))}
              </ul>

              <h3 className="mt-10 text-lg font-semibold text-slate-950">
                Current limitations
              </h3>
              <ul className="mt-4 space-y-3">
                {limitations.map((item) => (
                  <li
                    key={item}
                    className="border-l-2 border-slate-300 pl-4 leading-7 text-slate-600"
                  >
                    {item}
                  </li>
                ))}
              </ul>
            </div>
          </div>
        </Container>
      </section>
    </>
  );
}
