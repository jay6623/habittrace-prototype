import type { Metadata } from "next";
import Image from "next/image";
import Link from "next/link";
import { ButtonLink, Container, Kicker } from "@/components/marketing/ui";

export const metadata: Metadata = {
  title: "Getting started tutorial",
  description: "Learn HabitTrace in five short steps: create an account, plan a task, record an outcome, review your patterns, and explore the coach and groups.",
  alternates: { canonical: "/about/tutorial" },
};

const steps = [
  { id: "sign-in", title: "Sign in & find your way" },
  { id: "first-plan", title: "Create your first plan" },
  { id: "outcome", title: "Record what happened" },
  { id: "insights", title: "Learn & adjust" },
  { id: "explore", title: "Get help & plan together" },
];

const linkStyle = "font-semibold text-emerald-800 underline decoration-emerald-300 underline-offset-4 hover:decoration-emerald-800";

function Screenshot({ src, width, height, alt, caption, mobile = false }: {
  src: string; width: number; height: number; alt: string; caption: string; mobile?: boolean;
}) {
  return (
    <figure className={mobile ? "mx-auto w-full max-w-72" : "mt-8"}>
      <a href={src} target="_blank" rel="noopener noreferrer" className="block rounded-2xl outline-offset-4 focus-visible:outline-2 focus-visible:outline-emerald-700" aria-label={`${caption} — open full-size screenshot in a new tab`}>
        <Image src={src} width={width} height={height} alt={alt}
          sizes={mobile ? "288px" : "(max-width: 1024px) 100vw, 850px"}
          className="h-auto w-full rounded-2xl border border-slate-200 shadow-sm" />
      </a>
      <figcaption className="mt-3 text-sm leading-6 text-slate-500">{caption} Select the image to enlarge.</figcaption>
    </figure>
  );
}

export default function TutorialPage() {
  return (
    <>
      <section aria-labelledby="tutorial-heading" className="border-b border-slate-200 bg-slate-50">
        <Container className="py-14 sm:py-20">
          <Kicker>New user guide · About 5 minutes to read</Kicker>
          <h1 id="tutorial-heading" className="mt-4 max-w-3xl text-4xl font-semibold leading-tight tracking-tight sm:text-5xl">Your first plan, from intention to insight.</h1>
          <p className="mt-5 max-w-2xl text-lg leading-8 text-slate-600">Start with one small task. Plan it, do the work, then record how it went. HabitTrace turns those outcomes into patterns you can use next time.</p>
          <p className="mt-4 max-w-2xl leading-7 text-slate-600">You need an internet connection, a desktop or phone browser, and a Google account or email address. No installation or calendar connection is required. This guide is public; using the app requires signing in.</p>
          <div className="mt-7 flex flex-wrap gap-3">
            <ButtonLink href="/signup">Create an account</ButtonLink>
            <ButtonLink href="/login" variant="secondary">Sign in</ButtonLink>
          </div>
        </Container>
      </section>

      <Container className="grid gap-12 py-12 sm:py-16 lg:grid-cols-[13rem_minmax(0,1fr)] lg:gap-14">
        <nav aria-label="Tutorial steps" className="self-start lg:sticky lg:top-24">
          <h2 className="text-sm font-semibold uppercase tracking-wider text-slate-500">In this guide</h2>
          <ol className="mt-4 space-y-2">
            {steps.map((step, index) => (
              <li key={step.id}><a href={`#${step.id}`} className="flex min-h-11 items-center gap-3 rounded-xl px-3 py-2 text-sm font-medium text-slate-700 hover:bg-slate-100 focus-visible:outline-2 focus-visible:outline-emerald-700"><span className="text-emerald-700">{index + 1}.</span>{step.title}</a></li>
            ))}
          </ol>
          <p className="mt-5 text-sm leading-6 text-slate-500">Desktop and phone use the same account. Screenshots show an account with existing plans; your new account starts empty.</p>
        </nav>

        <div className="min-w-0 space-y-16 text-base leading-7 text-slate-600 sm:space-y-20">
          <section id="sign-in" aria-labelledby="sign-in-heading" className="scroll-mt-28">
            <Kicker>Step 1</Kicker>
            <h2 id="sign-in-heading" className="mt-2 text-2xl font-semibold tracking-tight text-slate-950 sm:text-3xl">Sign in & find your way</h2>
            <p className="mt-5">Choose <strong>Continue with Google</strong> on the sign-in page, or create an email account. If prompted, confirm your email before signing in. You will arrive at <strong>Today</strong>, your home for today’s plans.</p>
            <p className="mt-3">Use the sidebar on desktop or bottom navigation on phone. <strong>Plans</strong> holds your tasks; <strong>Calendar</strong> shows them by date. On phone, open <strong>More</strong> for additional screens.</p>
            <aside className="mt-5 rounded-2xl border border-emerald-200 bg-emerald-50 p-5 text-emerald-950">
              <h3 className="font-semibold">Try the built-in guided tour</h3>
              <p className="mt-2">New users are offered an interactive walkthrough with pointers on the real controls. Reopen it anytime from <strong>Settings → Tutorial → Replay tutorial</strong>. Use Next to move through the tour or close it to follow this guide.</p>
            </aside>
          </section>

          <section id="first-plan" aria-labelledby="first-plan-heading" className="scroll-mt-28 border-t border-slate-200 pt-10">
            <Kicker>Step 2</Kicker>
            <h2 id="first-plan-heading" className="mt-2 text-2xl font-semibold tracking-tight text-slate-950 sm:text-3xl">Create your first plan</h2>
            <ol className="mt-5 list-decimal space-y-3 pl-5 marker:font-semibold marker:text-emerald-700">
              <li>On Today, choose <strong>Add plan</strong> on desktop or <strong>Quick Add</strong> on phone.</li>
              <li>Enter a title such as <strong>Read one chapter</strong>. Choose a date, start time, duration (try 20 minutes), and category. Fill in any other required fields.</li>
              <li>Choose <strong>Save plan</strong>. If a schedule conflict appears, adjust the time or confirm the warning after reviewing it.</li>
            </ol>
            <p className="mt-4">Your plan should now appear on its scheduled date. Use Plans to review or edit it, or open Calendar and select the date to see its plans.</p>
            <Screenshot src="/today_page_screenshot.png" width={2876} height={1618} alt="Desktop Today screen showing Add plan, the timeline, and Outcome controls." caption="Desktop Today: add a plan, then find it in your timeline." />
          </section>

          <section id="outcome" aria-labelledby="outcome-heading" className="scroll-mt-28 border-t border-slate-200 pt-10">
            <Kicker>Step 3</Kicker>
            <h2 id="outcome-heading" className="mt-2 text-2xl font-semibold tracking-tight text-slate-950 sm:text-3xl">Record what actually happened</h2>
            <div className="mt-6 grid items-start gap-8 sm:grid-cols-[minmax(0,1fr)_minmax(0,0.85fr)]">
              <div>
                <p>Do your planned task. When you finish or stop, choose <strong>Outcome</strong> on desktop or <strong>Log outcome</strong> on phone.</p>
                <ol className="mt-4 list-decimal space-y-3 pl-5 marker:font-semibold marker:text-emerald-700">
                  <li>Select <strong>Completed</strong> or <strong>Not completed</strong>.</li>
                  <li>If unfinished, add partial progress or a reason when relevant. If you never began, check <strong>I didn’t start this task</strong>. Actual time and other details are optional.</li>
                  <li>Review your choices and press <strong>Submit</strong>. Selecting an outcome alone does not save it.</li>
                </ol>
                <p className="mt-4">Today updates after saving. Missed an earlier plan? Open <strong>Plans → Unlogged</strong> to catch up. Record honest outcomes, including misses, so your history stays useful.</p>
              </div>
              <Screenshot src="/mobile_today_screenshot.png" width={1004} height={1444} mobile alt="Phone Today screen with Quick Add and Log outcome buttons on plan cards." caption="Phone Today: record an outcome directly from a plan card." />
            </div>
          </section>

          <section id="insights" aria-labelledby="insights-heading" className="scroll-mt-28 border-t border-slate-200 pt-10">
            <Kicker>Step 4</Kicker>
            <h2 id="insights-heading" className="mt-2 text-2xl font-semibold tracking-tight text-slate-950 sm:text-3xl">Learn from your history & adjust</h2>
            <p className="mt-5">Open <strong>Insights</strong> after recording outcomes. Switch between Week, Month, and 3 months to explore completion trends, category performance, and failure reasons. New accounts may have no charts or only an early signal until more outcomes are recorded.</p>
            <p className="mt-3">Try one change: if evening plans often slip, schedule your next task earlier or make it shorter. Use Plans to edit an upcoming plan, then record its outcome to see how the change works for you. Experimental AI estimates are guidance, not guarantees.</p>
            <Screenshot src="/marketing/insights-desktop.png" width={2880} height={1626} alt="Insights screen with date-range controls, completion trends, and failure-pattern charts." caption="Insights: look for a pattern, then test one small change." />
          </section>

          <section id="explore" aria-labelledby="explore-heading" className="scroll-mt-28 border-t border-slate-200 pt-10">
            <Kicker>Step 5</Kicker>
            <h2 id="explore-heading" className="mt-2 text-2xl font-semibold tracking-tight text-slate-950 sm:text-3xl">Get help & plan together</h2>
            <p className="mt-5">Choose <strong>Ask coach</strong> and try “Help me plan a 20-minute study session tomorrow.” Review any suggested plan and confirm it before saving. Availability depends on the configured AI service; you can always add plans manually.</p>
            <p className="mt-3">For shared work, open <strong>Groups → New / Join</strong>. Create a group and share its invite code, or join with a teammate’s code. Add a shared task, set its deadline and assignees, and use announcements for updates. Your personal schedule and AI scores remain private.</p>
            <p className="mt-3">Explore <strong>Plans → Find a time</strong> or <strong>Generate day</strong> for scheduling help, <strong>Levels</strong> for progress, and <strong>Settings</strong> for preferences. The built-in tour covers these screens too.</p>
            <div className="mt-7 rounded-2xl bg-slate-950 p-6 text-slate-200">
              <h3 className="text-lg font-semibold text-white">You’re ready for your next plan</h3>
              <p className="mt-2">You can now create a plan, record an outcome, and review your patterns. Keep the next task small and repeat the loop.</p>
              <div className="mt-5 flex flex-wrap gap-3">
                <ButtonLink href="/login" variant="inverse">Open HabitTrace</ButtonLink>
                <Link href="/dashboard/settings#tutorial" className="inline-flex min-h-11 items-center rounded-full px-4 font-semibold text-white underline underline-offset-4">Replay the tour after signing in</Link>
              </div>
            </div>
          </section>
          <p className="border-t border-slate-200 pt-6 text-sm">Need another look? <a href="#tutorial-heading" className={linkStyle}>Return to the beginning</a> or <Link href="/about/features" className={linkStyle}>explore the feature overview</Link>.</p>
        </div>
      </Container>
    </>
  );
}
