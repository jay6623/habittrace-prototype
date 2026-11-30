import type { Metadata } from "next";
import Image from "next/image";
import {
  Container,
  PageIntro,
  PendingTag,
  SectionHeading,
} from "@/components/marketing/ui";
import { site, team, type TeamMember } from "@/lib/marketing/content";

export const metadata: Metadata = {
  title: "Team",
  description: `The students behind HabitTrace, a ${site.affiliation} project.`,
  alternates: { canonical: "/about/team" },
};

/** Number of empty cards shown while `team.members` is empty. Layout only. */
const PLACEHOLDER_CARDS = 4;

function MemberCard({ member }: { member: TeamMember }) {
  return (
    <li>
      {member.photo ? (
        <Image
          src={member.photo.src}
          width={member.photo.width}
          height={member.photo.height}
          alt={`Portrait of ${member.name}`}
          className="aspect-square w-full rounded-2xl object-cover"
        />
      ) : (
        <div className="flex aspect-square w-full items-center justify-center rounded-2xl border border-dashed border-slate-300 bg-slate-50">
          <PendingTag>Photo pending</PendingTag>
        </div>
      )}
      <h3 className="mt-5 text-lg font-semibold text-slate-950">
        {member.name}
      </h3>
      <p className="text-sm font-medium text-emerald-700">{member.role}</p>
      {member.contributions.length > 0 && (
        <ul className="mt-3 list-disc space-y-1.5 pl-5 text-[0.95rem] leading-6 text-slate-600">
          {member.contributions.map((item) => (
            <li key={item}>{item}</li>
          ))}
        </ul>
      )}
      {member.links.length > 0 && (
        <ul className="mt-3 flex flex-wrap gap-x-4">
          {member.links.map((link) => (
            <li key={link.href}>
              <a
                href={link.href}
                className="inline-flex min-h-11 items-center text-sm font-semibold text-slate-950 underline decoration-slate-300 decoration-2 underline-offset-4 hover:decoration-emerald-500"
                {...(link.href.startsWith("http")
                  ? { target: "_blank", rel: "noopener noreferrer" }
                  : {})}
              >
                {link.label}
              </a>
            </li>
          ))}
        </ul>
      )}
    </li>
  );
}

function PlaceholderCard() {
  return (
    <li>
      <div className="flex aspect-square w-full items-center justify-center rounded-2xl border border-dashed border-slate-300 bg-slate-50">
        <PendingTag>Photo pending</PendingTag>
      </div>
      <p className="mt-5 text-lg font-semibold text-slate-400">Full name</p>
      <p className="text-sm font-medium text-slate-400">Role</p>
      <p className="mt-3 text-[0.95rem] leading-6 text-slate-400">
        Individual contributions and approved contact links appear here.
      </p>
    </li>
  );
}

export default function TeamPage() {
  const hasMembers = team.members.length > 0;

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
              className="aspect-[16/9] w-full rounded-3xl object-cover sm:aspect-[21/9]"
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

          {!hasMembers && (
            <p
              role="note"
              className="mt-8 max-w-2xl rounded-xl bg-amber-100 px-4 py-3 text-sm leading-6 text-amber-950"
            >
              Team information has not been added yet. The cards below show the
              layout only; the number of cards does not reflect the size of the
              team.
            </p>
          )}

          <ul className="mt-12 grid gap-x-8 gap-y-14 sm:grid-cols-2 lg:grid-cols-4">
            {hasMembers
              ? team.members.map((member) => (
                  <MemberCard key={member.name} member={member} />
                ))
              : Array.from({ length: PLACEHOLDER_CARDS }, (_, index) => (
                  <PlaceholderCard key={index} />
                ))}
          </ul>
        </Container>
      </section>
    </>
  );
}
