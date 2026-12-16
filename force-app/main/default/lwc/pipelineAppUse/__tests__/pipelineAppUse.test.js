import { startUse, OPEN_DELAY_MS, IDLE_MS, RETURN_MS } from "c/pipelineAppUse";
import recordUse from "@salesforce/apex/ZB_PIPELINE_UsageRecorder.recordUse";

jest.mock(
  "@salesforce/apex/ZB_PIPELINE_UsageRecorder.recordUse",
  () => ({ default: jest.fn() }),
  { virtual: true }
);

const MINUTE = 60 * 1000;
let box;
let stop;
const host = { getBoundingClientRect: () => box };
const opens = () => recordUse.mock.calls.filter(([a]) => a.opened).length;
const minutes = () => recordUse.mock.calls.reduce((n, [a]) => n + a.minutes, 0);

describe("c-pipeline-app-use", () => {
  beforeEach(() => {
    jest.useFakeTimers();
    recordUse.mockReset();
    recordUse.mockResolvedValue(undefined);
    box = { width: 100, height: 100 };
  });
  afterEach(() => {
    stop();
    jest.useRealTimers();
  });

  it("records the open a moment after the start, then each whole minute", () => {
    stop = startUse(host, false);
    expect(recordUse).not.toHaveBeenCalled();
    jest.advanceTimersByTime(OPEN_DELAY_MS);
    expect(recordUse).toHaveBeenCalledWith({
      onPhone: false,
      opened: true,
      minutes: 0
    });
    jest.advanceTimersByTime(3 * MINUTE);
    expect(opens()).toBe(1);
    expect(minutes()).toBe(3);
  });

  it("counts nothing while it is not showing, or untouched for 15 minutes", () => {
    stop = startUse(host, false);
    box = { width: 0, height: 0 };
    jest.advanceTimersByTime(5 * MINUTE);
    expect(minutes()).toBe(0);
    box = { width: 100, height: 100 };
    window.dispatchEvent(new CustomEvent("keydown"));
    jest.advanceTimersByTime(IDLE_MS + 10 * MINUTE);
    expect(minutes()).toBe(15);
    window.dispatchEvent(new CustomEvent("pointerdown"));
    jest.advanceTimersByTime(MINUTE);
    expect(minutes()).toBe(16);
  });

  it("counts a return to the phone after 30 minutes as an open, and never on the desktop", () => {
    const away = (onPhone, ms) => {
      recordUse.mockClear();
      box = { width: 100, height: 100 };
      stop = startUse(host, onPhone);
      jest.advanceTimersByTime(MINUTE);
      box = { width: 0, height: 0 };
      jest.advanceTimersByTime(ms);
      box = { width: 100, height: 100 };
      jest.advanceTimersByTime(MINUTE);
      stop();
      return opens();
    };
    expect(away(true, RETURN_MS)).toBe(2);
    expect(away(true, 10 * MINUTE)).toBe(1);
    expect(away(false, RETURN_MS)).toBe(1);
  });

  it("stops, and a refusal never reaches the person", async () => {
    recordUse.mockRejectedValue(new Error("no"));
    stop = startUse(host, true);
    jest.advanceTimersByTime(MINUTE);
    await Promise.resolve();
    recordUse.mockImplementation(() => {
      throw new Error("no");
    });
    jest.advanceTimersByTime(MINUTE);
    const before = recordUse.mock.calls.length;
    stop();
    jest.advanceTimersByTime(10 * MINUTE);
    expect(recordUse.mock.calls.length).toBe(before);
  });
});
