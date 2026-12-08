/**
 * Editable content for the public HabitTrace website (/about).
 *
 * Everything a non-developer may need to change lives in this file: copy,
 * team members, screenshots, the demo video and resource links.
 *
 * Accuracy rules for this file:
 * - Describe only behavior that exists in the application today.
 * - Do not state AI accuracy figures or name a production AI provider.
 * - Leave `href`, `src` and `embedUrl` as `null` until the real value is
 *   verified. A `null` value renders as a labelled placeholder, never as a link.
 */

// ── Types ──────────────────────────────────────────────────────────────

export interface NavItem {
  label: string;
  href: string;
}

export interface LoopStep {
  title: string;
  summary: string;
  detail: string;
}

export interface Feature {
  id: string;
  title: string;
  group: string;
  location: string;
  tryIt: string;
  /** One sentence for the overview grid. */
  summary: string;
  /** Longer description for the features page. */
  description: string;
  points: string[];
  /** Short qualifier shown next to the title, e.g. "Experimental". */
  qualifier?: string;
  /** Shown on the /about overview grid. */
  highlight?: boolean;
}

export interface ComparisonRow {
  topic: string;
  calendar: string;
  habittrace: string;
}

export interface TechItem {
  layer: string;
  name: string;
  detail: string;
}

export interface ArchitectureNode {
  name: string;
  role: string;
}

export interface MarketingImage {
  /** Public asset path, e.g. "/marketing/today-desktop.png". */
  src: string;
  width: number;
  height: number;
}

export interface Screenshot {
  id: string;
  title: string;
  /** What the final screenshot must show. Also used as its alt text. */
  description: string;
  shape: "desktop" | "mobile";
  /** `null` until an approved screenshot is added to public/marketing/. */
  image: MarketingImage | null;
}

export interface ContactLink {
  label: string;
  href: string;
}

export interface TeamMember {
  name: string;
  role: string;
  contributions: string[];
  biography?: string[];
  /** Contact email approved by the member for public display. */
  email?: string;
  /** `null` until an approved photograph is added to public/marketing/. */
  photo: MarketingImage | null;
  /** Only links the member has approved for publication. */
  links: ContactLink[];
}

export interface Resource {
  title: string;
  description: string;
  /** `null` until the URL is verified. Renders as "Pending" instead of a link. */
  href: string | null;
  external?: boolean;
}

// ── Site ───────────────────────────────────────────────────────────────

export const site = {
  name: "HabitTrace",
  tagline: "Plan smarter. Understand your habits.",
  description:
    "HabitTrace is a planning app that records how your plans actually turn out, shows the patterns behind them, and uses that history to help you plan the next one.",
  affiliation: "University of Utah Computer Science Capstone",
  /**
   * While true, every page shows a review banner and asks search engines not
   * to index it. Set to false only after team details, screenshots, demo
   * links and the assignment requirements have been verified.
   */
  inReview: true,
  launchHref: "/login",
  signupHref: "/signup",
};

export const navigation: NavItem[] = [
  { label: "Overview", href: "/about" },
  { label: "Features", href: "/about/features" },
  { label: "Tutorial", href: "/about/tutorial" },
  { label: "Team", href: "/about/team" },
  { label: "Demo", href: "/about/demo" },
];

// ── Overview page ──────────────────────────────────────────────────────

export const hero = {
  headline: "Plan smarter. Understand your habits.",
  body: "Most planners stop once a task is on the calendar. HabitTrace keeps going: it records what actually happened, shows the patterns in your follow-through, and uses them to help you make the next plan a more realistic one.",
};

export const abstract = {
  heading: "A planner that learns from what actually happened",
  paragraphs: [
    "Calendars and task lists are good at recording intentions. They say very little about whether a plan was realistic, why it slipped, or what to change next time.",
    "HabitTrace treats every plan as something to learn from. You plan a task and record the outcome, including the reason when it does not go to plan. The app turns that history into personal insights, experimental success estimates, and an AI coach that can suggest changes to your schedule.",
    "The project is built by a student team as a University of Utah Computer Science Capstone, and runs as a web application that can be installed on a phone.",
  ],
};

export const valuePoints = [
  {
    title: "See how plans really go",
    body: "Every plan ends with an outcome: completed, partially done, or not completed, with a reason when it falls short.",
  },
  {
    title: "Find your own patterns",
    body: "Insights are drawn from your history, so you can see which kinds of plans, times and durations tend to work for you.",
  },
  {
    title: "Plan the next one better",
    body: "Time suggestions, estimates and the coach all use that history when you schedule what comes next.",
  },
];

export const loopSteps: LoopStep[] = [
  {
    title: "Plan",
    summary: "Add a task with a time and duration.",
    detail:
      "Create plans in a few seconds with Quick Add, or use the scheduler to find a time that fits your planning hours without conflicts.",
  },
  {
    title: "Track outcomes",
    summary: "Record what actually happened.",
    detail:
      "Work on your plan and log the result when you finish or stop. Partial and missed plans capture a reason, so the record explains itself later.",
  },
  {
    title: "Understand patterns",
    summary: "See trends in your follow-through.",
    detail:
      "Insights summarize completion trends and the most common reasons plans fall short, based on your own recorded history.",
  },
  {
    title: "Improve planning",
    summary: "Use your history for the next plan.",
    detail:
      "Estimates, time suggestions and the AI coach draw on what you have logged, so new plans start from evidence rather than optimism.",
  },
];

// ── Features ───────────────────────────────────────────────────────────

export const featureGroups = [
  {
    "id": "planning",
    "title": "Plan your day",
    "description": "Create work, explore times and organize your calendar."
  },
  {
    "id": "progress",
    "title": "Track and improve",
    "description": "Record honest outcomes and learn from your progress."
  },
  {
    "id": "ai",
    "title": "AI guidance",
    "description": "Review estimates, alternatives and coach proposals."
  },
  {
    "id": "team",
    "title": "Work with a team",
    "description": "Coordinate shared tasks while keeping personal details private."
  },
  {
    "id": "access",
    "title": "Account and access",
    "description": "Manage your profile, connections, mobile app and records."
  }
];

export const features: Feature[] = [
  {
    "id": "today",
    "group": "planning",
    "title": "Today at a glance",
    "summary": "See today’s timeline, your next plan, remaining work and unlogged outcomes.",
    "description": "Today brings your day into one view so you can decide what to do next and record what actually happened.",
    "location": "Today · desktop sidebar or phone bottom navigation",
    "tryIt": "Open Today, add a small plan, then return to its card when you are ready to record the outcome.",
    "points": [
      "Review your next plan and the day’s timeline.",
      "Check completed and remaining plans, planned time, and items that still need an outcome.",
      "Use Add plan on desktop or Quick Add on phone; open Outcome or Log outcome from a plan.",
      "Review the experimental planning outlook when predictions are available, or open Ask coach."
    ]
  },
  {
    "id": "planning",
    "group": "planning",
    "title": "Create, organize and edit plans",
    "summary": "Quick Add, notes, categories, priorities and filters keep your plans manageable.",
    "description": "A plan describes what you intend to do, when you will do it, and how much time it needs. Manage plans individually without having to generate an entire day.",
    "location": "Today → Add plan / Quick Add · Plans → List",
    "tryIt": "Enter a title, date, time and duration. Save the plan, then use its menu to edit, compare alternatives or delete it.",
    "points": [
      "Set a title, optional notes, category, date, start time, duration, importance, energy and focus.",
      "Use duration presets or a custom length; review history-based duration suggestions when enough completed records are available.",
      "Filter the list by status, category and priority; use the search bar to find plans by title or category.",
      "Review overlap warnings when adding a plan and change its schedule or details later.",
      "Open a plan’s menu for outcome recording, Find time, Compare plans & next steps, and deletion."
    ],
    "highlight": true
  },
  {
    "id": "calendar",
    "group": "planning",
    "title": "Calendar and date-based planning",
    "summary": "Browse your plans by date and edit them directly from the calendar.",
    "description": "Calendar connects your day-to-day tasks to a wider view. Selecting a date opens its plans so you can review the day or add work in context.",
    "location": "Calendar · phone: Calendar in bottom navigation",
    "tryIt": "Select a date, open a plan and edit its details or scheduled time.",
    "points": [
      "Browse the desktop month grid and the phone month or week view.",
      "Select a date to inspect its plans and scheduled time ranges.",
      "Filter by category and priority to focus on relevant work.",
      "Add a plan for the selected date or edit an existing plan in place."
    ]
  },
  {
    "id": "time-finder",
    "group": "planning",
    "title": "Find a time before saving a plan",
    "summary": "Enter a new plan’s conditions and preview recommended times without creating it first.",
    "description": "Find a time works for both new and existing plans. New plan mode checks availability and compares possible times before you commit anything to your schedule.",
    "location": "Plans → Find a time → New plan or Existing plan",
    "tryIt": "Enter the title, category, duration, importance, energy and focus. Choose a date and availability window, select Find recommended times, then add the plan at your selected time.",
    "points": [
      "Preview a new plan even when your schedule has no saved tasks.",
      "Use daily availability, 15-minute candidate intervals and a 15-minute buffer around existing work.",
      "New-plan previews check saved plans, overnight work and connected Google Calendar events; a warning explains when external events cannot be checked.",
      "Compare up to eight experimental AI-ranked choices, personalized from prior outcomes when available.",
      "If AI ranking is unavailable, use the available times shown in time order.",
      "Selecting a new-plan candidate does not save it. Add plan at selected time rechecks availability before creating it.",
      "Switch to Existing plan to move a saved pending task; choosing a time there applies the move."
    ],
    "qualifier": "Experimental ranking"
  },
  {
    "id": "daily-schedule",
    "group": "planning",
    "title": "Generate a day, then review it",
    "summary": "Place several tasks into a draft schedule with breaks and existing commitments in mind.",
    "description": "Generate day helps arrange a set of tasks together instead of placing them one at a time. You remain in control of the draft before it becomes real plans.",
    "location": "Plans → Generate day",
    "tryIt": "Choose a date and daily window, enter the tasks you want to place, generate the draft, adjust it and confirm when ready.",
    "points": [
      "Enter multiple task titles, durations, categories and planning conditions.",
      "Respect the requested window, minimum buffers, existing tasks and connected calendar busy time.",
      "Review suggested times and experimental completion estimates for scheduled items.",
      "Adjust draft times and review tasks that could not fit.",
      "Confirm the draft to add its scheduled tasks; generating a draft alone does not add them."
    ]
  },
  {
    "id": "outcomes",
    "group": "progress",
    "title": "Record and correct outcomes",
    "summary": "Track completed, partial, unfinished and not-started work, with optional actual details.",
    "description": "Record an outcome after you finish or stop working. You do not need to run a timer or provide exact timestamps to keep an honest record.",
    "location": "Today → Outcome / Log outcome · Plans → Unlogged",
    "tryIt": "Choose Completed or Not completed, add relevant details, and press Submit. For unfinished work, record progress or indicate that you did not start.",
    "points": [
      "Record completed work, partial progress, unfinished attempts or that you did not start.",
      "Optionally report minutes spent, actual start/end information and interruptions; unknown details remain unreported.",
      "Choose an optional failure reason, such as low energy, interruptions, too much scheduled or underestimated time.",
      "Use Unlogged to review past plans missing an outcome.",
      "Correct a recorded outcome or its details later rather than leaving an inaccurate history."
    ],
    "highlight": true
  },
  {
    "id": "insights",
    "group": "progress",
    "title": "Insights, category performance and workload",
    "summary": "Understand completion trends, common obstacles and how your daily load affects results.",
    "description": "Insights summarizes your own recorded plans and outcomes. It turns the history into patterns to review and small changes to test in future planning.",
    "location": "Insights · phone: More → Insights",
    "tryIt": "Choose Week, Month or 3 months. Compare your categories and workload, then test a different time or duration for your next plan.",
    "points": [
      "Switch between weekly, monthly and three-month reporting windows.",
      "Review completion metrics, planned versus completed minutes, and success trends over time.",
      "Explore performance by time of day, failure reasons and categories that need attention.",
      "Use the category performance table to compare results across types of work.",
      "Inspect schedule-load analysis and suggestions for days that may be too full.",
      "Read personalized patterns, changes from earlier periods and suggested next experiments.",
      "New accounts may show empty charts or an early signal until enough outcomes are recorded."
    ],
    "highlight": true
  },
  {
    "id": "levels",
    "group": "progress",
    "title": "XP, levels, streaks and achievements",
    "summary": "See progress through experience points, achievements and milestone tiers.",
    "description": "Levels rewards keeping useful records and following through. Both progress and honest reporting contribute, so a missed plan is still worth recording.",
    "location": "Levels · phone: More → Levels",
    "tryIt": "Record an outcome, then open Levels to see recent XP, progress toward the next level and achievement requirements.",
    "points": [
      "Earn XP for recording outcomes, including honest not-started records.",
      "Completed work earns additional XP based on importance and planned duration; partial work earns a proportional share.",
      "Track your level, progress bar, recent XP and activity across the last 14 days.",
      "Build a streak by completing at least one plan scheduled for that day.",
      "Unlock achievements, milestone tiers and their bonus XP."
    ]
  },
  {
    "id": "predictions",
    "group": "ai",
    "title": "Experimental success and failure estimates",
    "summary": "Review completion estimates and practical guidance based on plan conditions and past outcomes.",
    "description": "Prediction features combine a shared model with your own previous results when available. They are planning aids, not guarantees or measured real-user accuracy.",
    "location": "Plan cards · Today outlook · Find a time · plan comparison",
    "tryIt": "Review a plan’s estimated success and guidance, then compare a shorter duration or another time before changing the plan.",
    "points": [
      "Estimate completion using plan-time information such as category, timing, duration, energy and focus.",
      "Personal adjustments consider recorded outcomes, category, hour, weekday, duration and recency.",
      "Show possible failure reasons and recommended changes when available.",
      "Explain when personalization was applied and how many previous plans contributed.",
      "The shared AI V2 model is trained on synthetic data; its scores have not been validated as real-user probabilities."
    ],
    "qualifier": "Experimental"
  },
  {
    "id": "plan-options",
    "group": "ai",
    "title": "Compare plans and continue unfinished work",
    "summary": "Review alternatives, remaining effort and personal evidence before applying a change.",
    "description": "Compare plans & next steps helps you revisit a plan that feels unrealistic or an attempt that was only partly completed. Alternatives remain a review step until you choose to apply one.",
    "location": "Plans → a plan’s menu → Compare plans & next steps",
    "tryIt": "Enter remaining minutes if needed and your expected energy/focus. Compare the options, inspect the evidence and apply the available choice you prefer.",
    "points": [
      "Compare the current approach with available alternatives such as splitting work or allowing more time.",
      "Use recorded partial progress and an optional remaining-time estimate when planning the next attempt.",
      "Review observed duration ranges, history sample counts and the basis of a suggestion.",
      "Inspect conflicts, deadlines and unavailable choices before applying anything.",
      "Keep split-work estimates specific to each block rather than treating them as a combined success probability.",
      "Confirm an option to apply it; requesting a comparison alone leaves the plan unchanged."
    ],
    "qualifier": "Experimental"
  },
  {
    "id": "coach",
    "group": "ai",
    "title": "AI Coach conversations and charts",
    "summary": "Ask about your schedule, explore patterns and review planning proposals before saving.",
    "description": "Ask coach is available throughout the dashboard. The coach retrieves schedule and outcome information through app tools to help answer questions and prepare plans.",
    "location": "Ask coach button on dashboard screens",
    "tryIt": "Try “What made my plans difficult this week?” or “Help me plan a study session tomorrow.” Review any proposed times and confirm before saving.",
    "points": [
      "Ask about tasks, recorded performance, categories and planning patterns.",
      "Request available times, individual task proposals or a draft daily schedule.",
      "Review charts generated from your recorded data alongside the conversation.",
      "Keep and revisit saved conversations and proposals.",
      "Confirm proposed tasks or schedules before they are added.",
      "Expand the coach window on desktop and restore it when finished.",
      "Coach availability depends on the configured AI service; manual planning remains available."
    ],
    "highlight": true
  },
  {
    "id": "groups",
    "group": "team",
    "title": "Groups, shared tasks and announcements",
    "summary": "Coordinate shared work with invitations, assignments, roles and discussion threads.",
    "description": "Groups keeps team work together while each person retains their own account and personal schedule.",
    "location": "Groups → New / Join · group Tasks, Members and Overview tabs",
    "tryIt": "Create a group or join with an invite code, add a shared task and choose its assignees. Use announcements to share updates.",
    "points": [
      "Create a group, join with an invite code and invite teammates.",
      "Add shared tasks with deadlines, priorities and assignees; track each assigned person’s completion.",
      "Use owner, admin and member roles. Owners can manage admin roles; editing and management actions depend on permissions.",
      "Owners and admins can post announcements; members can open threads and reply.",
      "Owners and admins can delete an announcement after confirmation, including its replies.",
      "Use membership and group management controls to leave a group or, for the owner, delete it after confirmation."
    ],
    "highlight": true
  },
  {
    "id": "group-personal",
    "group": "team",
    "title": "Private planning for shared tasks",
    "summary": "Turn your share of a group task into personal work blocks without publishing your private schedule.",
    "description": "Assigned members can review their own predictions and find time for shared work. A shared task can span several personal blocks, each with its own schedule and outcome.",
    "location": "Groups → an assigned task → My prediction & plan",
    "tryIt": "Choose the amount of work for a block, search for times and add a selected block to your plans. Return to plan the rest or review an existing block.",
    "points": [
      "Search across 1, 7, 14 or 31 days, stopping at the shared deadline.",
      "Compare candidate dates and blocks against personal tasks and connected calendar busy time.",
      "Review private experimental predictions using your own history and expected conditions.",
      "Recheck a pending block’s prediction or move that block without rewriting completed work.",
      "Review changes when the shared deadline or estimate changes.",
      "Choose whether to share progress status; personal inputs and prediction scores stay private.",
      "When completed blocks cover your share, explicitly confirm whether to mark your shared assignment complete too."
    ]
  },
  {
    "id": "project",
    "group": "team",
    "title": "Project dependencies, milestones and help",
    "summary": "Map what depends on what, review bottlenecks and coordinate capacity through optional sharing.",
    "description": "The Project tab adds a project-level view of shared tasks. Its forecasts use shared work, dependencies and voluntarily supplied availability rather than exposing personal calendars.",
    "location": "Groups → select a group → Project",
    "tryIt": "Map task dependencies, create a milestone and review bottlenecks. Share only the capacity information your team needs, or ask for help with a specific handoff.",
    "points": [
      "Add or remove task dependencies to describe the order of shared work.",
      "Create milestones with due dates, linked tasks and completion criteria; review and confirm their status.",
      "Inspect bottlenecks, estimated finish dates, deadline slack and suggested next steps.",
      "Optionally share daily capacity, how long it is available and remaining effort for assigned work.",
      "Send help requests, reply and record acceptance without automatically reassigning the task.",
      "Forecasts are rule-based estimates from shared information, not a team success probability."
    ]
  },
  {
    "id": "search-and-alerts",
    "group": "access",
    "title": "Search and in-app notifications",
    "summary": "Find plans from the header and revisit recent app messages from the notification bell.",
    "description": "Shared dashboard controls keep navigation and recent activity messages close at hand while you work in different areas of the app.",
    "location": "Dashboard header → Search your plans / notification bell",
    "tryIt": "Search for part of a plan title or category and select a result to open that plan’s date. Open the bell to read recent app messages.",
    "points": [
      "Search your saved plans by title or category without opening each date first.",
      "Select a search result to open its matching plan in the list.",
      "Review recent success, information, warning and error messages from app actions.",
      "See an unread badge and mark messages read by opening the notification menu.",
      "These are in-app messages, not scheduled push reminders."
    ]
  },
  {
    "id": "account",
    "group": "access",
    "title": "Sign-in, onboarding and your profile",
    "summary": "Use Google or email sign-in and keep one account across desktop and phone.",
    "description": "An account keeps your plans, outcomes and preferences together. New users can set up a profile and use the same credentials on every supported browser.",
    "location": "Sign in / Create an account · Settings → Profile & planning",
    "tryIt": "Create an account with Google or email. Confirm email if prompted, sign in and set your preferred profile details.",
    "points": [
      "Sign in with Google or email and password; use password recovery when needed.",
      "Complete the account/profile onboarding flow.",
      "Update your name and profile photo from profile settings.",
      "Use the same account on desktop and the installed mobile web app.",
      "Personal plans and outcomes are scoped to your signed-in account."
    ]
  },
  {
    "id": "settings",
    "group": "access",
    "title": "Planning preferences and record export",
    "summary": "Set default durations and availability, or download your personal records.",
    "description": "Settings lets you adapt the app to your routine and take a copy of your data with you.",
    "location": "Settings → Profile & planning / Your records",
    "tryIt": "Set a default duration and daily availability. Choose Download records when you want a copy of your plans and history.",
    "points": [
      "Set the default plan duration used by Quick Add.",
      "Save your daily availability window for time suggestions.",
      "Open connected calendar settings from the same page.",
      "Download personal plans, execution history and saved profile information as JSON.",
      "Replay the app tutorial whenever you need a refresher."
    ]
  },
  {
    "id": "google-calendar",
    "group": "access",
    "title": "Optional Google Calendar connection",
    "summary": "Send HabitTrace plans to Google Calendar and check external busy time in supported planning tools.",
    "description": "Calendar export is one-way: HabitTrace sends its tasks to Google Calendar. Supported scheduling flows can also consult external busy times without importing those events as HabitTrace tasks.",
    "location": "Settings → Connected calendars → Manage integrations",
    "tryIt": "Connect Google Calendar, approve its requested access, and use Sync now to synchronize existing plans. Disconnect when you no longer need the connection.",
    "points": [
      "Create, update and remove corresponding Google events as HabitTrace tasks change.",
      "Use Sync now to synchronize existing tasks and review the connection state.",
      "Read external busy intervals for new-plan previews, generated schedules and group personal planning when connected.",
      "External events are not imported as HabitTrace tasks; edits in Google do not rewrite HabitTrace plans.",
      "Disconnect the connection from Integrations. Other listed integrations may remain unavailable."
    ],
    "qualifier": "Optional · one-way export"
  },
  {
    "id": "mobile",
    "group": "access",
    "title": "Mobile web app and home-screen installation",
    "summary": "Use the responsive phone layout or install HabitTrace from a supported browser.",
    "description": "HabitTrace is a progressive web app using the same account and data as the desktop website. The phone layout prioritizes quick planning and outcome recording.",
    "location": "Open HabitTrace in a phone browser · browser install / Add to Home Screen",
    "tryIt": "Sign in on your phone, add HabitTrace to your home screen using the browser’s installation option, and open it from the new icon.",
    "points": [
      "Use phone-friendly Today, Plans, Calendar, Groups and More navigation.",
      "Add plans, record outcomes and edit details in mobile forms.",
      "Switch between month and week calendar views on phone.",
      "Install from a supported iOS or Android browser; installation options depend on the browser.",
      "An offline fallback explains connection loss. Loading and saving plans requires a connection.",
      "This is a web/PWA experience; native app-store apps, push notifications and offline editing are not currently provided."
    ],
    "highlight": true
  },
  {
    "id": "tutorial",
    "group": "access",
    "title": "Guided tour and written tutorial",
    "summary": "Learn the main workflow through a screenshot guide and replayable in-app pointers.",
    "description": "Start with the public written tutorial, then follow the in-app walkthrough on real screens. Both explain how to plan, record an outcome and review what you have learned.",
    "location": "Website → Tutorial · Settings → Tutorial → Replay tutorial",
    "tryIt": "Read the five-step guide or choose Replay tutorial in Settings. Follow the highlighted controls, use Next and close the tour whenever you are ready.",
    "points": [
      "Read the public tutorial without creating an account.",
      "Follow screenshots for Today, outcome recording and Insights.",
      "Use the new-user walkthrough across Today, Plans, Calendar, Insights, Groups, Coach, Levels and Settings.",
      "Replay the interactive tour later without resetting your account or plans."
    ]
  }
];

export const comparison: ComparisonRow[] = [
  {
    topic: "What gets recorded",
    calendar: "What you intended to do, and when.",
    habittrace: "What you intended, what happened, and why it differed.",
  },
  {
    topic: "After the event",
    calendar: "The entry stays as it was written.",
    habittrace: "The plan closes with an outcome you can review later.",
  },
  {
    topic: "Learning over time",
    calendar: "Left to memory.",
    habittrace: "Trends and failure patterns from your own history.",
  },
  {
    topic: "Scheduling help",
    calendar: "Shows free time.",
    habittrace:
      "Suggests conflict-free times and shows an experimental completion estimate.",
  },
  {
    topic: "Guidance",
    calendar: "None.",
    habittrace: "An AI coach that proposes changes for you to confirm.",
  },
];

/** Stated plainly so the site does not overpromise. */
export const limitations: string[] = [
  "Success estimates are experimental guidance, not validated probabilities.",
  "Google Calendar exports plans one way. Busy-time checks do not import external events as HabitTrace tasks.",
  "Push notifications and offline editing are not available.",
];

// ── Technology ─────────────────────────────────────────────────────────

export const technology: TechItem[] = [
  {
    layer: "Web application",
    name: "Next.js, React and TypeScript",
    detail:
      "One responsive application for desktop and phone, installable as a progressive web app.",
  },
  {
    layer: "API",
    name: "FastAPI (Python)",
    detail:
      "Handles tasks, outcomes, analytics, groups and the coach. Every request is tied to the signed-in user.",
  },
  {
    layer: "Data and sign-in",
    name: "Supabase",
    detail:
      "PostgreSQL storage and authentication, including Google sign-in.",
  },
  {
    layer: "AI",
    name: "Prediction models and a language-model coach",
    detail:
      "Custom scoring models produce experimental estimates; a language model powers the conversational coach.",
  },
];

export const architecture: {
  client: ArchitectureNode;
  api: ArchitectureNode;
  services: ArchitectureNode[];
  notes: string[];
} = {
  client: {
    name: "Next.js web app",
    role: "Browser and installed phone app. Signs in with Supabase and sends the session token with each request.",
  },
  api: {
    name: "FastAPI service",
    role: "Verifies the token, derives the user from it, and applies all scheduling, analytics and group logic.",
  },
  services: [
    {
      name: "Supabase",
      role: "Authentication and PostgreSQL storage for profiles, tasks, outcomes, groups and AI planning records.",
    },
    {
      name: "Prediction models",
      role: "A scikit-learn pipeline and a newer scoring package that estimate completion and rank candidate times, adjusted by the user's history.",
    },
    {
      name: "Coach language model",
      role: "Interprets requests and selects from a fixed set of tools. The backend runs the tools and builds any charts from stored data.",
    },
    {
      name: "Google Calendar API",
      role: "Optional plan export and external busy-time checks for supported scheduling flows.",
    },
  ],
  notes: [
    "Scheduling rules, not the AI, are responsible for removing time conflicts and enforcing planning hours.",
    "Recording an outcome updates the personal adjustment straight away. It does not retrain the shared model.",
    "The shared AI V2 prediction model is trained on synthetic data. Its estimates are presented in the app as experimental.",
  ],
};

// ── Screenshots ────────────────────────────────────────────────────────
// Add approved captures to public/ and fill in `image`.
// Capture from a demo account; never publish real user data.

export const screenshots: Screenshot[] = [
  {
    id: "today",
    title: "Today",
    description:
      "The desktop Today view with the next plan, Quick Add and outcome logging.",
    shape: "desktop",
    image: {
      src: "/today_page_screenshot.png",
      width: 2876,
      height: 1618,
    },
  },
  {
    id: "insights",
    title: "Insights",
    description:
      "The Insights view showing completion trends and failure patterns.",
    shape: "desktop",
    image: {
      src: "/marketing/insights-desktop.png",
      width: 2880,
      height: 1626,
    },
  },
  {
    id: "coach",
    title: "AI Coach",
    description:
      "A coach conversation with a proposed plan awaiting confirmation.",
    shape: "desktop",
    image: {
      src: "/AI_coach_screenshot.png",
      width: 2880,
      height: 1616,
    },
  },
  {
    id: "groups",
    title: "Groups",
    description: "The Groups screen with shared tasks, assignees, announcements, and progress sharing.",
    shape: "desktop",
    image: {
      src: "/Insight_page_screenshot.png",
      width: 2880,
      height: 1622,
    },
  },
  {
    id: "mobile-today",
    title: "Mobile Today",
    description: "The phone Today screen with Quick Add and Log outcome controls.",
    shape: "mobile",
    image: {
      src: "/mobile_today_screenshot.png",
      width: 1004,
      height: 1444,
    },
  },
  {
    id: "mobile-insights",
    title: "Mobile Insights",
    description: "The phone Insights screen with completion metrics and execution trends.",
    shape: "mobile",
    image: {
      src: "/mobile_output_screeshot.png",
      width: 998,
      height: 1450,
    },
  },
];

/** Screenshot ids shown on the overview page. */
export const overviewScreenshotIds = ["today", "insights", "mobile-today"];

// ── Team ───────────────────────────────────────────────────────────────
// Add one entry per member once names, roles, contributions, photographs
// and contact links have been approved by that member.

export const team: {
  intro: string;
  groupPhoto: (MarketingImage & { alt: string }) | null;
  members: TeamMember[];
} = {
  intro:
    "HabitTrace is designed and built by a team of Computer Science students at the University of Utah as their Capstone project.",
  groupPhoto: {
    src: "/HabitTrace_Team.jpg",
    width: 1500,
    height: 900,
    alt: "The HabitTrace team standing together.",
  },
  members: [
    {
      name: "Dongjoo Lee",
      email: "jaylee6623@gmail.com",
      role: "Full-Stack & AI Developer",
      contributions: [
        "Developed AI prediction models, backend APIs, and advanced planning features for HabitTrace.",
      ],
      biography: [
        "I am Dongjoo Lee, a Computer Science student at the University of Utah with a minor in Mathematics. I am interested in building practical software that combines artificial intelligence with reliable, user-friendly systems.",
        "For my capstone project, HabitTrace, I develop AI-powered planning and prediction features that help users connect their schedules with actual task outcomes. My contributions span frontend development, backend APIs, database integration, and machine learning. This work has strengthened my ability to translate ideas into working features and collaborate across different parts of a software application.",
        "Beyond my capstone, I have explored natural language processing, reinforcement learning, and systems programming through academic projects. These experiences include implementing tokenization and transformer models, training learning agents, and developing a Unix shell with process management and job control.",
        "I aim to pursue a career in software engineering or applied AI, creating useful products while continuing to deepen my understanding of the systems that support them.",
      ],
      photo: {
        src: "/DongjooLee_profile_photo.JPG",
        width: 591,
        height: 591,
      },
      links: [],
    },
    {
      name: "Hyungju (Paul) Cha",
      email: "paul20337@gmail.com",
      role: "Machine Learning & Mobile Developer",
      contributions: [
        "Contributed to machine learning, the AI Coach system, and a mobile-friendly interface with PWA support for HabitTrace.",
      ],
      biography: [
        "I am a senior at the University of Utah pursuing a Bachelor's degree in Computer Science, with an expected graduation date of December 2026. My main interests are software engineering, artificial intelligence, machine learning, and computer vision. I enjoy building applications that solve real-world problems and make technology more useful in everyday life.",
        "For my senior capstone project, HabitTrace, I contributed to machine learning development, the AI Coach system, and mobile application development. I worked on integrating large language models with user activity data to provide personalized recommendations and help users better understand their habits. I also developed a mobile-friendly interface and implemented Progressive Web App (PWA) support, allowing users to install and access HabitTrace directly from their phones.",
        "Throughout my undergraduate studies, I have gained experience in backend development, database systems, data analysis, and machine learning through various academic and team projects. I enjoy learning new technologies, solving technical problems, and collaborating with others to build practical software solutions.",
        "After graduation, I hope to continue developing my technical skills and pursue a career in software engineering or artificial intelligence.",
      ],
      photo: {
        src: "/Hyungju_Cha_profile%20photo.jpeg",
        width: 1378,
        height: 1772,
      },
      links: [
        { label: "LinkedIn", href: "https://www.linkedin.com/in/hyungjucha" },
      ],
    },
    {
      name: "Yen Yee Tan",
      email: "yenyee1701@gmail.com",
      role: "Full-Stack Developer & Product-Focused Engineer",
      contributions: [
        "Developed user-centered features, interactive dashboards, and AI-powered functionalities for HabitTrace, focusing on solving real-world user problems, improving user experience, and transforming ideas into practical software solutions.",
      ],
      biography: [
        "I am Yen Yee Tan, a Computer Science student at the University of Utah pursuing a Bachelor of Science degree. I am passionate about building software that solves real-world problems, improves user experiences, and makes technology more intuitive and accessible.",
        "For my capstone project, HabitTrace, I contribute to full-stack development, user interface design, interactive dashboards, and AI-powered features. My approach to software development begins with understanding users’ needs and identifying their pain points, rather than simply implementing technical functionalities. I enjoy exploring how thoughtful design and intelligent systems can improve the way people interact with technology.",
        "Beyond my capstone, I have experience developing enterprise software solutions, including an employee attendance and workforce management system for a retail company in Malaysia. This experience has strengthened my understanding of how technology can address operational challenges and improve everyday workflows.",
        "I am also enthusiastic about AI-assisted development and vibe coding. I enjoy leveraging AI tools to rapidly prototype ideas, experiment with new technologies, and accelerate the process of turning concepts into functional products while maintaining software quality and reliability.",
        "My interests lie at the intersection of software engineering, artificial intelligence, product development, and human-centered design. My goal is to create meaningful, scalable, and user-focused products that deliver genuine value to individuals and businesses.",
      ],
      photo: {
        src: "/Yen_Yee_Tan_profile_phot.jpg",
        width: 2160,
        height: 2673,
      },
      links: [
        { label: "LinkedIn", href: "https://www.linkedin.com/in/yen-yee-tan-588512316" },
      ],
    },
    {
      name: "Seongjin Hwang",
      email: "hseongjin990@gmail.com",
      role: "Full-Stack Software Developer",
      contributions: [
        "Developed full-stack features, scheduling tools, user analytics, and automated testing for HabitTrace.",
      ],
      biography: [
        "I am Seongjin Hwang, a Computer Science student at the University of Utah. I enjoy building practical software, exploring new technologies, and finding ways to solve everyday problems through technology.",
        "For my capstone project, HabitTrace, I work on both frontend and backend development, focusing on scheduling features, personalized analytics, user experience, and automated testing. Working on this project has helped me gain hands-on experience in building a complete web application while collaborating with other developers.",
        "Outside of my capstone, I have gained experience in software development through internships and personal projects. I have worked with AI-powered applications, cloud storage, database integration, and full-stack web development. I also enjoy exploring the intersection of technology, business, and finance.",
        "Outside of technology, I enjoy playing soccer, working out, running, and traveling. I like challenging myself, learning new things, and working with people from different backgrounds.",
        "After graduation, I hope to pursue a career in software engineering, build products that people find useful, and continue growing both technically and professionally.",
      ],
      photo: {
        src: "/Seongjin_Hwang_profile_Photo.jpg",
        width: 2160,
        height: 2880,
      },
      links: [],
    },
    {
      name: "Lukai (Luke) Sheng",
      email: "lukai.sheng719@gmail.com",
      role: "Frontend & Feature Developer",
      contributions: [
        "Built the gamification system, group roles and permissions, and much of the frontend for HabitTrace.",
      ],
      biography: [
        "I am Lukai (Luke) Sheng, a Computer Science student at the University of Utah graduating in December 2026. I enjoy building software that people actually see and use, where a clean, friendly interface sits on top of solid backend logic.",
        "For my capstone project, HabitTrace, I work mainly on the frontend in Next.js, connecting it to our FastAPI backend and Supabase database. I own two major features: the gamification system, which rewards users with XP, levels, streaks, achievements, and milestones for following through on their habits, and group roles and shared work, including a permission matrix that lets group owners decide what admins and members can do. I have also contributed to environment setup, model training, deployment, and our demo presentations.",
        "Beyond my capstone, I have taken courses in computer systems, databases, computer graphics, and machine learning, and I have built Android apps with Kotlin and Jetpack Compose.",
        "After graduation, I hope to work as a software engineer, building useful products while continuing to grow as a developer.",
      ],
      photo: {
        src: "/Luaki_profile_photo.jpg",
        width: 2160,
        height: 2880,
      },
      links: [
        { label: "GitHub", href: "https://github.com/M0nK-M" },
      ],
    },
  ],
};

// ── Demo ───────────────────────────────────────────────────────────────

export const demo: {
  intro: string;
  access: { heading: string; body: string };
  video: {
    title: string;
    embedUrl: string;
    watchUrl: string;
    duration: string;
  };
  resources: Resource[];
} = {
  intro:
    "Try the live application, watch the walkthrough, and find the project materials in one place.",
  access: {
    heading: "Use the live application",
    body: "HabitTrace runs in the browser. Sign in with Google or create an account with an email address, then add your first plan from the Today screen.",
  },
  video: {
    title: "HabitTrace – Capstone Final Demo",
    // Privacy-enhanced embed: YouTube sets no cookies until playback starts.
    embedUrl: "https://www.youtube-nocookie.com/embed/NOLhkilULxk",
    watchUrl: "https://youtu.be/NOLhkilULxk",
    duration: "10:14",
  },
  resources: [
    {
      title: "New user tutorial",
      description: "Follow five short tutorial pages with screenshots, practice tasks, completion checks and links to the built-in guided tour.",
      href: "/about/tutorial",
    },
    {
      title: "Feature overview",
      description: "What HabitTrace does today and how it is built.",
      href: "/about/features",
    },
    {
      title: "Meet the team",
      description: "The students behind the project and their roles.",
      href: "/about/team",
    },
    {
      title: "Source code repository",
      description:
        "Link to be added once the public repository URL is verified.",
      href: null,
      external: true,
    },
    {
      title: "Demo video",
      description: "Watch the Capstone final demo on YouTube (10:14).",
      href: "https://youtu.be/NOLhkilULxk",
      external: true,
    },
    {
      title: "Capstone presentation materials",
      description:
        "Poster and slides to be added once they are final and approved.",
      href: null,
      external: true,
    },
  ],
};
