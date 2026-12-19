import "@fontsource/patrick-hand/400.css";
import * as tuner from "./tuner.ts";
import { paint } from "./draw.ts";
import { createPicker } from "./picker.ts";
import { tuningById, type Tuning } from "./tunings.ts";

const canvas = document.querySelector("canvas")!;
const start = document.querySelector<HTMLButtonElement>("#start")!;
const startLabel = start.querySelector(".label")!;

const remembered = (): string | null => {
  try {
    return localStorage.getItem("tuning");
  } catch {
    return null;
  }
};

const remember = (tuning: Tuning) => {
  try {
    localStorage.setItem("tuning", tuning.id);
  } catch {}
};

const openMicrophone = async () => {
  const context = new AudioContext({ latencyHint: "interactive" });
  try {
    await context.resume();
    const stream = await navigator.mediaDevices.getUserMedia({
      audio: { echoCancellation: false, noiseSuppression: false, autoGainControl: false },
    });
    await context.audioWorklet.addModule(`${import.meta.env.BASE_URL}capture.js`);
    const capture = new AudioWorkletNode(context, "capture", { numberOfInputs: 1, numberOfOutputs: 0 });
    capture.port.onmessage = (event: MessageEvent<Float32Array>) => tuner.pushSamples(instance, event.data);
    context.createMediaStreamSource(stream).connect(capture);
    return context;
  } catch (error) {
    context.close();
    throw error;
  }
};

let wakeLock: WakeLockSentinel | null = null;
const keepAwake = async () => {
  if (!("wakeLock" in navigator) || document.visibilityState !== "visible") return;
  if (wakeLock && !wakeLock.released) return;
  try {
    wakeLock = await navigator.wakeLock.request("screen");
  } catch {
    wakeLock = null;
  }
};

const fit = () => {
  const density = Math.min(3, window.devicePixelRatio || 1);
  canvas.width = Math.round(canvas.clientWidth * density);
  canvas.height = Math.round(canvas.clientHeight * density);
};

await Promise.race([document.fonts.load('40px "Patrick Hand"'), new Promise((done) => setTimeout(done, 1500))]);
const instance = await tuner.init();
const reading = tuner.createReading();
let tuning = tuningById(remembered());
let microphone: AudioContext | null = null;

createPicker(document.querySelector("#tuning")!, document.querySelector("#sheet")!, tuning, (chosen) => {
  tuning = chosen;
  tuner.setTuning(instance, new Uint8Array(chosen.notes));
  remember(chosen);
});

new ResizeObserver(fit).observe(canvas);
fit();

let last = performance.now();
const frame = (now: number) => {
  tuner.update(instance, reading, (now - last) / 1000);
  paint(canvas, reading, tuning);
  last = now;
  requestAnimationFrame(frame);
};
requestAnimationFrame(frame);

start.hidden = false;
start.addEventListener("click", async () => {
  startLabel.textContent = "waking up…";
  try {
    microphone = await openMicrophone();
    tuner.listen(instance, Math.round(microphone.sampleRate));
    start.hidden = true;
    await keepAwake();
  } catch (error) {
    console.error(error);
    startLabel.textContent = "no microphone :( tap to try again";
  }
});

document.addEventListener("visibilitychange", () => {
  if (document.visibilityState !== "visible" || !microphone) return;
  microphone.resume();
  keepAwake();
});
