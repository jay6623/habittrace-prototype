"use client";

import {
  Chart as ChartJS,
  CategoryScale,
  LinearScale,
  BarElement,
  Title,
  Tooltip,
  Legend,
} from "chart.js";
import { Bar } from "react-chartjs-2";
import type { ScheduleLoadAnalysis, ScheduleLoadBucket } from "@/lib/api";

ChartJS.register(CategoryScale, LinearScale, BarElement, Title, Tooltip, Legend);

const tooltipStyle = {
  backgroundColor: "#0f172a",
  titleFont: { size: 13 },
  bodyFont: { size: 12 },
  padding: 12,
  cornerRadius: 12,
  displayColors: false,
};

function chartOptions(yLabel: string) {
  return {
    responsive: true,
    maintainAspectRatio: false,
    plugins: {
      legend: { display: false },
      tooltip: {
        ...tooltipStyle,
        callbacks: {
          label: (ctx: {
            dataIndex: number;
            parsed: { y: number | null };
            dataset: { sampleCounts?: number[] };
          }) => {
            const rate = ctx.parsed.y;
            const n = ctx.dataset.sampleCounts?.[ctx.dataIndex] ?? 0;
            if (rate == null || n <= 0) return "Not enough outcomes";
            return `${rate}% success · n=${n}`;
          },
        },
      },
    },
    scales: {
      x: {
        grid: { display: false },
        ticks: { font: { size: 11 }, color: "#94a3b8", maxRotation: 0 },
      },
      y: {
        min: 0,
        max: 100,
        title: {
          display: true,
          text: yLabel,
          color: "#94a3b8",
          font: { size: 11 },
        },
        grid: { color: "#f1f5f9" },
        ticks: {
          font: { size: 11 },
          color: "#94a3b8",
          callback: (v: number | string) => `${v}%`,
        },
      },
    },
  };
}

function bucketChartData(buckets: ScheduleLoadBucket[]) {
  const sampleCounts = buckets.map((b) => b.sample_count);
  return {
    labels: buckets.map((b) => b.label),
    datasets: [
      {
        label: "Success rate %",
        data: buckets.map((b) =>
          b.sample_count > 0 && b.success_rate !== null ? b.success_rate : null,
        ),
        sampleCounts,
        backgroundColor: buckets.map((b) =>
          b.sample_count >= 3 ? "#38bdf8" : "#cbd5e1",
        ),
        borderWidth: 0,
        borderRadius: 6,
      },
    ],
  };
}

function BucketChart({
  title,
  subtitle,
  buckets,
}: {
  title: string;
  subtitle: string;
  buckets: ScheduleLoadBucket[];
}) {
  const hasSamples = buckets.some((b) => b.sample_count > 0);
  return (
    <div className="bg-white rounded-xl border border-slate-200 p-3">
      <div className="text-sm font-semibold text-slate-950">{title}</div>
      <div className="text-xs text-slate-500 mb-2">{subtitle}</div>
      <div className="h-[170px]">
        {hasSamples ? (
          <Bar
            options={chartOptions("Success rate") as never}
            data={bucketChartData(buckets) as never}
          />
        ) : (
          <div className="h-full flex items-center justify-center text-sm text-slate-400">
            No resolved outcomes in this view yet
          </div>
        )}
      </div>
    </div>
  );
}

export default function ScheduleLoadAnalysisCard({
  data,
  loading,
}: {
  data: ScheduleLoadAnalysis | null;
  loading?: boolean;
}) {
  if (loading && !data) {
    return (
      <section className="bg-white rounded-xl border border-slate-200 p-4">
        <p role="status" className="text-sm text-slate-500 text-center py-8">
          Loading schedule load analysis…
        </p>
      </section>
    );
  }

  if (!data) {
    return (
      <section className="bg-white rounded-xl border border-slate-200 p-4">
        <h2 className="text-sm font-semibold">Schedule load &amp; structure</h2>
        <p className="mt-2 text-sm text-slate-500">
          Schedule analysis could not be loaded for this period.
        </p>
      </section>
    );
  }

  return (
    <section className="space-y-3">
      <div className="grid grid-cols-1 md:grid-cols-2 gap-3">
        <BucketChart
          title="Success by daily planned hours"
          subtitle="How day-level scheduled load relates to follow-through"
          buckets={data.by_daily_planned_hours}
        />
        <BucketChart
          title="Success by scheduled gap"
          subtitle="Buffer between the previous plan’s end and this start"
          buckets={data.by_gap_minutes}
        />
        <BucketChart
          title="Success by task position"
          subtitle="1st, 2nd, … plan in the day’s schedule order"
          buckets={data.by_task_position}
        />
        <BucketChart
          title="Success by minutes already planned"
          subtitle="Accumulated planned minutes earlier the same day"
          buckets={data.by_accumulated_minutes}
        />
      </div>

      {data.available && data.suggestions.length > 0 ? (
        <div className="grid gap-3 sm:grid-cols-3">
          {data.suggestions.map((suggestion) => (
            <div
              key={suggestion.kind}
              className="rounded-xl border border-sky-100 bg-sky-50/70 p-3"
            >
              <div className="text-[11px] font-bold uppercase tracking-wide text-sky-700">
                {suggestion.title}
              </div>
              <div className="mt-1 text-lg font-bold text-slate-950">
                {suggestion.value_label}
              </div>
              <p className="mt-1 text-xs leading-relaxed text-slate-600">
                {suggestion.detail}
              </p>
            </div>
          ))}
        </div>
      ) : (
        <div className="rounded-xl border border-amber-100 bg-amber-50 px-4 py-3 text-sm text-amber-900">
          {data.reason ??
            "Not enough historical scheduling data to suggest a workload, buffer, or position yet."}
          <span className="mt-1 block text-xs text-amber-800/80">
            Charts still show whatever outcomes exist; grey bars have fewer than 3 samples.
          </span>
        </div>
      )}
    </section>
  );
}
