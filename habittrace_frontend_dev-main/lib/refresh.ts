"use client";

import { useEffect } from "react";

export const DATA_CHANGED = "habittrace:data-changed";

export function notifyDataChanged() {
  if (typeof window !== "undefined")
    window.dispatchEvent(new Event(DATA_CHANGED));
}

/**
 * Soft-refresh after successful writes and when the tab becomes visible again.
 * Does not refresh on window focus (avoids reloads when clicking DevTools/other apps).
 * Calls `refresh(true)` so loaders can skip full-page loading states.
 */
export function useDataRefresh(refresh: (soft?: boolean) => unknown) {
  useEffect(() => {
    let timer: ReturnType<typeof setTimeout>;
    const schedule = () => {
      clearTimeout(timer);
      timer = setTimeout(() => refresh(true), 250);
    };
    const visible = () => {
      if (document.visibilityState === "visible") schedule();
    };
    window.addEventListener(DATA_CHANGED, schedule);
    document.addEventListener("visibilitychange", visible);
    return () => {
      clearTimeout(timer);
      window.removeEventListener(DATA_CHANGED, schedule);
      document.removeEventListener("visibilitychange", visible);
    };
  }, [refresh]);
}
