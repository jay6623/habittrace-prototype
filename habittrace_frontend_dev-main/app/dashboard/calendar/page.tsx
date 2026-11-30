"use client";

import { useCallback, useEffect, useState, type KeyboardEvent } from "react";
import MobileCalendar from "@/components/mobile/mobile-calendar";
import PlanEditForm from "@/components/mobile/plan-edit-form";
import QuickAddForm from "@/components/mobile/quick-add-form";
import Dialog from "@/components/ui/dialog";
import {
  formatScheduledRange,
  formatTaskTime,
  toQuickTaskCreate,
} from "@/lib/mobile-task";
import { useDataRefresh } from "@/lib/refresh";
import { createTask, getTasks, type Task } from "@/lib/api";
import PlanFilters, {
  ALL_PLAN_FILTERS,
  matchesPlanFilters,
  type PlanFilterState,
} from "@/components/layout/plan-filters";

const categoryChipColors: Record<string, string> = {
  Study: "bg-sky-100 text-sky-800",
  Work: "bg-violet-100 text-violet-800",
  Chores: "bg-amber-100 text-amber-800",
  "Fitness/Health": "bg-emerald-100 text-emerald-800",
  "Errands/Admin": "bg-slate-100 text-slate-700",
  "Hobbies/Leisure": "bg-rose-100 text-rose-800",
  Social: "bg-indigo-100 text-indigo-800",
  Other: "bg-gray-100 text-gray-700",
};

const DAYS_OF_WEEK = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
const MONTH_NAMES = [
  "January",
  "February",
  "March",
  "April",
  "May",
  "June",
  "July",
  "August",
  "September",
  "October",
  "November",
  "December",
];

function localDateStr(date = new Date()): string {
  return [
    date.getFullYear(),
    String(date.getMonth() + 1).padStart(2, "0"),
    String(date.getDate()).padStart(2, "0"),
  ].join("-");
}

function dateFromParts(year: number, month: number, day: number): string {
  return localDateStr(new Date(year, month, day, 12));
}

function dateFromIso(iso: string): Date {
  return new Date(`${iso}T12:00:00`);
}

function getDaysInMonth(year: number, month: number) {
  return new Date(year, month + 1, 0).getDate();
}

function getFirstDayOfMonth(year: number, month: number) {
  return new Date(year, month, 1).getDay();
}

function formatDateLabel(iso: string): string {
  return dateFromIso(iso).toLocaleDateString("en-US", {
    weekday: "short",
    month: "short",
    day: "numeric",
    year: "numeric",
  });
}

function timeToMinutes(timeStr: string): number {
  const match = timeStr.trim().match(/^(\d{1,2}):(\d{2})\s*(AM|PM)$/i);
  if (!match) return 0;
  let hour = Number(match[1]);
  const minute = Number(match[2]);
  const meridiem = match[3].toUpperCase();
  if (meridiem === "AM" && hour === 12) hour = 0;
  if (meridiem === "PM" && hour !== 12) hour += 12;
  return hour * 60 + minute;
}

function statusLabel(task: Task) {
  if (task.task_status === "success") return "Completed";
  if (task.task_status === "failed") return "Not completed";
  return "Planned";
}

export default function CalendarPage() {
  const [desktop, setDesktop] = useState<boolean | null>(null);
  useEffect(() => {
    const media = window.matchMedia("(min-width: 1024px)");
    const update = () => setDesktop(media.matches);
    update();
    media.addEventListener("change", update);
    return () => media.removeEventListener("change", update);
  }, []);
  if (desktop === null) return <p role="status">Loading calendar...</p>;
  return desktop ? <DesktopCalendar /> : <MobileCalendar />;
}
function DesktopCalendar() {
  const today = new Date();
  const todayIso = localDateStr(today);
  const [year, setYear] = useState(today.getFullYear());
  const [month, setMonth] = useState(today.getMonth());
  const [weekAnchor, setWeekAnchor] = useState(todayIso);
  const [view, setView] = useState<"month" | "week">("month");
  const [tasks, setTasks] = useState<Task[]>([]);
  const [planFilters, setPlanFilters] = useState<PlanFilterState>(ALL_PLAN_FILTERS);
  const [loading, setLoading] = useState(true);

  const [error, setError] = useState<string | null>(null);
  const [selectedDate, setSelectedDate] = useState<string | null>(null);
  const [selectedTask, setSelectedTask] = useState<Task | null>(null);
  const [draft, setDraft] = useState<{ planned_date: string } | null>(null);

  const loadTasks = useCallback((soft = false) => {
    if (!soft) setLoading(true);
    setError(null);
    getTasks()
      .then((items) => setTasks(items))
      .catch((err) => {
        console.warn("Could not load tasks:", err);
        setTasks([]);
        setError("Couldn’t load your calendar. Please try again.");
      })
      .finally(() => {
        if (!soft) setLoading(false);
      });
  }, [setTasks]);

  useEffect(() => {
    const timer = setTimeout(loadTasks, 0);
    return () => clearTimeout(timer);
  }, [loadTasks]);

  useDataRefresh(loadTasks);

  const daysInMonth = getDaysInMonth(year, month);
  const firstDay = getFirstDayOfMonth(year, month);
  const prevMonthDays = getDaysInMonth(year, month - 1);
  const trailingDays = Array.from(
    { length: firstDay },
    (_, i) => prevMonthDays - firstDay + 1 + i,
  );
  const currentDays = Array.from({ length: daysInMonth }, (_, i) => i + 1);
  const totalCells = trailingDays.length + currentDays.length;
  const remainingCells = totalCells % 7 === 0 ? 0 : 7 - (totalCells % 7);
  const leadingDays = Array.from({ length: remainingCells }, (_, i) => i + 1);

  function openDay(date: string) {
    setError(null);
    setSelectedTask(null);
    setSelectedDate(date);
  }

  function openAddTask(date: string) {
    setError(null);
    setSelectedTask(null);
    setSelectedDate(null);
    setDraft({ planned_date: date });
  }

  function goToPrevMonth() {
    if (month === 0) {
      setMonth(11);
      setYear((value) => value - 1);
    } else {
      setMonth((value) => value - 1);
    }
  }

  function goToNextMonth() {
    if (month === 11) {
      setMonth(0);
      setYear((value) => value + 1);
    } else {
      setMonth((value) => value + 1);
    }
  }

  function goToToday() {
    setYear(today.getFullYear());
    setMonth(today.getMonth());
    setWeekAnchor(todayIso);
  }

  function moveWeek(offset: number) {
    const next = dateFromIso(weekAnchor);
    next.setDate(next.getDate() + offset * 7);
    setWeekAnchor(localDateStr(next));
  }

  function changeView(nextView: "month" | "week") {
    if (nextView === view) return;
    if (nextView === "week") {
      const day = Math.min(today.getDate(), getDaysInMonth(year, month));
      setWeekAnchor(dateFromParts(year, month, day));
    } else {
      const anchor = dateFromIso(weekAnchor);
      setYear(anchor.getFullYear());
      setMonth(anchor.getMonth());
    }
    setView(nextView);
  }

  function tasksForDate(date: string): Task[] {
    return tasks
      .filter((task) => task.planned_date === date && matchesPlanFilters(task, planFilters))
      .sort(
        (a, b) =>
          timeToMinutes(a.planned_start_time) -
          timeToMinutes(b.planned_start_time),
      );
  }

  function taskChipColor(task: Task) {
    if (task.task_status === "success")
      return "bg-emerald-100 text-emerald-800";
    if (task.task_status === "failed") return "bg-rose-100 text-rose-800";
    return (
      categoryChipColors[task.task_category] ?? "bg-slate-100 text-slate-700"
    );
  }

  function weekDays() {
    const anchor = dateFromIso(weekAnchor);
    const sunday = new Date(anchor);
    sunday.setDate(anchor.getDate() - anchor.getDay());
    return Array.from({ length: 7 }, (_, index) => {
      const date = new Date(sunday);
      date.setDate(sunday.getDate() + index);
      return date;
    });
  }

  const visibleWeek = weekDays();
  const weekStart = visibleWeek[0];
  const weekEnd = visibleWeek[6];
  const weekLabel =
    weekStart.getFullYear() === weekEnd.getFullYear()
      ? `${weekStart.toLocaleDateString("en-US", { month: "short", day: "numeric" })} – ${weekEnd.toLocaleDateString("en-US", { month: "short", day: "numeric", year: "numeric" })}`
      : `${weekStart.toLocaleDateString("en-US", { month: "short", day: "numeric", year: "numeric" })} – ${weekEnd.toLocaleDateString("en-US", { month: "short", day: "numeric", year: "numeric" })}`;

  const dayPlans = selectedDate ? tasksForDate(selectedDate) : [];

  function activateDay(date: string) {
    openDay(date);
  }

  function onDayKeyDown(
    event: KeyboardEvent<HTMLElement>,
    date: string,
  ) {
    if (event.key === "Enter" || event.key === " ") {
      event.preventDefault();
      activateDay(date);
    }
  }

  return (
    <div className="space-y-5">
      <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between">
        <div>
          <div className="text-xs font-medium uppercase tracking-[0.14em] text-slate-500">
            Calendar
          </div>
          <h1 className="mt-1 text-xl font-semibold tracking-tight text-slate-950">
            Task calendar
          </h1>
        </div>

        <div className="flex flex-wrap items-center gap-3">
          <div className="flex items-center gap-2">
            <button
              type="button"
              onClick={() => (view === "month" ? goToPrevMonth() : moveWeek(-1))}
              className="grid h-9 w-9 place-items-center rounded-xl border border-slate-200 bg-white text-slate-600 hover:bg-slate-50"
              aria-label={view === "month" ? "Previous month" : "Previous week"}
            >
              <svg width="16" height="16" viewBox="0 0 24 24" fill="none">
                <path
                  d="M15 18l-6-6 6-6"
                  stroke="currentColor"
                  strokeWidth="2"
                  strokeLinecap="round"
                  strokeLinejoin="round"
                />
              </svg>
            </button>
            <span className="min-w-[140px] text-center text-sm font-medium text-slate-700">
              {view === "month" ? `${MONTH_NAMES[month]} ${year}` : weekLabel}
            </span>
            <button
              type="button"
              onClick={() => (view === "month" ? goToNextMonth() : moveWeek(1))}
              className="grid h-9 w-9 place-items-center rounded-xl border border-slate-200 bg-white text-slate-600 hover:bg-slate-50"
              aria-label={view === "month" ? "Next month" : "Next week"}
            >
              <svg width="16" height="16" viewBox="0 0 24 24" fill="none">
                <path
                  d="M9 18l6-6-6-6"
                  stroke="currentColor"
                  strokeWidth="2"
                  strokeLinecap="round"
                  strokeLinejoin="round"
                />
              </svg>
            </button>
          </div>

          <PlanFilters filters={planFilters} onChange={setPlanFilters} tone="slate" />
          <button
            type="button"
            onClick={goToToday}
            className="rounded-xl border border-slate-200 bg-white px-3 py-2 text-sm font-medium text-slate-600 hover:bg-slate-50"
          >
            Today
          </button>

          <button
            type="button"
            onClick={() => openAddTask(todayIso)}
            className="rounded-xl bg-slate-900 px-4 py-2 text-sm font-medium text-white hover:bg-slate-800"
          >
            + Add task
          </button>

          <div className="flex overflow-hidden rounded-xl border border-slate-200">
            {(["month", "week"] as const).map((nextView) => (
              <button
                key={nextView}
                type="button"
                onClick={() => changeView(nextView)}
                className={`px-4 py-2 text-sm font-medium capitalize transition-colors ${
                  view === nextView
                    ? "bg-slate-900 text-white"
                    : "bg-white text-slate-500 hover:text-slate-700"
                }`}
              >
                {nextView}
              </button>
            ))}
          </div>
        </div>
      </div>

      {error && (
        <div role="alert" className="panel">
          {error}{" "}
          <button className="btn-secondary" onClick={() => loadTasks()}>
            Retry
          </button>
        </div>
      )}
      {loading && (
        <div className="py-4 text-center text-sm text-slate-400 animate-pulse">
          Loading tasks...
        </div>
      )}

      {view === "month" && (
        <div className="overflow-x-auto rounded-2xl border border-slate-200 bg-white p-4 sm:p-5">
          <div className="mb-2 grid min-w-[640px] grid-cols-7 gap-2">
            {DAYS_OF_WEEK.map((day) => (
              <div
                key={day}
                className="text-center text-xs font-medium uppercase tracking-wide text-slate-400"
              >
                {day}
              </div>
            ))}
          </div>

          <div className="grid min-w-[640px] auto-rows-[8.25rem] grid-cols-7 gap-2">
            {trailingDays.map((day) => (
              <div
                key={`prev-${day}`}
                className="rounded-xl border border-slate-100 bg-slate-50/60 p-2"
              >
                <span className="text-sm text-slate-300">{day}</span>
              </div>
            ))}

            {currentDays.map((day) => {
              const date = dateFromParts(year, month, day);
              const dayTasks = tasksForDate(date);
              const isToday = date === todayIso;
              const extraCount = Math.max(0, dayTasks.length - 2);

              return (
                <div
                  key={`curr-${day}`}
                  role="button"
                  tabIndex={0}
                  onClick={() => activateDay(date)}
                  onKeyDown={(event) => onDayKeyDown(event, date)}
                  className={`flex h-full cursor-pointer flex-col rounded-xl border p-2 text-left transition-colors hover:border-slate-300 hover:bg-slate-50 focus:outline-none focus:ring-2 focus:ring-slate-300 ${
                    isToday
                      ? "border-slate-900 bg-slate-50"
                      : "border-slate-200 bg-white"
                  }`}
                  aria-label={`View plans on ${formatDateLabel(date)}`}
                >
                  <span
                    className={`inline-flex h-6 w-6 shrink-0 items-center justify-center text-sm ${
                      isToday
                        ? "rounded-full bg-slate-900 font-medium text-white"
                        : "font-medium text-slate-600"
                    }`}
                  >
                    {day}
                  </span>

                  <div className="mt-1 min-h-0 flex-1 space-y-1 overflow-hidden">
                    {dayTasks.slice(0, 2).map((task) => (
                      <button
                        type="button"
                        key={task.id}
                        onClick={(event) => {
                          event.stopPropagation();
                          setSelectedTask(task);
                        }}
                        className={`block w-full truncate rounded-md px-1.5 py-0.5 text-left text-[11px] font-normal leading-snug ${taskChipColor(task)}`}
                        title={`${task.title} · ${formatScheduledRange(task.planned_start_time, task.planned_duration_min)}`}
                      >
                        {task.planned_start_time && (
                          <span className="mr-1 opacity-60">
                            {formatTaskTime(task.planned_start_time)}
                          </span>
                        )}
                        {task.title}
                      </button>
                    ))}
                  </div>

                  {extraCount > 0 && (
                    <span className="mt-1 shrink-0 px-0.5 text-[11px] font-medium leading-none text-slate-600">
                      +{extraCount} more
                    </span>
                  )}
                </div>
              );
            })}

            {leadingDays.map((day) => (
              <div
                key={`next-${day}`}
                className="rounded-xl border border-slate-100 bg-slate-50/60 p-2"
              >
                <span className="text-sm text-slate-300">{day}</span>
              </div>
            ))}
          </div>
        </div>
      )}

      {view === "week" && (
        <div className="overflow-x-auto rounded-2xl border border-slate-200 bg-white p-4 sm:p-5">
          <div className="grid min-w-[640px] auto-rows-[14rem] grid-cols-7 gap-2">
            {visibleWeek.map((dateObject) => {
              const date = localDateStr(dateObject);
              const dayTasks = tasksForDate(date);
              const isToday = date === todayIso;

              return (
                <div
                  key={date}
                  role="button"
                  tabIndex={0}
                  onClick={() => activateDay(date)}
                  onKeyDown={(event) => onDayKeyDown(event, date)}
                  className={`flex h-full cursor-pointer flex-col overflow-hidden rounded-xl border p-2 text-left transition-colors hover:border-slate-300 hover:bg-slate-50 focus:outline-none focus:ring-2 focus:ring-slate-300 ${
                    isToday
                      ? "border-slate-900 bg-slate-50"
                      : "border-slate-200 bg-white"
                  }`}
                  aria-label={`View plans on ${formatDateLabel(date)}`}
                >
                  <div className="text-center">
                    <div className="text-[11px] font-medium uppercase tracking-wide text-slate-400">
                      {DAYS_OF_WEEK[dateObject.getDay()]}
                    </div>
                    <div
                      className={`mx-auto mt-1 flex h-7 w-7 items-center justify-center rounded-full text-sm ${
                        isToday
                          ? "bg-slate-900 font-medium text-white"
                          : "font-medium text-slate-600"
                      }`}
                    >
                      {dateObject.getDate()}
                    </div>
                  </div>

                  <div className="mt-2 min-h-0 flex-1 space-y-1 overflow-y-auto">
                    {dayTasks.map((task) => (
                      <button
                        type="button"
                        key={task.id}
                        onClick={(event) => {
                          event.stopPropagation();
                          setSelectedTask(task);
                        }}
                        className={`w-full rounded-md px-1.5 py-1 text-left text-[11px] font-normal leading-snug ${taskChipColor(task)}`}
                      >
                        <div className="truncate">{task.title}</div>
                        {task.planned_start_time && (
                          <div className="mt-0.5 opacity-60">
                            {formatScheduledRange(
                              task.planned_start_time,
                              task.planned_duration_min,
                            )}
                          </div>
                        )}
                      </button>
                    ))}
                    {dayTasks.length === 0 && (
                      <div className="pt-6 text-center text-xs text-slate-300">
                        No plans
                      </div>
                    )}
                  </div>
                </div>
              );
            })}
          </div>
        </div>
      )}

      <div className="flex flex-wrap gap-3 text-xs text-slate-500">
        <div className="flex items-center gap-1.5">
          <div className="h-2.5 w-2.5 rounded-full bg-emerald-400" />
          Success
        </div>
        <div className="flex items-center gap-1.5">
          <div className="h-2.5 w-2.5 rounded-full bg-rose-400" />
          Failed
        </div>
        <div className="flex items-center gap-1.5">
          <div className="h-2.5 w-2.5 rounded-full bg-sky-400" />
          Pending
        </div>
      </div>

      {selectedDate && !selectedTask && (
        <Dialog
          title={formatDateLabel(selectedDate)}
          onClose={() => setSelectedDate(null)}
        >
          <div className="space-y-4">
            <p className="text-sm text-slate-500">
              {dayPlans.length === 0
                ? "No plans on this day yet."
                : `${dayPlans.length} plan${dayPlans.length === 1 ? "" : "s"} scheduled`}
            </p>
            {dayPlans.length === 0 ? (
              <p className="rounded-xl border border-dashed border-slate-200 bg-slate-50 px-4 py-8 text-center text-sm text-slate-500">
                Add something small for this day when you&apos;re ready.
              </p>
            ) : (
              <ul className="space-y-2">
                {dayPlans.map((task) => (
                  <li key={task.id}>
                    <button
                      type="button"
                      className="flex w-full items-start justify-between gap-3 rounded-xl border border-slate-200 bg-white px-4 py-3 text-left transition hover:border-slate-300 hover:bg-slate-50"
                      onClick={() => setSelectedTask(task)}
                    >
                      <div className="min-w-0">
                        <p className="truncate text-sm font-medium text-slate-950">
                          {task.title}
                        </p>
                        <p className="mt-1 text-xs text-slate-500">
                          {formatScheduledRange(task.planned_start_time, task.planned_duration_min)}{" "}
                          · {task.task_category}
                        </p>
                      </div>
                      <span
                        className={`shrink-0 rounded-full px-2.5 py-1 text-[11px] font-medium ${taskChipColor(task)}`}
                      >
                        {statusLabel(task)}
                      </span>
                    </button>
                  </li>
                ))}
              </ul>
            )}
            <button
              type="button"
              className="btn-primary w-full"
              onClick={() => {
                const date = selectedDate;
                setSelectedDate(null);
                openAddTask(date);
              }}
            >
              + Add plan
            </button>
          </div>
        </Dialog>
      )}

      {selectedTask && (
        <PlanEditForm task={selectedTask} onDismiss={() => setSelectedTask(null)}
          onSaved={(saved) => {
            setTasks((items) => items.map((item) => item.id === saved.id ? saved : item));
            const date = dateFromIso(saved.planned_date);
            setYear(date.getFullYear()); setMonth(date.getMonth());
            setWeekAnchor(saved.planned_date); setSelectedDate(saved.planned_date);
            setSelectedTask(null);
          }} />
      )}

      {draft && (
        <QuickAddForm
          initialDate={draft.planned_date}
          onDismiss={() => setDraft(null)}
          onSubmit={async (value) => {
            await createTask(
              toQuickTaskCreate(
                value,
                tasks.filter((task) => task.planned_date === value.plannedDate).length + 1,
              ),
            );
            setDraft(null);
            loadTasks();
          }}
        />
      )}
    </div>
  );
}
