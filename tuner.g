//! A guitar tuner. The page streams the microphone into a ring of samples, and every animation frame the McLeod pitch
//! method runs on the newest stretch of it. A hand-drawn cat holds the needle and points it at how far off the note is in
//! cents: off the nearest note when tuning chromatically, or off the nearest string of the chosen tuning.
const { js } = import("std/js");
const { link } = import("std/link");
const { math } = import("std/math");

/// The page's canvas.
pub const Canvas = js.Value("HTMLCanvasElement");

const draw = js.source(`
const scenes = new WeakMap<HTMLCanvasElement, CanvasRenderingContext2D>();
const contextOf = (canvas: HTMLCanvasElement): CanvasRenderingContext2D => {
  let found = scenes.get(canvas);
  if (!found) {
    found = canvas.getContext("2d")!;
    scenes.set(canvas, found);
  }
  return found;
};

type Colour = number[];
const PAPER: Colour = [29, 27, 38], INK: Colour = [243, 234, 216], FAINT: Colour = [96, 91, 116];
const GREEN: Colour = [143, 227, 168], PEACH: Colour = [255, 196, 128], PINK: Colour = [255, 140, 164];
const rgb = (c: Colour, alpha = 1): string => \`rgba(\${c[0]},\${c[1]},\${c[2]},\${alpha})\`;
const mix = (a: Colour, b: Colour, t: number): Colour => a.map((v, i) => v + (b[i] - v) * t);
const colourFor = (cents: number): Colour => Math.abs(cents) <= 5 ? GREEN : Math.abs(cents) <= 15 ? PEACH : PINK;
const FONT = \`"Patrick Hand", "Comic Sans MS", ui-rounded, system-ui, sans-serif\`;

// Every stroke wobbles by a jitter drawn from a hash of the stroke's order and the current "boil", which changes a few
// times a second, so the drawing shimmers the way hand-drawn animation does without crawling every frame.
let boil = 0;
let counter = 0;
const jitter = (amount: number): number => {
  const x = Math.sin(++counter * 12.9898 + boil * 78.233) * 43758.5453;
  return (x - Math.floor(x) - 0.5) * 2 * amount;
};

type Point = [number, number];
const smooth = (c: CanvasRenderingContext2D, points: Point[], closed: boolean) => {
  c.beginPath();
  if (closed) {
    const last = points[points.length - 1];
    c.moveTo((last[0] + points[0][0]) / 2, (last[1] + points[0][1]) / 2);
    for (let i = 0; i < points.length; i++) {
      const p = points[i], q = points[(i + 1) % points.length];
      c.quadraticCurveTo(p[0], p[1], (p[0] + q[0]) / 2, (p[1] + q[1]) / 2);
    }
    c.closePath();
  } else {
    c.moveTo(points[0][0], points[0][1]);
    for (let i = 1; i < points.length - 1; i++) {
      const p = points[i], q = points[i + 1];
      c.quadraticCurveTo(p[0], p[1], (p[0] + q[0]) / 2, (p[1] + q[1]) / 2);
    }
    const end = points[points.length - 1];
    c.lineTo(end[0], end[1]);
  }
};
const wobble = (points: Point[], amount: number): Point[] => points.map(([x, y]) => [x + jitter(amount), y + jitter(amount)]);

const line = (c: CanvasRenderingContext2D, x1: number, y1: number, x2: number, y2: number, amount: number) => {
  const steps = Math.max(2, Math.round(Math.hypot(x2 - x1, y2 - y1) / 22));
  const points: Point[] = [];
  for (let i = 0; i <= steps; i++) points.push([x1 + ((x2 - x1) * i) / steps, y1 + ((y2 - y1) * i) / steps]);
  smooth(c, wobble(points, amount), false);
  c.stroke();
};
const curve = (c: CanvasRenderingContext2D, points: Point[], amount: number) => {
  smooth(c, wobble(points, amount), false);
  c.stroke();
};
const blob = (c: CanvasRenderingContext2D, x: number, y: number, rx: number, ry: number, amount: number, fill?: string) => {
  const points: Point[] = [];
  const count = 14;
  for (let i = 0; i < count; i++) {
    const a = (i / count) * Math.PI * 2;
    points.push([x + Math.cos(a) * rx, y + Math.sin(a) * ry]);
  }
  smooth(c, wobble(points, amount), true);
  if (fill) {
    c.fillStyle = fill;
    c.fill();
  }
  c.stroke();
};
const text = (c: CanvasRenderingContext2D, value: string, x: number, y: number, px: number, colour: string, tilt = 0.04) => {
  c.save();
  c.translate(x + jitter(px * 0.02), y + jitter(px * 0.02));
  c.rotate(jitter(tilt));
  c.font = \`\${Math.round(px)}px \${FONT}\`;
  c.fillStyle = colour;
  c.fillText(value, 0, 0);
  c.restore();
};

const rotate = (x: number, y: number, a: number): Point => [x * Math.cos(a) - y * Math.sin(a), x * Math.sin(a) + y * Math.cos(a)];

// The cat, lying on the ground under the gauge, whose tail is the needle: the tail rises from its back at the gauge's
// hub and points at how far off the note is, puffing up into a bottle brush as the note goes badly wrong. The cat
// watches the tail's tip, smiles with its eyes shut when the string is in tune, stares when it is far off, and dozes,
// breathing slowly, while nothing plays.
const tail = (c: CanvasRenderingContext2D, x: number, y: number, s: number, tipX: number, tipY: number, fuzz: number, tone: Colour, time: number) => {
  const length = Math.hypot(tipX - x, tipY - y);
  const dx = (tipX - x) / length, dy = (tipY - y) / length;
  const sway = Math.sin(time * 2.6) * s * 0.008;
  const spine: Point[] = [];
  for (let i = 0; i <= 24; i++) {
    const t = i / 24;
    const bend = Math.sin(t * Math.PI) * (s * 0.025 + sway) * (1 - t * 0.5);
    spine.push([x + dx * length * t - dy * bend, y + dy * length * t + dx * bend]);
  }
  const width = s * 0.011;
  if (fuzz > 0.02) {
    // Puffed up: a ragged outline of fur around the tail, thicker towards the tip.
    const edge = (side: number): Point[] => spine.map(([px, py], i) => {
      const t = i / 24;
      const puff = width * (1 + fuzz * 2.2 * Math.min(1, t * 2.5)) * (i % 2 === 0 ? 1.45 : 0.85);
      return [px - dy * puff * side + jitter(s * 0.003 * fuzz), py + dx * puff * side + jitter(s * 0.003 * fuzz)];
    });
    const outline = [...edge(1), ...edge(-1).reverse()];
    c.beginPath();
    c.moveTo(outline[0][0], outline[0][1]);
    for (const [px, py] of outline) c.lineTo(px, py);
    c.closePath();
    c.fillStyle = rgb(tone, 0.25 + 0.2 * fuzz);
    c.fill();
    c.strokeStyle = rgb(tone);
    c.lineWidth = Math.max(1.5, s * 0.005);
    c.stroke();
  }
  c.strokeStyle = rgb(tone);
  c.lineWidth = Math.max(3, width * 1.5);
  smooth(c, wobble(spine, s * 0.0015), false);
  c.stroke();
};

const cat = (c: CanvasRenderingContext2D, x: number, y: number, s: number, tipX: number, tipY: number, mood: number, presence: number, time: number) => {
  const ink = rgb(INK);
  const fill = rgb(PAPER);
  const asleep = presence < 0.3;
  const breath = asleep ? Math.sin(time * 1.6) * 0.004 : 0;
  const p = (dx: number, dy: number): Point => [x + dx * s, y + dy * s];
  c.lineWidth = Math.max(2, s * 0.0075);
  c.strokeStyle = ink;

  c.save();
  c.strokeStyle = rgb(FAINT, 0.6);
  line(c, x - s * 0.42, y + s * 0.135, x + s * 0.16, y + s * 0.135, s * 0.002);
  c.restore();

  // The body, a loaf, its back rising and falling as it sleeps.
  smooth(c, wobble([p(-0.2, -0.035 - breath), p(-0.1, -0.06 - breath), p(-0.01, -0.05 - breath), p(0.055, -0.005), p(0.07, 0.07), p(0.04, 0.128), p(-0.08, 0.132), p(-0.22, 0.13), p(-0.27, 0.1)], s * 0.003), true);
  c.fillStyle = fill;
  c.fill();
  c.stroke();

  // The head and both ears as one outline, turned a little toward the tail's tip.
  const r = s * 0.066;
  const [headX, headY] = p(-0.255, 0.035);
  const scared = !asleep && mood > 25;
  const tilt = asleep ? -0.12 : Math.max(-0.2, Math.min(0.25, Math.atan2(tipY - headY, tipX - headX) * 0.12 + 0.1));
  c.save();
  c.translate(headX, headY);
  c.rotate(tilt);
  const outline: Point[] = [];
  for (let i = 0; i < 18; i++) {
    const a = (i / 18) * Math.PI * 2;
    outline.push([Math.cos(a) * r * 1.15, Math.sin(a) * r * 0.95]);
    if (i === 12 || i === 15) {
      const side = i === 12 ? -1 : 1;
      outline.push([side * r * (scared ? 1.1 : 0.95), -r * (scared ? 1.45 : 1.55)]);
    }
  }
  smooth(c, wobble(outline, s * 0.0025), true);
  c.fillStyle = fill;
  c.fill();
  c.stroke();
  const eyeY = -r * 0.05, eyeX = r * 0.45;
  c.lineWidth = Math.max(1.5, s * 0.006);
  if (asleep) {
    for (const side of [-1, 1]) curve(c, [[side * eyeX - r * 0.16, eyeY + r * 0.02], [side * eyeX, eyeY + r * 0.12], [side * eyeX + r * 0.16, eyeY + r * 0.02]], s * 0.001);
  } else if (mood <= 5) {
    for (const side of [-1, 1]) curve(c, [[side * eyeX - r * 0.16, eyeY + r * 0.06], [side * eyeX, eyeY - r * 0.12], [side * eyeX + r * 0.16, eyeY + r * 0.06]], s * 0.001);
  } else {
    const [lookX, lookY] = rotate(tipX - headX, tipY - headY, -tilt);
    const length = Math.hypot(lookX, lookY) || 1;
    for (const side of [-1, 1]) {
      const ex = side * eyeX + (lookX / length) * r * 0.08, ey = eyeY + (lookY / length) * r * 0.06;
      if (scared) {
        c.fillStyle = fill;
        c.lineWidth = Math.max(1.2, s * 0.004);
        blob(c, side * eyeX, eyeY, r * 0.2, r * 0.22, s * 0.0008, fill);
        c.fillStyle = ink;
        c.beginPath();
        c.arc(ex, ey, r * 0.07, 0, Math.PI * 2);
        c.fill();
      } else {
        c.fillStyle = ink;
        c.beginPath();
        c.arc(ex, ey, r * 0.1, 0, Math.PI * 2);
        c.fill();
      }
    }
  }
  c.lineWidth = Math.max(1.5, s * 0.006);
  if (scared) {
    blob(c, 0, r * 0.38, r * 0.08, r * 0.1, s * 0.0008);
  } else {
    curve(c, [[-r * 0.18, r * 0.25], [-r * 0.09, r * 0.34], [0, r * 0.25], [r * 0.09, r * 0.34], [r * 0.18, r * 0.25]], s * 0.0008);
  }
  if (!asleep && mood <= 5) {
    c.fillStyle = rgb(PINK, 0.4 * presence);
    for (const side of [-1, 1]) {
      c.beginPath();
      c.ellipse(side * r * 0.72, r * 0.25, r * 0.15, r * 0.09, 0, 0, Math.PI * 2);
      c.fill();
    }
  }
  c.restore();

  // Front paws tucked in under the chin.
  c.lineWidth = Math.max(2, s * 0.0075);
  for (const at of [-0.3, -0.225]) blob(c, x + at * s, y + s * 0.118, s * 0.026, s * 0.016, s * 0.0015, fill);
};

export function paint(
  canvas: HTMLCanvasElement, presence: number, name: string, accidental: string, octave: number,
  cents: number, needle: number, hertz: number, closest: number, strings: string, level: number, listening: boolean,
): void {
  const c = contextOf(canvas);
  const time = performance.now() / 1000;
  boil = Math.floor(time * 7);
  counter = 0;
  const density = canvas.width / Math.max(1, canvas.clientWidth);
  const w = canvas.width / density, h = canvas.height / density;
  c.setTransform(density, 0, 0, density, 0, 0);
  c.fillStyle = rgb(PAPER);
  c.fillRect(0, 0, w, h);
  c.lineCap = "round";
  c.lineJoin = "round";
  c.textAlign = "center";
  c.textBaseline = "middle";

  const toneColour = mix(FAINT, colourFor(cents), presence);
  const tone = rgb(toneColour);
  const top = 72;
  const size = Math.min(w * 0.92, (h - top) / 1.1);
  const middle = w / 2;
  const cx = middle + size * 0.06;
  const cy = top + (h - top) / 2 - size * 0.06;
  const radius = size * 0.44;
  const sweep = Math.PI * 0.36;

  // The scale, a tick every five cents, and a soft green patch where the note counts as in tune.
  c.save();
  c.lineWidth = size * 0.07;
  c.strokeStyle = rgb(GREEN, presence > 0 && Math.abs(cents) <= 5 ? 0.18 + 0.2 * presence : 0.1);
  const band: Point[] = [];
  for (let i = -4; i <= 4; i++) {
    const a = -Math.PI / 2 + (i / 40) * sweep;
    band.push([cx + Math.cos(a) * (radius - size * 0.03), cy + Math.sin(a) * (radius - size * 0.03)]);
  }
  curve(c, band, size * 0.004);
  c.restore();
  const arcPoints: Point[] = [];
  for (let i = 0; i <= 20; i++) {
    const a = -Math.PI / 2 + ((i - 10) / 10) * sweep;
    arcPoints.push([cx + Math.cos(a) * radius, cy + Math.sin(a) * radius]);
  }
  c.strokeStyle = rgb(FAINT);
  c.lineWidth = Math.max(2, size * 0.006);
  curve(c, arcPoints, size * 0.003);
  for (let i = -50; i <= 50; i += 5) {
    const a = -Math.PI / 2 + (i / 50) * sweep;
    const major = i % 25 === 0;
    const inner = radius - size * (i === 0 ? 0.075 : major ? 0.06 : i % 10 === 0 ? 0.042 : 0.028);
    c.strokeStyle = i === 0 ? rgb(INK) : rgb(FAINT, major ? 1 : 0.7);
    c.lineWidth = i === 0 ? Math.max(3, size * 0.009) : Math.max(1.5, size * 0.005);
    line(c, cx + Math.cos(a) * inner, cy + Math.sin(a) * inner, cx + Math.cos(a) * radius, cy + Math.sin(a) * radius, size * 0.002);
  }
  for (const [label, at] of [["-50", -1], ["-25", -0.5], ["+25", 0.5], ["+50", 1]] as const) {
    const a = -Math.PI / 2 + at * sweep;
    const r = radius - size * 0.1;
    text(c, label, cx + Math.cos(a) * r, cy + Math.sin(a) * r, size * 0.045, rgb(FAINT));
  }

  // The cat's tail, from the hub out to the scale.
  const angle = Math.max(-1, Math.min(1, needle / 50)) * sweep;
  const tipX = cx + Math.sin(angle) * (radius + size * 0.01), tipY = cy - Math.cos(angle) * (radius + size * 0.01);
  const fuzz = presence * Math.max(0, Math.min(1, (Math.abs(cents) - 20) / 25));
  tail(c, cx, cy, size, tipX, tipY, fuzz, toneColour, time);
  cat(c, cx, cy, size, tipX, tipY, Math.abs(cents), presence, time);
  if (presence < 0.3 && listening) {
    const drift = (time * 0.6) % 1;
    text(c, "z", cx - size * 0.2 + drift * size * 0.04, cy - size * 0.07 - drift * size * 0.06, size * (0.035 + drift * 0.02), rgb(FAINT, 1 - drift));
  }

  // The note, and how far off it is.
  const noteY = cy + size * 0.28;
  if (presence > 0) {
    c.globalAlpha = presence;
    text(c, name, middle, noteY, size * 0.16, tone, 0.05);
    c.save();
    c.font = \`\${Math.round(size * 0.16)}px \${FONT}\`;
    const half = c.measureText(name).width / 2;
    c.restore();
    if (accidental) text(c, accidental, middle + half + size * 0.03, noteY - size * 0.04, size * 0.06, tone);
    text(c, String(octave), middle + half + size * 0.03, noteY + size * 0.04, size * 0.05, rgb(FAINT));
    const rounded = Math.round(cents);
    const offBy = rounded === 0 ? "in tune!" : \`\${rounded > 0 ? "+" : "−"}\${Math.abs(rounded)} cents\${rounded > 50 ? " · tune down" : rounded < -50 ? " · tune up" : ""}\`;
    text(c, \`\${hertz.toFixed(1)} Hz  ·  \${offBy}\`, middle, noteY + size * 0.12, size * 0.048, rgb(INK, 0.85), 0.02);
    c.globalAlpha = 1;
  } else {
    text(c, listening ? "play a string!" : "waking up the microphone…", middle, noteY + size * 0.02, size * 0.055, rgb(FAINT), 0.03);
  }

  // The tuning's open strings as little bubbles, the one being tuned lit; none when tuning chromatically.
  const names = strings ? strings.split(" ") : [];
  const count = names.length;
  const chip = Math.min((w - 32) / (count * 1.22), size * 0.12);
  const gap = chip * 0.22;
  const left = middle - (count * chip + (count - 1) * gap) / 2;
  const row = Math.min(h - chip - 26, noteY + size * 0.2);
  for (let i = 0; i < count; i++) {
    const x = left + i * (chip + gap) + chip / 2;
    const y = row + chip / 2;
    const lit = i === closest && presence > 0;
    c.strokeStyle = lit ? tone : rgb(FAINT, 0.8);
    c.lineWidth = lit ? Math.max(2.5, size * 0.007) : Math.max(1.5, size * 0.004);
    blob(c, x, y, chip / 2, chip / 2, chip * 0.03, lit ? rgb(mix(PAPER, toneColour, 0.18)) : rgb(PAPER));
    const letter = names[i].slice(0, -1).replace("#", "♯").replace("b", "♭");
    const register = names[i].slice(-1);
    text(c, letter, x - chip * 0.07, y, chip * (letter.length > 1 ? 0.42 : 0.5), lit ? rgb(INK) : rgb(INK, 0.6));
    text(c, register, x + chip * (letter.length > 1 ? 0.24 : 0.18), y + chip * 0.12, chip * 0.26, rgb(FAINT));
  }

  // How loud the microphone is, as a wobbly thread along the bottom.
  c.strokeStyle = rgb(FAINT, 0.35);
  c.lineWidth = 3;
  line(c, middle - size * 0.2, h - 14, middle + size * 0.2, h - 14, 1);
  if (level > 0.01) {
    c.strokeStyle = rgb(FAINT);
    line(c, middle - size * 0.2, h - 14, middle - size * 0.2 + size * 0.4 * Math.min(1, level), h - 14, 1);
  }
}
`);
const paint = link.import(draw, "paint", fn (canvas: Canvas, presence: f64, name: string, accidental: string, octave: i32, cents: f64, needle: f64, hertz: f64, closest: i32, strings: string, level: f64, listening: bool));

/// The ring the page writes microphone samples into, as they arrive, and the Worker reads from.
const RING: u32 = 1 << 15;
var ring: [RING]f32 = undefined;
var written: u32 = 0;
var sampleRate: u32 = 0;

/// How many decimated samples one analysis looks at, and the longest period it looks for in them.
const WINDOW: u32 = 2048;
const MAX_LAG: u32 = 640;

/// The open strings of the chosen tuning, as MIDI note numbers, and their names for the page; none when chromatic.
const MOST_STRINGS: u32 = 12;
var strings: [MOST_STRINGS]f64 = undefined;
var stringCount: u32 = 0;
var stringNames: [MOST_STRINGS * 4]u8 = undefined;
var stringNamesLength: u32 = 0;
/// Each pitch class's letter spelled with sharps, and spelled with flats; `SHARPS` marks the ones with an accidental.
const SHARP_LETTERS: [12]u8 = ['C', 'C', 'D', 'D', 'E', 'F', 'F', 'G', 'G', 'A', 'A', 'B'];
const FLAT_LETTERS: [12]u8 = ['C', 'D', 'D', 'E', 'E', 'F', 'G', 'G', 'A', 'A', 'B', 'B'];
var flats: bool = false;
const SHARPS: [12]bool = [false, true, false, true, false, false, true, false, true, false, true, false];

/// What the tuner keeps from frame to frame.
const Tuner = struct {
    canvas: ?Canvas = null;
    samples: [WINDOW]f32 = undefined;
    nsdf: [MAX_LAG]f32 = undefined;
    /// The latest few estimates, in MIDI note numbers with fractions; their median is what is shown.
    recent: [5]f64 = undefined;
    recentCount: u32 = 0;
    recentNext: u32 = 0;
    /// The pitch shown, eased toward the median, and the needle, eased toward its cents.
    shown: f64 = 0;
    needle: f64 = 0;
    /// How visible the reading is: 1 while a note sounds, fading once it stops.
    presence: f64 = 0;
    silentFor: f64 = 0;
    level: f64 = 0;
    noteName: [1]u8 = undefined;
};

var tuner = Tuner{};

/// Draws on `canvas` from the next frame on.
@js.export
pub const attach = fn (canvas: Canvas) {
    let old = tuner.canvas;
    tuner.canvas = js.value.keep(canvas);
    if (old != null) {
        js.value.release(old);
    }
};

/// Tells the tuner the microphone's sample rate, before its first samples.
@js.export
pub const listen = fn (rate: u32) {
    sampleRate = rate;
};

/// Tunes to `notes`, the open strings as MIDI note numbers from low to high, or chromatically to any note when empty,
/// spelling notes with flats when `spellFlat` is set.
@js.export
pub const setTuning = fn (notes: []const u8, spellFlat: bool) {
    flats = spellFlat;
    stringCount = 0;
    stringNamesLength = 0;
    for (i in 0..math.min(u32(notes.len), MOST_STRINGS)) {
        let note = u32(notes[i]);
        strings[stringCount] = f64(note);
        stringCount += 1;
        if (stringNamesLength > 0) {
            stringNames[stringNamesLength] = ' ';
            stringNamesLength += 1;
        }
        stringNames[stringNamesLength] = if (flats) FLAT_LETTERS[note % 12] else SHARP_LETTERS[note % 12];
        stringNamesLength += 1;
        if (SHARPS[note % 12]) {
            stringNames[stringNamesLength] = if (flats) 'b' else '#';
            stringNamesLength += 1;
        }
        stringNames[stringNamesLength] = u8('0' + (note / 12 - 1) % 10);
        stringNamesLength += 1;
    }
};

/// Appends a block of microphone samples to the ring.
@js.export
pub const pushSamples = fn (samples: []const f32) {
    for (i in 0..samples.len) {
        ring[(written +% u32(i)) & (RING - 1)] = samples[i];
    }
    written +%= u32(samples.len);
};

/// Runs one animation frame, `seconds` after the last.
@js.export
pub const frame = fn (seconds: f64) {
    let t = &tuner;
    let dt = math.clamp(seconds, 0.001, 0.1);
    let listening = sampleRate > 0;
    if (listening) {
        analyse(t, f64(sampleRate), dt);
    }
    show(t, listening, dt);
};

/// Reads the newest samples, finds their pitch, and eases the reading toward it.
const analyse = fn (t: *Tuner, rate: f64, dt: f64) {
    // Above 32 kHz every pair of samples is averaged into one, which halves the work and still hears past the top string's harmonics.
    let step: u32 = if (rate > 32000) 2 else 1;
    let effective = rate / f64(step);
    let end = written;
    let from = end -% WINDOW * step;
    var energy: f64 = 0;
    for (i in 0..WINDOW) {
        var sum: f32 = 0;
        for (k in 0..step) {
            sum += ring[(from +% u32(i) * step +% k) & (RING - 1)];
        }
        let value = sum / f32(step);
        t.samples[i] = value;
        energy += f64(value * value);
    }
    let rms = math.sqrt(energy / f64(WINDOW));
    t.level += (math.clamp(rms * 12, 0.0, 1.0) - t.level) * math.clamp(dt * 12, 0.0, 1.0);

    let hertz = if (rms > 0.006) pitchOf(t, effective) else 0;
    if (hertz > 0) {
        let midi = 69 + 12 * math.log2(hertz / 440);
        record(t, midi);
        t.silentFor = 0;
    } else {
        t.silentFor += dt;
        if (t.silentFor > 0.25) {
            t.recentCount = 0;
        }
    }

    if (t.recentCount > 0) {
        let target = median(t);
        // A jump of more than a semitone is a new note, so the reading moves at once instead of sweeping across.
        if (t.presence < 0.05 || math.abs(target - t.shown) > 1) {
            t.shown = target;
        } else {
            t.shown += (target - t.shown) * math.clamp(dt * 14, 0.0, 1.0);
        }
        t.presence = math.clamp(t.presence + dt * 8, 0.0, 1.0);
    } else if (t.silentFor > 0.8) {
        t.presence = math.clamp(t.presence - dt * 2.5, 0.0, 1.0);
    }
};

/// The McLeod pitch method: the normalised square difference of the window against itself at each lag, whose first
/// peak near the highest one is the period, refined by a parabola through its neighbours. Zero when there is no clear one.
const pitchOf = fn (t: *Tuner, rate: f64): f64 {
    let x = t.samples[0..];
    let shortest: u32 = u32(rate / 1400);
    let longest: u32 = math.min(MAX_LAG, u32(rate / 38));
    // The energy of the two overlapping stretches at each lag loses one sample from each end as the lag grows, so it
    // is carried from lag to lag rather than summed again, leaving only the correlation to sum.
    var squares: f32 = 0;
    for (j in 0..WINDOW) {
        squares += x[j] * x[j];
    }
    squares *= 2;
    for (lag in 0..longest) {
        if (lag > 0) {
            let first = x[lag - 1];
            let last = x[WINDOW - u32(lag)];
            squares -= first * first + last * last;
        }
        var correlation: f32 = 0;
        let span = WINDOW - u32(lag);
        for (j in 0..span) {
            correlation += x[j] * x[j + lag];
        }
        t.nsdf[lag] = if (squares > 0) 2 * correlation / squares else 0;
    }

    // Each run of positive values after the first fall below zero holds one key maximum.
    var keys: [64]u32 = undefined;
    var keyCount: u32 = 0;
    var best: f32 = 0;
    var lag: u32 = 1;
    while (lag < longest && t.nsdf[lag] > 0) {
        lag += 1;
    }
    while (lag < longest && keyCount < keys.len) {
        while (lag < longest && t.nsdf[lag] <= 0) {
            lag += 1;
        }
        var top: u32 = lag;
        while (lag < longest && t.nsdf[lag] > 0) {
            if (t.nsdf[lag] > t.nsdf[top]) {
                top = lag;
            }
            lag += 1;
        }
        if (top < longest && top >= shortest && t.nsdf[top] > 0) {
            keys[keyCount] = top;
            keyCount += 1;
            best = math.max(best, t.nsdf[top]);
        }
    }
    if (keyCount == 0 || best < 0.8) {
        return 0;
    }
    let threshold = best * 0.9;
    for (k in 0..keyCount) {
        let peak = keys[k];
        if (t.nsdf[peak] >= threshold) {
            var period = f64(peak);
            if (peak > 0 && peak + 1 < longest) {
                let left = f64(t.nsdf[peak - 1]);
                let middle = f64(t.nsdf[peak]);
                let right = f64(t.nsdf[peak + 1]);
                let curve = left - 2 * middle + right;
                if (curve < 0) {
                    period += 0.5 * (left - right) / curve;
                }
            }
            return rate / period;
        }
    }
    return 0;
};

const record = fn (t: *Tuner, midi: f64) {
    // An estimate more than a semitone from the others starts the history over, so a new note shows without waiting.
    if (t.recentCount > 0 && math.abs(midi - median(t)) > 1) {
        t.recentCount = 0;
    }
    t.recent[t.recentNext] = midi;
    t.recentNext = (t.recentNext + 1) % u32(t.recent.len);
    t.recentCount = math.min(t.recentCount + 1, u32(t.recent.len));
};

const median = fn (t: *const Tuner): f64 {
    var sorted: [5]f64 = undefined;
    let n = t.recentCount;
    for (i in 0..n) {
        // The history is a ring: its newest `n` entries end just before `recentNext`.
        sorted[i] = t.recent[(t.recentNext + u32(t.recent.len) - n + u32(i)) % u32(t.recent.len)];
    }
    for (i in 1..n) {
        var j = i;
        while (j > 0 && sorted[j - 1] > sorted[j]) {
            let swap = sorted[j];
            sorted[j] = sorted[j - 1];
            sorted[j - 1] = swap;
            j -= 1;
        }
    }
    return sorted[n / 2];
};

/// Draws the reading against its target: the nearest note when chromatic, otherwise the nearest open string.
const show = fn (t: *Tuner, listening: bool, dt: f64) {
    let canvas = t.canvas ?? return;
    var target = math.round(t.shown);
    var closest: i32 = -1;
    if (stringCount > 0) {
        var best: u32 = 0;
        for (i in 1..stringCount) {
            if (math.abs(t.shown - strings[i]) < math.abs(t.shown - strings[best])) {
                best = u32(i);
            }
        }
        target = strings[best];
        closest = i32(best);
    }
    let note = u32(math.max(target, 0.0));
    let index = note % 12;
    let octave = i32(note / 12) - 1;
    let hertz = 440 * math.pow(2.0, (t.shown - 69) / 12);
    let cents = (t.shown - target) * 100;
    t.needle += (cents - t.needle) * math.clamp(dt * 10, 0.0, 1.0);
    let names = string(stringNames[0..stringNamesLength]);
    let letter = if (flats) FLAT_LETTERS[index] else SHARP_LETTERS[index];
    let accidental = if (!SHARPS[index]) "" else if (flats) "♭" else "♯";
    t.noteName[0] = letter;
    paint(canvas, t.presence, string(t.noteName[0..1]), accidental, octave, cents, t.needle, hertz, closest, names, t.level, listening);
};
