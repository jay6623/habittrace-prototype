# HabitTrace Supabase schemas

This directory contains SQL for two separate data boundaries.

## Files

| File | Target | Purpose |
|---|---|---|
| `schema.sql` | Primary application project | Profiles, tasks, executions, prediction cache, RLS, signup trigger, and indexes |
| `task_notes.sql` | Primary application project | Optional `tasks.notes` column for existing databases |
| `task_ai_sync_schema.sql` | Primary application project | Durable task-to-AI links and transactional snapshot delivery jobs |
| `execution_outcome_sync_schema.sql` | Primary application project | Measured execution outcomes, idempotent logging, and durable delivery jobs |
| `ai_outcome_delivery_schema.sql` | AI V2 project | Atomic versioned outcome/reason delivery and withdrawal of ineligible labels |
| `google_calendar_schema.sql` | Primary application project | Encrypted Google connection records and task-to-event links |
| `group_scheduling_schema.sql` | Primary application project | Groups, invite-code memberships, and shared group tasks |
| `group_announcements_schema.sql` | Primary application project | Group announcements and member replies |
| `group_task_completion_schema.sql` | Primary application project | Per-assignee group task completion |
| `group_personal_planning_schema.sql` | Primary application project | Shared duration/deadline timezone and private personal-plan links |
| `group_planning_extensions.sql` | Primary application project | Multiple private work blocks, source-change snapshots and opt-in shared progress |
| `profile_avatar.sql` | Primary application project | Optional `profiles.avatar_url` for Groups member photos |
| `ai_schema.sql` | AI V2 project | AI plan inputs, outcomes, confirmed reasons, model versions, predictions, time recommendations, constraints, triggers, indexes, and RLS |
| `verify_ai_schema.sql` | AI V2 project | Read-only post-deployment verification queries |

## Primary application schema

Run `schema.sql` in the Supabase SQL Editor for the project used by frontend authentication and the V1 FastAPI services.
Run `task_ai_sync_schema.sql` in that same primary project **before deploying
the server-owned task/AI linking code**. Do not run it in the AI project.
Run `google_calendar_schema.sql` in the same project when enabling Google Calendar.
Run `group_scheduling_schema.sql` in the same project to enable group scheduling. Its tables are backend-only: RLS is enabled with no browser policies, and the FastAPI service enforces group membership on every query.

### Private personal planning for group tasks

Before deploying the group prediction UI, apply `group_personal_planning_schema.sql`
to the **primary** project after `group_scheduling_schema.sql` and
`task_ai_sync_schema.sql`. Keep the existing `group_task_completion_schema.sql`
and execution-outcome migrations applied as described below.

Shared tasks gain optional `estimated_duration_minutes` and `due_timezone_name`.
Existing deadlines without a timezone retain the legacy viewer-timezone interpretation;
new group tasks record their creator's timezone. A date-only deadline means the
end of that day for personal planning.

Before deploying the extended group planning UI, apply
`group_planning_extensions.sql` **after** `group_personal_planning_schema.sql`
and `group_task_completion_schema.sql` in the primary project. This upgrade
preserves existing links as the initial block, replaces user/source uniqueness
with user/source/block-key uniqueness, and adds private source snapshots and
an optional shared status. Apply migrations in this order; do not reapply the
older personal-planning migration after the extension.

Assigned members use **My prediction & plan** in Groups to:

- Search 1, 7, 14 (default), or 31 days starting at the chosen work date, stopping
  at the group deadline. Slots start every 30 minutes during 08:00–22:00. Up to
  three alternatives favor different days and show estimated score, scheduled
  busy minutes including the block, and slack after finishing. Busy intervals
  are clipped to the day and merged. Expected energy/focus are held constant
  during comparison; users can change them and review again. For deadlines more
  than 31 days away, choose a later work date to search the next window.
- Recheck and move a pending block, with its original schedule displayed before
  confirmation. The edited block is excluded from its own conflict context.
  Finished blocks and running timers cannot be rescheduled through this API.
  Confirmation rechecks the group version, deadline, conflicts, and pending status.
- Split a long task by choosing a smaller block duration, saving it, and using
  **Plan another block** for the rest, including other dates. Allocation totals
  and unallocated estimated minutes are shown. Each block is reviewed and saved
  separately with a stable retry key; this is not a batch auto-scheduler.
- Review a changed deadline/estimate. Existing plans with no source snapshot
  also require a first review. Acknowledge only after pending blocks fit the new
  deadline. Acknowledgment updates pending AI deadline metadata without moving
  the schedule; historical execution inputs stay intact.
- Explicitly share completion after recorded blocks cover the shared estimate
  and no blocks remain pending (without an estimate, at least one successful
  block is required). This only updates the caller's shared assignment outcome.
  It does not create an execution, duplicate XP, or publish private inputs.
  Sharing may be confirmed after the deadline; it is not evidence of on-time
  completion. Normal group completion remains available separately.
- Select **Plan confirmed**, **In progress**, or **Needs help** in the shared task
  row, or clear it with **Not shared**. No status is published automatically.

A private dashboard banner checks for source changes / completion follow-up on
load, after data writes, and when returning to the tab. It is not a push service.
Personal schedules, scores, and energy/focus inputs remain private. Google
Calendar busy lookup follows pages (up to 5,000 events); incomplete lookup is
reported as a warning. An unavailable model still permits availability-only
suggestions and explicit confirmation.

Private API routes under `/groups/{group_id}/tasks/{task_id}`:

| Method | Suffix | Purpose |
|---|---|---|
| GET | `personal-plans` | Own block list, allocation and source-change status |
| POST | `personal-preview` | Read-only prediction / alternatives; `personal_task_id` selects an existing pending block |
| POST | `personal-plan` | Explicit create/update; `block_key` makes creation retries idempotent |
| POST | `acknowledge-source` | Review with `expected_source_updated_at` |
| POST | `linked-completion` | Publish caller's completion with `confirmed: true` |
| PATCH | `progress` | Publish or clear caller's `shared_progress` only |

`GET /groups/personal-review` returns the signed-in assignee's private follow-up
items. Private responses use `Cache-Control: no-store`. Every route checks current
membership and assignment. Group responses never contain linked personal plans
or predictions. Existing task-to-AI delivery and execution tracking still handle
each block. Group/task deletion clears links and preserves personal history.
The basic link-validation trigger also applies to new split blocks, including
direct browser inserts. Group tables retain RLS without browser write policies.

Verify the original and upgrade migrations with isolated PostgreSQL (no production credentials):

```bash
node supabase/tests/group_personal_planning.test.mjs /path/to/pglite/dist/index.js
node supabase/tests/group_planning_extensions.test.mjs /path/to/pglite/dist/index.js
```

The schema manages:

- `profiles`, linked one-to-one with `auth.users`
- `tasks`, scoped by `user_id`
- `executions`, including nullable end/status fields for an active run
- `predictions`, used as an optional V1 result cache
- RLS ownership policies using `auth.uid()`
- A signup trigger that creates a profile from Auth metadata
- Date and user query indexes
- `idx_executions_one_active_per_task`, a partial unique index that prevents two open executions for one task
- backend-only `calendar_connections` and `calendar_event_links` tables when the optional Calendar schema is applied

The FastAPI backend uses a service-role client, so it must still apply the verified JWT user's UUID explicitly on every query. RLS is defense in depth and protects direct browser access; it does not replace backend ownership filters.

## Task-to-AI delivery

Task inserts and planning edits atomically capture an immutable payload in the
primary project's backend-only `task_ai_sync_jobs` table. Each job has a stable
UUID that becomes the AI plan ID. Edits reference the previous UUID; retries
deliver parents first and reuse IDs rather than create duplicate inputs.
Schedule context and the snapshot timestamp are captured during the task write,
not recalculated after a delayed retry. Effort requirements are not copied into
the user's optional current-energy/current-focus observations.

The backend attempts delivery after writes and when reading individual tasks.
`GET /tasks` retries up to three pending tasks and stops at the first failure.
`POST /tasks/{task_id}/ai-plan` explicitly retries delivery. There is no background
worker: jobs for inactive users wait for a read or explicit retry. A request
processes at most 100 revisions of one task. AI downtime leaves the primary task
saved with `ai_sync_status=pending`; API responses expose `ai_plan_input_id` only
after delivery is acknowledged. Links are shared across devices and sign-outs.

Existing browser-only links are not imported or trusted. Existing task rows stay
`unlinked` until edited or explicitly linked while pending. A legacy completed
task cannot be linked through the retry endpoint, preventing retrospective
outcomes from silently manufacturing earlier planning inputs. Historical AI rows
are preserved. Outcome delivery requires the two additional migrations below.

Verification after migration (read-only):

```sql
select ai_sync_status, count(*) from public.tasks group by ai_sync_status;
select status, count(*) from public.task_ai_sync_jobs group by status;
select t.id from public.tasks t
left join public.task_ai_sync_jobs j on j.id = t.ai_plan_input_id
where t.ai_plan_input_id is not null and j.id is null;
```

The last query should return no rows. Isolated PostgreSQL regression checks are
available at `supabase/tests/task_ai_sync.test.mjs`; run with Node and a local
PGlite installation path as its argument. They use no production credentials.

## Execution outcomes and failure reasons

Apply migrations before deploying the updated execution API and frontend:

1. **Primary project:** `schema.sql` → `task_ai_sync_schema.sql` →
   `execution_outcome_sync_schema.sql`.
2. **AI project:** `ai_schema.sql` → `ai_outcome_delivery_schema.sql`.

These migrations do not infer progress or backfill historical execution rows.
New partial results require an explicit completion ratio; completed results use
1, and abandoned/not-started results use 0. Not-started results contain no actual
timestamps or interruption events. Missing outcomes and open timers never create
failure labels. Unknown legacy failure progress remains unknown. Active minutes
are nullable; elapsed wall time is not silently presented as focused work time.

The primary execution transaction also updates the task status and captures an
immutable outcome delivery job. Execution records retain the AI plan ID captured
at their start even if the task is edited later. Manual-log requests carry a
user-scoped idempotency key; retries return the original execution. The current
frontend uses the task UUID as that key and uses the revision endpoint to correct
an already-recorded result.

AI delivery uses a backend-only RPC to update the result and its confirmed reason
in one transaction. A monotonically increasing revision and plan lock prevent old
retries from overwriting newer corrections. Corrections to success remove old
failure reasons. Inputs captured after execution began, or after the scheduled
start of a not-started plan, are excluded from learning. A correction that makes
an existing label ineligible withdraws that label; a retained delivery version
prevents delayed requests from resurrecting it. Primary user records remain.

Delivery runs after writes, on execution-list reads (including Today’s active
timer query), and via `POST /executions/{execution_id}/ai-outcome`. Reads retry at
most three pending executions and stop on an outage; each execution processes at
most 100 queued revisions. There is no background worker or offline client write
queue. A failed primary request still requires a user retry; a successful primary
save survives an AI outage without relying on another browser request.

`ai_outcome_sync_status` is `unlinked`, `pending`, `synced`, or `ineligible`.
Read-only primary checks:

```sql
select ai_outcome_sync_status, count(*) from public.executions group by 1;
select status, count(*) from public.execution_ai_sync_jobs group by 1;
select e.id from public.executions e
left join public.execution_ai_sync_jobs j on j.id = e.ai_outcome_job_id
where e.ai_outcome_job_id is not null and j.id is null;
```

The last query should return no rows. PostgreSQL regression checks are in
`supabase/tests/execution_outcome_sync.test.mjs`.

### Optional actual times (`execution_optional_times.sql`)

Primary project, after `execution_outcome_sync_schema.sql`. It replaces only the
two execution trigger functions; no tables, columns, indexes or rows change, and
it can be re-run. Finished outcomes other than `not_started` may now omit actual
times, so a plan can be logged without a timer and without inventing timestamps:

| Stored times | Meaning |
|---|---|
| both null | Unknown. For Completed, the UI shows the scheduled end as a labelled fallback. |
| end only | User-reported finish time; no observed start. Not sent to the AI project. |
| start only | Legacy timer start whose finish was not reported. |
| both | Timer measurement or manually entered range (existing checks apply). |

`active_minutes` and `interruption_count` null mean unknown (not reported); 0 means
a reported zero. Not-started outcomes always store 0 for both. Historical values
are never rewritten. A failure reason is optional (null = not given). Analytics
and Coach averages use only reported counts and complete start/end ranges. AI
model features never use actual times or interruptions; labels come from
`outcome_status`, `completion_ratio` and reasons.

The AI project needs `ai_outcome_nullable_interruptions.sql` (after
`ai_schema.sql` and `ai_outcome_delivery_schema.sql`) so a null count can be
delivered; without it those deliveries fail and stay `pending` until it is applied.

Deploy order (back up both projects first):
1. AI project: `ai_outcome_nullable_interruptions.sql`.
2. Primary project: `execution_optional_times.sql`.
3. Backend, then frontend.

Both migrations only relax constraints, so the currently deployed backend and
frontend keep working after steps 1–2. Read-only pre-check on the primary project:
`select is_nullable from information_schema.columns where table_schema='public'
and table_name='executions' and column_name='interruption_count';` must return
`YES` (it is nullable in `schema.sql`); if not, stop and review.

Rollback: redeploy the previous frontend and backend, then re-run
`execution_outcome_sync_schema.sql` on the primary project (rows without times
stay readable but reject further edits until times are supplied). Leave the AI
migration in place: `set not null` fails while any count is null, and nulls must
not be rewritten as 0. Run
`node supabase/tests/execution_optional_times.test.mjs <pglite dist/index.js>`.

## AI V2 schema

Run `ai_schema.sql` against the isolated AI project. It creates or aligns these tables:

- `ai_plan_inputs`
- `ai_plan_outcomes`
- `ai_failure_reason_definitions`
- `ai_outcome_failure_reasons`
- `ai_model_versions`
- `ai_success_predictions`
- `ai_failure_predictions`
- `ai_time_recommendations`
- `ai_time_candidates`
- `ai_daily_schedules`

The script enables RLS but intentionally creates no browser-access policies. AI V2 access goes through FastAPI and its backend-only service-role client.

## Deployment procedure

1. Back up an existing Supabase database.
2. Open the SQL Editor in the correct project.
3. Run the complete schema file in one operation.
4. Do not ignore transaction or constraint errors; inspect existing rows that violate the current contract.
5. For AI V2, run `verify_ai_schema.sql` and review every result before connecting production traffic.

`CREATE TABLE IF NOT EXISTS` cannot repair every arbitrary old or partial table definition. Treat future changes as versioned migrations and verify existing environments explicitly.

## Backend environment

Primary project credentials belong in `backend/.env`:

```dotenv
SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co
SUPABASE_SERVICE_KEY=your-primary-service-role-secret
SUPABASE_ANON_KEY=your-primary-anon-key
```

AI V2 credentials also remain backend-only:

```dotenv
AI_SUPABASE_URL=https://YOUR_AI_PROJECT_REF.supabase.co
AI_SUPABASE_SERVICE_ROLE_KEY=your-ai-service-role-secret
```

Never place either service-role key in a frontend `.env.local`, a `NEXT_PUBLIC_` variable, browser code, fixtures, logs, or source control.

## Current status model

Primary V1 task and execution rows use `pending`, `success`, and `failed`. An active execution has `actual_end_time = null` and `task_status = null` until completion.

AI V2 outcomes use `not_started`, `partial`, `completed`, and `abandoned`. The frontend maps mobile choices to both models without changing the primary table contract.

## Planning decisions and project forecasts

Apply `planning_intelligence_schema.sql` to the PRIMARY DB after
`group_planning_extensions.sql`, `task_ai_sync_schema.sql`, and
`execution_outcome_sync_schema.sql`, before deploying the new UI.

- Plans → task menu → **Compare plans & next steps** compares keeping, moving, buffering, or splitting the full work scope. Confirmation applies the server-created option atomically; retries return the same result. Comparisons expire after 15 minutes. Changed inputs, results, deadlines and conflicts require a new comparison. Recorded outcomes are preserved; remaining attempts use a private continuation link.
- Outcome recording accepts optional partial progress, actual minutes and actual start. Unknown times remain unknown. Comparable-duration ranges describe observations, not confidence intervals.
- Groups → **Project** connects predecessor tasks, creates/edits/removes milestones, and requires an owner/admin to confirm completion criteria. Cycles and cross-group edges are rejected.
- Shared daily availability and remaining estimates are optional. Project forecasts read shared group data only, never personal calendars, scores or energy. Daily capacity uses the project's shared timezone and 08:00–22:00 calendar days, including weekends. Missing inputs remain unknown. Estimates apply per unfinished assignee unless overridden by that assignee. Help requests record discussion agreements without automatically changing assignments.
- Insights displays private exposure/selection/result counts and Brier error, including chronological cohorts and model versions. Only exact applied snapshot matches with known post-selection actual starts count. Missing outcomes are excluded; partial means the block was not fully completed. These observational metrics do not establish causal benefit.

Private comparison tables and the atomic apply RPC are backend-only.
Verify without production credentials:

```bash
node supabase/tests/planning_intelligence.test.mjs /path/to/pglite/dist/index.js
```

### Project tab: database setup required

If Groups → Project reports a database update is required, apply
`planning_intelligence_schema.sql` in the **primary** Supabase SQL Editor after
the prerequisites above. Repeated retries cannot create missing database objects.
The API returns `503 project_setup_required` for missing project tables/columns;
network outages and other database errors remain distinct.

Read-only verification in that SQL Editor (no user records are returned):

```sql
select planning_timezone_name from public.groups limit 0;
select shared_minutes_per_day, capacity_until from public.group_members limit 0;
select shared_remaining_minutes, remaining_updated_at from public.group_task_assignees limit 0;
select group_id from public.group_task_dependencies limit 0;
select group_id from public.group_project_milestones limit 0;
select group_id from public.group_help_requests limit 0;
```

If SQL succeeds but the API still reports missing objects, reload the PostgREST
schema cache with `notify pgrst, 'reload schema';`, then use **Check again**.
Groups tasks and announcements remain accessible while project setup is incomplete.

Announcement deletion needs no new migration: owners/admins can delete through
`DELETE /groups/{group_id}/announcements/{announcement_id}`. The existing
`group_announcements_schema.sql` foreign key deletes that announcement's replies
in the same transaction. Ordinary members cannot delete announcements.
