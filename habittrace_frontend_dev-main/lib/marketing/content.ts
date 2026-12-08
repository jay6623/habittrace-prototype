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
    "HabitTrace treats every plan as something to learn from. You plan a task, start it, and record the outcome, including the reason when it does not go to plan. The app turns that history into personal insights, experimental success estimates, and an AI coach that can suggest changes to your schedule.",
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
      "Start a plan when you begin and log the result when you stop. Partial and missed plans capture a reason, so the record explains itself later.",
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

export const features: Feature[] = [
  {
    id: "planning",
    title: "Task planning and calendar",
    summary:
      "Quick Add, month and week calendars, and a scheduler that suggests conflict-free times.",
    description:
      "Plans carry a date, start time, duration, category and importance. Add one in seconds from the Today screen, or lay out a day in the scheduler.",
    points: [
      "Quick Add with sensible defaults and optional details",
      "Month and week calendar views with in-place editing",
      "Time suggestions that avoid conflicts and respect your saved planning hours",
      "Optional duration suggestions based on your past completions",
    ],
    highlight: true,
  },
  {
    id: "outcomes",
    title: "Outcome tracking",
    summary:
      "Start a plan, then record whether it was completed, partially done, or not completed.",
    description:
      "A plan is not finished when it is scheduled. HabitTrace records when you start, how it ended and, when it fell short, why.",
    points: [
      "Completed, partially done, not completed, or still in progress",
      "A standard set of reasons for partial and missed plans",
      "Actual start and end times can be added afterwards if no timer was running",
      "A review list for past plans that still need an outcome",
    ],
    highlight: true,
  },
  {
    id: "insights",
    title: "Personalized insights",
    summary:
      "Trends and failure patterns drawn from your own planning history.",
    description:
      "The Insights view turns recorded outcomes into a picture of how your plans tend to go, using only your own data.",
    points: [
      "Completion trends over time",
      "The reasons your plans most often fall short",
      "A personal outlook that updates as new outcomes are logged",
    ],
    highlight: true,
  },
  {
    id: "coach",
    title: "AI Coach",
    summary:
      "A conversational coach that reads your schedule and proposes changes you confirm.",
    description:
      "Ask the coach about your schedule or ask it to plan something. It looks up your tasks and history through a fixed set of tools rather than guessing.",
    points: [
      "Answers questions about your schedule and recorded patterns",
      "Proposes new plans; nothing is added until you confirm it",
      "Can illustrate an answer with a chart built from your data",
      "Stays on planning and coaching topics by design",
    ],
    highlight: true,
  },
  {
    id: "predictions",
    title: "Success predictions",
    qualifier: "Experimental",
    summary:
      "An experimental estimate of how likely a plan is to be completed.",
    description:
      "Each plan can show an estimated chance of completion. The estimate comes from a shared model and is adjusted using your own completed plans.",
    points: [
      "Adjusted by your history: category, time of day, weekday, duration and recency",
      "Labelled as experimental wherever it appears in the app",
      "The shared model is currently trained on synthetic data and has not been validated against real-user outcomes",
    ],
  },
  {
    id: "groups",
    title: "Group scheduling and collaboration",
    summary:
      "Shared tasks, roles, announcements and a project forecast for teams.",
    description:
      "Groups give a team one place for shared work, and connect each shared task back to the personal plans of the people doing it.",
    points: [
      "Create a group or join one with an invite code",
      "Shared tasks with assignment and status updates",
      "Admin and member roles, announcements and replies",
      "A project forecast with milestones and task dependencies",
      "Turn a shared task into a plan on your own schedule",
    ],
    highlight: true,
  },
  {
    id: "levels",
    title: "Levels and streaks",
    summary: "XP, levels, streaks and achievements for following through.",
    description:
      "Logging outcomes earns experience points. The Levels view tracks progress, streaks and milestones over time.",
    points: [
      "XP and levels earned from recorded activity",
      "Streaks, achievements and milestones",
    ],
  },
  {
    id: "google-calendar",
    title: "Google Calendar sync",
    qualifier: "One-way",
    summary: "Send HabitTrace tasks to Google Calendar.",
    description:
      "Connect a Google account to copy HabitTrace tasks into Google Calendar as events. Synchronization is one-way and optional.",
    points: [
      "HabitTrace tasks appear as Google Calendar events",
      "Sync runs when you ask for it from the Integrations screen",
      "Events are not imported from Google into HabitTrace",
    ],
  },
  {
    id: "mobile",
    title: "Installable mobile web app",
    summary:
      "Add HabitTrace to a phone home screen and use it like an app.",
    description:
      "The same account works on desktop and phone. On a phone, HabitTrace can be installed from the browser and opens full screen.",
    points: [
      "Installs from the browser on iOS and Android",
      "A phone layout focused on adding, starting and finishing plans",
      "An offline screen when there is no connection; plans need a connection to load and save",
    ],
    highlight: true,
  },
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
  "Google Calendar synchronization is one-way, from HabitTrace to Google.",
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
      role: "Optional one-way export of tasks as calendar events.",
    },
  ],
  notes: [
    "Scheduling rules, not the AI, are responsible for removing time conflicts and enforcing planning hours.",
    "Recording an outcome updates the personal adjustment straight away. It does not retrain the shared model.",
    "The shared prediction model is trained on synthetic data. Its estimates are presented in the app as experimental.",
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
      description: "Get started in five short steps, with screenshots and links to the built-in guided tour.",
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
