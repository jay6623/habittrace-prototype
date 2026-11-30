"use client";

import { useCallback, useEffect, useRef, useState } from "react";
import {
  getGroupPersonalReviews,
  type GroupPersonalContext,
  type GroupTask,
} from "@/lib/api";
import { useDataRefresh } from "@/lib/refresh";
import GroupPersonalPlan from "./group-personal-plan";

/** Private follow-up after any outcome write; shared completion remains an explicit action. */
export default function GroupPlanUpdates() {
  const [reviews, setReviews] = useState<GroupPersonalContext[]>([]);
  const [selected, setSelected] = useState<GroupTask | null>(null);
  const [error, setError] = useState(false);
  const generation = useRef({ sequence: 0 });
  const load = useCallback(async () => {
    const request = ++generation.current.sequence;
    try {
      const next = await getGroupPersonalReviews();
      if (request === generation.current.sequence) {
        setReviews(next);
        setError(false);
      }
    } catch {
      if (request === generation.current.sequence) setError(true);
    }
  }, []);
  useEffect(() => {
    const state = generation.current;
    const timer = setTimeout(() => void load(), 0);
    return () => {
      clearTimeout(timer);
      state.sequence++;
    };
  }, [load]);
  useDataRefresh(load);
  if (!reviews.length && !error && !selected) return null;

  return (
    <aside
      aria-label="Private group plan updates"
      className="mb-5 overflow-hidden rounded-xl border border-slate-200 bg-white shadow-sm"
    >
      <div className="flex flex-wrap items-start justify-between gap-3 border-b border-slate-100 px-4 py-3">
        <div>
          <p className="text-[11px] font-bold uppercase tracking-[0.14em] text-slate-500">
            Groups
          </p>
          <h2 className="mt-0.5 text-sm font-semibold text-slate-950">
            Linked group plans
          </h2>
          <p className="mt-0.5 text-xs text-slate-500">
            Private follow-ups for shared work that needs your attention.
          </p>
        </div>
        {reviews.length > 0 && (
          <div className="rounded-lg bg-slate-50 px-2.5 py-1 text-xs font-semibold tabular-nums text-slate-700 ring-1 ring-slate-200">
            {reviews.length} open
          </div>
        )}
      </div>

      {error && (
        <div className="flex flex-wrap items-center gap-2 border-b border-amber-100 bg-amber-50 px-4 py-3 text-sm text-amber-900">
          <span>We couldn’t check group plan updates.</span>
          <button
            type="button"
            className="rounded-md bg-white px-2.5 py-1 text-xs font-semibold text-slate-800 ring-1 ring-slate-200 hover:bg-slate-50"
            onClick={() => void load()}
          >
            Retry
          </button>
        </div>
      )}

      {reviews.length > 0 && (
        <ul className="divide-y divide-slate-100">
          {reviews.map((review) => {
            const needsReview = review.blocks.some((b) => b.source_changed);
            return (
              <li key={review.group_task.id}>
                <button
                  type="button"
                  className="flex w-full items-start gap-3 px-4 py-3 text-left transition-colors hover:bg-slate-50"
                  onClick={() => setSelected(review.group_task)}
                >
                  <span
                    aria-hidden="true"
                    className={`mt-1.5 h-2 w-2 shrink-0 rounded-full ${
                      needsReview ? "bg-amber-400" : "bg-emerald-400"
                    }`}
                  />
                  <span className="min-w-0 flex-1">
                    <span className="block truncate text-sm font-semibold text-slate-950">
                      {review.group_task.title}
                    </span>
                    <span
                      className={`mt-1 inline-flex rounded-md px-2 py-0.5 text-[11px] font-semibold ${
                        needsReview
                          ? "bg-amber-50 text-amber-800 ring-1 ring-amber-100"
                          : "bg-emerald-50 text-emerald-800 ring-1 ring-emerald-100"
                      }`}
                    >
                      {needsReview
                        ? "Deadline or estimate needs review"
                        : "Share completion with the group?"}
                    </span>
                  </span>
                  <span className="shrink-0 self-center text-xs font-semibold text-slate-400">
                    Open →
                  </span>
                </button>
              </li>
            );
          })}
        </ul>
      )}

      {selected && (
        <GroupPersonalPlan
          task={selected}
          onClose={() => {
            setSelected(null);
            void load();
          }}
          onAdded={() => void load()}
        />
      )}
    </aside>
  );
}
