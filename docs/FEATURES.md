# Everything Monkr can do

The readme gives you the short tour. This is the long one, with every device, background, layout and export setting. Prefer to click around? [Open Monkr](https://wemiller.com/tools/monkr/app/).

## 20+ Device Frames

Pixel-perfect frames for the devices people actually use:

| Category | Devices |
|----------|---------|
| **iPhone** | 18 Pro Max, 18 Pro & iPhone Duo — inner/outer, folded & unfolded — (official Apple bezels); 17 Pro Max, 17 Pro, 17 Air, 17, 16 Pro Max, 16 Pro, 16 Plus, 16, 15 series, 14 series |
| **Android** | Pixel 7 Pro, Nothing Phone |
| **iPad** | Pro (M5) 13" & 11" (official Apple bezels), Pro 13", Pro 11", Air, Mini |
| **Mac** | MacBook Pro 16", MacBook Air M2, MacBook Air 13" |
| **Desktop** | iMac M4 24" & MacBook Neo (official Apple bezels), iMac 24", iMac Pro, Pro Display XDR |
| **Watch** | Apple Watch Series 11 46mm, Apple Watch Ultra 3 49mm — official Apple product bezels (see [APPLE-BEZELS.md](APPLE-BEZELS.md)) |
| **Misc** | Apple Studio Display / Studio Display XDR 2026 (official Apple bezels, marketing frames only — no ASC screenshot type) |
| **Other** | Apple TV 4K, Flat Screen TV, Browser (Light & Dark) |

Each device includes multiple color variants and can be freely positioned, scaled, rotated, and tilted in 3D.

Official Apple product-bezel frames are kept in sync with
[Apple Design Resources](https://developer.apple.com/design/resources/) by
`npm run sync-bezels` — it discovers every published `Bezel-*.dmg`, diffs
against `static/devices/manifest.json`, measures the screen cutouts, and
generates registry entries + mask SVGs automatically. A new device class
shows up on its own — the run flags anything a human must decide (a frame
with more than one screen, a cutout no App Store screenshot size fits, a
folding device) instead of importing it silently. See
[APPLE-BEZELS.md](APPLE-BEZELS.md) for the workflow, flags, and
license notes.

## Backgrounds That Pop

- **30+ gradient presets** - Cosmic, warm, cool, nature, pastel, neon, and mesh gradients
- **100+ curated images** - Abstract, cosmic, earth, holographic, mystic, glass, radiant, vintage, and classic macOS wallpapers (Big Sur through Tahoe)
- **Solid colors** with full color picker
- **Transparent** backgrounds for compositing
- **Trim transparent edges** - crop a transparent PNG export to the visible mockup (shadows and antialiased edges kept). Saved with the project; applies to Download, Copy, and Export All Variations, never to App Store slides
- **Custom uploads** - drag & drop any image
- **Unsplash integration** - search millions of free photos

## Scene Presets

One-click layouts that look professional instantly:

- **Single device** - Hero shots, centered, tilted
- **Duo layouts** - Side by side, overlapping, responsive pairs
- **Multi-device** - Fan spreads, perspective rows, cascades
- **Ecosystem** - Full Apple lineup in one shot
- **App Store** - Pre-configured multi-slide layouts for iPhone and iPad

## App Store Screenshot Mode

Built specifically for shipping apps:

- Toggle App Store mode and pick your platform (iPhone 6.9", iPad 13" and more)
- Canvas automatically sizes to App Store guidelines
- Choose 1-10 sections that split the canvas into slides
- Design across all slides using the same tools
- Export slices each section into a separate screenshot
- Visual divider lines and section labels keep you oriented

## Text Overlays

- Multiple font families with weight control (100-900)
- Alignment, letter spacing, and line height
- Text shadow with color, blur, and offset
- **Arc text** for curved headlines
- Position above, below, or anywhere on canvas
- 3D tilt and rotation

## Animation & Video Export

Create animated mockups and export as video:

- **7 animation presets** - Full Spin, Rock, Tilt Showcase, Float, Zoom Pulse, Slide In, Rise
- Adjustable duration and FPS
- Loop support
- Export as **MP4** (H.264), **MOV**, or **WebM** (VP9)
- Powered by FFmpeg WASM - encoding happens entirely in your browser

## Export Options

| Format | Use Case |
|--------|----------|
| **PNG** | Lossless quality, transparency support |
| **JPG** | Smaller files, great for web — no alpha channel, so it's disabled while Background is "None" |
| **MP4** | Animated mockups, social media |
| **MOV** | QuickTime-compatible video |
| **WebM** | Web-optimized video |

All image exports support **1x, 2x, and 3x** scale for retina-quality output. One-click **copy to clipboard** for quick sharing.

## Device Customization

Every device on the canvas can be individually tuned:

- **Position** - Drag or use precise X/Y controls
- **Scale** - Pinch or slider from tiny to oversized
- **Rotation** - Free rotation in degrees
- **3D Tilt** - Perspective tilt on X and Y axes
- **Shadow** - Color, blur, spread, and offset
- **Glow** - Edge glow with customizable color and intensity
- **Frame style** - Full device frame, outline only, or frameless

## Layout Templates

20+ arrangement templates for multi-device compositions:

- Single Center, Tilted, Hero Left/Right
- Side by Side, Overlap, Stacked
- Fan, Cascade, Perspective Row
- Grid 2x2, Scattered, Isometric
- Phone+Tablet, Laptop+Phone, Floating Stack
- Showcase 5 and more

## Canvas Presets

Pre-configured sizes for every platform:

- **General** - 16:9, 9:16, 1:1, Ultrawide
- **Social** - Dribbble, Twitter, Instagram (Post & Story), LinkedIn, Product Hunt, Open Graph
- **App Store** - All iPhone sizes, iPad, Mac, Apple TV, Apple Watch (46mm & Ultra 49mm)
- **Google Play** - Phone, Tablet 7" & 10", Feature Graphic

## Quality of Life

- **Auto-save** - Your project persists in localStorage automatically
- **Import/Export** - Save and load `.monkr` project files
- **Reset** - One-click clean slate
- **Mobile friendly** - Responsive sidebar with swipe navigation
- **Zero server dependency** - Everything runs client-side
