import type { Metadata } from "next";
import { notFound } from "next/navigation";
import TutorialGuide from "@/components/marketing/tutorial-guide";
import { tutorialChapters, tutorialHref } from "@/lib/marketing/tutorial";

export const dynamicParams = false;

export function generateStaticParams() {
  return tutorialChapters.slice(1).map((chapter) => ({ step: chapter.slug }));
}

async function chapterFor(params: Promise<{ step: string }>) {
  const { step } = await params;
  const chapter = tutorialChapters.slice(1).find((item) => item.slug === step);
  if (!chapter) notFound();
  return chapter;
}

export async function generateMetadata({ params }: { params: Promise<{ step: string }> }): Promise<Metadata> {
  const chapter = await chapterFor(params);
  return {
    title: `${chapter.title} · Tutorial`,
    description: chapter.goal,
    alternates: { canonical: tutorialHref(chapter.slug) },
  };
}

export default async function TutorialStepPage({ params }: { params: Promise<{ step: string }> }) {
  return <TutorialGuide chapter={await chapterFor(params)} />;
}
