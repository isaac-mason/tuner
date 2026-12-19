const { math } = import("std/math");

const RING: u32 = 1 << 15;
const WINDOW: u32 = 2048;
const MAX_LAG: u32 = 640;
const HISTORY: u32 = 5;
pub const MOST_STRINGS: u32 = 12;

const DECIMATE_ABOVE_RATE: f64 = 32000;
const LOWEST_HZ: f64 = 38;
const HIGHEST_HZ: f64 = 1400;
const SILENT_RMS: f64 = 0.006;
const MIN_CLARITY: f32 = 0.8;
const PEAK_RATIO: f32 = 0.9;
const NEW_NOTE_SEMITONES: f64 = 1;
const FORGET_AFTER_SECONDS: f64 = 0.25;
const FADE_AFTER_SECONDS: f64 = 0.8;

pub const Reading = struct {
    presence: f64 = 0;
    note: u32 = 0;
    cents: f64 = 0;
    needle: f64 = 0;
    hertz: f64 = 0;
    closest: i32 = -1;
    level: f64 = 0;
    listening: bool = false;
};

pub const Tuner = struct {
    ring: [RING]f32 = undefined;
    written: u32 = 0;
    sampleRate: u32 = 0;
    strings: [MOST_STRINGS]f64 = undefined;
    stringCount: u32 = 0;
    window: [WINDOW]f32 = undefined;
    nsdf: [MAX_LAG]f32 = undefined;
    history: [HISTORY]f64 = undefined;
    historyCount: u32 = 0;
    historyNext: u32 = 0;
    pitch: f64 = 0;
    needle: f64 = 0;
    presence: f64 = 0;
    silentFor: f64 = 0;
    level: f64 = 0;
};

pub const listen = fn (t: *Tuner, rate: u32) {
    t.sampleRate = rate;
};

pub const setTuning = fn (t: *Tuner, notes: []const u8) {
    t.stringCount = math.min(u32(notes.len), MOST_STRINGS);
    for (i in 0..t.stringCount) {
        t.strings[i] = f64(notes[i]);
    }
};

pub const push = fn (t: *Tuner, samples: []const f32) {
    for (i in 0..samples.len) {
        t.ring[(t.written +% u32(i)) & (RING - 1)] = samples[i];
    }
    t.written +%= u32(samples.len);
};

pub const update = fn (t: *Tuner, seconds: f64): Reading {
    let dt = math.clamp(seconds, 0.001, 0.1);
    let listening = t.sampleRate > 0;
    if (listening) {
        hear(t, dt);
    }
    let closest = closestString(t);
    let target = if (closest < 0) math.round(t.pitch) else t.strings[u32(closest)];
    let cents = (t.pitch - target) * 100;
    t.needle = ease(t.needle, cents, 10, dt);
    return Reading{
        presence: t.presence,
        note: u32(math.max(target, 0.0)),
        cents: cents,
        needle: t.needle,
        hertz: hertzOf(t.pitch),
        closest: closest,
        level: t.level,
        listening: listening,
    };
};

const hear = fn (t: *Tuner, dt: f64) {
    let rate = f64(t.sampleRate);
    let step: u32 = if (rate > DECIMATE_ABOVE_RATE) 2 else 1;
    let rms = fillWindow(t, step);
    t.level = ease(t.level, math.clamp(rms * 12, 0.0, 1.0), 12, dt);

    let hertz = if (rms > SILENT_RMS) detectPitch(t, rate / f64(step)) else 0;
    if (hertz > 0) {
        remember(t, midiOf(hertz));
        t.silentFor = 0;
    } else {
        t.silentFor += dt;
        if (t.silentFor > FORGET_AFTER_SECONDS) {
            forget(t);
        }
    }

    if (t.historyCount > 0) {
        let heard = median(t);
        let newNote = t.presence < 0.05 || math.abs(heard - t.pitch) > NEW_NOTE_SEMITONES;
        t.pitch = if (newNote) heard else ease(t.pitch, heard, 14, dt);
        t.presence = math.clamp(t.presence + dt * 8, 0.0, 1.0);
    } else if (t.silentFor > FADE_AFTER_SECONDS) {
        t.presence = math.clamp(t.presence - dt * 2.5, 0.0, 1.0);
    }
};

const fillWindow = fn (t: *Tuner, step: u32): f64 {
    let from = t.written -% WINDOW * step;
    var energy: f64 = 0;
    for (i in 0..WINDOW) {
        var sum: f32 = 0;
        for (k in 0..step) {
            sum += t.ring[(from +% u32(i) * step +% k) & (RING - 1)];
        }
        let value = sum / f32(step);
        t.window[i] = value;
        energy += f64(value * value);
    }
    return math.sqrt(energy / f64(WINDOW));
};

const detectPitch = fn (t: *Tuner, rate: f64): f64 {
    let shortest = u32(rate / HIGHEST_HZ);
    let longest = math.min(MAX_LAG, u32(rate / LOWEST_HZ));
    normalisedSquareDifference(t, longest);
    let period = choosePeriod(t, shortest, longest);
    return if (period > 0) rate / period else 0;
};

const normalisedSquareDifference = fn (t: *Tuner, longest: u32) {
    let x = t.window[0..];
    var energy: f32 = 0;
    for (j in 0..WINDOW) {
        energy += 2 * x[j] * x[j];
    }
    for (lag in 0..longest) {
        if (lag > 0) {
            let leaving = x[lag - 1];
            let entering = x[WINDOW - u32(lag)];
            energy -= leaving * leaving + entering * entering;
        }
        var correlation: f32 = 0;
        for (j in 0..WINDOW - u32(lag)) {
            correlation += x[j] * x[j + lag];
        }
        t.nsdf[lag] = if (energy > 0) 2 * correlation / energy else 0;
    }
};

const choosePeriod = fn (t: *const Tuner, shortest: u32, longest: u32): f64 {
    var peaks: [64]u32 = undefined;
    var peakCount: u32 = 0;
    var highest: f32 = 0;
    var lag: u32 = 1;
    while (lag < longest && t.nsdf[lag] > 0) {
        lag += 1;
    }
    while (lag < longest && peakCount < peaks.len) {
        while (lag < longest && t.nsdf[lag] <= 0) {
            lag += 1;
        }
        var top = lag;
        while (lag < longest && t.nsdf[lag] > 0) {
            if (t.nsdf[lag] > t.nsdf[top]) {
                top = lag;
            }
            lag += 1;
        }
        if (top < longest && top >= shortest && t.nsdf[top] > 0) {
            peaks[peakCount] = top;
            peakCount += 1;
            highest = math.max(highest, t.nsdf[top]);
        }
    }
    if (highest < MIN_CLARITY) {
        return 0;
    }
    for (i in 0..peakCount) {
        let peak = peaks[i];
        if (t.nsdf[peak] >= highest * PEAK_RATIO) {
            return refinePeak(t, peak, longest);
        }
    }
    return 0;
};

const refinePeak = fn (t: *const Tuner, peak: u32, longest: u32): f64 {
    if (peak == 0 || peak + 1 >= longest) {
        return f64(peak);
    }
    let left = f64(t.nsdf[peak - 1]);
    let middle = f64(t.nsdf[peak]);
    let right = f64(t.nsdf[peak + 1]);
    let curvature = left - 2 * middle + right;
    return if (curvature < 0) f64(peak) + 0.5 * (left - right) / curvature else f64(peak);
};

const remember = fn (t: *Tuner, midi: f64) {
    if (t.historyCount > 0 && math.abs(midi - median(t)) > NEW_NOTE_SEMITONES) {
        forget(t);
    }
    t.history[t.historyNext] = midi;
    t.historyNext = (t.historyNext + 1) % HISTORY;
    t.historyCount = math.min(t.historyCount + 1, HISTORY);
};

const forget = fn (t: *Tuner) {
    t.historyCount = 0;
    t.historyNext = 0;
};

const median = fn (t: *const Tuner): f64 {
    var sorted = t.history;
    let n = t.historyCount;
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

const closestString = fn (t: *const Tuner): i32 {
    if (t.stringCount == 0) {
        return -1;
    }
    var best: u32 = 0;
    for (i in 1..t.stringCount) {
        if (math.abs(t.pitch - t.strings[i]) < math.abs(t.pitch - t.strings[best])) {
            best = u32(i);
        }
    }
    return i32(best);
};

const ease = fn (from: f64, to: f64, speed: f64, dt: f64): f64 {
    return from + (to - from) * math.clamp(dt * speed, 0.0, 1.0);
};

const midiOf = fn (hertz: f64): f64 {
    return 69 + 12 * math.log2(hertz / 440);
};

const hertzOf = fn (midi: f64): f64 {
    return 440 * math.pow(2.0, (midi - 69) / 12);
};
