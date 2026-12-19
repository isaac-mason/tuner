const { js } = import("std/js");
const core = import("./tuner.g");

const readingShape = js.object(core.Reading);

var tuner = core.Tuner{};

@js.export
pub const listen = fn (rate: u32) {
    core.listen(&tuner, rate);
};

@js.export
pub const setTuning = fn (notes: []const u8) {
    core.setTuning(&tuner, notes);
};

@js.export
pub const pushSamples = fn (samples: []const f32) {
    core.push(&tuner, samples);
};

@js.export
pub const update = fn (@js.out @readingShape out: *core.Reading, seconds: f64) {
    out.* = core.update(&tuner, seconds);
};
