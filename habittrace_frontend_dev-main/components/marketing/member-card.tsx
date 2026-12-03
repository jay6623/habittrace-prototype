"use client";

import Image from "next/image";
import { useEffect, useId, useRef, useState } from "react";
import type { TeamMember } from "@/lib/marketing/content";
import { PendingTag } from "./ui";

export default function MemberCard({ member }: { member: TeamMember }) {
  const [open, setOpen] = useState(false);
  const dialog = useRef<HTMLDialogElement>(null);
  const titleId = useId();
  const dialogId = useId();

  useEffect(() => {
    if (!open) return;
    const element = dialog.current;
    const previousFocus = document.activeElement as HTMLElement | null;
    const previousOverflow = document.body.style.overflow;
    element?.showModal();
    document.body.style.overflow = "hidden";
    return () => {
      element?.close();
      document.body.style.overflow = previousOverflow;
      previousFocus?.focus();
    };
  }, [open]);

  function portrait(detail = false) {
    return member.photo ? (
      <Image
        src={member.photo.src}
        width={member.photo.width}
        height={member.photo.height}
        alt={`Portrait of ${member.name}`}
        sizes={detail ? "(max-width: 640px) 80vw, 288px" : "(max-width: 640px) 100vw, 320px"}
        className={detail
          ? "h-auto w-full rounded-2xl"
          : "aspect-square w-full rounded-2xl object-cover"}
      />
    ) : (
      <span className="flex aspect-square w-full items-center justify-center rounded-2xl border border-dashed border-slate-300 bg-slate-50">
        <PendingTag>Photo pending</PendingTag>
      </span>
    );
  }

  function emailLink() {
    return member.email ? (
      <a
        href={`mailto:${member.email}`}
        className="mt-2 inline-flex min-h-11 max-w-full items-center break-all rounded-lg text-sm font-medium text-emerald-800 underline decoration-emerald-300 underline-offset-4 hover:decoration-emerald-800 focus-visible:outline-2 focus-visible:outline-emerald-700"
      >
        {member.email}
      </a>
    ) : null;
  }

  return (
    <li>
      <button
        type="button"
        aria-label={`Read about ${member.name}`}
        aria-haspopup="dialog"
        aria-controls={dialogId}
        onClick={() => setOpen(true)}
        className="group block w-full cursor-pointer rounded-2xl text-left outline-offset-8 transition hover:bg-slate-50 focus-visible:outline-2 focus-visible:outline-emerald-700"
      >
        {portrait()}
      </button>
      {emailLink()}
      <button
        type="button"
        aria-label={`Read full biography of ${member.name}`}
        aria-haspopup="dialog"
        aria-controls={dialogId}
        onClick={() => setOpen(true)}
        className="group mt-3 block w-full cursor-pointer rounded-xl text-left outline-offset-4 transition hover:bg-slate-50 focus-visible:outline-2 focus-visible:outline-emerald-700"
      >
        <span className="block text-lg font-semibold text-slate-950">{member.name}</span>
        <span className="block text-sm font-medium text-emerald-700">{member.role}</span>
        {member.contributions.map((item) => (
          <span key={item} className="mt-3 block text-[0.95rem] leading-6 text-slate-600">{item}</span>
        ))}
        <span className="mt-4 block text-sm font-semibold text-emerald-700 underline decoration-emerald-300 underline-offset-4 group-hover:decoration-emerald-700">Read full bio</span>
      </button>
      {member.links.length > 0 && (
        <ul className="mt-3 flex flex-wrap gap-x-4">
          {member.links.map((link) => (
            <li key={link.href}>
              <a href={link.href} className="inline-flex min-h-11 items-center text-sm font-semibold text-slate-950 underline underline-offset-4"
                {...(link.href.startsWith("http") ? { target: "_blank", rel: "noopener noreferrer" } : {})}>
                {link.label}
              </a>
            </li>
          ))}
        </ul>
      )}
      <dialog
        id={dialogId}
        ref={dialog}
        aria-labelledby={titleId}
        onCancel={(event) => { event.preventDefault(); setOpen(false); }}
        onClose={() => setOpen(false)}
        onClick={(event) => {
          if (event.target !== event.currentTarget) return;
          const bounds = event.currentTarget.getBoundingClientRect();
          if (event.clientX < bounds.left || event.clientX > bounds.right || event.clientY < bounds.top || event.clientY > bounds.bottom) setOpen(false);
        }}
        className="m-auto max-h-[90dvh] w-[calc(100%-2rem)] max-w-4xl overflow-y-auto overscroll-contain rounded-3xl border border-slate-200 bg-white p-6 text-slate-950 shadow-2xl backdrop:bg-slate-950/60 sm:p-8"
      >
        <div className="mb-6 flex items-start justify-between gap-4">
          <div>
            <h2 id={titleId} className="text-2xl font-semibold tracking-tight">{member.name}</h2>
            <p className="mt-1 font-medium text-emerald-700">{member.role}</p>
          </div>
          <button type="button" onClick={() => setOpen(false)} aria-label="Close profile"
            className="flex h-11 w-11 shrink-0 items-center justify-center rounded-full border border-slate-200 text-2xl hover:bg-slate-100 focus-visible:outline-2 focus-visible:outline-emerald-700">×</button>
        </div>
        <div className="grid items-start gap-8 sm:grid-cols-[minmax(0,0.8fr)_minmax(0,1.5fr)]">
          <div className="mx-auto w-full max-w-72">
            {portrait(true)}
            {emailLink()}
            {member.links.length > 0 && (
              <ul className="mt-1 flex flex-wrap gap-x-4">
                {member.links.map((link) => (
                  <li key={link.href}>
                    <a href={link.href} className="inline-flex min-h-11 items-center text-sm font-semibold text-slate-950 underline underline-offset-4"
                      {...(link.href.startsWith("http") ? { target: "_blank", rel: "noopener noreferrer" } : {})}>
                      {link.label}
                    </a>
                  </li>
                ))}
              </ul>
            )}
          </div>
          <div className="space-y-5 text-base leading-7 text-slate-600">
            {(member.biography ?? member.contributions).map((paragraph) => <p key={paragraph}>{paragraph}</p>)}
          </div>
        </div>
      </dialog>
    </li>
  );
}
