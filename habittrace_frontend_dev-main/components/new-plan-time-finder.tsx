"use client";

import { useEffect, useRef, useState, type FormEvent } from "react";
import { createTask, getTasks, previewNewPlanTimes, type TimePreview } from "@/lib/api";
import { localDateString, TASK_CATEGORIES, toStoredTime } from "@/lib/mobile-task";
import type { Preferences } from "@/lib/preferences";
import { useToast } from "@/components/ui/toast";
import { notifyDataChanged } from "@/lib/refresh";

export default function NewPlanTimeFinder({ date, preferences, onCreated, onSavingChange }: {
  date: string;
  preferences: Preferences;
  onCreated: () => void;
  onSavingChange: (saving: boolean) => void;
}) {
  const toast = useToast();
  const [draft, setDraft] = useState({ title: "", category: "Study", durationMinutes: preferences.defaultDuration, importance: 3, energyLevel: 3, focusLevel: 3 });
  const [search, setSearch] = useState<{ key: string; result: TimePreview } | null>(null);
  const [selected, setSelected] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const generation = useRef(0);
  const input = { ...draft, date, earliestTime: preferences.workStart, latestTime: preferences.workEnd };
  const key = JSON.stringify(input);
  const result = search?.key === key ? search.result : null;

  useEffect(() => {
    // Changing any condition invalidates both the displayed result and pending responses.
    generation.current += 1;
    setSelected(null);
    setError(null);
    setBusy(false);
    return () => { generation.current += 1; };
  }, [key]);

  async function findTimes(event: FormEvent) {
    event.preventDefault();
    if (busy || saving) return;
    if (date < localDateString() || input.latestTime <= input.earliestTime) {
      setError("Choose today or a future date and an availability window that ends after it starts.");
      return;
    }
    const id = ++generation.current;
    setBusy(true);
    setError(null);
    setSearch(null);
    setSelected(null);
    try {
      const preview = await previewNewPlanTimes(input);
      if (id === generation.current) setSearch({ key, result: preview });
    } catch {
      if (id === generation.current) setError("Couldn’t find times. Check your connection and try again. No plan was saved.");
    } finally {
      if (id === generation.current) setBusy(false);
    }
  }

  async function savePlan() {
    if (!selected || !result || saving) return;
    setSaving(true);
    onSavingChange(true);
    setError(null);
    try {
      // Refresh availability before saving: another plan may have been added since the preview.
      const fresh = await previewNewPlanTimes(input);
      if (!fresh.candidates.some((candidate) => candidate.start === selected)) {
        setSearch({ key, result: fresh });
        setSelected(null);
        setError("That time is no longer available in these recommendations. Choose another time.");
        return;
      }
      const tasks = await getTasks(date);
      const start = new Date(selected);
      const clock = `${String(start.getHours()).padStart(2, "0")}:${String(start.getMinutes()).padStart(2, "0")}`;
      await createTask({
        title: draft.title.trim(), task_category: draft.category,
        planned_date: date, planned_start_time: toStoredTime(clock),
        planned_duration_min: draft.durationMinutes, importance: draft.importance,
        energy_level: draft.energyLevel, focus_level: draft.focusLevel,
        total_tasks_today: tasks.length + 1,
      });
      setSearch(null);
      setSelected(null);
      notifyDataChanged();
      toast.success("Plan added", `${draft.title.trim()} · ${start.toLocaleTimeString([], { hour: "numeric", minute: "2-digit" })}`);
      onCreated();
    } catch {
      setError("Couldn’t add the plan. Check your plans before retrying if the connection was interrupted.");
    } finally {
      setSaving(false);
      onSavingChange(false);
    }
  }

  return (
    <section className="panel space-y-5" aria-labelledby="new-plan-time-heading">
      <div>
        <h2 id="new-plan-time-heading" className="text-xl font-semibold">Find a time for a new plan</h2>
        <p className="mt-2 text-sm leading-6 text-slate-600">Enter what you want to do. Preview available times before adding anything to your schedule.</p>
      </div>
      <form onSubmit={(event) => void findTimes(event)}>
        <fieldset disabled={saving} className="space-y-4">
          <legend className="sr-only">New plan details</legend>
          <div className="grid gap-4 sm:grid-cols-2">
            <label className="text-sm font-medium">Plan title
              <input className="field mt-2" required maxLength={200} value={draft.title} placeholder="e.g. Study for an exam" onChange={(e) => setDraft({ ...draft, title: e.target.value })} />
            </label>
            <label className="text-sm font-medium">Category
              <select className="field mt-2" value={draft.category} onChange={(e) => setDraft({ ...draft, category: e.target.value })}>
                {TASK_CATEGORIES.map((category) => <option key={category} value={category}>{category}</option>)}
              </select>
            </label>
            <label className="text-sm font-medium">Duration (minutes)
              <input className="field mt-2" type="number" required min={5} max={720} step={1} value={draft.durationMinutes || ""} onChange={(e) => setDraft({ ...draft, durationMinutes: Number(e.target.value) })} />
            </label>
            {([
              ["importance", "Importance"], ["energyLevel", "Expected energy"], ["focusLevel", "Expected focus"],
            ] as const).map(([field, label]) => (
              <label key={field} className="text-sm font-medium">{label}
                <select className="field mt-2" value={draft[field]} onChange={(e) => setDraft({ ...draft, [field]: Number(e.target.value) })}>
                  {[1, 2, 3, 4, 5].map((value) => <option key={value} value={value}>{value} — {value === 1 ? "Low" : value === 5 ? "High" : value === 3 ? "Medium" : value === 2 ? "Somewhat low" : "Somewhat high"}</option>)}
                </select>
              </label>
            ))}
          </div>
          <p className="text-sm text-slate-500">Search date: {date}. Uses the daily availability above, with a 15-minute buffer around existing plans and connected calendar events.</p>
          <button type="submit" className="btn-primary" disabled={busy || !draft.title.trim()}>{busy ? "Finding times…" : "Find recommended times"}</button>
        </fieldset>
      </form>
      {busy && <p role="status" className="text-sm text-slate-500">Checking availability and comparing times…</p>}
      {error && <p role="alert" className="text-sm text-rose-700">{error}</p>}
      {result && (
        <div className="space-y-4 border-t border-slate-200 pt-5" aria-live="polite">
          <h3 className="font-semibold">{result.candidates.length ? "Choose a time" : "No time fits this plan"}</h3>
          {result.warnings.map((warning) => <p key={warning} className="rounded-xl bg-amber-50 p-3 text-sm text-amber-900">{warning}</p>)}
          {!result.candidates.length && <p className="text-sm text-slate-600">Try another date, a shorter duration, or a wider daily availability window. No plan has been added.</p>}
          <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
            {result.candidates.map((candidate) => (
              <button type="button" key={candidate.start} aria-pressed={selected === candidate.start} disabled={saving}
                onClick={() => setSelected(candidate.start)}
                className={`rounded-2xl border p-4 text-left focus-visible:outline-2 focus-visible:outline-violet-700 ${selected === candidate.start ? "border-violet-700 bg-violet-50" : "border-slate-200 hover:border-violet-400"}`}>
                <span className="block text-sm font-semibold text-violet-700">Option {candidate.rank}</span>
                <span className="mt-1 block font-semibold">{new Date(candidate.start).toLocaleTimeString([], { hour: "numeric", minute: "2-digit" })} – {new Date(candidate.end).toLocaleTimeString([], { hour: "numeric", minute: "2-digit" })}</span>
                {candidate.success_probability !== null && <span className="mt-2 block text-sm text-slate-600">Estimated success {Math.round(candidate.success_probability * 100)}% · Experimental</span>}
                {candidate.personalized && <span className="mt-1 block text-xs text-emerald-700">Personalized using {candidate.history_samples} previous plans</span>}
              </button>
            ))}
          </div>
          {result.candidates.length > 0 && <>
            <p className="text-sm text-slate-500">Selecting a time only previews your choice. Estimates are guidance; add the plan when you are ready.</p>
            <button type="button" className="btn-primary" disabled={!selected || saving} onClick={() => void savePlan()}>{saving ? "Adding plan…" : "Add plan at selected time"}</button>
          </>}
        </div>
      )}
    </section>
  );
}
