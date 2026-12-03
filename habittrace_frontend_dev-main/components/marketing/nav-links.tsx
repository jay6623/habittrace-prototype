"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import type { NavItem } from "@/lib/marketing/content";

/** Client component only so the current page can be marked with aria-current. */
export default function NavLinks({ items }: { items: NavItem[] }) {
  const pathname = usePathname();
  return (
    <ul className="flex items-center gap-1 overflow-x-auto whitespace-nowrap">
      {items.map((item) => {
        const current = pathname === item.href;
        return (
          <li key={item.href}>
            <Link
              href={item.href}
              aria-current={current ? "page" : undefined}
              className={`inline-flex min-h-11 items-center rounded-full px-3 text-sm font-medium transition-colors sm:px-3.5 ${
                current ? "text-slate-950" : "text-slate-500 hover:text-slate-950"
              }`}
            >
              <span
                className={
                  current
                    ? "underline decoration-emerald-500 decoration-2 underline-offset-8"
                    : undefined
                }
              >
                {item.label}
              </span>
            </Link>
          </li>
        );
      })}
    </ul>
  );
}
