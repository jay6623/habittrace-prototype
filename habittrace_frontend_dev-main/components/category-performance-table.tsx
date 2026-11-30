"use client";

import { useMemo, useState } from "react";
import type { CategoryPerformanceRow } from "@/lib/api";

type SortKey =
  | "category"
  | "total_tasks"
  | "success_rate"
  | "start_rate"
  | "avg_duration_error_min"
  | "high_priority_success_rate";

type SortDir = "asc" | "desc";

const COLUMNS: { key: SortKey; label: string; title: string; align?: "left" | "right" }[] = [
  { key: "category", label: "Category", title: "Task category", align: "left" },
  { key: "total_tasks", label: "Total tasks", title: "Plans in this period", align: "right" },
  {
    key: "success_rate",
    label: "Success rate",
    title: "Completed successfully ÷ resolved outcomes",
    align: "right",
  },
  {
    key: "start_rate",
    label: "Start rate",
    title: "Plans that were started ÷ outcomes with known start status",
    align: "right",
  },
  {
    key: "avg_duration_error_min",
    label: "Duration error",
    title: "Average actual − planned minutes on completed plans with valid duration",
    align: "right",
  },
  {
    key: "high_priority_success_rate",
    label: "High-priority success",
    title: "Success rate for importance 4–5 plans",
    align: "right",
  },
];

function formatPercent(value: number | null): string {
  return value === null ? "—" : `${value}%`;
}

function formatDurationError(value: number | null, sampleCount: number): string {
  if (value === null) return "—";
  const sign = value > 0 ? "+" : "";
  const label = `${sign}${value} min`;
  return sampleCount > 0 ? label : "—";
}

function sortValue(row: CategoryPerformanceRow, key: SortKey): string | number {
  const value = row[key];
  if (value === null || value === undefined) {
    // Push missing metrics to the end for both directions via a sentinel handled in compare.
    return key === "category" ? "" : Number.NEGATIVE_INFINITY;
  }
  return value;
}

export default function CategoryPerformanceTable({
  rows,
  loading,
}: {
  rows: CategoryPerformanceRow[];
  loading?: boolean;
}) {
  const [sortKey, setSortKey] = useState<SortKey>("total_tasks");
  const [sortDir, setSortDir] = useState<SortDir>("desc");

  const sorted = useMemo(() => {
    const copy = [...rows];
    copy.sort((left, right) => {
      const a = sortValue(left, sortKey);
      const b = sortValue(right, sortKey);
      const aMissing = left[sortKey] === null || left[sortKey] === undefined;
      const bMissing = right[sortKey] === null || right[sortKey] === undefined;
      if (aMissing !== bMissing) return aMissing ? 1 : -1;
      let cmp = 0;
      if (typeof a === "string" && typeof b === "string") {
        cmp = a.localeCompare(b);
      } else {
        cmp = Number(a) - Number(b);
      }
      if (cmp === 0) cmp = left.category.localeCompare(right.category);
      return sortDir === "asc" ? cmp : -cmp;
    });
    return copy;
  }, [rows, sortDir, sortKey]);

  function toggleSort(key: SortKey) {
    if (sortKey === key) {
      setSortDir((dir) => (dir === "asc" ? "desc" : "asc"));
      return;
    }
    setSortKey(key);
    setSortDir(key === "category" ? "asc" : "desc");
  }

  return (
    <section className="bg-white rounded-xl border border-slate-200 p-3 sm:p-4">
      <div className="flex flex-wrap items-start justify-between gap-2 mb-3">
        <div>
          <h2 className="text-sm font-semibold text-slate-950">Category performance</h2>
          <p className="text-xs text-slate-500 mt-0.5">
            How each category has gone in this period. Click a column to sort.
          </p>
        </div>
      </div>

      {loading ? (
        <p role="status" className="text-sm text-slate-500 py-8 text-center">
          Loading category performance…
        </p>
      ) : rows.length === 0 ? (
        <p className="text-sm text-slate-500 py-8 text-center">
          No category data in this period yet.
        </p>
      ) : (
        <div className="overflow-x-auto -mx-1 px-1">
          <table className="w-full min-w-[640px] border-collapse text-left text-sm">
            <thead>
              <tr className="border-b border-slate-200 text-xs text-slate-500">
                {COLUMNS.map((col) => {
                  const active = sortKey === col.key;
                  return (
                    <th
                      key={col.key}
                      scope="col"
                      title={col.title}
                      className={`py-2 px-2 font-semibold whitespace-nowrap ${
                        col.align === "right" ? "text-right" : "text-left"
                      }`}
                    >
                      <button
                        type="button"
                        onClick={() => toggleSort(col.key)}
                        className={`inline-flex items-center gap-1 rounded-md px-1 py-0.5 transition-colors hover:bg-slate-100 hover:text-slate-800 ${
                          active ? "text-slate-900" : ""
                        } ${col.align === "right" ? "ml-auto" : ""}`}
                        aria-sort={
                          active ? (sortDir === "asc" ? "ascending" : "descending") : "none"
                        }
                      >
                        {col.label}
                        <span aria-hidden="true" className="text-[10px] text-slate-400">
                          {active ? (sortDir === "asc" ? "▲" : "▼") : "↕"}
                        </span>
                      </button>
                    </th>
                  );
                })}
              </tr>
            </thead>
            <tbody>
              {sorted.map((row) => (
                <tr
                  key={row.category}
                  className="border-b border-slate-100 last:border-b-0 text-slate-800"
                >
                  <td className="py-2.5 px-2 font-medium text-slate-950">{row.category}</td>
                  <td className="py-2.5 px-2 text-right tabular-nums">{row.total_tasks}</td>
                  <td className="py-2.5 px-2 text-right tabular-nums">
                    {formatPercent(row.success_rate)}
                    {row.resolved_count > 0 && row.success_rate !== null ? (
                      <span className="sr-only"> from {row.resolved_count} resolved</span>
                    ) : null}
                  </td>
                  <td className="py-2.5 px-2 text-right tabular-nums">
                    {formatPercent(row.start_rate)}
                  </td>
                  <td className="py-2.5 px-2 text-right tabular-nums">
                    {formatDurationError(
                      row.avg_duration_error_min,
                      row.duration_error_sample_count,
                    )}
                  </td>
                  <td className="py-2.5 px-2 text-right tabular-nums">
                    {formatPercent(row.high_priority_success_rate)}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
          <p className="mt-3 text-[11px] leading-relaxed text-slate-500">
            Duration error uses completed plans with a reported actual duration (active minutes or
            start/end times). High priority means importance 4–5. Dashes mean not enough data.
          </p>
        </div>
      )}
    </section>
  );
}
