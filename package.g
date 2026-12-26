const { Build } = import("std/package");

pub const build = fn (b: *Build) {
    b.install(b.library(name = "tuner", root = "web.g", target = { arch: .wasm32, os: .js }), folder = "web/src");
};
