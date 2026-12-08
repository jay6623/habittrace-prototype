/** Five short, task-based pages; reference material stays outside the required walkthrough. */
export interface TutorialExercise {
  title: string;
  actions: string[];
}

export interface TutorialChapter {
  slug: string;
  title: string;
  goal: string;
  exercises: TutorialExercise[];
  checkpoint: string;
  note?: string;
  screenshotId: string;
  caption: string;
  covers: string[];
}

export const tutorialHref = (slug: string) =>
  slug === "start" ? "/about/tutorial" : `/about/tutorial/${slug}`;

export const tutorialChapters: TutorialChapter[] = [
  {
    slug: "start",
    title: "Sign in and get oriented",
    goal: "Open your account and find the controls you will use throughout this guide.",
    exercises: [
      {
        title: "Create your account",
        actions: [
          "Choose Create an account, then sign up with Google or enter your name, email and password. Confirm your email if prompted, then sign in. Already registered? Use Sign in instead; Forgot password helps if you cannot remember your password.",
          "Complete the profile setup if shown. Today is your home screen. Use the desktop sidebar or the phone’s bottom navigation; More contains additional screens on phone.",
        ],
      },
      {
        title: "Set up a comfortable planning window",
        actions: [
          "Open Settings → Profile & planning. Set your display name, upload a profile picture if you like, and choose a default duration and daily availability. Save your preferences. For this example, leave room for a 20-minute task tomorrow.",
          "Return to Today. The header search finds saved plans by title or category. The bell opens recent in-app messages and marks them read; it is not a scheduled push reminder.",
        ],
      },
      {
        title: "Use the built-in tour or install on phone",
        actions: [
          "New users are offered a tour with pointers on real controls. Choose Next to follow it, or close it to practice with this written guide. Replay anytime from Settings → Tutorial → Replay tutorial.",
          "On a phone, optionally use your browser’s Install or Add to Home Screen option. Open the new icon and use the same account. Keep an internet connection to load and save plans; offline editing is not available.",
        ],
      },
    ],
    checkpoint: "You can open Today, Plans, Calendar and Settings, and know how to replay the guided tour.",
    screenshotId: "mobile-today",
    caption: "Phone Today: your next plan, Quick Add, Log outcome and bottom navigation. A new account starts empty.",
    covers: ["account", "today", "settings", "search-and-alerts", "mobile", "tutorial"],
  },
  {
    slug: "planning",
    title: "Find a time and save your first plan",
    goal: "Schedule “Read one chapter” for 20 minutes without needing an existing plan first.",
    exercises: [
      {
        title: "Preview a time before saving",
        actions: [
          "Open Plans → Find a time → New plan. Choose tomorrow’s date and review the daily availability above the form.",
          "Enter Read one chapter, select Study, and set Duration to 20 minutes. Use 3 for importance, expected energy and expected focus. Choose Find recommended times.",
          "Select a suggested time, then choose Add plan at selected time. Selecting a suggestion alone does not save anything. If no time fits, shorten the task, widen availability or choose another date. If AI ranking is unavailable, you can still choose from the available times shown.",
        ],
      },
      {
        title: "Find, edit or add a plan directly",
        actions: [
          "Open Calendar and select tomorrow to find your plan. Open it to edit its details or time. The phone calendar offers month and week views. In Plans → List, use status, category and priority filters or search for Read one chapter in the header.",
          "If you already know the time, use Today → Add plan on desktop or Quick Add on phone. Enter the title, date, time, duration and category; add optional notes and review any duration suggestion or conflict warning before Save plan.",
          "To move saved work, use Plans → Find a time → Existing plan and select a pending plan. Choosing a time in that mode applies the move. Use the plan’s menu to delete an unwanted practice plan.",
        ],
      },
      {
        title: "Try a whole-day draft when needed",
        actions: [
          "For several tasks, open Plans → Generate day. Add Write notes and Review flashcards with their durations, choose the day’s window and generate a draft. Review suggested times and tasks that could not fit, adjust the draft, then confirm to add its tasks. Generating alone does not save them.",
        ],
      },
    ],
    checkpoint: "Read one chapter appears on its scheduled date. You know the difference between previewing a time and saving a plan.",
    note: "Time suggestions use your availability and buffers around existing work. Supported planning flows also check connected Google Calendar busy time; review any warning if that check fails.",
    screenshotId: "today",
    caption: "Desktop Today: Add plan, scheduled work in the timeline, and Outcome controls. Your sample task appears on the date you chose.",
    covers: ["planning", "calendar", "time-finder", "daily-schedule"],
  },
  {
    slug: "outcomes",
    title: "Record results and learn from them",
    goal: "Close the loop with an honest outcome, then use Insights and Levels to review your progress.",
    exercises: [
      {
        title: "Log what actually happened",
        actions: [
          "Do your task at its planned time. When finished or stopped, choose Outcome on desktop or Log outcome on phone. No timer is required. Do not mark a future task completed just to follow this guide.",
          "Select Completed or Not completed. For unfinished work, enter partial progress when relevant; if you never began, check I didn’t start this task. Minutes spent, actual time details, interruptions and a failure reason are optional. Review your choices and press Submit; selecting an outcome alone does not save it.",
          "Use Plans → Unlogged to catch up on past tasks missing results. If a saved outcome is wrong, reopen the plan’s outcome controls to correct it.",
        ],
      },
      {
        title: "Use one pattern to improve the next plan",
        actions: [
          "Open Insights and switch Week, Month or 3 months. Review completion trends, category performance, failure reasons and schedule-load analysis. Your new account may show empty charts or an early signal until you have more recorded outcomes.",
          "When a pattern emerges, test one change: move an evening task earlier, reduce its duration or leave more room in a busy day. Edit an upcoming plan and record its next outcome to compare what happens.",
        ],
      },
      {
        title: "Check your progress",
        actions: [
          "Open Levels to see XP, level progress, recent activity, achievements and milestone tiers. Honest outcome records earn XP, including not-started records. Completed work and partial progress can earn more; completing a plan scheduled for that day contributes to your streak.",
        ],
      },
    ],
    checkpoint: "Your recorded outcome is reflected in the plan’s status. You can find Insights and Levels without expecting a new account to have established patterns.",
    screenshotId: "insights",
    caption: "Insights from an example account with history. Use the date-range buttons to explore trends, categories and obstacles.",
    covers: ["outcomes", "insights", "levels"],
  },
  {
    slug: "coach",
    title: "Use AI guidance and compare alternatives",
    goal: "Ask for help, inspect a proposal and choose a practical next step yourself.",
    exercises: [
      {
        title: "Ask the coach for a plan",
        actions: [
          "Choose Ask coach on any dashboard screen. Try: Help me plan a 20-minute study session tomorrow. Read the suggested times, choose a suitable option and confirm the proposal before it is saved. A chat request or suggestion alone is not a saved task.",
          "After you have recorded outcomes, ask What made my plans difficult this week? The coach can use your schedule and history, show data-based charts, and prepare individual plans or daily schedule drafts. Revisit saved conversations; on desktop you can expand and restore the coach window.",
        ],
      },
      {
        title: "Read an estimate in context",
        actions: [
          "Review estimated success and guidance on a plan or a recommended time when available. A personalization label explains when your past outcomes contributed. Treat scores and possible failure reasons as experimental guidance, not promises or measured personal accuracy.",
        ],
      },
      {
        title: "Compare a smaller or better-timed attempt",
        actions: [
          "In Plans, open a plan’s menu → Compare plans & next steps. Set expected energy and focus; for unfinished work, enter remaining minutes if needed. Compare available options, such as splitting work or allowing more time, and read the supporting history and duration evidence.",
          "Choose an available option and apply it only after reviewing conflicts and deadlines. Comparing alone leaves the plan unchanged. A continuation keeps the earlier outcome; split blocks have their own estimates rather than one combined success probability.",
        ],
      },
    ],
    checkpoint: "You can tell an AI suggestion from a confirmed task and can review an alternative before changing your schedule.",
    note: "If the coach or prediction service is unavailable, continue with manual planning and outcome recording. The shared AI V2 model uses synthetic training data and has not been validated as real-user probabilities.",
    screenshotId: "coach",
    caption: "AI Coach: a conversation, a scheduling proposal and recommended choices awaiting the user’s confirmation.",
    covers: ["coach", "predictions", "plan-options"],
  },
  {
    slug: "teamwork",
    title: "Plan with a team and manage your records",
    goal: "Try shared work while keeping personal planning private, then find optional account tools.",
    exercises: [
      {
        title: "Create a group and assign work",
        actions: [
          "Open Groups → New / Join. Create a practice group or join with an invite code. Add Review chapter notes, give it a deadline and assign yourself. Owners can manage admin roles; task and management actions depend on your role.",
          "Post an announcement if you are an owner/admin, then open its thread to reply. Owners/admins can delete a post with its replies after confirmation. Use group controls to leave, or the owner’s delete control to remove a practice group.",
        ],
      },
      {
        title: "Connect shared work to your own plans",
        actions: [
          "On your assigned task, open My prediction & plan. Set a work-block duration and expected conditions, search across the available day range, select a time and add the block to your plans. For a longer task, use Plan another block. Recheck or move a pending block, and review deadline changes when prompted.",
          "Your predictions and personal calendar stay private. Choose Share my progress only if you want to share status. When completed blocks cover your share, explicitly confirm whether to mark your shared assignment complete too.",
          "In Project, connect dependent tasks and create a milestone with a due date, linked tasks and completion criteria. Review bottlenecks; optionally share daily capacity or remaining effort, or send and reply to a help request. Accepting help does not automatically reassign work; forecasts use shared information, not a team success probability.",
        ],
      },
      {
        title: "Connect a calendar or take your records with you",
        actions: [
          "Optionally open Settings → Connected calendars → Manage integrations. Connect Google Calendar and use Sync now for existing tasks. HabitTrace exports plans one way; supported scheduling tools can check external busy time, but Google events are not imported as HabitTrace tasks. Disconnect from Integrations when needed.",
          "Open Settings → Your records → Download records to export your plans, execution history and saved profile as JSON. Return to Settings → Tutorial → Replay tutorial whenever you need the on-screen pointers again.",
        ],
      },
    ],
    checkpoint: "You know how to create shared work, keep personal details private, find project tools and export your own records.",
    note: "Teamwork and calendar connections are optional. You can finish the core planning-and-outcome workflow on your own, without inviting anyone or connecting another service.",
    screenshotId: "groups",
    caption: "Groups: shared tasks, assignees, announcements, progress-sharing choices and the Project tab.",
    covers: ["groups", "group-personal", "project", "google-calendar", "settings"],
  },
];

export const tutorialUpdateSummary =
  "We updated our original tutorial into five short, task-based web pages with screenshots and clear completion checks. The guide now walks new users through account setup, planning and time recommendations before saving, outcome logging, Insights and Levels, AI Coach and plan comparisons, and group collaboration with privacy controls. It also covers optional calendar connections and record export, and explains how to replay the built-in interactive tour from Settings. The written tutorial is publicly accessible and linked from our project website; the longer demo video is supplementary.";
