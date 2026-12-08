/**
 * HabitTrace API client
 *
 * All functions communicate with the FastAPI backend at NEXT_PUBLIC_API_URL
 * (defaults to http://localhost:8000). Trailing slashes are stripped.
 *
 * Auth:
 *   - The signed-in Supabase session JWT is sent as
 *     `Authorization: Bearer <token>`.
 *   - User-owned endpoints never accept a client-supplied user ID; the backend
 *     scopes service-role access to the verified JWT owner.
 */

import { supabase } from "./supabase";
import { notifyDataChanged } from "./refresh";
import { localDateString } from "./mobile-task";
import { isCoachChart, type CoachChartSpec } from "./coach-chart";

function normalizeApiBaseUrl(url: string): string {
  return url.trim().replace(/\/+$/, "");
}

const API_URL = normalizeApiBaseUrl(
  process.env.NEXT_PUBLIC_API_URL ?? "http://localhost:8000"
);

// ── Types mirroring the backend schemas ────────────────────────────────────

export interface Task {
  id: string;
  user_id: string;
  title: string;
  notes?: string | null;
  source_group_task_id?: string | null;
  continuation_of_task_id?: string | null;
  group_block_key?: string | null;
  task_category: string;
  planned_start_time: string;
  planned_date: string;
  planned_duration_min: number;
  importance: number;
  energy_level: number;
  focus_level: number;
  total_tasks_today: number;
  task_status: "pending" | "success" | "failed";
  created_at: string;
  /** AI V2 immutable plan snapshot created for this task, when available. */
  ai_plan_input_id?: string | null;
  ai_sync_status?: "unlinked" | "pending" | "synced";
  timezone_name?: string;
  prediction?: Prediction;
}

export interface TaskCreate {
  title: string;
  notes?: string | null;
  task_category: string;
  planned_start_time: string;
  planned_date?: string;
  planned_duration_min: number;
  importance: number;
  energy_level: number;
  focus_level: number;
  total_tasks_today: number;
  timezone_name?: string;
}

const AI_PLAN_MAP_KEY = "habittrace_ai_plan_ids";
const aiPlanRequests = new Map<string, Promise<string>>();

/** Remove the obsolete browser-only map on sign-out. Server links persist. */
export function clearStoredAIPlanIds(): void {
  if (typeof window === "undefined") return;
  try {
    localStorage.removeItem(AI_PLAN_MAP_KEY);
  } catch {
    // Storage can be unavailable (private mode, blocked site data).
  }
}

export interface ExecutionCreate {
  task_id: string;
  actual_start_time: string | null;
  actual_end_time: string | null;
  /** null = not reported (unknown); 0 = reported zero. */
  interruption_count: number | null;
  stopped_early: boolean;
  task_status: "success" | "failed";
  failure_reason?: string;
  outcome_status?: MobileOutcomeStatus;
  completion_ratio?: number;
  active_minutes?: number | null;
  actual_end_unknown?: boolean;
}

export interface Execution {
  id: string;
  task_id: string;
  user_id: string;
  actual_start_time: string | null;
  actual_end_time: string | null;
  interruption_count: number | null;
  stopped_early: boolean;
  task_status: "success" | "failed" | null;
  failure_reason: string | null;
  created_at: string;
  outcome_status?: MobileOutcomeStatus | null;
  completion_ratio?: number | null;
  active_minutes?: number | null;
  ai_outcome_sync_status?: "unlinked" | "pending" | "synced" | "ineligible";
}

export interface ExecutionCompleteInput {
  actual_start_time?: string;
  actual_end_time?: string;
  interruption_count?: number | null;
  stopped_early?: boolean;
  task_status: "success" | "failed";
  failure_reason?: string;
  outcome_status?: MobileOutcomeStatus;
  completion_ratio?: number;
  active_minutes?: number | null;
  /** Finish time not reported: the server must not stamp the request time on a running timer. */
  actual_end_unknown?: boolean;
}

export type MobileOutcomeStatus = "not_started" | "completed" | "partial" | "abandoned";

export interface OutcomeMeasurements {
  completion_ratio: number;
  interruption_count: number;
}

/**
 * Save one primary result; the server durably delivers it and its reason to AI.
 * A plan with a running (legacy) timer is finished in place so its start is kept.
 */
export async function savePlanOutcome(
  taskId: string,
  input: ExecutionCompleteInput,
  activeExecutionId?: string,
): Promise<Execution> {
  if (activeExecutionId) return completeExecution(activeExecutionId, input);
  return logExecution({
    ...input,
    task_id: taskId,
    actual_start_time: input.actual_start_time ?? null,
    actual_end_time: input.actual_end_time ?? null,
    // Keep null (unknown); only an omitted field falls back to the legacy default 0.
    interruption_count: input.interruption_count === undefined ? 0 : input.interruption_count,
    stopped_early: input.stopped_early ?? false,
  });
}

export interface PredictRequest {
  task_category: string;
  planned_start_time: string;
  planned_date?: string;
  planned_duration_min: number;
  importance: number;
  energy_level: number;
  focus_level: number;
  total_tasks_today: number;
  user_id?: string;
}

export interface Prediction {
  success_probability: number;
  base_success_probability?: number | null;
  personalized: boolean;
  personalization?: PersonalizationSummary;
  predicted_failure_reason: string | null;
  failure_probabilities: Record<string, number>;
  top_positive_factors: { feature: string; contribution: number; value: number }[];
  top_negative_factors: { feature: string; contribution: number; value: number }[];
  explanation?: {
    source?: string;
    factors?: { feature: string; direction: string; value: number; message: string }[];
  };
  recommended_actions?: { code: string; title: string; detail: string }[];
}

export interface PersonalizationSummary {
  applied: boolean;
  sample_count: number;
  confidence: number;
  history_success_rate: number | null;
  factors: {
    type: string;
    direction: "positive" | "negative";
    sample_count: number;
    message: string;
  }[];
}

export interface TimeCandidate {
  id: string;
  recommendation_id: string;
  candidate_start: string;
  candidate_end: string;
  predicted_success_probability: number;
  conflict_penalty: number;
  overload_penalty: number;
  preference_penalty: number;
  final_score: number;
  rank: number;
  reason_snapshot: {
    predicted_failure_reason?: string | null;
    strategy?: string;
    personalization?: PersonalizationSummary;
  };
}

export interface TimeRecommendation {
  id: string;
  plan_input_id: string;
  model_version_id: string;
  earliest_start: string;
  latest_end: string;
  slot_interval_minutes: number;
  minimum_buffer_minutes: number;
  status: "generated" | "accepted" | "modified" | "dismissed" | "expired";
  selected_candidate_id: string | null;
  created_at: string;
  candidates: TimeCandidate[];
}

export interface DailyScheduleTaskDraft {
  clientId: string;
  title: string;
  estimatedDurationMinutes: number;
  deadlineAt?: string | null;
  importance: number;
  category: string;
  difficulty?: number;
  requiredEnergy?: number;
  requiredFocus?: number;
  isFixedTime?: boolean;
  fixedStart?: string | null;
}

export interface DailyScheduledTask {
  task_id: string;
  title: string;
  estimated_duration_minutes: number;
  deadline_at: string | null;
  importance: number;
  category: string;
  difficulty: number;
  required_energy: number;
  required_focus: number;
  is_fixed_time: boolean;
  scheduled_start: string;
  scheduled_end: string;
  predicted_success_probability: number;
  final_score: number;
  explanation: string;
  created_task_id: string | null;
  plan_input_id: string | null;
}

export interface DailySchedule {
  id: string;
  user_id: string;
  selected_date: string;
  timezone_name: string;
  day_start: string;
  day_end: string;
  minimum_buffer_minutes: number;
  slot_interval_minutes: number;
  max_planned_minutes: number;
  max_focus_block_minutes: number;
  status: "draft" | "confirmed";
  scheduled_tasks: DailyScheduledTask[];
  unscheduled_tasks: {
    task_id: string;
    title: string;
    estimated_duration_minutes: number;
    reason: string;
  }[];
  warnings: string[];
  created_at: string;
  confirmed_at: string | null;
}

interface PersistedAIPredictionResponse {
  model_version: string;
  success_probability: number;
  base_success_probability?: number | null;
  personalization?: PersonalizationSummary;
  failure_reason_probabilities: Record<string, number>;
  predicted_failure_reason: string | null;
  explanation?: Prediction["explanation"];
  recommended_actions?: Prediction["recommended_actions"];
}

export interface AnalyticsSummary {
  period: string;
  total_tasks: number;
  success_rate: number;
  total_planned_minutes: number;
  avg_importance: number;
  /** null when no execution in the period reported an interruption count. */
  avg_interruptions: number | null;
  most_failed_category: string;
  best_time_of_day: string;
  failure_by_category: Record<string, number>;
  failure_by_reason: Record<string, number>;
  execution_trend: { label: string; planned_mins: number; completed_mins: number; success_rate: number }[];
  success_by_hour: Record<string, number>;
}

export interface CategoryPerformanceRow {
  category: string;
  total_tasks: number;
  /** null when the category has no resolved (success/failed) outcomes. */
  success_rate: number | null;
  /** null when start/not-start cannot be determined from recorded outcomes. */
  start_rate: number | null;
  /** Mean (actual − planned) minutes on completed tasks with valid duration; null if none. */
  avg_duration_error_min: number | null;
  /** null when no high-priority (importance ≥ 4) resolved tasks. */
  high_priority_success_rate: number | null;
  resolved_count: number;
  start_sample_count: number;
  duration_error_sample_count: number;
  high_priority_count: number;
}

export interface CategoryPerformance {
  period: string;
  categories: CategoryPerformanceRow[];
}

export interface ScheduleLoadBucket {
  label: string;
  success_rate: number | null;
  sample_count: number;
}

export interface ScheduleLoadSuggestion {
  kind: "daily_workload" | "scheduling_buffer" | "task_position" | string;
  title: string;
  detail: string;
  value_label: string;
}

export interface ScheduleLoadAnalysis {
  period: string;
  available: boolean;
  reason: string | null;
  resolved_task_count: number;
  day_count: number;
  /** Sum of planned durations for all plans in the period. */
  total_scheduled_minutes: number;
  /** Planned durations of successful plans (scheduled workload completed). */
  total_completed_scheduled_minutes: number;
  by_daily_planned_hours: ScheduleLoadBucket[];
  by_gap_minutes: ScheduleLoadBucket[];
  by_task_position: ScheduleLoadBucket[];
  by_accumulated_minutes: ScheduleLoadBucket[];
  suggestions: ScheduleLoadSuggestion[];
}

export interface TaskSummary {
  id: string;
  title: string;
  task_category: string;
  task_status: "pending" | "success" | "failed";
  planned_start_time: string;
  planned_duration_min: number;
  predicted_success: number | null;
}

export interface PlanHealth {
  overall_success_probability: number;
  task_count: number;
  risks: { level: string; title: string; detail: string }[];
  tasks: TaskSummary[];
}

export interface PersonalizedOutlookTask {
  id: string;
  title: string;
  success_probability: number;
  predicted_failure_reason: string | null;
}

export interface PersonalizedOutlook {
  available: boolean;
  reason: "no_pending_plans" | "model_unavailable" | null;
  date: string | null;
  task_count: number;
  predicted_success_probability: number | null;
  highest_potential: PersonalizedOutlookTask | null;
  needs_attention: PersonalizedOutlookTask | null;
  recommendation: { code: string; title: string; detail: string } | null;
  personalization: PersonalizationSummary;
}

export interface PersonalizedPattern {
  type: "category" | "time_of_day" | "weekday" | "duration";
  label: string;
  direction: "positive" | "negative";
  sample_count: number;
  success_rate: number;
  difference: number;
  message: string;
}

export interface PersonalizedInsights {
  available: boolean;
  reason: "insufficient_data" | null;
  period: "week" | "month" | "3months";
  sample_count: number;
  confidence_label: "learning" | "early" | "moderate" | "strong";
  success_rate: number | null;
  previous_success_rate: number | null;
  change_percentage_points: number | null;
  strongest_pattern: PersonalizedPattern | null;
  pattern_to_watch: PersonalizedPattern | null;
  recommended_experiment: { title: string; detail: string };
}

// ── Auth headers ────────────────────────────────────────────────────────────

async function buildHeaders(): Promise<HeadersInit> {
  const headers: Record<string, string> = {
    "Content-Type": "application/json",
  };

  try {
    const {
      data: { session },
    } = await supabase.auth.getSession();

    if (session?.access_token) {
      headers["Authorization"] = `Bearer ${session.access_token}`;
      return headers;
    }
  } catch (error) {
    throw new Error("We couldn't verify your session. Try again.", {
      cause: error,
    });
  }

  // User-owned endpoints require a verified Supabase identity.
  throw new Error("You need to sign in.");
}

// ── Generic fetch wrapper ───────────────────────────────────────────────────

/**
 * Thrown for non-2xx responses. Still an `Error` with the historical
 * `API <method> <path> → <status>: <body>` message, so existing callers that
 * string-match on the message keep working; new callers can branch on
 * `status` and show the backend's `detail` text directly.
 */
export class ApiError extends Error {
  readonly status: number;
  /** The backend's `detail` string when the body was `{ detail, code }`. */
  readonly detail: string | null;
  /** The backend's machine-readable `code` (e.g. "not_found"), when present. */
  readonly code: string | null;

  constructor(message: string, status: number, detail: string | null, code: string | null) {
    super(message);
    this.name = "ApiError";
    this.status = status;
    this.detail = detail;
    this.code = code;
  }
}

function parseErrorBody(text: string): { detail: string | null; code: string | null } {
  try {
    const parsed = JSON.parse(text) as { detail?: unknown; code?: unknown };
    return {
      detail: typeof parsed.detail === "string" ? parsed.detail : null,
      code: typeof parsed.code === "string" ? parsed.code : null,
    };
  } catch {
    return { detail: null, code: null };
  }
}

const pendingReads = new Map<string, Promise<unknown>>();
async function apiFetch<T>(path: string, options: RequestInit = {}): Promise<T> {
  if ((options.method ?? "GET") !== "GET") {
    pendingReads.clear();
    return apiFetchUnshared<T>(path, options);
  }
  if (options.signal || options.headers) return apiFetchUnshared<T>(path, options);
  const headers = await buildHeaders();
  const key = JSON.stringify([path, headers, options]);
  const existing = pendingReads.get(key);
  if (existing) return existing as Promise<T>;
  const promise = apiFetchUnshared<T>(path, options, headers);
  pendingReads.set(key, promise);
  try { return await promise; }
  finally { if (pendingReads.get(key) === promise) pendingReads.delete(key); }
}

async function apiFetchUnshared<T>(
  path: string,
  options: RequestInit = {},
  preparedHeaders?: HeadersInit
): Promise<T> {
  const headers = preparedHeaders ?? await buildHeaders();
  const res = await fetch(`${API_URL}${path}`, {
    ...options,
    cache: options.cache ?? "no-store",
    headers: { ...headers, ...(options.headers ?? {}) },
  });

  if (!res.ok) {
    const text = await res.text().catch(() => res.statusText);
    const { detail, code } = parseErrorBody(text);
    throw new ApiError(
      `API ${options.method ?? "GET"} ${path} → ${res.status}: ${text}`,
      res.status,
      detail,
      code
    );
  }

  // Reads started while the write was pending can still contain pre-write data.
  if ((options.method ?? "GET") !== "GET") pendingReads.clear();

  if (["POST", "PATCH", "PUT", "DELETE"].includes(options.method ?? "GET") && /^\/(tasks|executions|groups)(\/|$)/.test(path) && !path.endsWith("/personal-preview")) notifyDataChanged();
  if (options.method === "POST" && /^\/planning\/comparisons\/[^/]+\/apply$/.test(path)) notifyDataChanged();

  // 204 No Content
  if (res.status === 204) return undefined as T;

  return res.json() as Promise<T>;
}

// ── Google Calendar integration ──────────────────────────────────────────────

export interface GoogleCalendarStatus {
  configured: boolean;
  connected: boolean;
  timezone: string | null;
  last_synced_at: string | null;
  last_error: string | null;
}

export interface GoogleCalendarSyncResult {
  synced: number;
  failed: number;
  errors: string[];
}

export async function getGoogleCalendarStatus(): Promise<GoogleCalendarStatus> {
  return apiFetch<GoogleCalendarStatus>("/integrations/google-calendar/status");
}

export async function connectGoogleCalendar(input: {
  providerToken: string;
  providerRefreshToken?: string;
  timezone: string;
}): Promise<{ status: GoogleCalendarStatus; sync: GoogleCalendarSyncResult }> {
  return apiFetch("/integrations/google-calendar/connect", {
    method: "POST",
    body: JSON.stringify({
      provider_token: input.providerToken,
      provider_refresh_token: input.providerRefreshToken,
      timezone: input.timezone,
    }),
  });
}

export async function syncGoogleCalendar(): Promise<GoogleCalendarSyncResult> {
  return apiFetch<GoogleCalendarSyncResult>("/integrations/google-calendar/sync", {
    method: "POST",
  });
}

export async function disconnectGoogleCalendar(): Promise<void> {
  return apiFetch<void>("/integrations/google-calendar", { method: "DELETE" });
}

// ── Tasks ────────────────────────────────────────────────────────────────────

export async function getTasks(date?: string): Promise<Task[]> {
  const qs = date ? `?date=${date}` : "";
  return apiFetch<Task[]>(`/tasks${qs}`);
}

export async function getTask(taskId: string): Promise<Task> {
  return apiFetch<Task>(`/tasks/${taskId}`);
}

export async function createTask(task: TaskCreate): Promise<Task> {
  return apiFetch<Task>("/tasks", {
    method: "POST",
    body: JSON.stringify({
      ...task,
      planned_date: task.planned_date ?? localDateString(),
      timezone_name: task.timezone_name ?? Intl.DateTimeFormat().resolvedOptions().timeZone ?? "UTC",
    }),
  });
}

/** Retry the server-owned snapshot delivery, including on another device. */
export async function ensureAIPlan(
  task: Pick<Task, "id" | "ai_plan_input_id" | "timezone_name">,
): Promise<string> {
  if (task.ai_plan_input_id) return task.ai_plan_input_id;
  const inFlight = aiPlanRequests.get(task.id);
  if (inFlight) return inFlight;
  const request = apiFetch<Task>(`/tasks/${task.id}/ai-plan`, {
    method: "POST",
    body: JSON.stringify({
      timezone_name: task.timezone_name ?? Intl.DateTimeFormat().resolvedOptions().timeZone ?? "UTC",
    }),
  }).then((saved) => {
    if (!saved.ai_plan_input_id) throw new Error("AI plan sync is pending.");
    return saved.ai_plan_input_id;
  }).finally(() => aiPlanRequests.delete(task.id));
  aiPlanRequests.set(task.id, request);
  return request;
}

function parsePlannedStart(time: string, date: string): string {
  const match = time.trim().match(/^(\d{1,2}):(\d{2})\s*(AM|PM)?$/i);
  if (!match) {
    throw new Error(`Invalid planned_start_time: ${time}`);
  }

  let hour = Number(match[1]);
  const minute = Number(match[2]);
  const meridiem = match[3]?.toUpperCase();
  if (meridiem) {
    if (hour < 1 || hour > 12) throw new Error(`Invalid planned_start_time: ${time}`);
    if (meridiem === "PM" && hour !== 12) hour += 12;
    if (meridiem === "AM" && hour === 12) hour = 0;
  }
  if (hour > 23 || minute > 59) throw new Error(`Invalid planned_start_time: ${time}`);

  const local = new Date(`${date}T${String(hour).padStart(2, "0")}:${String(minute).padStart(2, "0")}:00`);
  if (Number.isNaN(local.getTime())) throw new Error(`Invalid planned date: ${date}`);
  return local.toISOString();
}

export interface TaskUpdate {
  title?: string;
  notes?: string | null;
  task_category?: string;
  planned_start_time?: string;
  planned_date?: string;
  planned_duration_min?: number;
  importance?: number;
  energy_level?: number;
  focus_level?: number;
}

export async function updateTask(taskId: string, update: TaskUpdate): Promise<Task> {
  return apiFetch<Task>(`/tasks/${taskId}`, {
    method: "PATCH",
    body: JSON.stringify(update),
  });
}

export async function deleteTask(taskId: string): Promise<void> {
  return apiFetch<void>(`/tasks/${taskId}`, { method: "DELETE" });
}

// ── Executions ───────────────────────────────────────────────────────────────

export async function logExecution(execution: ExecutionCreate): Promise<Execution> {
  return apiFetch<Execution>("/executions", {
    method: "POST",
    body: JSON.stringify({ ...execution, idempotency_key: execution.task_id }),
  });
}

export async function getActiveExecutions(): Promise<Execution[]> {
  return apiFetch<Execution[]>("/executions?active=true");
}

export async function getExecutions(): Promise<Execution[]> {
  return apiFetch<Execution[]>("/executions");
}

export async function getLatestFinishedExecution(
  taskId: string,
): Promise<Execution | null> {
  const executions = await getExecutions();
  return (
    executions.find(
      (execution) =>
        execution.task_id === taskId && execution.task_status != null,
    ) ?? null
  );
}

export async function startExecution(taskId: string): Promise<Execution> {
  return apiFetch<Execution>("/executions/start", {
    method: "POST",
    body: JSON.stringify({ task_id: taskId }),
  });
}

export async function completeExecution(
  executionId: string,
  input: ExecutionCompleteInput,
): Promise<Execution> {
  return apiFetch<Execution>(`/executions/${executionId}/complete`, {
    method: "PATCH",
    body: JSON.stringify(input),
  });
}

export async function reviseExecution(
  executionId: string,
  input: ExecutionCompleteInput,
): Promise<Execution> {
  return apiFetch<Execution>(`/executions/${executionId}`, {
    method: "PATCH",
    body: JSON.stringify(input),
  });
}

// ── Predictions ──────────────────────────────────────────────────────────────

export async function predict(req: PredictRequest): Promise<Prediction> {
  return apiFetch<Prediction>("/predict", {
    method: "POST",
    body: JSON.stringify(req),
  });
}

/** Run the AI V2 model for an owned plan and persist the prediction in AI DB. */
export async function predictAIPlan(planInputId: string): Promise<Prediction> {
  const result = await apiFetch<PersistedAIPredictionResponse>(
    `/api/v2/ai/plans/${planInputId}/predict`,
    { method: "POST" }
  );
  return {
    success_probability: result.success_probability,
    base_success_probability: result.base_success_probability,
    personalized: result.personalization?.applied ?? false,
    personalization: result.personalization,
    predicted_failure_reason: result.predicted_failure_reason,
    failure_probabilities: result.failure_reason_probabilities,
    top_positive_factors: [],
    top_negative_factors: [],
    explanation: result.explanation,
    recommended_actions: result.recommended_actions,
  };
}

export async function createTimeRecommendation(
  planInputId: string,
  date: string,
  options: {
    earliestTime?: string;
    latestTime?: string;
    slotIntervalMinutes?: number;
    minimumBufferMinutes?: number;
  } = {},
): Promise<TimeRecommendation> {
  return apiFetch<TimeRecommendation>(
    `/api/v2/ai/plans/${planInputId}/time-recommendations`,
    {
      method: "POST",
      body: JSON.stringify({
        earliest_start: parsePlannedStart(options.earliestTime ?? "8:00 AM", date),
        latest_end: parsePlannedStart(options.latestTime ?? "10:00 PM", date),
        slot_interval_minutes: options.slotIntervalMinutes ?? 15,
        minimum_buffer_minutes: options.minimumBufferMinutes ?? 15,
      }),
    },
  );
}

export interface NewPlanTimeInput {
  title: string;
  category: string;
  durationMinutes: number;
  importance: number;
  energyLevel: number;
  focusLevel: number;
  date: string;
  earliestTime: string;
  latestTime: string;
}

export interface TimePreview {
  candidates: {
    start: string;
    end: string;
    rank: number;
    success_probability: number | null;
    personalized: boolean;
    history_samples: number;
  }[];
  warnings: string[];
}

/** Preview only: this endpoint creates neither a task nor an AI plan snapshot. */
export function previewNewPlanTimes(input: NewPlanTimeInput): Promise<TimePreview> {
  return apiFetch<TimePreview>("/api/v2/ai/time-recommendations/preview", {
    method: "POST",
    body: JSON.stringify({
      title: input.title.trim(),
      category: input.category,
      duration_minutes: input.durationMinutes,
      importance: input.importance,
      energy_level: input.energyLevel,
      focus_level: input.focusLevel,
      earliest_start: parsePlannedStart(input.earliestTime, input.date),
      latest_end: parsePlannedStart(input.latestTime, input.date),
      timezone_name: Intl.DateTimeFormat().resolvedOptions().timeZone || "UTC",
      slot_interval_minutes: 15,
      minimum_buffer_minutes: 15,
    }),
  });
}

export async function selectTimeCandidate(
  recommendationId: string,
  candidateId: string,
): Promise<TimeRecommendation> {
  return apiFetch<TimeRecommendation>(
    `/api/v2/ai/time-recommendations/${recommendationId}/select`,
    {
      method: "POST",
      body: JSON.stringify({ candidate_id: candidateId, status: "accepted" }),
    },
  );
}

export async function generateDailySchedule(input: {
  selectedDate: string;
  timezoneName: string;
  dayStart: string;
  dayEnd: string;
  minimumBufferMinutes?: number;
  slotIntervalMinutes?: number;
  maxPlannedMinutes?: number;
  maxFocusBlockMinutes?: number;
  tasks: DailyScheduleTaskDraft[];
}): Promise<DailySchedule> {
  return apiFetch<DailySchedule>("/api/v2/ai/daily-schedules/generate", {
    method: "POST",
    body: JSON.stringify({
      selected_date: input.selectedDate,
      timezone_name: input.timezoneName,
      day_start: input.dayStart,
      day_end: input.dayEnd,
      minimum_buffer_minutes: input.minimumBufferMinutes ?? 15,
      slot_interval_minutes: input.slotIntervalMinutes ?? 15,
      max_planned_minutes: input.maxPlannedMinutes ?? 480,
      max_focus_block_minutes: input.maxFocusBlockMinutes ?? 120,
      tasks: input.tasks.map((task) => ({
        client_id: task.clientId,
        title: task.title,
        estimated_duration_minutes: task.estimatedDurationMinutes,
        deadline_at: task.deadlineAt ?? null,
        importance: task.importance,
        category: task.category,
        difficulty: task.difficulty ?? 3,
        required_energy: task.requiredEnergy ?? 3,
        required_focus: task.requiredFocus ?? 3,
        is_fixed_time: task.isFixedTime ?? false,
        fixed_start: task.isFixedTime ? (task.fixedStart ?? null) : null,
      })),
    }),
  });
}

export async function getDailySchedule(scheduleId: string): Promise<DailySchedule> {
  return apiFetch<DailySchedule>(`/api/v2/ai/daily-schedules/${scheduleId}`);
}

export async function updateDailySchedule(
  scheduleId: string,
  adjustments: { taskId: string; scheduledStart: string }[],
): Promise<DailySchedule> {
  return apiFetch<DailySchedule>(`/api/v2/ai/daily-schedules/${scheduleId}`, {
    method: "PATCH",
    body: JSON.stringify({
      adjustments: adjustments.map((item) => ({
        task_id: item.taskId,
        scheduled_start: item.scheduledStart,
      })),
    }),
  });
}

export async function confirmDailySchedule(scheduleId: string): Promise<DailySchedule> {
  const result = await apiFetch<DailySchedule>(
    `/api/v2/ai/daily-schedules/${scheduleId}/confirm`,
    { method: "POST" },
  );
  notifyDataChanged();
  return result;
}

/** Read the latest persisted prediction without creating another database row. */
export async function getAIPlanPrediction(planInputId: string): Promise<Prediction | null> {
  const response = await apiFetch<{ prediction: PersistedAIPredictionResponse | null }>(
    `/api/v2/ai/plans/${planInputId}/prediction`
  );
  if (!response.prediction) return null;
  return {
    success_probability: response.prediction.success_probability,
    base_success_probability: response.prediction.base_success_probability,
    personalized: response.prediction.personalization?.applied ?? false,
    personalization: response.prediction.personalization,
    predicted_failure_reason: response.prediction.predicted_failure_reason,
    failure_probabilities: response.prediction.failure_reason_probabilities,
    top_positive_factors: [],
    top_negative_factors: [],
    explanation: response.prediction.explanation,
    recommended_actions: response.prediction.recommended_actions,
  };
}

/** Reuse a persisted prediction and create one only when this plan has none. */
export async function getOrCreateAIPlanPrediction(planInputId: string): Promise<Prediction> {
  const existing = await getAIPlanPrediction(planInputId);
  return existing ?? predictAIPlan(planInputId);
}

// ── Analytics ────────────────────────────────────────────────────────────────

export async function getAnalyticsSummary(
  period: "week" | "month" | "3months" = "week"
): Promise<AnalyticsSummary> {
  return apiFetch<AnalyticsSummary>(`/analytics/summary?period=${period}`);
}

export async function getCategoryPerformance(
  period: "week" | "month" | "3months" = "week",
): Promise<CategoryPerformance> {
  return apiFetch<CategoryPerformance>(
    `/analytics/category-performance?period=${period}`,
  );
}

export async function getScheduleLoadAnalysis(
  period: "week" | "month" | "3months" = "week",
): Promise<ScheduleLoadAnalysis> {
  return apiFetch<ScheduleLoadAnalysis>(`/analytics/schedule-load?period=${period}`);
}

export async function getPlanHealth(): Promise<PlanHealth> {
  return apiFetch<PlanHealth>("/analytics/plan-health");
}

export async function getPersonalizedOutlook(): Promise<PersonalizedOutlook> {
  const timezone = Intl.DateTimeFormat().resolvedOptions().timeZone || "UTC";
  const params = new URLSearchParams({
    date: localDateString(),
    timezone_name: timezone,
  });
  return apiFetch<PersonalizedOutlook>(`/analytics/personalized-outlook?${params}`);
}

export async function getPersonalizedInsights(
  period: "week" | "month" | "3months",
): Promise<PersonalizedInsights> {
  const params = new URLSearchParams({
    period,
    end_date: localDateString(),
  });
  return apiFetch<PersonalizedInsights>(`/analytics/personalized-insights?${params}`);
}

// ── XP & levels ──────────────────────────────────────────────────────────────

export type XpOutcome = "completed" | "partial" | "not_started" | "abandoned" | "failed";

/** XP one plan earned from its latest recorded outcome. */
export interface XpEvent {
  task_id: string;
  title: string;
  task_category: string;
  planned_date: string;
  outcome: XpOutcome;
  completion_ratio: number;
  logging_xp: number;
  completion_xp: number;
  xp: number;
}

export interface Achievement {
  id: string;
  title: string;
  description: string;
  icon: string;
  kind: "achievement" | "streak";
  bonus_xp: number;
  target: number;
  progress: number;
  unlocked: boolean;
  unlocked_on: string | null;
}

export interface MilestoneTier {
  target: number;
  bonus_xp: number;
  unlocked: boolean;
  unlocked_on: string | null;
}

export interface Milestone {
  id: string;
  title: string;
  unit: string;
  value: number;
  tiers: MilestoneTier[];
}

export interface XpSummary {
  total_xp: number;
  /** XP from plan outcomes. */
  plan_xp: number;
  /** Bonus XP from unlocked achievements and milestones. */
  bonus_xp: number;
  level: number;
  level_title: string;
  level_start_xp: number;
  next_level_xp: number;
  xp_into_level: number;
  xp_to_next_level: number;
  /** 0..1 progress within the current level. */
  progress: number;
  xp_this_week: number;
  outcomes_logged: number;
  plans_completed: number;
  daily_xp: { date: string; xp: number }[];
  recent: XpEvent[];
  /** A day counts when at least one plan planned for it was completed. */
  streak: { current: number; longest: number; active_today: boolean };
  badges_unlocked: number;
  badges_total: number;
  achievements: Achievement[];
  milestones: Milestone[];
  recent_unlocks: { title: string; icon: string; bonus_xp: number; unlocked_on: string }[];
}

export async function getXpSummary(): Promise<XpSummary> {
  const timezone = Intl.DateTimeFormat().resolvedOptions().timeZone || "UTC";
  return apiFetch<XpSummary>(
    `/gamification/summary?${new URLSearchParams({ timezone })}`,
  );
}

// ── Chat (streaming SSE) ─────────────────────────────────────────────────────

export interface ChatMessage {
  role: "user" | "assistant";
  content: string;
  chart?: CoachChartSpec;
}

export interface CoachTimeOption {
  start: string;
  end: string;
  score: number;
  reasons: string[];
}

export interface CoachTaskProposal {
  kind?: "task";
  id: string;
  task: TaskCreate;
  options: CoachTimeOption[];
}

export interface CoachDailyScheduleProposal {
  kind: "daily_schedule";
  schedule: DailySchedule;
}

export type CoachProposal = CoachTaskProposal | CoachDailyScheduleProposal;

export interface CoachConversation {
  id: string;
  messages: Array<ChatMessage & { id: string; created_at: string; metadata?: { chart?: unknown } }>;
  pending_proposals: CoachProposal[];
}

export type ChatStreamEvent =
  | { type: "chart"; chart: CoachChartSpec }
  | { type: "token"; token: string }
  | { type: "conversation"; conversationId: string }
  | { type: "proposal"; proposal: CoachProposal };

/**
 * Streams AI coach tokens, optional chart, and confirmation proposals via SSE.
 */
export async function* streamChatEvents(
  message: string,
  history: ChatMessage[],
  conversationId?: string,
): AsyncGenerator<ChatStreamEvent> {
  const headers = await buildHeaders();
  const timezoneName = Intl.DateTimeFormat().resolvedOptions().timeZone || "UTC";
  const res = await fetch(`${API_URL}/chat`, {
    method: "POST",
    headers: { ...headers, "Content-Type": "application/json" },
    body: JSON.stringify({
      message,
      history,
      conversation_id: conversationId ?? null,
      timezone_name: timezoneName,
    }),
  });

  if (!res.ok || !res.body) {
    throw new Error(`Chat API error ${res.status}`);
  }

  const reader  = res.body.getReader();
  const decoder = new TextDecoder();
  let   buffer  = "";

  while (true) {
    const { done, value } = await reader.read();
    if (done) break;

    buffer += decoder.decode(value, { stream: true });
    const lines = buffer.split("\n");
    buffer = lines.pop() ?? "";

    for (const line of lines) {
      if (!line.startsWith("data: ")) continue;
      const data = line.slice(6).trim();
      if (data === "[DONE]") return;
      try {
        const parsed = JSON.parse(data);
        if (parsed.error) throw new Error(parsed.error);
        if (parsed.token) yield { type: "token", token: parsed.token as string };
        if (parsed.conversation_id) {
          yield { type: "conversation", conversationId: parsed.conversation_id as string };
        }
        if (parsed.proposal) {
          yield { type: "proposal", proposal: parsed.proposal as CoachProposal };
        }
        if (isCoachChart(parsed.chart)) yield { type: "chart", chart: parsed.chart };
      } catch (e) {
        if (e instanceof SyntaxError) continue;
        throw e;
      }
    }
  }
}

/** @deprecated use streamChatEvents */
export async function* streamChat(
  message: string,
  history: ChatMessage[]
): AsyncGenerator<string> {
  for await (const event of streamChatEvents(message, history)) {
    if (event.type === "token") yield event.token;
  }
}

export async function getLatestCoachConversation(): Promise<CoachConversation | null> {
  return apiFetch<CoachConversation | null>("/chat/conversations/latest");
}

export async function archiveCoachConversation(conversationId: string): Promise<void> {
  return apiFetch<void>(`/chat/conversations/${conversationId}`, { method: "DELETE" });
}

export async function confirmCoachProposal(
  proposalId: string,
  candidateStart: string,
  task: TaskCreate,
): Promise<Task> {
  return apiFetch<Task>(`/chat/proposals/${proposalId}/confirm`, {
    method: "POST",
    body: JSON.stringify({ candidate_start: candidateStart, task }),
  });
}

export async function dismissCoachProposal(proposalId: string): Promise<void> {
  return apiFetch<void>(`/chat/proposals/${proposalId}/dismiss`, { method: "POST" });
}

// ── Group scheduling ─────────────────────────────────────────────────────────
// Mirrors backend/app/schemas/group.py. Membership is enforced server-side:
// a group the caller does not belong to answers 404 on every route.

export type GroupRole = "owner" | "admin" | "member";
export type GroupTaskStatus = "pending" | "success" | "failed";
export type GroupTaskPriority = "high" | "medium" | "low";

export interface Group {
  id: string;
  owner_id: string;
  name: string;
  invite_code: string;
  created_at: string;
  /** The signed-in user's role in this group. */
  role: GroupRole;
}

export interface GroupMember {
  user_id: string;
  role: GroupRole;
  joined_at: string;
  display_name: string | null;
  avatar_url?: string | null;
}

export interface GroupTask {
  id: string;
  group_id: string;
  created_by: string;
  assigned_to: string | null;
  assignee_name: string | null;
  assigned_to_ids: string[];
  assignees: {
    user_id: string;
    display_name: string | null;
    avatar_url?: string | null;
    outcome: "success" | "failed" | null;
    shared_progress?: GroupSharedProgress;
  }[];
  title: string;
  category: string;
  priority: GroupTaskPriority;
  status: GroupTaskStatus;
  /** ISO date, e.g. "2026-09-07". */
  due_date: string | null;
  /** ISO time, e.g. "14:00:00". */
  due_time: string | null;
  estimated_duration_minutes?: number | null;
  due_timezone_name?: string | null;
  created_at: string;
  updated_at: string;
}

export interface GroupDetail {
  group: Group;
  members: GroupMember[];
  /** Newest first. */
  tasks: GroupTask[];
}

export interface GroupTaskCreate {
  title: string;
  category?: string;
  priority?: GroupTaskPriority;
  due_date?: string | null;
  /** "HH:MM" or "HH:MM:SS". */
  due_time?: string | null;
  estimated_duration_minutes?: number | null;
  due_timezone_name?: string | null;
  assigned_to?: string | null;
  assigned_to_ids?: string[];
}

/** Send only the fields to change; an empty `assigned_to_ids` list unassigns everyone. */
export interface GroupTaskUpdate {
  title?: string;
  category?: string;
  priority?: GroupTaskPriority;
  status?: GroupTaskStatus;
  due_date?: string | null;
  due_time?: string | null;
  estimated_duration_minutes?: number | null;
  due_timezone_name?: string | null;
  assigned_to?: string | null;
  assigned_to_ids?: string[];
}

export type GroupSharedProgress = "planned" | "in_progress" | "needs_help" | null;

export interface GroupPersonalPlanInput {
  personal_task_id?: string;
  block_key?: string;
  search_days?: number;
  expected_source_updated_at?: string;
  planned_start: string;
  planned_duration_minutes: number;
  timezone_name: string;
  required_energy: number;
  required_focus: number;
  current_energy: number;
  current_focus: number;
}

export interface GroupPersonalPreview {
  prediction: {
    success_probability: number;
    predicted_failure_reason: string | null;
    personalization: PersonalizationSummary;
    recommended_actions: { code: string; title: string; detail: string }[];
  } | null;
  conflicts: string[];
  warnings: string[];
  candidates: {
    planned_start: string;
    success_probability: number | null;
    daily_planned_minutes: number;
    deadline_slack_minutes: number | null;
  }[];
  search_start: string | null;
  search_end: string | null;
  personal_task: Task | null;
}

export interface GroupPersonalContext {
  group_task: GroupTask;
  blocks: { task: Task; source_changed: boolean; finishes_after_deadline: boolean }[];
  planned_minutes: number;
  completed_minutes: number;
  partial_progress_minutes: number;
  remaining_minutes: number | null;
  can_share_completion: boolean;
  shared_outcome: "success" | "failed" | null;
}

export function getGroupPersonalContext(groupId: string, taskId: string): Promise<GroupPersonalContext> {
  return apiFetch(`/groups/${groupId}/tasks/${taskId}/personal-plans`);
}

export function getGroupPersonalReviews(): Promise<GroupPersonalContext[]> {
  return apiFetch("/groups/personal-review");
}

export function acknowledgeGroupSource(
  groupId: string, taskId: string, sourceVersion: string,
): Promise<GroupPersonalContext> {
  return apiFetch(`/groups/${groupId}/tasks/${taskId}/acknowledge-source`, {
    method: "POST", body: JSON.stringify({ expected_source_updated_at: sourceVersion }),
  });
}

export function shareGroupLinkedCompletion(groupId: string, taskId: string): Promise<GroupPersonalContext> {
  return apiFetch(`/groups/${groupId}/tasks/${taskId}/linked-completion`, {
    method: "POST", body: JSON.stringify({ confirmed: true }),
  });
}

export function shareGroupProgress(
  groupId: string, taskId: string, sharedProgress: GroupSharedProgress,
): Promise<GroupTask> {
  return apiFetch(`/groups/${groupId}/tasks/${taskId}/progress`, {
    method: "PATCH", body: JSON.stringify({ shared_progress: sharedProgress }),
  });
}

export function previewGroupPersonalPlan(
  groupId: string, taskId: string, input: GroupPersonalPlanInput,
): Promise<GroupPersonalPreview> {
  return apiFetch(`/groups/${groupId}/tasks/${taskId}/personal-preview`, {
    method: "POST", body: JSON.stringify(input),
  });
}

export function confirmGroupPersonalPlan(
  groupId: string, taskId: string, input: GroupPersonalPlanInput,
): Promise<Task> {
  return apiFetch(`/groups/${groupId}/tasks/${taskId}/personal-plan`, {
    method: "POST", body: JSON.stringify(input),
  });
}

export async function getGroups(): Promise<Group[]> {
  return apiFetch<Group[]>("/groups");
}

export async function createGroup(name: string): Promise<Group> {
  return apiFetch<Group>("/groups", {
    method: "POST",
    body: JSON.stringify({ name }),
  });
}

export async function joinGroup(inviteCode: string): Promise<Group> {
  return apiFetch<Group>("/groups/join", {
    method: "POST",
    body: JSON.stringify({ invite_code: inviteCode }),
  });
}

export async function getGroupDetail(groupId: string): Promise<GroupDetail> {
  const timezone = Intl.DateTimeFormat().resolvedOptions().timeZone || "UTC";
  const params = new URLSearchParams({ timezone });
  return apiFetch<GroupDetail>(`/groups/${groupId}?${params.toString()}`);
}

export async function logGroupTaskCompletion(
  groupId: string,
  taskId: string,
  outcome: "success" | "failed"
): Promise<GroupTask> {
  const timezone = Intl.DateTimeFormat().resolvedOptions().timeZone || "UTC";
  return apiFetch<GroupTask>(`/groups/${groupId}/tasks/${taskId}/completion`, {
    method: "POST",
    body: JSON.stringify({ outcome, timezone }),
  });
}

export async function deleteGroup(groupId: string): Promise<void> {
  return apiFetch<void>(`/groups/${groupId}`, { method: "DELETE" });
}

export async function leaveGroup(groupId: string): Promise<void> {
  return apiFetch<void>(`/groups/${groupId}/leave`, { method: "POST" });
}

/** Owner-only: promote a member to admin, or demote them back to member. */
export async function updateGroupMemberRole(
  groupId: string,
  userId: string,
  role: "admin" | "member"
): Promise<GroupMember> {
  return apiFetch<GroupMember>(`/groups/${groupId}/members/${userId}`, {
    method: "PATCH",
    body: JSON.stringify({ role }),
  });
}

export async function createGroupTask(
  groupId: string,
  input: GroupTaskCreate
): Promise<GroupTask> {
  return apiFetch<GroupTask>(`/groups/${groupId}/tasks`, {
    method: "POST",
    body: JSON.stringify(input),
  });
}

export async function updateGroupTask(
  groupId: string,
  taskId: string,
  update: GroupTaskUpdate
): Promise<GroupTask> {
  return apiFetch<GroupTask>(`/groups/${groupId}/tasks/${taskId}`, {
    method: "PATCH",
    body: JSON.stringify(update),
  });
}

export async function deleteGroupTask(groupId: string, taskId: string): Promise<void> {
  return apiFetch<void>(`/groups/${groupId}/tasks/${taskId}`, { method: "DELETE" });
}

export interface GroupAnnouncementReply {
  id: string;
  announcement_id: string;
  group_id: string;
  author_id: string;
  author_name: string | null;
  author_role: GroupRole | null;
  author_avatar_url?: string | null;
  body: string;
  created_at: string;
}

export interface GroupAnnouncement {
  id: string;
  group_id: string;
  author_id: string;
  author_name: string | null;
  author_role: GroupRole | null;
  author_avatar_url?: string | null;
  title: string;
  body: string;
  created_at: string;
  replies: GroupAnnouncementReply[];
}

export async function getGroupAnnouncements(
  groupId: string
): Promise<GroupAnnouncement[]> {
  return apiFetch<GroupAnnouncement[]>(`/groups/${groupId}/announcements`);
}

export async function createGroupAnnouncement(
  groupId: string,
  input: { title: string; body: string }
): Promise<GroupAnnouncement> {
  return apiFetch<GroupAnnouncement>(`/groups/${groupId}/announcements`, {
    method: "POST",
    body: JSON.stringify(input),
  });
}

export async function deleteGroupAnnouncement(groupId: string, announcementId: string): Promise<void> {
  return apiFetch<void>(`/groups/${groupId}/announcements/${announcementId}`, { method: "DELETE" });
}

export async function replyToGroupAnnouncement(
  groupId: string,
  announcementId: string,
  body: string
): Promise<GroupAnnouncementReply> {
  return apiFetch<GroupAnnouncementReply>(
    `/groups/${groupId}/announcements/${announcementId}/replies`,
    {
      method: "POST",
      body: JSON.stringify({ body }),
    }
  );
}

// ── Health ───────────────────────────────────────────────────────────────────

export async function getHealth(): Promise<{
  status: string;
  ml_models_loaded: boolean;
  supabase_configured: boolean;
}> {
  return fetch(`${API_URL}/health`).then((r) => r.json());
}


export async function exportAccount(): Promise<{ exported_at: string; scope: string; tasks: Task[]; executions: Execution[] }> {
  return apiFetch("/account/export");
}


export interface DurationRecommendation {
  available: boolean;
  recommended_minutes: number | null;
  sample_count: number;
  basis: "same_title" | "similar_category" | "insufficient_history";
  median_elapsed_minutes: number | null;
  lookback_days: number;
  reason: string | null;
}

export function getDurationRecommendation(
  title: string, category: string, plannedMinutes: number, excludeTaskId?: string,
): Promise<DurationRecommendation> {
  const params = new URLSearchParams({
    title: title.trim(), category, planned_minutes: String(plannedMinutes),
  });
  if (excludeTaskId) params.set("exclude_task_id", excludeTaskId);
  return apiFetch<DurationRecommendation>(`/analytics/duration-recommendation?${params}`);
}

// Decision support: model scores remain per work block; no team-wide probability.
export interface PlanChoiceBlock {
  planned_start: string;
  duration_minutes: number;
  local_date: string;
  local_time: string;
  success_probability: number | null;
  daily_minutes: number;
  deadline_slack_minutes: number | null;
  factors: { message: string; sample_count: number; direction: string }[];
  actions: { code: string; title: string; detail: string }[];
}
export interface PlanChoice {
  id: string;
  title: string;
  description: string;
  available: boolean;
  unavailable_reasons: string[];
  blocks: PlanChoiceBlock[];
  total_minutes: number;
}
export interface PlanComparison {
  id: string;
  task_title: string;
  timezone_name: string;
  options: PlanChoice[];
  warnings: string[];
  evidence: {
    history_samples: number;
    history_factors: { message: string; sample_count: number }[];
    duration: DurationRecommendation & {
      observed_lower_minutes: number | null;
      observed_upper_minutes: number | null;
      range_note: string;
    };
    progress_ratio: number | null;
    remaining_minutes: number;
    remaining_basis: string;
    continuation: boolean;
    note: string;
  };
}
export function comparePlanChoices(
  taskId: string,
  remainingMinutes?: number,
  expectedEnergy = 3,
  expectedFocus = 3,
): Promise<PlanComparison> {
  return apiFetch("/planning/compare", {
    method: "POST",
    body: JSON.stringify({
      task_id: taskId,
      remaining_minutes: remainingMinutes,
      expected_energy: expectedEnergy,
      expected_focus: expectedFocus,
    }),
  });
}
export function recordComparisonViewed(
  id: string,
): Promise<{ recorded: boolean }> {
  return apiFetch(`/planning/comparisons/${id}/viewed`, { method: "POST" });
}
export function applyPlanChoice(
  id: string,
  optionId: string,
): Promise<{ tasks: Task[]; message: string }> {
  return apiFetch(`/planning/comparisons/${id}/apply`, {
    method: "POST",
    body: JSON.stringify({ option_id: optionId, confirmed: true }),
  });
}
export interface PredictionEvaluation {
  by_model: {
    model_version: string;
    count: number;
    brier_score: number | null;
  }[];
  generated: number;
  shown: number;
  selected: number;
  evaluated: { count: number; brier_score: number | null };
  earlier: { count: number; brier_score: number | null };
  later: { count: number; brier_score: number | null };
  note: string;
  window: string;
}
export function getPredictionEvaluation(): Promise<PredictionEvaluation> {
  return apiFetch("/planning/evaluation");
}
export interface ForecastTask {
  task_id: string;
  title: string;
  status: "complete" | "at_risk" | "unknown" | "blocked" | "scheduled";
  reasons: string[];
  predecessor_ids: string[];
  blocked_by: string[];
  forecast_finish: string | null;
  remaining_minutes: number | null;
  assignee_ids: string[];
  downstream_count: number;
}
export interface ProjectForecast {
  tasks: ForecastTask[];
  dependencies: { task_id: string; predecessor_id: string }[];
  milestones: {
    id: string;
    title: string;
    due_date: string;
    task_ids: string[];
    completion_criteria: string;
    timezone_name?: string;
    status: string;
    forecast_finish: string | null;
    slack_minutes: number | null;
    missing_task_ids: string[];
  }[];
  workload: {
    user_id: string;
    name: string;
    minutes_per_day: number | null;
    available_until: string | null;
    remaining_minutes: number;
    has_unknown_work: boolean;
    capacity_minutes: number | null;
    spare_minutes: number | null;
  }[];
  suggestions: {
    task_id: string;
    title: string;
    reason: string;
    helper_ids: string[];
  }[];
  help_requests: {
    id: string;
    task_id: string;
    requester_id: string;
    helper_id: string;
    message: string;
    status: string;
  }[];
  assumptions: string[];
  generated_at: string;
  timezone_name: string;
}
export function getProjectForecast(groupId: string): Promise<ProjectForecast> {
  const timezone = Intl.DateTimeFormat().resolvedOptions().timeZone || "UTC";
  return apiFetch(
    `/groups/${groupId}/forecast?timezone_name=${encodeURIComponent(timezone)}`,
  );
}
export function setProjectDependency(
  groupId: string,
  taskId: string,
  predecessorId: string,
  remove = false,
) {
  return apiFetch(`/groups/${groupId}/dependencies`, {
    method: remove ? "DELETE" : "POST",
    body: JSON.stringify({ task_id: taskId, predecessor_id: predecessorId }),
  });
}
export function createProjectMilestone(
  groupId: string,
  input: {
    title: string;
    due_date: string;
    task_ids: string[];
    completion_criteria: string;
    timezone_name?: string;
  },
) {
  return apiFetch(`/groups/${groupId}/milestones`, {
    method: "POST",
    body: JSON.stringify(input),
  });
}
export function confirmProjectMilestone(groupId: string, id: string) {
  return apiFetch(`/groups/${groupId}/milestones/${id}/confirm`, {
    method: "POST",
  });
}
export function shareProjectCapacity(
  groupId: string,
  minutes: number | null,
  until: string | null,
) {
  return apiFetch(`/groups/${groupId}/my-capacity`, {
    method: "PATCH",
    body: JSON.stringify({ minutes_per_day: minutes, available_until: until }),
  });
}
export function shareRemainingWork(
  groupId: string,
  taskId: string,
  minutes: number | null,
) {
  return apiFetch(`/groups/${groupId}/tasks/${taskId}/my-remaining-work`, {
    method: "PATCH",
    body: JSON.stringify({ remaining_minutes: minutes }),
  });
}
export function requestProjectHelp(
  groupId: string,
  taskId: string,
  helperId: string,
  message: string,
) {
  return apiFetch(`/groups/${groupId}/help-requests`, {
    method: "POST",
    body: JSON.stringify({ task_id: taskId, helper_id: helperId, message }),
  });
}
export function replyProjectHelp(
  groupId: string,
  id: string,
  status: "accepted" | "declined",
) {
  return apiFetch(`/groups/${groupId}/help-requests/${id}`, {
    method: "PATCH",
    body: JSON.stringify({ status }),
  });
}

export function setProjectTimezone(groupId: string, timezoneName: string) {
  return apiFetch(`/groups/${groupId}/planning-timezone`, {
    method: "PATCH",
    body: JSON.stringify({ timezone_name: timezoneName }),
  });
}

export function editProjectMilestone(
  groupId: string,
  id: string,
  input: {
    title: string;
    due_date: string;
    task_ids: string[];
    completion_criteria: string;
    timezone_name: string;
  },
) {
  return apiFetch(`/groups/${groupId}/milestones/${id}`, {
    method: "PATCH",
    body: JSON.stringify(input),
  });
}
export function removeProjectMilestone(groupId: string, id: string) {
  return apiFetch(`/groups/${groupId}/milestones/${id}`, { method: "DELETE" });
}
