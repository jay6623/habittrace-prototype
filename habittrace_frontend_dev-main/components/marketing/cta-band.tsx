import { site } from "@/lib/marketing/content";
import { ButtonLink, Container } from "./ui";

/** Closing call to action shared by every page. */
export default function CtaBand() {
  return (
    <section aria-labelledby="cta-heading" className="bg-slate-950">
      <Container className="py-20 sm:py-28">
        <div className="max-w-2xl">
          <h2
            id="cta-heading"
            className="text-3xl font-semibold leading-tight tracking-tight text-white sm:text-5xl sm:leading-[1.1]"
          >
            Start with one plan and see how it goes.
          </h2>
          <p className="mt-5 text-lg leading-8 text-slate-300">
            HabitTrace runs in the browser on desktop and phone. Sign in to add
            your first plan.
          </p>
          <div className="mt-9 flex flex-wrap gap-3">
            <ButtonLink href={site.launchHref} variant="inverse">
              Launch HabitTrace
            </ButtonLink>
            <ButtonLink href="/about/demo" variant="inverseSecondary">
              View the demo
            </ButtonLink>
          </div>
        </div>
      </Container>
    </section>
  );
}
