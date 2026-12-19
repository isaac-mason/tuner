//! A guitar tuner for the browser: ginny compiled to wasm, run by a small Vite page.
const { Package, Target } = import("std/package");

pub const configure = fn (p: *Package) {
    p.setName("tuner");
    let web = Target{ arch: .wasm32, os: .js };
    let tuner = p.addLibrary(name = "tuner", root = "tuner.g", target = web, debug = p.standardDebug());
    p.installArtifact(tuner, directory = "web/src");
};
