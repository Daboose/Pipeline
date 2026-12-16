/**
 * Records who uses Pipeline, for REPORTRA (Robert, 2026-12-16; design AAADESIGN/app-usage-tracking.md). Used by pipelineApp
 * (desktop) and pipelineMobile (phone). It records that the screen was opened and the minutes it is in use, and nothing else.
 * A minute counts only while the screen is showing AND was touched, clicked, scrolled or typed in during the last 15 minutes.
 * Each whole minute is sent as it completes, because leaving the page loses anything not sent. It never bothers the person:
 * every error is swallowed.
 */
import recordUse from "@salesforce/apex/ZB_PIPELINE_UsageRecorder.recordUse";

export const IDLE_MS = 15 * 60 * 1000;
export const SAMPLE_MS = 10 * 1000;
export const MINUTE_MS = 60 * 1000;
export const OPEN_DELAY_MS = 3000; // a moment after the start, so Pipeline's own loading is not held up
export const RETURN_MS = 30 * 60 * 1000;
const INPUTS = ["pointermove", "pointerdown", "keydown", "wheel"];

const send = (onPhone, opened, minutes) => {
  try {
    const call = recordUse({ onPhone, opened, minutes });
    if (call && call.catch) call.catch(() => {});
  } catch {
    // recording never bothers the person
  }
};

const isShowing = (host) => {
  try {
    if (document.visibilityState === "hidden") return false;
    const box = host.getBoundingClientRect();
    return box.width > 0 && box.height > 0;
  } catch {
    return false;
  }
};

/**
 * Starts recording and gives back the function that stops it (call it in disconnectedCallback).
 * host: the component's own element; onPhone: true for the phone screen. The Salesforce phone app keeps the page alive when it is
 * put away, so on the phone coming back after 30 minutes or more counts as another open.
 */
export function startUse(host, onPhone) {
  let lastInput = Date.now();
  let lastSample = lastInput;
  let lastShowing = lastInput;
  let banked = 0;
  const onInput = () => {
    lastInput = Date.now();
  };
  const sample = () => {
    const now = Date.now();
    // a long gap (computer asleep, page in the background) never counts as more than two samples
    const gap = Math.min(now - lastSample, 2 * SAMPLE_MS);
    lastSample = now;
    if (!isShowing(host)) return;
    if (onPhone && now - lastShowing >= RETURN_MS) {
      lastInput = now;
      send(onPhone, true, 0);
    }
    lastShowing = now;
    if (gap <= 0 || now - lastInput > IDLE_MS) return;
    banked += gap;
    if (banked >= MINUTE_MS) {
      const minutes = Math.floor(banked / MINUTE_MS);
      banked -= minutes * MINUTE_MS;
      send(onPhone, false, minutes);
    }
  };
  INPUTS.forEach((t) =>
    window.addEventListener(t, onInput, { capture: true, passive: true })
  );
  // eslint-disable-next-line @lwc/lwc/no-async-operation
  const openTimer = setTimeout(() => send(onPhone, true, 0), OPEN_DELAY_MS);
  // eslint-disable-next-line @lwc/lwc/no-async-operation
  const timer = setInterval(sample, SAMPLE_MS);
  return () => {
    clearTimeout(openTimer);
    clearInterval(timer);
    INPUTS.forEach((t) =>
      window.removeEventListener(t, onInput, { capture: true })
    );
  };
}
