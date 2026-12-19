# tuner

A guitar tuner for the browser, written in [ginny](https://github.com/isaac-mason/ginny) and compiled to WebAssembly.
A cat lies under the gauge; its tail is the needle.

Pick **Chromatic** to tune to any note, or a preset (standard, drop, open, midwest emo, bass, ukulele and more) to tune
against the nearest string. The pick is remembered.

## How it works

- `tuner.g` holds everything but the page: the pitch detection and the drawing. The page streams the microphone into a
  ring of samples through an AudioWorklet; each animation frame, the tuner runs the McLeod pitch method (a normalised
  autocorrelation) on the newest 85 ms of it, takes the median of the last few estimates, and draws.
- `web/` is a small Vite page: the tap-to-start screen (browsers need a tap before they hand out the microphone), the
  tuning picker, and the frame loop.

## Running

Needs `ginny` on your `PATH`.

```sh
cd web
pnpm install
pnpm dev      # rebuilds the wasm on change and serves on :5180
pnpm deploy   # builds and pushes web/dist to the gh-pages branch
```

The microphone only works over HTTPS or on localhost, so use the deployed page on a phone.
