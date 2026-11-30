"use client";

import {
  useCallback,
  useEffect,
  useLayoutEffect,
  useRef,
  useState,
  type CSSProperties,
} from "react";
import { usePathname, useRouter } from "next/navigation";
import { supabase } from "@/lib/supabase";
import {
  OPEN_TUTORIAL_EVENT,
  TUTORIAL_STEPS,
  TUTORIAL_VERSION,
  findTutorialTarget,
  shouldOfferTutorial,
  type TutorialStep,
} from "@/lib/tutorial";

type AppTutorialProps = {
  userId: string;
  metadata: Record<string, unknown>;
};

type Rect = { top: number; left: number; width: number; height: number };

const PAD = 10;
const CARD_WIDTH = 340;
const CARD_EST_HEIGHT = 280;

function measure(el: HTMLElement): Rect {
  const r = el.getBoundingClientRect();
  return {
    top: r.top - PAD,
    left: r.left - PAD,
    width: r.width + PAD * 2,
    height: r.height + PAD * 2,
  };
}

function isFixedOrSticky(el: HTMLElement) {
  const pos = window.getComputedStyle(el).position;
  return pos === "fixed" || pos === "sticky";
}

/** Keep the tip card fully on-screen, near the highlighted target when possible. */
function cardStyle(rect: Rect | null, step: TutorialStep): CSSProperties {
  const vw = window.innerWidth;
  const vh = window.innerHeight;
  const width = Math.min(CARD_WIDTH, vw - 24);
  const gap = 14;

  if (!rect) {
    return {
      position: "fixed",
      left: "50%",
      top: "50%",
      transform: "translate(-50%, -50%)",
      width,
      maxHeight: vh - 24,
      overflowY: "auto",
    };
  }

  const placement =
    step.placement === "auto"
      ? rect.top > vh * 0.5
        ? "top"
        : "bottom"
      : (step.placement ?? "bottom");

  let top = 12;
  let left = 12;

  if (placement === "left") {
    left = rect.left - gap - width;
    top = rect.top + rect.height / 2 - CARD_EST_HEIGHT / 2;
  } else if (placement === "right") {
    left = rect.left + rect.width + gap;
    top = rect.top + rect.height / 2 - CARD_EST_HEIGHT / 2;
  } else if (placement === "top") {
    left = rect.left + rect.width / 2 - width / 2;
    top = rect.top - gap - CARD_EST_HEIGHT;
  } else {
    left = rect.left + rect.width / 2 - width / 2;
    top = rect.top + rect.height + gap;
  }

  // Clamp so Skip / Next always stay reachable.
  left = Math.min(Math.max(12, left), vw - width - 12);
  top = Math.min(Math.max(12, top), Math.max(12, vh - CARD_EST_HEIGHT - 12));

  return {
    position: "fixed",
    left,
    top,
    width,
    maxHeight: vh - 24,
    overflowY: "auto",
  };
}

export default function AppTutorial({ userId, metadata }: AppTutorialProps) {
  const router = useRouter();
  const pathname = usePathname();
  const [open, setOpen] = useState(false);
  const [step, setStep] = useState(0);
  const [saving, setSaving] = useState(false);
  const [rect, setRect] = useState<Rect | null>(null);
  const [ready, setReady] = useState(false);
  const savingRef = useRef(false);
  const autoOpenedRef = useRef(false);
  const highlightedRef = useRef<HTMLElement | null>(null);
  const cardRef = useRef<HTMLDivElement | null>(null);

  const current = TUTORIAL_STEPS[step];
  const isFirst = step === 0;
  const isLast = step === TUTORIAL_STEPS.length - 1;

  const clearHighlight = useCallback(() => {
    const el = highlightedRef.current;
    if (!el) return;
    el.style.zIndex = "";
    el.style.position = "";
    el.classList.remove("tutorial-target-live");
    highlightedRef.current = null;
  }, []);

  const closeAndPersist = useCallback(async () => {
    clearHighlight();
    setOpen(false);
    setStep(0);
    setRect(null);
    setReady(false);
    if (savingRef.current) return;
    savingRef.current = true;
    setSaving(true);
    try {
      await supabase.auth.updateUser({
        data: {
          tutorial: {
            completed: true,
            version: TUTORIAL_VERSION,
            completed_at: new Date().toISOString(),
          },
        },
      });
    } catch (error) {
      console.warn("Could not save tutorial completion:", error);
    } finally {
      savingRef.current = false;
      setSaving(false);
    }
  }, [clearHighlight]);

  const goToStep = useCallback(
    (index: number) => {
      clearHighlight();
      setReady(false);
      setRect(null);
      const next = Math.max(0, Math.min(TUTORIAL_STEPS.length - 1, index));
      setStep(next);
      const targetRoute = TUTORIAL_STEPS[next]?.route;
      if (targetRoute && targetRoute !== pathname) {
        router.push(targetRoute);
      }
    },
    [clearHighlight, pathname, router],
  );

  useEffect(() => {
    const openManual = () => {
      clearHighlight();
      setStep(0);
      setReady(false);
      setRect(null);
      setOpen(true);
      router.push("/dashboard");
    };
    window.addEventListener(OPEN_TUTORIAL_EVENT, openManual);
    return () => window.removeEventListener(OPEN_TUTORIAL_EVENT, openManual);
  }, [clearHighlight, router]);

  useEffect(() => {
    if (!userId || autoOpenedRef.current) return;
    if (!shouldOfferTutorial(metadata)) return;
    autoOpenedRef.current = true;
    const timer = window.setTimeout(() => {
      setStep(0);
      setOpen(true);
    }, 500);
    return () => window.clearTimeout(timer);
  }, [userId, metadata]);

  // Locate target after navigation / resize; keep rect in sync with live layout.
  useLayoutEffect(() => {
    if (!open) return;
    let cancelled = false;
    let tries = 0;
    let raf = 0;

    const syncRect = () => {
      const el = highlightedRef.current;
      if (!el || cancelled) return;
      setRect(measure(el));
    };

    const apply = () => {
      if (cancelled) return;
      clearHighlight();
      const targetId = current?.target;
      if (!targetId) {
        setRect(null);
        setReady(true);
        return;
      }
      const el = findTutorialTarget(targetId);
      if (!el) {
        tries += 1;
        if (tries < 25) {
          window.setTimeout(apply, 80);
          return;
        }
        setRect(null);
        setReady(true);
        return;
      }

      // Fixed launchers are already on-screen; smooth scroll shifts measurements.
      if (!isFixedOrSticky(el)) {
        el.scrollIntoView({ block: "nearest", inline: "nearest", behavior: "auto" });
      }

      const style = window.getComputedStyle(el);
      if (style.position === "static") el.style.position = "relative";
      el.style.zIndex = "10040";
      el.classList.add("tutorial-target-live");
      highlightedRef.current = el;

      // Two frames: after scroll/layout, then after paint (avoids stale coords).
      requestAnimationFrame(() => {
        if (cancelled) return;
        syncRect();
        setReady(true);
        raf = requestAnimationFrame(syncRect);
      });
    };

    const timer = window.setTimeout(apply, current?.route ? 140 : 0);
    const onResize = () => syncRect();
    window.addEventListener("resize", onResize);
    window.addEventListener("scroll", onResize, true);
    return () => {
      cancelled = true;
      window.clearTimeout(timer);
      cancelAnimationFrame(raf);
      window.removeEventListener("resize", onResize);
      window.removeEventListener("scroll", onResize, true);
    };
  }, [open, step, current, pathname, clearHighlight]);

  useEffect(() => () => clearHighlight(), [clearHighlight]);

  // After the tip card mounts, re-clamp using its real height so Next stays visible.
  useLayoutEffect(() => {
    if (!open || !ready || !rect || !cardRef.current) return;
    const card = cardRef.current;
    const vh = window.innerHeight;
    const cardHeight = card.getBoundingClientRect().height;
    const maxTop = Math.max(12, vh - cardHeight - 12);
    const currentTop = parseFloat(card.style.top || "12");
    if (currentTop > maxTop) {
      card.style.top = `${maxTop}px`;
    }
  }, [open, ready, rect, step]);

  if (!open || !current) return null;

  const vw = typeof window !== "undefined" ? window.innerWidth : 0;
  const vh = typeof window !== "undefined" ? window.innerHeight : 0;

  const pads = rect
    ? [
        { top: 0, left: 0, width: vw, height: Math.max(0, rect.top) },
        {
          top: rect.top,
          left: 0,
          width: Math.max(0, rect.left),
          height: rect.height,
        },
        {
          top: rect.top,
          left: rect.left + rect.width,
          width: Math.max(0, vw - rect.left - rect.width),
          height: rect.height,
        },
        {
          top: rect.top + rect.height,
          left: 0,
          width: vw,
          height: Math.max(0, vh - rect.top - rect.height),
        },
      ]
    : [{ top: 0, left: 0, width: "100%" as const, height: "100%" as const }];

  return (
    <div className="fixed inset-0 z-[10030]" role="dialog" aria-modal="true" aria-label="App tutorial">
      {pads.map((pad, index) => (
        <div
          key={index}
          aria-hidden="true"
          className="fixed bg-slate-950/55"
          style={{
            top: pad.top,
            left: pad.left,
            width: pad.width,
            height: pad.height,
          }}
        />
      ))}

      {rect && (
        <div
          aria-hidden="true"
          className="pointer-events-none fixed rounded-xl shadow-[0_0_0_3px_#34d399,0_0_0_7px_rgba(52,211,153,0.28)]"
          style={{
            top: rect.top,
            left: rect.left,
            width: rect.width,
            height: rect.height,
          }}
        />
      )}

      <div
        ref={cardRef}
        className="z-[10050] rounded-2xl border border-slate-200 bg-white p-4 shadow-2xl"
        style={cardStyle(rect, current)}
      >
        <div className="flex items-start justify-between gap-3">
          <div>
            <p className="text-[11px] font-bold uppercase tracking-[0.14em] text-slate-500">
              Tour · {step + 1} / {TUTORIAL_STEPS.length}
            </p>
            <h2 className="mt-1 text-base font-semibold text-slate-950">
              {current.title}
            </h2>
          </div>
          <button
            type="button"
            className="btn-secondary !min-h-9 !px-2.5 !py-1 text-sm"
            disabled={saving}
            onClick={() => void closeAndPersist()}
            aria-label="Close tutorial"
          >
            ×
          </button>
        </div>

        <div className="mt-3 h-1.5 overflow-hidden rounded-full bg-slate-100">
          <div
            className="h-full rounded-full bg-emerald-500 transition-[width] duration-200"
            style={{ width: `${((step + 1) / TUTORIAL_STEPS.length) * 100}%` }}
          />
        </div>

        <p className="mt-3 text-sm leading-relaxed text-slate-600">{current.body}</p>
        {current.action && (
          <p className="mt-2 rounded-lg bg-emerald-50 px-3 py-2 text-xs font-medium text-emerald-900 ring-1 ring-emerald-100">
            {current.action}
          </p>
        )}
        {!ready && current.target && (
          <p className="mt-2 text-xs text-slate-400">Finding the control…</p>
        )}

        <div className="mt-4 flex flex-wrap items-center gap-2">
          <button
            type="button"
            className="btn-secondary"
            disabled={saving}
            onClick={() => void closeAndPersist()}
          >
            Skip tour
          </button>
          <div className="ml-auto flex gap-2">
            {!isFirst && (
              <button
                type="button"
                className="btn-secondary"
                disabled={saving}
                onClick={() => goToStep(step - 1)}
              >
                Back
              </button>
            )}
            {isLast ? (
              <button
                type="button"
                className="btn-primary"
                disabled={saving}
                onClick={() => void closeAndPersist()}
              >
                {saving ? "Saving…" : "Finish"}
              </button>
            ) : (
              <button
                type="button"
                className="btn-primary"
                disabled={saving}
                onClick={() => goToStep(step + 1)}
              >
                Next
              </button>
            )}
          </div>
        </div>
      </div>
    </div>
  );
}
