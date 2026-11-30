import Link from "next/link";
import type { ReactNode } from "react";

/** Shared page width and gutters for every marketing section. */
export function Container({
  children,
  className = "",
}: {
  children: ReactNode;
  className?: string;
}) {
  return (
    <div className={`mx-auto w-full max-w-6xl px-5 sm:px-8 ${className}`}>
      {children}
    </div>
  );
}

const buttonBase =
  "inline-flex min-h-11 items-center justify-center gap-1 rounded-full px-5 text-sm font-semibold transition-colors";

const buttonVariants = {
  primary: "bg-slate-950 text-white hover:bg-slate-800",
  secondary:
    "border border-slate-300 text-slate-900 hover:border-slate-400 hover:bg-slate-50",
  // For dark surfaces. The global focus outline is dark, so add a light ring.
  inverse:
    "bg-white text-slate-950 hover:bg-slate-200 focus-visible:ring-2 focus-visible:ring-white focus-visible:ring-offset-2 focus-visible:ring-offset-slate-950",
  inverseSecondary:
    "border border-slate-600 text-white hover:border-slate-400 hover:bg-slate-900 focus-visible:ring-2 focus-visible:ring-white focus-visible:ring-offset-2 focus-visible:ring-offset-slate-950",
};

export function ButtonLink({
  href,
  children,
  variant = "primary",
  className = "",
}: {
  href: string;
  children: ReactNode;
  variant?: keyof typeof buttonVariants;
  className?: string;
}) {
  return (
    <Link
      href={href}
      className={`${buttonBase} ${buttonVariants[variant]} ${className}`}
    >
      {children}
    </Link>
  );
}

/** Small label above a heading. */
export function Kicker({ children }: { children: ReactNode }) {
  return <p className="text-sm font-semibold text-emerald-700">{children}</p>;
}

/** Qualifier beside a feature title, e.g. "Experimental". */
export function Qualifier({ children }: { children: ReactNode }) {
  return (
    <span className="inline-flex items-center rounded-full border border-slate-300 px-2.5 py-0.5 text-xs font-medium text-slate-600">
      {children}
    </span>
  );
}

/** Marks content that is intentionally unfinished and awaiting real material. */
export function PendingTag({
  children = "Placeholder",
}: {
  children?: ReactNode;
}) {
  return (
    <span className="inline-flex items-center rounded-full bg-amber-100 px-2.5 py-0.5 text-xs font-semibold text-amber-900">
      {children}
    </span>
  );
}

/** Title block at the top of the Features, Team and Demo pages. */
export function PageIntro({
  kicker,
  title,
  children,
}: {
  kicker: string;
  title: string;
  children: ReactNode;
}) {
  return (
    <Container className="pb-14 pt-16 sm:pb-20 sm:pt-24">
      <div className="max-w-3xl">
        <Kicker>{kicker}</Kicker>
        <h1 className="mt-4 text-4xl font-semibold leading-[1.08] tracking-tight text-slate-950 sm:text-6xl">
          {title}
        </h1>
        <p className="mt-6 text-lg leading-8 text-slate-600 sm:text-xl sm:leading-9">
          {children}
        </p>
      </div>
    </Container>
  );
}

/** Left-aligned heading used inside page sections. */
export function SectionHeading({
  id,
  kicker,
  title,
  children,
}: {
  id: string;
  kicker?: string;
  title: string;
  children?: ReactNode;
}) {
  return (
    <div className="max-w-2xl">
      {kicker && <Kicker>{kicker}</Kicker>}
      <h2
        id={id}
        className={`text-3xl font-semibold leading-tight tracking-tight text-slate-950 sm:text-4xl ${kicker ? "mt-3" : ""}`}
      >
        {title}
      </h2>
      {children && (
        <p className="mt-4 text-lg leading-8 text-slate-600">{children}</p>
      )}
    </div>
  );
}
