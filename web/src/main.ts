import "@fontsource/patrick-hand/400.css";
import * as tuner from "./tuner.ts";
import { GROUPS } from "./tunings.ts";
import { createPicker } from "./picker.ts";

const canvas = document.querySelector("canvas")!;
const button = document.querySelector<HTMLButtonElement>("#start")!;
const label = button.querySelector(".label")!;
// The canvas draws its text in the handwritten face, so it waits for the face to load, briefly.
await Promise.race([document.fonts.load('40px "Patrick Hand"'), new Promise((done) => setTimeout(done, 1500))]);
const instance = await tuner.init();
tuner.attach(instance, canvas);

const tunings = new Map(GROUPS.flatMap((group) => group.tunings).map((tuning) => [tuning.id, tuning]));
let remembered = "chromatic";
try {
  remembered = localStorage.getItem("tuning") ?? remembered;
} catch {}
createPicker(document.querySelector("#tuning")!, document.querySelector("#sheet")!, tunings.get(remembered) ?? tunings.get("chromatic")!, (tuning) => {
  tuner.setTuning(instance, new Uint8Array(tuning.notes), tuning.flats ?? false);
  try {
    localStorage.setItem("tuning", tuning.id);
  } catch {}
});

const fit = () => {
  const density = Math.min(3, window.devicePixelRatio || 1);
  canvas.width = Math.round(canvas.clientWidth * density);
  canvas.height = Math.round(canvas.clientHeight * density);
};
new ResizeObserver(fit).observe(canvas);
fit();

let last = performance.now();
const loop = (now: number) => {
  tuner.frame(instance, (now - last) / 1000);
  last = now;
  requestAnimationFrame(loop);
};
requestAnimationFrame(loop);

let context: AudioContext | null = null;
let wakeLock: WakeLockSentinel | null = null;

const keepAwake = async () => {
  try {
    if ("wakeLock" in navigator && document.visibilityState === "visible") wakeLock = await navigator.wakeLock.request("screen");
  } catch {
    wakeLock = null;
  }
};

const start = async () => {
  context = new AudioContext({ latencyHint: "interactive" });
  // Created inside the tap so that iOS lets it run; the microphone prompt follows.
  await context.resume();
  const stream = await navigator.mediaDevices.getUserMedia({
    audio: { echoCancellation: false, noiseSuppression: false, autoGainControl: false },
  });
  await context.audioWorklet.addModule(`${import.meta.env.BASE_URL}capture.js`);
  const source = context.createMediaStreamSource(stream);
  const capture = new AudioWorkletNode(context, "capture", { numberOfInputs: 1, numberOfOutputs: 0 });
  capture.port.onmessage = (event: MessageEvent<Float32Array>) => tuner.pushSamples(instance, event.data);
  source.connect(capture);
  tuner.listen(instance, Math.round(context.sampleRate));
  await keepAwake();
};

button.hidden = false;
button.addEventListener("click", async () => {
  label.textContent = "waking up…";
  try {
    await start();
    button.hidden = true;
  } catch (error) {
    console.error(error);
    context?.close();
    context = null;
    label.textContent = "no microphone :( tap to try again";
  }
});

document.addEventListener("visibilitychange", () => {
  if (document.visibilityState !== "visible" || !context) return;
  context.resume();
  if (!wakeLock || wakeLock.released) keepAwake();
});
