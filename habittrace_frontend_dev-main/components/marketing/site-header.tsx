import Link from "next/link";
import { navigation, site } from "@/lib/marketing/content";
import BrandMark from "./brand-mark";
import NavLinks from "./nav-links";
import { ButtonLink, Container } from "./ui";

export default function SiteHeader() {
  return (
    <header className="sticky top-0 z-40 border-b border-slate-200/80 bg-white/85 backdrop-blur-md">
      <Container>
        {/* Phones: brand and CTA on the first row, page links on the second. */}
        <div className="flex flex-wrap items-center justify-between gap-x-6 md:h-16 md:flex-nowrap">
          <Link
            href="/about"
            className="flex min-h-14 items-center gap-2.5 rounded-lg sm:min-h-0"
            aria-label={`${site.name} overview`}
          >
            <BrandMark className="h-8 w-8" />
            <span className="text-base font-semibold tracking-tight text-slate-950">
              {site.name}
            </span>
          </Link>
          <nav
            aria-label="Website"
            className="order-last -mx-3 w-[calc(100%+1.5rem)] border-t border-slate-200/80 md:order-none md:mx-0 md:w-auto md:border-0"
          >
            <NavLinks items={navigation} />
          </nav>
          <ButtonLink href={site.launchHref} className="min-h-10 px-4">
            Launch<span className="hidden sm:inline">HabitTrace</span>
          </ButtonLink>
        </div>
      </Container>
    </header>
  );
}
