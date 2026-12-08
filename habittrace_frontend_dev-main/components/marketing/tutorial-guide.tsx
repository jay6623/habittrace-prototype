import Image from "next/image";
import Link from "next/link";
import { demo, screenshots } from "@/lib/marketing/content";
import {
  tutorialChapters,
  tutorialHref,
  tutorialUpdateSummary,
  type TutorialChapter,
} from "@/lib/marketing/tutorial";
import { ButtonLink, Container, Kicker } from "./ui";

const textLink = "rounded-md font-semibold text-emerald-800 underline decoration-emerald-300 underline-offset-4 hover:decoration-emerald-800 focus-visible:outline-2 focus-visible:outline-emerald-700";

function TutorialScreenshot({ chapter }: { chapter: TutorialChapter }) {
  const shot = screenshots.find((item) => item.id === chapter.screenshotId);
  if (!shot?.image) return null;
  return (
    <figure className={`my-8 ${shot.shape === "mobile" ? "mx-auto max-w-64" : "w-full"}`}>
      <a href={shot.image.src} target="_blank" rel="noopener noreferrer" className="block rounded-2xl outline-offset-4 focus-visible:outline-2 focus-visible:outline-emerald-700"
        aria-label={`${shot.title}: open full-size screenshot in a new tab`}>
        <Image src={shot.image.src} width={shot.image.width} height={shot.image.height} alt={shot.description}
          sizes={shot.shape === "mobile" ? "256px" : "(max-width: 1024px) 100vw, 850px"}
          className="h-auto w-full rounded-2xl border border-slate-200 shadow-sm" />
      </a>
      <figcaption className="mt-3 text-sm leading-6 text-slate-500">{chapter.caption} Select the image to enlarge.</figcaption>
    </figure>
  );
}

export default function TutorialGuide({ chapter }: { chapter: TutorialChapter }) {
  const index = tutorialChapters.findIndex((item) => item.slug === chapter.slug);
  const previous = tutorialChapters[index - 1];
  const next = tutorialChapters[index + 1];
  return (
    <>
      <section className="border-b border-slate-200 bg-slate-50" aria-labelledby="tutorial-title">
        <Container className="py-10 sm:py-14">
          <Kicker>New user tutorial · Page {index + 1} of 5</Kicker>
          <h1 id="tutorial-title" className="mt-3 max-w-3xl text-3xl font-semibold leading-tight tracking-tight text-slate-950 sm:text-4xl">{chapter.title}</h1>
          <p className="mt-4 max-w-3xl text-lg leading-8 text-slate-600">{chapter.goal}</p>
          {index === 0 && (
            <div className="mt-5 max-w-3xl space-y-3 text-base leading-7 text-slate-600">
              <p><strong>Five short pages · about 10 minutes to read.</strong> Set up your first plan in the first two pages, then practice at your own pace. Doing your real task and waiting for email confirmation take extra time.</p>
              <p><strong>Before you begin:</strong> have an internet connection, a desktop or phone browser, and a Google account or email address. Installation, a calendar connection and teammates are optional. This tutorial is public; using the app requires signing in.</p>
              <p>Keep this guide open in another tab while using the app. Screenshots show an example account with existing records; a new account starts empty.</p>
              <div className="flex flex-wrap gap-3 pt-2">
                <ButtonLink href="/signup">Create an account</ButtonLink>
                <ButtonLink href="/login" variant="secondary">Sign in</ButtonLink>
              </div>
            </div>
          )}
        </Container>
      </section>

      <Container className="py-8 sm:py-12">
        <nav aria-label="Tutorial pages" className="mb-10 rounded-2xl border border-slate-200 p-3 sm:p-5">
          <ol className="grid grid-cols-5 gap-2 sm:gap-4">
            {tutorialChapters.map((item, position) => (
              <li key={item.slug}>
                <Link href={tutorialHref(item.slug)} aria-current={item.slug === chapter.slug ? "page" : undefined}
                  className={`flex min-h-11 flex-col items-center gap-2 rounded-xl p-2 text-center text-sm leading-5 outline-offset-2 ${item.slug === chapter.slug ? "bg-emerald-50 font-semibold text-emerald-900 ring-1 ring-emerald-200" : "text-slate-600 hover:bg-slate-50"}`}>
                  <span aria-hidden="true" className="flex h-7 w-7 items-center justify-center rounded-full border border-current font-semibold">{position + 1}</span>
                  <span className="hidden sm:block">{item.title}</span>
                  <span className="sr-only sm:hidden">Page {position + 1}: {item.title}</span>
                </Link>
              </li>
            ))}
          </ol>
        </nav>

        <article className="mx-auto max-w-4xl space-y-8 text-base leading-7 text-slate-600">
          {chapter.exercises.map((exercise, exerciseIndex) => (
            <section key={exercise.title} aria-labelledby={`exercise-${exerciseIndex}`}>
              <h2 id={`exercise-${exerciseIndex}`} className="text-xl font-semibold text-slate-950 sm:text-2xl">{exercise.title}</h2>
              <ol className="mt-4 list-decimal space-y-3 pl-5 marker:font-semibold marker:text-emerald-700">
                {exercise.actions.map((action) => <li key={action} className="pl-1">{action}</li>)}
              </ol>
              {exerciseIndex === 0 && <TutorialScreenshot chapter={chapter} />}
            </section>
          ))}

          {index === 0 && (
            <aside className="rounded-2xl border border-emerald-200 bg-emerald-50 p-5 text-emerald-950" aria-labelledby="built-in-tour-heading">
              <h2 id="built-in-tour-heading" className="font-semibold">This guide works with the in-app tutorial</h2>
              <p className="mt-2">The built-in tour highlights Today, Plans, Calendar, Insights, Groups, Ask coach, Levels and Settings. Use it for pointers while practicing; these five web pages provide the examples and expected results. Replay it from <strong>Settings → Tutorial → Replay tutorial</strong>.</p>
            </aside>
          )}
          {chapter.note && <p className="rounded-2xl bg-slate-50 p-5 text-sm leading-6">{chapter.note}</p>}
          <section className="rounded-2xl border border-emerald-200 bg-emerald-50 p-5 text-emerald-950" aria-labelledby="checkpoint-heading">
            <h2 id="checkpoint-heading" className="font-semibold">Before you continue</h2>
            <p className="mt-2">{chapter.checkpoint}</p>
          </section>

          {!next && (
            <>
              <section aria-labelledby="tutorial-complete-heading">
                <h2 id="tutorial-complete-heading" className="text-2xl font-semibold text-slate-950">You’re ready to keep planning</h2>
                <p className="mt-3">Repeat the core loop: make a small plan, record its real outcome, review a pattern and try one change. Group and calendar tools are there when you need them.</p>
                <div className="mt-5 flex flex-wrap gap-3">
                  <ButtonLink href="/login">Open HabitTrace</ButtonLink>
                  <ButtonLink href="/dashboard/settings#tutorial" variant="secondary">Replay the tour after signing in</ButtonLink>
                </div>
              </section>
              <aside className="border-t border-slate-200 pt-6" aria-labelledby="tutorial-update-heading">
                <h2 id="tutorial-update-heading" className="font-semibold text-slate-950">About this updated tutorial</h2>
                <p className="mt-2 text-sm leading-6">{tutorialUpdateSummary}</p>
                <p className="mt-3 text-sm"><Link href="/about/tutorial" className={textLink}>Tutorial starting page</Link></p>
              </aside>
            </>
          )}

          <nav aria-label="Continue tutorial" className="flex flex-wrap items-center justify-between gap-4 border-t border-slate-200 pt-6">
            {previous ? <Link href={tutorialHref(previous.slug)} className={`inline-flex min-h-11 items-center ${textLink}`}>Previous: {previous.title}</Link> : <Link href="/about" className={`inline-flex min-h-11 items-center ${textLink}`}>Project home</Link>}
            {next ? <ButtonLink href={tutorialHref(next.slug)}>Next: {next.title}</ButtonLink> : <ButtonLink href="/about/tutorial" variant="secondary">Start the guide again</ButtonLink>}
          </nav>
          <p className="text-sm leading-6 text-slate-500">Optional reference: <Link href="/about/features" className={textLink}>complete feature guide</Link>. Prefer a video? The <a href={demo.video.watchUrl} target="_blank" rel="noopener noreferrer" className={textLink}>final demo ({demo.video.duration})</a> is a longer, supplementary walkthrough, not required for this five-page tutorial.</p>
        </article>
      </Container>
    </>
  );
}
