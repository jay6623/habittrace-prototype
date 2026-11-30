import Link from "next/link";
import { navigation, site } from "@/lib/marketing/content";
import BrandMark from "./brand-mark";
import { Container } from "./ui";

const footerLink =
  "inline-flex min-h-9 items-center text-sm text-slate-600 hover:text-slate-950";

export default function SiteFooter() {
  return (
    <footer className="border-t border-slate-200">
      <Container className="py-12 sm:py-16">
        <div className="grid gap-10 sm:grid-cols-[1.4fr_1fr_1fr]">
          <div>
            <Link
              href="/about"
              className="inline-flex items-center gap-2.5 rounded-lg"
            >
              <BrandMark className="h-7 w-7" />
              <span className="font-semibold tracking-tight text-slate-950">
                {site.name}
              </span>
            </Link>
            <p className="mt-4 max-w-xs text-sm leading-6 text-slate-600">
              {site.tagline}
            </p>
          </div>
          <nav aria-label="Footer">
            <h2 className="text-sm font-semibold text-slate-950">Website</h2>
            <ul className="mt-3">
              {navigation.map((item) => (
                <li key={item.href}>
                  <Link href={item.href} className={footerLink}>
                    {item.label}
                  </Link>
                </li>
              ))}
            </ul>
          </nav>
          <nav aria-label="Application">
            <h2 className="text-sm font-semibold text-slate-950">
              Application
            </h2>
            <ul className="mt-3">
              <li>
                <Link href={site.launchHref} className={footerLink}>
                  Sign in
                </Link>
              </li>
              <li>
                <Link href={site.signupHref} className={footerLink}>
                  Create an account
                </Link>
              </li>
            </ul>
          </nav>
        </div>
        <p className="mt-12 border-t border-slate-200 pt-6 text-sm text-slate-500">
          {site.name} is a {site.affiliation} project.
        </p>
      </Container>
    </footer>
  );
}
