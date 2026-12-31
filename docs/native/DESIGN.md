# Monkr native: design note

Status: proposal, 2026-12-14. Branch `native-app`, worktree `~/Worktrees/monkr-native`.
Nothing here is pushed, tagged or submitted.

## 1. What exists today (web)

Monkr composites a **DOM tree** and screenshots it:

| Piece | Where | How it renders |
|---|---|---|
| Background (solid, CSS gradient, image, transparent) | `Canvas.svelte`, `gradients.ts`, `backgrounds.ts` | CSS background |
| Device frame + screenshot | `DeviceFrame.svelte` (frame PNG per colour, `display.svg` mask, screen rect from `devices.generated.json`) | screenshot masked under frame PNG |
| 3D tilt | `perspective(1200px) rotateX rotateY scale` | CSS 3D |
| iPhone body depth | `bodySpecs` in `DeviceFrame.svelte` | up to 16 extruded planes (conic gradients) + 4 wall planes with buttons/ports |
| Shadow / glow | `drop-shadow()` or SVG filter when `spread` is set | CSS filters |
| Text blocks | `fonts.ts`, `Canvas.svelte` | web fonts, arc and wave paths, text shadow |
| Perspective photo scenes | `mockups.ts`, `perspective.ts` | `matrix3d()` homography into a stock photo |
| App Store slides | `export.ts` | one wide capture, sliced |
| Animation | `animation.ts` | 7 presets, keyframes, `easeInOut` cubic, chained sequences, relative mode |
| Still export | `export.ts` | `html-to-image` (SVG `foreignObject` → canvas) |
| Video export (browser) | `animation.ts` `captureAndExportVideo` | per frame `toBlob` PNG → ffmpeg.wasm FS → libx264 `-preset fast -crf 18` (or libvpx-vp9 WebM). Looping copies every frame a second time |
| Video export (CLI) | `cli/animate.mjs` | Playwright Chromium, per frame `toJpeg(q0.92)` → files → system ffmpeg libx264 `-preset slow -crf 18` |
| Project file | `state.svelte.ts` `exportProject` / `loadProject` | `.monkr` = JSON, `version: 3`, screenshots and background image inline as data URLs |

The `.monkr` file stores **no animation** (the `animation` block is not in `exportProject`); animation only enters through the CLI (`--sequence`) or the editor session.

## 2. What needs native rendering

Ranked by how much hardware acceleration changes the experience:

1. **Video / animation export** (the reason for this app). Every frame today goes DOM → SVG → raster → PNG/JPEG encode → decode in ffmpeg → software x264. Native: scene state → GPU composite → `CVPixelBuffer` (IOSurface) → VideoToolbox through `AVAssetWriter`, no image encode/decode in the middle. Also unlocks HEVC, HEVC with alpha, ProRes 4444 alpha (the browser's WebM-with-alpha cannot be written by Apple frameworks; HEVC-alpha `.mov` is the Apple-native equivalent), 4K and 60 fps, and audio mux (Tom score) in the same writer.
2. **Live preview at display rate.** The web editor re-lays-out DOM on every slider move; the animation preview is not frame-accurate. A Metal-backed Core Image pipeline can scrub and play the timeline at 60 fps.
3. **Large stills.** App Store slides at 3x are 4000+ px wide strips; `html-to-image` hits canvas size and memory limits and needs a Safari double-capture workaround. Core Image renders tiled with no such limit.
4. **Batch render** (a folder of screenshots into framed images), today a serial Playwright loop.

Everything else (editor UI, device catalogue, templates) is a straight port, not a hardware win.

## 3. Proposed architecture

One Swift package + one SwiftUI app target (macOS arm64 only, iOS/iPadOS).

```
apple/
  project.yml                 XcodeGen (matches the owner's other apps)
  Package.swift               MonkrKit
  Sources/MonkrKit/
    Format/    MonkrProject (Codable, v3), tolerant decode, unknown-field round trip, data-URL assets
    Model/     Scene resolution: project + time -> [ResolvedLayer] (pure values)
    Animation/ presets, keyframe eval (same cubic ease), chained sequences, relative mode
    Camera/    CSS perspective(1200) + rotateX/Y + scale -> projected quad; homography (mockup scenes later)
    Style/     CSS gradient parser (linear/radial/mesh stacks), colour parsing (hex, rgb[a], oklab "rgb(from …)")
    Devices/   device registry reader (devices.generated.json + manifest), frame/mask asset lookup
    Render/    CoreImage + CoreGraphics renderer on a Metal CIContext -> CVPixelBuffer / CGImage
    Export/    StillExporter (PNG/JPEG/slices/trim), VideoExporter (AVAssetWriter, VideoToolbox), Tom audio mux
  Sources/monkr-native/       CLI, flag-compatible with bin/monkr.mjs render|animate
  Sources/MonkrApp/           SwiftUI editor (macOS + iOS)
  Tests/MonkrKitTests/
```

Key decisions:

- **Renderer: Core Image on a Metal `CIContext`, not a hand-written Metal shader stack and not a `CALayer` tree.** Core Image already gives GPU gaussian blur (shadow, glow), masking, `CIPerspectiveTransform`, blend modes and tiling, and renders straight into IOSurface-backed pixel buffers. A `CALayer` tree would have to be rasterized off-screen (`CARenderer`) with weaker determinism for export and no tile rendering. Custom Metal kernels are reserved for the two things Core Image cannot do (body-depth wall shading, arc text warp) if profiling asks for them.
- **Deterministic and testable without a GPU:** everything up to `[ResolvedLayer]` (positions, projected quads, colours, shadow params, per-frame animation values) is pure Swift value types. The `.monkr` codec, animation evaluator, camera maths and gradient parser get exact unit tests. The renderer gets golden-image tests with a tolerance.
- **Parity target = the web renderer.** Goldens are produced by the web CLI (`monkr render`) in the Hank guest or CI and compared with mean per-pixel error and a structural similarity floor, so "native looks like web" is a number, not an opinion.
- **Export path:** `AVAssetWriterInputPixelBufferAdaptor` with its pool; render each frame into a pooled buffer; HEVC/H.264 hardware encode (VideoToolbox is selected by AVAssetWriter), ProRes 4444 for alpha. Loop = writing the frame list twice by index, no copies. Frames are independent, so a bounded two-frame-in-flight pipeline overlaps render and encode.
- **Format compatibility is a hard contract.** `MonkrProject` reads every v1-v3 file the web writes and writes v3 back. Unknown keys are preserved on round trip (web may add fields before native does). The native app never changes what the web or CLI reads. An optional `animation` block is *added* only if the web side learns to read it, otherwise native keeps animation in a sidecar section ignored by the web loader (`x-native`), so older web builds still open the file.
- **Assets:** device frame PNGs/masks (97 MB) and backgrounds (48 MB) are not duplicated in git. An Xcode build phase copies `static/devices` and the manifest into the app bundle; `devices.generated.json` is the single registry. `sync-bezels` stays the only way to add a device.
- **Fonts:** web uses Google Fonts. Native bundles the open-licence ones it needs (OFL) and falls back to system fonts per family; the list in `fonts.ts` is the contract.
- **UI:** SwiftUI, one editor for macOS and iOS (inspector on the right on Mac, sheet on iPhone), `.monkr` as a `FileDocument` (document-based app), drag-drop screenshots, a timeline strip for presets/sequences.

### Native UI rule (owner, 2026-12-14)

The app is **fully native SwiftUI**. No `WKWebView`, no embedded copy of the Svelte site, no HTML anywhere in the app or the renderer. The Svelte code is the *reference* for behaviour and the source of the golden images, nothing more. Controls are real platform controls (inspector `Form`, `Slider`, `ColorPicker`, `PhotosPicker`/drop targets, `Table`/`List` device picker, Metal-backed canvas view, a native timeline), with menu bar commands, keyboard shortcuts, undo/redo, document windows and Quick Look on macOS, and size-class adaptive layout on iPhone/iPad. A test greps the sources for `WebKit`/`WKWebView` imports so it cannot creep in.

## 4. What stays web-only (for now)

- The hosted web app, `/headless` route, `monkr render`, `monkr animate` and `bin/monkr.mjs`. The shared screenshot pipeline (`_shared`, rocket, `update-screenshots.sh`) keeps calling them. They are not replaced by the native CLI; the native CLI is an *additional*, faster path with the same flags and same output names, and only becomes the pipeline default after a parity gate passes and the owner agrees.
- Unsplash search and the stock-photo perspective scenes (`mockups.ts`): network + licensed photos. Native imports a custom photo + four corners later (the homography is already planned in `Camera/`).
- WebM VP9 output and ffmpeg.wasm (replaced by HEVC-alpha / ProRes on native).
- localStorage autosave, `calibrate` route, mobile sidebar, `legacy-import.ts`, Windows/Linux users generally.

## 5. Measuring the speed-up

Baseline = the existing web paths, measured on the same fixture in the Hank/Tart guest (the host is not allowed to run browsers and is currently at load ~200):

- Fixture: 1080×1920, 30 fps, 5 s = 150 frames, one iPhone 17 Pro Max with a screenshot, gradient background, tilt-showcase then float, shadow on. Second fixture 3840×2160, 60 fps, 3 s, for the 4K claim.
- `tools/bench/web-animate.mjs` (to write, Node, drives `monkr animate` and records: per-frame capture ms, total capture, ffmpeg encode ms, wall clock, output size). The in-browser ffmpeg.wasm path is measured with the same script through Playwright (`captureAndExportVideo`).
- Native: `monkr-native animate` prints the same fields (render ms/frame, encode wait, wall clock, bytes).
- Reported as frames/second and wall seconds per output second, 3 runs each, median. Nothing is claimed before it is measured.

Static expectation from the code (to be confirmed, not a claim): the web CLI is bound by `toJpeg` per frame (SVG serialisation + raster of the whole DOM, roughly hundreds of ms at this size) and by `-preset slow` software x264; the browser path additionally pays PNG encode, a WASM-FS copy per frame, and a second full copy when looping.

## 6. Free / paid split (proposal; no prices, no price decisions here)

Principles (owner rules): core is free, power-user extras are paid and always optional, paid copy says it is optional, funds new features and OS fixes, one person maintains 24+ apps. Nothing the web app does today for free gets removed from the web; native free should feel at least as complete as the web.

**Free (always):** every device frame and colour; every background (gradients, images, solid, transparent, custom); text with all fonts, arc/wave, shadows; all scene presets and layout templates; App Store slides mode and every canvas preset; PNG/JPG stills at 1x/2x/3x, trim, copy; open/save `.monkr`; the 7 animation presets; **MP4 (H.264) video up to 1080p at 30 fps, single preset, no watermark.**

**Paid (Miller Suite / Ultimate, optional):**
- 4K and 60 fps video; HEVC, HEVC-with-alpha and ProRes 4444 alpha export (transparent video).
- Chained sequences and relative mode on the timeline; custom keyframes; music score with Tom and audio mux.
- Batch render a whole folder / every locale in one go; Shortcuts and App Intents actions; the native command-line tool.
- Synced project library across devices (iCloud) and presets of your own looks.

Alternative the owner may prefer: instead of feature gates, the Luma-style **monthly free allowance** (`SuiteMonthlyQuota`, counted in distinct projects) for any video export beyond the free MP4. Recommendation: feature gates above, because a quota on the one headline feature reads as a trial, while the gated items are genuinely power-user.

Family: Monkr is a **utility** app, so a Suite or Ultimate subscription covers it (Player Won does not). Open for the owner: whether Monkr also gets its own standalone plan or a lifetime unlock, and at what price (undecided, so none are written anywhere). The code supports both: the app's own unlock is OR-ed with the Suite (`SuiteAppEntitlement`), never replaced by it. App Store product ids follow the existing pattern `<bundle id>.suite.<tier>.<period>` and an optional `<bundle id>.lifetime`; they hold no prices (StoreKit supplies `displayPrice`).

Private pieces the owner supplies at integration time (never in this AGPL repo): the Suite registry entry for Monkr's bundle id (`_private/miller-suite-registry.json`, `MillerSuiteRegistry.json` bundled at build), the prices file, the ASC products and the screenshot for review.

### Native-only paid features, ranked (value to a buyer vs work for us)

The free web app already does stills, presets and basic video. A paid native Monkr must do things a browser tab cannot. Ranked best first (value / work, both High-Med-Low):

| # | Feature | Why a browser cannot | Value | Work | Notes |
|---|---|---|---|---|---|
| 1 | **Batch render: every locale x every device size in one run** (folder of screenshots per locale, text swapped per locale) | needs file-system access, long jobs, GPU throughput | High | Low-Med | Reuses the renderer; the single biggest time saver for app makers. Mirrors what `update-screenshots.sh` does by hand |
| 2 | **Xcode / Fastlane / App Store export layout** (correct sizes, `fastlane/screenshots/<locale>/` or `deliver` naming, ASC display-type names) | files on disk in the exact layout | High | Low | Writing the folder is free of risk; *uploading* to App Store Connect stays a separate step that needs the owner's typed go, never automatic |
| 3 | **Hardware 4K / 60 fps video, HEVC, HEVC-alpha, ProRes 4444** | VideoToolbox; browser caps at ~1080p and software x264 | High | Med | Core of the app (section 3), already planned; free keeps 1080p/30 H.264 |
| 4 | **Shortcuts / App Intents, Share and Files extensions** ("Frame this screenshot" from the share sheet, Photos, Files, automations) | OS integration | Med-High | Low-Med | App Intents are cheap once the renderer exists |
| 5 | **Drag-in / live capture from Simulator and connected devices** (Mac: `simctl io screenshot`, device capture) | process and device access | Med-High | Low-Med | Mac only; capture only runs when the person clicks, never in a background loop |
| 6 | **Local background removal** (Vision foreground mask, on-device) and subject cut-outs for hero shots | on-device ML | Med-High | Low | System API, no model to ship, nothing leaves the device |
| 7 | **Watch folders** (re-render when a screenshot file changes) | file watching | Med | Low | Mac only; pairs with 1 and 2 |
| 8 | **Project sync via iCloud** | native containers | Med | Low (file documents in iCloud Drive) / High (CloudKit) | Choose iCloud Drive documents: nearly free, no server |
| 9 | **Local captions** (on-device speech or text suggestions for headlines, per locale) | on-device models | Med | Med-High | Later; quality varies by language, so hold until 1-2 are shipped |

Suggested paid bundle for the first release: 1, 2, 3 (4K/HEVC/alpha), 4, 6; then 5, 7, 8; 9 last. Free stays meaningful: everything in section 6 above including 1080p MP4. Nothing is gated that the web app already gives away for free except the performance-class video formats, and the web app is unchanged.

### Android

The owner also wants an Android edition: **Kotlin and Jetpack Compose** (no WebView), with rendering on the GPU (OpenGL ES or Vulkan through `RenderEffect`/`SurfaceTexture`) and video through `MediaCodec` hardware encoders and `MediaMuxer`. It shares the `.monkr` format, the golden images and the parity tests with Apple, and the same free/paid split. Order: Apple first (this branch), Android after the format and renderer behaviour are pinned by goldens, in its own worktree and session. Entitlement on Android goes through the shared licensing service, not Play Billing (dropped everywhere per the owner). Not started.

## 6b. Status log

- 2026-12-14: `MonkrKit` has the `.monkr` codec, animation/camera ports, device registry export (drift-checked by `npm test`), CSS colour and gradient parser, SVG screen masks, a Core Image still renderer, PNG/JPEG/trim export, `BatchRender` (the `monkr render` equivalent), `ImageDiff`, and an `AVAssetWriter` video exporter (H.264, HEVC, HEVC-alpha, ProRes 4444). 71 tests, all run in the soren27 guest.
- Parity so far: the real Kern iPad project rendered natively vs a web render from the same minute (older web build with no shadow): mean difference 0.74/255 with shadow off, 1.8% of pixels differ by more than 8 levels (edges of resampled text), 0.6% by more than 32. The web golden is from an older Monkr build, so a fresh web render (Hank guest or CI) is still needed before the shadow can be compared.
- Not yet rendered: text blocks, magic background, CSS-drawn devices (TV, browser), iPhone body-depth extrusion. Each is reported by `renderer.warnings` rather than dropped silently.

## 7. Plan

0. Owner additions 2026-12-14: native UI on both platforms, paid features must be native-only (ranked above).
1. **Foundation (this wave):** MonkrKit `Format` + `Model` + `Animation` + `Camera` + `Style` with tests; `.monkr` fixtures from the existing repo and `_shared` designs; CI-safe `swift test`.
2. **Renderer:** Core Image still renderer (background, frame + masked screenshot, tilt, shadow, glow, text) with golden parity tests against web output.
3. **Video:** `VideoExporter` (AVAssetWriter + VideoToolbox), frame loop, loop mode, HEVC/H.264/ProRes; `monkr-native animate` with the CLI flags; benchmark vs web in the Hank guest.
4. **App:** SwiftUI document app (macOS + iOS), timeline, export sheet; Miller Suite wiring (`MonkrSuite.swift`, paywall, gates, free allowance of nothing beyond the split above) copied from the Luma branch pattern.
5. **Later, owner-gated:** body-depth extrusion, perspective photo scenes, ASC products, TestFlight, store listing: none of it without a typed go.

Hard rules honoured: no UI/sim/e2e runs on the host (UI and browser tests go to the Hank/Tart guest or CI), one heavy lane at a time (host load limit 15; it is ~200 right now so only light work runs until it drops), arm64-only Mac, no yellow/gold/amber in the icon or UI, no prices in public copy.

### Status, 2026-12-14 (app)
- SwiftUI document app (`apple/App`, XcodeGen `apple/project.yml`): `.monkr` as a `FileDocument`, live Core Image preview, native inspector (canvas, background, devices, position/tilt, shadow, glow, layouts, animation), screenshot drop/picker, undo/redo, export sheet (PNG/JPEG, H.264/HEVC/alpha/ProRes). No WebKit anywhere (enforced by `NoWebViewTests`).
- Free/paid gating is `ExportPolicy` (tested) + `Entitlements` (nothing unlocked until Miller Suite wiring lands). No prices anywhere.
- Verified in the guest: macOS and iOS (generic device) builds succeed; MonkrKit suite and 3 app tests pass. Canvas snapshot checked visually. The inspector and export sheet are NOT visually checked (ImageRenderer cannot draw Form/Picker); they need a real window run in the guest.
- 2 s Kern iPhone clip, H.264, 1284x2778, 60 frames: 1.65 s in the GPU-less guest (36 fps). Web baseline and on-device hardware timings still unmeasured.
- Open: Miller Suite wiring, icon, text blocks / magic background / CSS devices in the renderer, Android.

### Status, 2026-12-14 (Suite + icon)
- Icon: `apple/Design/make-icon.swift` draws two tilted glass phones on indigo/violet with a teal rim light (Core Graphics, no assets) and writes the asset catalog (iOS 1024 + every macOS size). No yellow, gold or amber.
- Miller Suite: `apple/App/Suite/MonkrSuite.swift`, compiled only when the MillerSuite package is linked (`#if canImport(MillerSuite)`). The open-source build (`project.yml`) is the free tier and holds no private registry, certificate or product ids. The Suite build is `project.suite.yml` via `apple/tools/gen-suite-project.sh`, which stages the private registry and Apple root into git-ignored `.suite-inputs/` and swaps in the iCloud/keychain entitlements.
- One Suite or Ultimate subscription unlocks every optional extra (`Entitlements.apply(isPro:)`); there is no grandfathering (never a paid app) and no standalone product until a standalone price is decided. No prices in this repo.
- Owner action needed: add `com.blainemiller.Monkr` to the private registry's utilities (not touched here). Until then a Suite build covers nothing and the free tier is unaffected.
- Verified in the guest: open-source macOS build and tests, iOS build, and a macOS build with the package linked. The Suite iOS build, the paywall on screen and a real StoreKit purchase are not verified.

### Status, 2026-12-14 (QA pass)
- Ran the app in a real window in the guest (macOS, screenshots reviewed): editor, inspector, empty state, export sheet (image and video tabs, locked-option note).
- Polish: drag and pinch the device on the canvas, an empty-state prompt, sections ordered by use, Reset Position, Copy Image, accessible slider labels, a minimum window size, no stray autofocus, and opening a file no longer marks it Edited.
- Free video now has "Fit 1080p" for any canvas (App Store sizes included); native size, 2x/3x, 60 fps, HEVC and alpha stay optional.
- Text renderer (CoreText): blocks and the legacy overlay, above/below/custom, wrapping and max width, weight, spacing, line height, shadow, rotation, tilt, arc and wave paths. Fonts fall back to the system font when the web font is not installed (Inter is not bundled yet).
- Tests: MonkrKit 84 passing, app 7 passing (1 snapshot skipped without a flag), web drift tests passing.
- Debug-only QA flags (`-qaShowExport`, `-qaExportKind`, `-qaFPS`) are compiled out of release builds.

### Status, 2026-12-31 (new plans screen, 1.1 build 14)
- The plans screen is MillerSuite's `SuiteShowcaseView`: `App/Suite/MonkrPaywall.swift` (store and who owns what), `PaywallContent.swift` (words and pictures), `PaywallArt.swift`. Its pictures are in `SuiteAssets/`, which only the Suite build carries. It sells Monkr monthly, yearly and lifetime, Miller Suite monthly and yearly, and Ultimate monthly, yearly and lifetime, and leaves out whatever the person already has.
- It names only what the app really holds back: 4K, 60 fps and HEVC video, clear backgrounds, larger pictures and 3D phones. Chained sequences, batch render and an iCloud library have a `ProFeature` name but no control in the app, so they aren't sold. Add them to the screen together with the feature.
- Plans are shared the standard way (`SuiteAccess.standard`). The Suite build has its own Info.plist, `App/Resources/MonkrSuite-Info.plist`, with `MillerSuiteIdentifier` and `MillerSuiteCloudKit`; they belong with `MonkrSuite.entitlements` and never reach the open-source build, where CloudKit would crash without the entitlement.
- One support note everywhere: `App/SupportNote.swift`.
- `SuiteTests` and `SuiteUITests` run in the Suite build only, on test plans with invented prices. `-MonkrPlan <product id>` (debug builds) opens the screen on one purchase; `PlansUITests` makes the App Review picture of each. For the App Store's prices run `tools/make-review-prices.py` first.
