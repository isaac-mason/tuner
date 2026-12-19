import type { Reading } from "./tuner.ts";
import { noteName, octaveOf, type Tuning } from "./tunings.ts";

type Point = [number, number];
type Colour = [number, number, number];
type Context = CanvasRenderingContext2D;
type Mood = "asleep" | "happy" | "curious" | "scared";
type Layout = { w: number; h: number; size: number; middle: number; cx: number; cy: number; radius: number };

const PAPER: Colour = [29, 27, 38];
const INK: Colour = [243, 234, 216];
const FAINT: Colour = [96, 91, 116];
const GREEN: Colour = [143, 227, 168];
const PEACH: Colour = [255, 196, 128];
const PINK: Colour = [255, 140, 164];
const FONT = `"Patrick Hand", "Comic Sans MS", ui-rounded, system-ui, sans-serif`;
const TAU = Math.PI * 2;
const SWEEP = Math.PI * 0.36;

const clamp = (value: number, low: number, high: number) => Math.max(low, Math.min(high, value));
const range = (from: number, to: number, step = 1) => Array.from({ length: Math.floor((to - from) / step) + 1 }, (_, i) => from + i * step);
const rgb = ([r, g, b]: Colour, alpha = 1) => `rgba(${r},${g},${b},${alpha})`;
const mix = (a: Colour, b: Colour, t: number): Colour => [0, 1, 2].map((i) => a[i] + (b[i] - a[i]) * t) as Colour;
const toneFor = (cents: number) => (Math.abs(cents) <= 5 ? GREEN : Math.abs(cents) <= 15 ? PEACH : PINK);
const rotate = ([x, y]: Point, a: number): Point => [x * Math.cos(a) - y * Math.sin(a), x * Math.sin(a) + y * Math.cos(a)];

const moodOf = (presence: number, cents: number): Mood => {
  if (presence < 0.3) return "asleep";
  if (Math.abs(cents) <= 5) return "happy";
  return Math.abs(cents) > 25 ? "scared" : "curious";
};

let boil = 0;
let counter = 0;
const jitter = (amount: number) => {
  const x = Math.sin(++counter * 12.9898 + boil * 78.233) * 43758.5453;
  return (x - Math.floor(x) - 0.5) * 2 * amount;
};
const wobble = (points: Point[], amount: number) => points.map(([x, y]): Point => [x + jitter(amount), y + jitter(amount)]);

const style = (c: Context, colour: string, width: number) => {
  c.strokeStyle = colour;
  c.lineWidth = width;
};

const trace = (c: Context, points: Point[], closed: boolean) => {
  const mid = (p: Point, q: Point): Point => [(p[0] + q[0]) / 2, (p[1] + q[1]) / 2];
  c.beginPath();
  if (closed) {
    c.moveTo(...mid(points[points.length - 1], points[0]));
    points.forEach((p, i) => c.quadraticCurveTo(...p, ...mid(p, points[(i + 1) % points.length])));
    c.closePath();
    return;
  }
  c.moveTo(...points[0]);
  for (let i = 1; i < points.length - 1; i++) c.quadraticCurveTo(...points[i], ...mid(points[i], points[i + 1]));
  c.lineTo(...points[points.length - 1]);
};

const stroke = (c: Context, points: Point[], amount: number, fill?: string) => {
  const closed = fill !== undefined;
  trace(c, wobble(points, amount), closed);
  if (fill) {
    c.fillStyle = fill;
    c.fill();
  }
  c.stroke();
};

const line = (c: Context, [x1, y1]: Point, [x2, y2]: Point, amount: number) => {
  const steps = Math.max(2, Math.round(Math.hypot(x2 - x1, y2 - y1) / 22));
  stroke(c, range(0, steps).map((i): Point => [x1 + ((x2 - x1) * i) / steps, y1 + ((y2 - y1) * i) / steps]), amount);
};

const ellipse = (c: Context, [x, y]: Point, rx: number, ry: number, amount: number, fill = "") => {
  stroke(c, range(0, 13).map((i): Point => [x + Math.cos((i / 14) * TAU) * rx, y + Math.sin((i / 14) * TAU) * ry]), amount, fill);
};

const dot = (c: Context, [x, y]: Point, rx: number, ry: number, colour: string) => {
  c.fillStyle = colour;
  c.beginPath();
  c.ellipse(x, y, rx, ry, 0, 0, TAU);
  c.fill();
};

const write = (c: Context, value: string, [x, y]: Point, px: number, colour: string, tilt = 0.04) => {
  c.save();
  c.translate(x + jitter(px * 0.02), y + jitter(px * 0.02));
  c.rotate(jitter(tilt));
  c.font = `${Math.round(px)}px ${FONT}`;
  c.fillStyle = colour;
  c.fillText(value, 0, 0);
  c.restore();
};

const contexts = new WeakMap<HTMLCanvasElement, Context>();
const contextOf = (canvas: HTMLCanvasElement) => {
  if (!contexts.has(canvas)) contexts.set(canvas, canvas.getContext("2d")!);
  return contexts.get(canvas)!;
};

const layoutOf = (w: number, h: number): Layout => {
  const top = 72;
  const size = Math.min(w * 0.92, (h - top) / 1.1);
  return { w, h, size, middle: w / 2, cx: w / 2 + size * 0.06, cy: top + (h - top) / 2 - size * 0.06, radius: size * 0.44 };
};

const polar = (l: Layout, angle: number, distance: number): Point => [l.cx + Math.sin(angle) * distance, l.cy - Math.cos(angle) * distance];

const gauge = (c: Context, l: Layout, cents: number, presence: number) => {
  const inTune = presence > 0 && Math.abs(cents) <= 5;
  style(c, rgb(GREEN, inTune ? 0.18 + 0.2 * presence : 0.1), l.size * 0.07);
  stroke(c, range(-4, 4).map((i) => polar(l, (i / 40) * SWEEP, l.radius - l.size * 0.03)), l.size * 0.004);

  style(c, rgb(FAINT), Math.max(2, l.size * 0.006));
  stroke(c, range(-10, 10).map((i) => polar(l, (i / 10) * SWEEP, l.radius)), l.size * 0.003);

  for (const i of range(-50, 50, 5)) {
    const major = i % 25 === 0;
    const length = i === 0 ? 0.075 : major ? 0.06 : i % 10 === 0 ? 0.042 : 0.028;
    if (i === 0) style(c, rgb(INK), Math.max(3, l.size * 0.009));
    else style(c, rgb(FAINT, major ? 1 : 0.7), Math.max(1.5, l.size * 0.005));
    const angle = (i / 50) * SWEEP;
    line(c, polar(l, angle, l.radius - l.size * length), polar(l, angle, l.radius), l.size * 0.002);
  }

  for (const at of [-1, -0.5, 0.5, 1]) {
    const label = `${at > 0 ? "+" : ""}${at * 50}`;
    write(c, label, polar(l, at * SWEEP, l.radius - l.size * 0.1), l.size * 0.045, rgb(FAINT));
  }
};

const tail = (c: Context, l: Layout, tip: Point, fuzz: number, tone: Colour, time: number) => {
  const s = l.size;
  const length = Math.hypot(tip[0] - l.cx, tip[1] - l.cy);
  const dx = (tip[0] - l.cx) / length;
  const dy = (tip[1] - l.cy) / length;
  const sway = Math.sin(time * 2.6) * s * 0.008;
  const spine = range(0, 24).map((i): Point => {
    const t = i / 24;
    const bend = Math.sin(t * Math.PI) * (s * 0.025 + sway) * (1 - t * 0.5);
    return [l.cx + dx * length * t - dy * bend, l.cy + dy * length * t + dx * bend];
  });
  const width = s * 0.011;

  if (fuzz > 0.02) {
    const edge = (side: number) =>
      spine.map(([x, y], i): Point => {
        const puff = width * (1 + fuzz * 2.2 * Math.min(1, (i / 24) * 2.5)) * (i % 2 === 0 ? 1.45 : 0.85);
        return [x - dy * puff * side + jitter(s * 0.003 * fuzz), y + dx * puff * side + jitter(s * 0.003 * fuzz)];
      });
    const outline = [...edge(1), ...edge(-1).reverse()];
    c.beginPath();
    outline.forEach((p) => c.lineTo(...p));
    c.closePath();
    c.fillStyle = rgb(tone, 0.25 + 0.2 * fuzz);
    c.fill();
    style(c, rgb(tone), Math.max(1.5, s * 0.005));
    c.stroke();
  }

  style(c, rgb(tone), Math.max(3, width * 1.5));
  stroke(c, spine, s * 0.0015);
};

const face = (c: Context, r: number, s: number, mood: Mood, look: Point, presence: number) => {
  const ink = rgb(INK);
  const eyeX = r * 0.45;
  const eyeY = -r * 0.05;
  const lookLength = Math.hypot(...look) || 1;
  style(c, ink, Math.max(1.5, s * 0.006));

  for (const side of [-1, 1]) {
    const x = side * eyeX;
    if (mood === "asleep") stroke(c, [[x - r * 0.16, eyeY + r * 0.02], [x, eyeY + r * 0.12], [x + r * 0.16, eyeY + r * 0.02]], s * 0.001);
    if (mood === "happy") stroke(c, [[x - r * 0.16, eyeY + r * 0.06], [x, eyeY - r * 0.12], [x + r * 0.16, eyeY + r * 0.06]], s * 0.001);
    const pupil: Point = [x + (look[0] / lookLength) * r * 0.08, eyeY + (look[1] / lookLength) * r * 0.06];
    if (mood === "curious") dot(c, pupil, r * 0.1, r * 0.1, ink);
    if (mood === "scared") {
      c.lineWidth = Math.max(1.2, s * 0.004);
      ellipse(c, [x, eyeY], r * 0.2, r * 0.22, s * 0.0008, rgb(PAPER));
      dot(c, pupil, r * 0.07, r * 0.07, ink);
    }
  }

  c.lineWidth = Math.max(1.5, s * 0.006);
  if (mood === "scared") ellipse(c, [0, r * 0.38], r * 0.08, r * 0.1, s * 0.0008);
  else stroke(c, [[-r * 0.18, r * 0.25], [-r * 0.09, r * 0.34], [0, r * 0.25], [r * 0.09, r * 0.34], [r * 0.18, r * 0.25]], s * 0.0008);

  if (mood === "happy") for (const side of [-1, 1]) dot(c, [side * r * 0.72, r * 0.25], r * 0.15, r * 0.09, rgb(PINK, 0.4 * presence));
};

const cat = (c: Context, l: Layout, tip: Point, mood: Mood, presence: number, time: number) => {
  const s = l.size;
  const at = (dx: number, dy: number): Point => [l.cx + dx * s, l.cy + dy * s];
  const fill = rgb(PAPER);
  const breath = mood === "asleep" ? Math.sin(time * 1.6) * 0.004 : 0;

  style(c, rgb(FAINT, 0.6), Math.max(2, s * 0.0075));
  line(c, at(-0.42, 0.135), at(0.16, 0.135), s * 0.002);

  style(c, rgb(INK), Math.max(2, s * 0.0075));
  const back = [at(-0.2, -0.035 - breath), at(-0.1, -0.06 - breath), at(-0.01, -0.05 - breath)];
  stroke(c, [...back, at(0.055, -0.005), at(0.07, 0.07), at(0.04, 0.128), at(-0.08, 0.132), at(-0.22, 0.13), at(-0.27, 0.1)], s * 0.003, fill);

  const r = s * 0.066;
  const head = at(-0.255, 0.035);
  const facing = Math.atan2(tip[1] - head[1], tip[0] - head[0]) * 0.12 + 0.1;
  const tilt = mood === "asleep" ? -0.12 : clamp(facing, -0.2, 0.25);
  const ears = mood === "scared" ? [1.1, 1.45] : [0.95, 1.55];
  const outline = range(0, 17).flatMap((i): Point[] => {
    const a = (i / 18) * TAU;
    const point: Point = [Math.cos(a) * r * 1.15, Math.sin(a) * r * 0.95];
    if (i === 12) return [point, [-r * ears[0], -r * ears[1]]];
    if (i === 15) return [point, [r * ears[0], -r * ears[1]]];
    return [point];
  });

  c.save();
  c.translate(...head);
  c.rotate(tilt);
  stroke(c, outline, s * 0.0025, fill);
  face(c, r, s, mood, rotate([tip[0] - head[0], tip[1] - head[1]], -tilt), presence);
  c.restore();

  style(c, rgb(INK), Math.max(2, s * 0.0075));
  for (const x of [-0.3, -0.225]) ellipse(c, at(x, 0.118), s * 0.026, s * 0.016, s * 0.0015, fill);
};

const readout = (c: Context, l: Layout, reading: Reading, tuning: Tuning, tone: string) => {
  const y = l.cy + l.size * 0.28;
  if (reading.presence <= 0) {
    const waiting = reading.listening ? "play a string!" : "waking up the microphone…";
    write(c, waiting, [l.middle, y + l.size * 0.02], l.size * 0.055, rgb(FAINT), 0.03);
    return;
  }

  const [letter, ...accidental] = noteName(reading.note, tuning.flats);
  c.font = `${Math.round(l.size * 0.16)}px ${FONT}`;
  const right = l.middle + c.measureText(letter).width / 2 + l.size * 0.03;
  const cents = Math.round(reading.cents);
  const sign = cents > 0 ? "+" : "−";
  const hint = cents > 50 ? " · tune down" : cents < -50 ? " · tune up" : "";
  const offBy = cents === 0 ? "in tune!" : `${sign}${Math.abs(cents)} cents${hint}`;

  c.globalAlpha = reading.presence;
  write(c, letter, [l.middle, y], l.size * 0.16, tone, 0.05);
  if (accidental.length) write(c, accidental.join(""), [right, y - l.size * 0.04], l.size * 0.06, tone);
  write(c, String(octaveOf(reading.note)), [right, y + l.size * 0.04], l.size * 0.05, rgb(FAINT));
  write(c, `${reading.hertz.toFixed(1)} Hz  ·  ${offBy}`, [l.middle, y + l.size * 0.12], l.size * 0.048, rgb(INK, 0.85), 0.02);
  c.globalAlpha = 1;
};

const strings = (c: Context, l: Layout, reading: Reading, tuning: Tuning, tone: Colour) => {
  const count = tuning.notes.length;
  const chip = Math.min((l.w - 32) / (count * 1.22), l.size * 0.12);
  const gap = chip * 0.22;
  const left = l.middle - (count * chip + (count - 1) * gap) / 2 + chip / 2;
  const y = Math.min(l.h - chip - 26, l.cy + l.size * 0.48) + chip / 2;

  tuning.notes.forEach((note, i) => {
    const x = left + i * (chip + gap);
    const lit = i === reading.closest && reading.presence > 0;
    const letter = noteName(note, tuning.flats);
    const wide = letter.length > 1;
    if (lit) style(c, rgb(tone), Math.max(2.5, l.size * 0.007));
    else style(c, rgb(FAINT, 0.8), Math.max(1.5, l.size * 0.004));
    ellipse(c, [x, y], chip / 2, chip / 2, chip * 0.03, rgb(lit ? mix(PAPER, tone, 0.18) : PAPER));
    write(c, letter, [x - chip * 0.07, y], chip * (wide ? 0.42 : 0.5), rgb(INK, lit ? 1 : 0.6));
    write(c, String(octaveOf(note)), [x + chip * (wide ? 0.24 : 0.18), y + chip * 0.12], chip * 0.26, rgb(FAINT));
  });
};

const meter = (c: Context, l: Layout, level: number) => {
  const y = l.h - 14;
  const start: Point = [l.middle - l.size * 0.2, y];
  style(c, rgb(FAINT, 0.35), 3);
  line(c, start, [l.middle + l.size * 0.2, y], 1);
  if (level <= 0.01) return;
  style(c, rgb(FAINT), 3);
  line(c, start, [start[0] + l.size * 0.4 * Math.min(1, level), y], 1);
};

export const paint = (canvas: HTMLCanvasElement, reading: Reading, tuning: Tuning) => {
  const c = contextOf(canvas);
  const time = performance.now() / 1000;
  const density = canvas.width / Math.max(1, canvas.clientWidth);
  const l = layoutOf(canvas.width / density, canvas.height / density);
  const tone = mix(FAINT, toneFor(reading.cents), reading.presence);
  const mood = moodOf(reading.presence, reading.cents);
  const angle = clamp(reading.needle / 50, -1, 1) * SWEEP;
  const tip = polar(l, angle, l.radius + l.size * 0.01);
  const fuzz = reading.presence * clamp((Math.abs(reading.cents) - 20) / 25, 0, 1);

  boil = Math.floor(time * 7);
  counter = 0;
  c.setTransform(density, 0, 0, density, 0, 0);
  c.fillStyle = rgb(PAPER);
  c.fillRect(0, 0, l.w, l.h);
  c.lineCap = "round";
  c.lineJoin = "round";
  c.textAlign = "center";
  c.textBaseline = "middle";

  gauge(c, l, reading.cents, reading.presence);
  tail(c, l, tip, fuzz, tone, time);
  cat(c, l, tip, mood, reading.presence, time);
  if (mood === "asleep" && reading.listening) {
    const drift = (time * 0.6) % 1;
    const z: Point = [l.cx - l.size * (0.2 - drift * 0.04), l.cy - l.size * (0.07 + drift * 0.06)];
    write(c, "z", z, l.size * (0.035 + drift * 0.02), rgb(FAINT, 1 - drift));
  }
  readout(c, l, reading, tuning, rgb(tone));
  strings(c, l, reading, tuning, tone);
  meter(c, l, reading.level);
};
