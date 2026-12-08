import type { Metadata } from "next";
import TutorialGuide from "@/components/marketing/tutorial-guide";
import { tutorialChapters } from "@/lib/marketing/tutorial";

export const metadata: Metadata = {
  title: "New user tutorial",
  description: "Five short, screenshot-based pages for getting started with HabitTrace: account setup, planning, outcomes, AI guidance and team collaboration.",
  alternates: { canonical: "/about/tutorial" },
};

export default function TutorialPage() {
  return <TutorialGuide chapter={tutorialChapters[0]} />;
}
