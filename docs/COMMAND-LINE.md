# Monkr from the command line

For the day you have forty screenshots to frame and no wish to click forty times. First [get Monkr running on your computer](HOW-IT-WORKS.md#run-locally), then come back here.

## CLI rendering (headless)

Render `.monkr` projects to framed images from the command line — no clicking
through the UI. It drives Monkr's own renderer (headless Chromium + the
`/headless` route), so output is **pixel-identical to the Export button**.

```bash
npm install                         # installs Playwright (a devDependency)
npx playwright install chromium     # one-time browser download

# render a project's embedded screenshots
npm run render -- shot.monkr --out out/
#   or, if linked/installed:  monkr render shot.monkr --out out/

# swap in fresh screenshots (a folder, in name order) and re-save the .monkr
monkr render App-iphone.monkr --out out/ --save --screenshots raw/iphone/
```

One framed image is written per screenshot. Useful flags: `--save` (write the
updated `.monkr`), `--format png|jpg`, `--scale 1|2|3`, `--trim` / `--no-trim`
(crop a transparent PNG to its visible pixels), `--build` (force a
rebuild first), and `--device/--color/--canvas` to synthesize a default frame
when no `.monkr` exists yet. Run `monkr render --help` for the full list. The
CLI auto-builds the static site on first use and rebuilds automatically when
`src/` has changed since the last build. Implemented in `bin/monkr.mjs` +
`cli/render.mjs`, backed by the headless route at `src/routes/headless/`.

## CLI animation (headless video)

`monkr animate` plays Monkr's animation presets over a project and writes a
video, using the same renderer frame by frame and the system `ffmpeg`
(`brew install ffmpeg`) for H.264 encoding. Presets can be **chained**, which
is what short social clips (YouTube Shorts, Reels) need: an entrance, then a
loop.

```bash
# rise in from below, then float for the rest of a 7-second 9:16 clip
monkr animate short.monkr --out short.mp4 --duration 7000 --relative \
  --sequence "rise@0:1400,float@1400:7000"
```

`--sequence` takes `preset@start:end` steps in milliseconds (a bare preset name
runs the whole clip). A step longer than its preset repeats whole cycles, and a
step that continues a property picks up where the previous one ended, so chains
never jump. `--relative` applies presets as offsets from each device's own
position and pose, instead of the editor's absolute values, so a composed layout
keeps its composition. Other flags: `--fps`, `--silent-audio` (adds a silent AAC
track), `--build`.

Add music with [Tom](https://github.com/blaineam/Tom), a seeded music machine:
`--music synthwave` (or `--music "chip:#road-trip"` for a specific,
shareable tune) scores the clip with a Tom jingle whose final hit lands at
`--music-hit` ms (default: 74% of the clip). Tom is optional. Monkr finds it via
`TOM_BIN` or `tom` on your PATH, and only needs it when you ask for music. Implemented in `cli/animate.mjs`; the chaining and relative
math live in `src/lib/animation.ts` (`buildSequenceTracks`, `resolveTrackValue`).
