import Image from "next/image";
import type { Screenshot } from "@/lib/marketing/content";
import { PendingTag } from "./ui";

/**
 * Shows an approved screenshot, or a clearly labelled empty frame when none
 * has been supplied yet. The frame never imitates application content.
 */
export default function ScreenshotFrame({ shot }: { shot: Screenshot }) {
  const mobile = shot.shape === "mobile";
  return (
    <figure className={mobile ? "mx-auto w-full max-w-[15rem]" : "w-full"}>
      {shot.image ? (
        <Image
          src={shot.image.src}
          width={shot.image.width}
          height={shot.image.height}
          alt={shot.description}
          className="h-auto w-full rounded-2xl border border-slate-200"
        />
      ) : (
        <div
          className={`${mobile ? "aspect-[9/16]" : "aspect-[16/10]"} flex flex-col items-center justify-center gap-3 rounded-2xl border border-dashed border-slate-300 bg-slate-50 p-6 text-center`}
        >
          <PendingTag>Screenshot pending</PendingTag>
          <p className="max-w-[16rem] text-sm leading-6 text-slate-500">
            {shot.description}
          </p>
        </div>
      )}
      <figcaption className="mt-3 text-sm font-medium text-slate-950">
        {shot.title}
      </figcaption>
    </figure>
  );
}
