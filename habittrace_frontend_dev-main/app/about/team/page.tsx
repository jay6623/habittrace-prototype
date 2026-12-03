import type { Metadata } from "next";
import Image from "next/image";
import {
  Container,
  PageIntro,
  PendingTag,
  SectionHeading,
} from "@/components/marketing/ui";
import { site, team } from "@/lib/marketing/content";
import MemberCard from "@/components/marketing/member-card";

export const metadata: Metadata = {
  title: "Team",
  description: `The students behind HabitTrace, a ${site.affiliation} project.`,
  alternates: { canonical: "/about/team" },
};

/** Keep a place for every team member until their profile is supplied. */
const TEAM_SIZE = 5;

function PlaceholderCard() {
  return (
    <li>
      <div className="flex aspect-square w-full items-center justify-center rounded-2xl border border-dashed border-slate-300 bg-slate-50">
        <PendingTag>Photo pending</PendingTag>
      </div>
      <p className="mt-5 text-lg font-semibold text-slate-400">Full name</p>
      <p className="text-sm font-medium text-slate-400">Role</p>
      <p className="mt-3 text-[0.95rem] leading-6 text-slate-400">
        Profile and introduction coming soon.
      </p>
    </li>
  );
}

export default function TeamPage() {
  const pendingMembers = Math.max(0, TEAM_SIZE - team.members.length);

  return (
    <>
      <PageIntro kicker="Team" title="The people behind HabitTrace">
        {team.intro}
      </PageIntro>

      {/* Team photograph */}
      <section aria-label="Team photograph">
        <Container className="pb-20 sm:pb-28">
          {team.groupPhoto ? (
            <Image
              src={team.groupPhoto.src}
              width={team.groupPhoto.width}
              height={team.groupPhoto.height}
              alt={team.groupPhoto.alt}
              priority
              sizes="(max-width: 1280px) 100vw, 1280px"
              className="h-auto w-full rounded-3xl"
            />
          ) : (
            <div className="flex aspect-[16/9] w-full flex-col items-center justify-center gap-3 rounded-3xl border border-dashed border-slate-300 bg-slate-50 p-6 text-center sm:aspect-[21/9]">
              <PendingTag>Team photograph pending</PendingTag>
              <p className="max-w-sm text-sm leading-6 text-slate-500">
                A photograph of the full team will be placed here once it has
                been approved.
              </p>
            </div>
          )}
        </Container>
      </section>

      {/* Members */}
      <section aria-labelledby="members-heading" className="border-t border-slate-200">
        <Container className="py-20 sm:py-28">
          <SectionHeading id="members-heading" title="Team members">
            Roles and individual contributions to the project.
          </SectionHeading>

          <ul className="mt-12 grid gap-x-6 gap-y-14 sm:grid-cols-2 md:grid-cols-3 lg:grid-cols-5">
            {team.members.map((member) => (
              <MemberCard key={member.name} member={member} />
            ))}
            {Array.from({ length: pendingMembers }, (_, index) => (
              <PlaceholderCard key={`pending-${index}`} />
            ))}
          </ul>
        </Container>
      </section>
    </>
  );
}
