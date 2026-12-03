import { site } from "@/lib/marketing/content";

/** Shown on every page until `site.inReview` is set to false. */
export default function ReviewBanner() {
  if (!site.inReview) return null;
  return (
    <div
      role="note"
      className="bg-amber-100 px-5 py-2 text-center text-xs font-medium leading-5 text-amber-950 sm:text-sm"
    >
      Development preview. Some team profiles and demo materials are still
      being finalized.
    </div>
  );
}
