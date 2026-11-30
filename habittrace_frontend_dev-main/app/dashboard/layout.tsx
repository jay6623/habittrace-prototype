"use client";
import { useEffect, useState } from "react";
import { usePathname, useRouter } from "next/navigation";
import GroupPlanUpdates from "@/components/group/group-plan-updates";
import Sidebar from "@/components/layout/sidebar";
import TopBar from "@/components/layout/topbar";
import MobileNav from "@/components/mobile/mobile-nav";
import PlanTabs from "@/components/layout/plan-tabs";
import CoachChat from "@/components/coach-chat";
import AppTutorial from "@/components/tutorial/app-tutorial";
import Dialog from "@/components/ui/dialog";
import { useAuth } from "@/app/providers";
export default function DashboardLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  const { user, loading } = useAuth();
  const router = useRouter();
  const pathname = usePathname();
  const [coach, setCoach] = useState(false);
  useEffect(() => {
    const openCoach = () => setCoach(true);
    window.addEventListener("habittrace:open-coach", openCoach);
    return () => window.removeEventListener("habittrace:open-coach", openCoach);
  }, []);
  useEffect(() => {
    if (!loading && !user)
      router.replace("/login");
  }, [user, loading, pathname, router]);
  if (loading)
    return (
      <div className="grid min-h-dvh place-items-center" role="status">
        Loading your workspace…
      </div>
    );
  if (!user) return null;
  return (
    <div className="flex min-h-dvh bg-slate-50">
      <a
        href="#main-content"
        className="sr-only focus:not-sr-only focus:fixed focus:z-50 focus:bg-white focus:p-4"
      >
        Skip to content
      </a>
      <Sidebar />
      <div className="min-w-0 flex-1">
        <TopBar />
        <main
          id="main-content"
          data-mobile-layout="compact"
          className={
            pathname.startsWith("/dashboard/group")
              ? "w-full px-3 pb-[calc(10rem+env(safe-area-inset-bottom))] pt-3 lg:pt-6 sm:px-4 lg:pb-24"
              : "mx-auto max-w-7xl px-3 pb-[calc(10rem+env(safe-area-inset-bottom))] pt-3 sm:px-6 lg:pb-24 lg:pt-6"
          }
        >
          {/\/dashboard\/(habits|scheduler)(\/(unlogged|generate))?$/.test(
            pathname,
          ) && <PlanTabs />}
          {children}
          {pathname.startsWith("/dashboard/group") && (
            <div className="mt-5">
              <GroupPlanUpdates key={user.id} />
            </div>
          )}
        </main>
      </div>
      <MobileNav />
      <button
        type="button"
        onClick={() => setCoach(true)}
        aria-label="Ask coach"
        data-tutorial="ask-coach"
        className="mobile-coach-launcher group fixed bottom-24 right-4 z-30 inline-flex items-center gap-2.5 rounded-full border border-emerald-300/40 bg-slate-950 px-4 py-3 text-sm font-semibold text-white shadow-[0_14px_30px_-10px_rgba(15,23,42,0.65),0_0_0_1px_rgba(15,23,42,0.12)] transition duration-200 hover:-translate-y-0.5 hover:border-emerald-300/70 hover:bg-slate-900 hover:shadow-[0_18px_36px_-12px_rgba(15,23,42,0.7)] focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-emerald-400 active:translate-y-0 lg:bottom-6 lg:right-6 lg:px-5"
      >
        <span
          aria-hidden="true"
          className="grid h-7 w-7 place-items-center rounded-full bg-emerald-400/20 text-emerald-300 ring-1 ring-emerald-300/30 transition group-hover:bg-emerald-400/30"
        >
          <svg width="15" height="15" viewBox="0 0 24 24" fill="none">
            <path
              d="M5 12a7 7 0 0 1 7-7h0a7 7 0 0 1 7 7v5.2c0 .9-.7 1.6-1.6 1.6H12a7 7 0 0 1-7-7Z"
              stroke="currentColor"
              strokeWidth="1.8"
              strokeLinejoin="round"
            />
            <path
              d="M9 11.5h6M9 14.5h3.5"
              stroke="currentColor"
              strokeWidth="1.8"
              strokeLinecap="round"
            />
          </svg>
        </span>
        <span>Ask coach</span>
      </button>

      {coach && (
        <Dialog variant="coach" title="Plan with your coach" onClose={() => setCoach(false)}>
          <p className="mb-3 shrink-0 text-sm text-slate-500 group-data-[compact-height=true]/coach:hidden">
            Ask about your schedule or make a plan. Review proposed changes
            before applying them.
          </p>
          <div className="min-h-0 min-w-0 flex-1">
            <CoachChat />
          </div>
        </Dialog>
      )}

      <AppTutorial
        key={user.id}
        userId={user.id}
        metadata={(user.user_metadata ?? {}) as Record<string, unknown>}
      />
    </div>
  );
}
