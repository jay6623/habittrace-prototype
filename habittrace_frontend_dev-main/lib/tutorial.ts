/** Interactive first-run / replayable tour stored in Supabase Auth user_metadata. */

export const TUTORIAL_VERSION = 2;
export const OPEN_TUTORIAL_EVENT = "habittrace:open-tutorial";

export type TutorialState = {
  completed: boolean;
  version: number;
  completed_at?: string;
};

export function readTutorialState(
  metadata: Record<string, unknown> = {},
): TutorialState {
  const raw = metadata.tutorial;
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) {
    return { completed: false, version: 0 };
  }
  const data = raw as Record<string, unknown>;
  return {
    completed: data.completed === true,
    version: typeof data.version === "number" ? data.version : 0,
    completed_at:
      typeof data.completed_at === "string" ? data.completed_at : undefined,
  };
}

/** True when the user still needs the current tutorial (never finished or outdated version). */
export function shouldOfferTutorial(
  metadata: Record<string, unknown> = {},
): boolean {
  const state = readTutorialState(metadata);
  return !state.completed || state.version < TUTORIAL_VERSION;
}

export function openTutorial() {
  if (typeof window !== "undefined") {
    window.dispatchEvent(new Event(OPEN_TUTORIAL_EVENT));
  }
}

export type TutorialPlacement = "auto" | "top" | "bottom" | "left" | "right";

export type TutorialStep = {
  id: string;
  title: string;
  body: string;
  /** Navigate here before highlighting (optional for intro/outro). */
  route?: string;
  /** Matches `[data-tutorial="..."]` on a visible element. */
  target?: string;
  placement?: TutorialPlacement;
  /** Shown under the body — what to try on this screen. */
  action?: string;
};

export const TUTORIAL_STEPS: TutorialStep[] = [
  {
    id: "welcome",
    title: "Welcome to HabitTrace",
    body: "This short walkthrough moves you through the real app. You’ll visit each core area with a pointer on the controls that matter.",
    action: "Press Next to begin on Today.",
  },
  {
    id: "today",
    title: "Today — your home base",
    body: "Each day starts here: see what’s next, add a plan, and log how it went. Honest outcomes (including misses) power Insights later.",
    route: "/dashboard",
    target: "nav-today",
    placement: "right",
    action: "Try the highlighted Today tab, or press Next.",
  },
  {
    id: "today-add",
    title: "Add a plan",
    body: "Use Add plan / Quick Add to schedule a timed block. Pick a time, duration, and category — keep the first one small.",
    route: "/dashboard",
    target: "today-add-plan",
    placement: "bottom",
    action: "You can open Add plan now to try it, then press Next.",
  },
  {
    id: "plans",
    title: "Plans — manage your work",
    body: "Plans is where you browse the list, find a free slot, generate a draft day, and catch up on unlogged items.",
    route: "/dashboard/habits",
    target: "nav-plans",
    placement: "right",
    action: "Open Plans with the pointer, or press Next.",
  },
  {
    id: "plan-tabs",
    title: "Plan views & Unlogged",
    body: "List, Find a time, and Generate day switch how you plan. Unlogged (right) collects finished or past items that still need an outcome — the badge shows how many need attention.",
    route: "/dashboard/habits",
    target: "plan-tabs",
    placement: "bottom",
    action: "Try a tab or open Unlogged, then press Next.",
  },
  {
    id: "calendar",
    title: "Calendar — see the week and month",
    body: "Calendar shows plans on a grid. Click any day to open every plan for that date, or add a new one.",
    route: "/dashboard/calendar",
    target: "nav-calendar",
    placement: "right",
    action: "Visit Calendar, click a day if you like, then Next.",
  },
  {
    id: "insights",
    title: "Insights — what works for you",
    body: "After a few logged outcomes, Insights shows success trends, category performance, and how day load affects follow-through.",
    route: "/dashboard/analytics",
    target: "insights-page",
    placement: "bottom",
    action: "Scroll the charts if you want, then press Next.",
  },
  {
    id: "groups",
    title: "Groups — shared work, private calendars",
    body: "Create or join a group for shared tasks and forecasts. Your personal calendar and AI scores stay private unless you opt in to share progress.",
    route: "/dashboard/group",
    target: "nav-groups",
    placement: "right",
    action: "Glance at Groups, then Next.",
  },
  {
    id: "coach",
    title: "Ask coach",
    body: "The coach button stays available on every dashboard screen. Ask about your patterns or request planning options — you confirm before anything is saved.",
    target: "ask-coach",
    placement: "left",
    action: "You can open Ask coach to peek, then press Next.",
  },
  {
    id: "levels",
    title: "Levels — progress from honesty",
    body: "Logging outcomes earns XP and badges. Partial work and honest “not started” logs count — the system rewards good data, not fake streaks.",
    route: "/dashboard/levels",
    target: "levels-page",
    placement: "bottom",
    action: "Check Levels, then Next.",
  },
  {
    id: "settings",
    title: "Settings & replay",
    body: "Set your name, default duration, and daily availability here. You can replay this tour anytime from the Tutorial section.",
    route: "/dashboard/settings",
    target: "settings-tutorial",
    placement: "top",
    action: "This is also where Replay tutorial lives.",
  },
  {
    id: "ready",
    title: "You’re ready",
    body: "Add one small plan on Today, then log the outcome when you’re done. Come back to Insights after a few days to see your patterns.",
    route: "/dashboard",
    action: "Press Finish to close the tour.",
  },
];

export function navTutorialId(href: string): string {
  if (href === "/dashboard") return "nav-today";
  if (href.includes("/habits") || href.includes("/scheduler")) return "nav-plans";
  if (href.includes("/calendar")) return "nav-calendar";
  if (href.includes("/group")) return "nav-groups";
  if (href.includes("/analytics")) return "nav-insights";
  if (href.includes("/levels")) return "nav-levels";
  if (href.includes("/settings") || href.includes("/integrations"))
    return "nav-settings";
  return "nav-other";
}

export function findTutorialTarget(id: string): HTMLElement | null {
  const nodes = Array.from(
    document.querySelectorAll<HTMLElement>(`[data-tutorial="${id}"]`),
  );
  const visible = nodes.find((node) => {
    const style = window.getComputedStyle(node);
    if (style.display === "none" || style.visibility === "hidden") return false;
    const rect = node.getBoundingClientRect();
    return rect.width > 2 && rect.height > 2;
  });
  return visible ?? null;
}
