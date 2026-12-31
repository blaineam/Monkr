# How Monkr works

How to run Monkr yourself, put it on your own server, and find your way around the code.

## Run locally

```bash
git clone https://github.com/blaineam/Monkr.git
cd Monkr
npm install
npm run dev
```

Open [http://localhost:5173](http://localhost:5173) and you're in.

## Build for production

```bash
npm run build
npm run preview  # preview the build locally
```

The static build outputs to `build/` and can be deployed anywhere - GitHub Pages, Netlify, Vercel, Cloudflare Pages, or your own server.

Serving it from a folder instead of the root of a site? Set `MONKR_BASE` when you build, for example `MONKR_BASE=/monkr npm run build`.

## How the hosted copy is served

The app at wemiller.com/tools/monkr/app/ is a
small shell (~0.6 MB) built by `scripts/build-portfolio.sh` (base path
`/tools/monkr/app`, output `build-portfolio/`) and mirrored into the portfolio
site. The device frames and backgrounds (~145 MB) are not copied there: the shell
loads them from monkr.wemiller.com with CORS (`VITE_MONKR_MEDIA_ORIGIN`, see
`src/lib/site.ts`). This repo's Pages deploy keeps publishing them, but runs
`scripts/legacy-site.mjs`, which turns every page on monkr.wemiller.com into a
redirect to the new address (path, query and hash kept) and adds `migrate.html`,
which hands saved projects in that origin's localStorage to the new address in
the browser (`src/lib/legacy-import.ts`; nothing is uploaded).

## Tech Stack

| Layer | Technology |
|-------|-----------|
| **Framework** | [SvelteKit](https://kit.svelte.dev) 3 + [Svelte](https://svelte.dev) 5 (runes) |
| **Language** | [TypeScript](https://typescriptlang.org) 6 |
| **Styling** | [Tailwind CSS](https://tailwindcss.com) 4 |
| **Icons** | [Lucide](https://lucide.dev) |
| **Image Export** | [html-to-image](https://github.com/bubkoo/html-to-image) |
| **Video Export** | [FFmpeg WASM](https://ffmpegwasm.netlify.app) |
| **Build** | [Vite](https://vitejs.dev) 8 |
| **Deploy** | Static adapter (GitHub Pages) |

## Project Structure

```
src/
├── lib/
│   ├── components/     # Svelte components (Canvas, Sidebar, ExportButton, etc.)
│   ├── stores/         # State management with Svelte 5 runes
│   ├── animation.ts    # Animation system + FFmpeg video export
│   ├── backgrounds.ts  # Curated background image registry
│   ├── export.ts       # Image export + App Store section slicing
│   ├── fonts.ts        # Font loading and management
│   ├── gradients.ts    # Gradient preset definitions
│   ├── mockups.ts      # Perspective mockup scenes
│   ├── presets.ts      # Canvas size presets
│   ├── scenes.ts       # One-click scene presets
│   ├── templates.ts    # Layout arrangement templates
│   ├── types.ts        # TypeScript type definitions
│   └── unsplash.ts     # Unsplash API integration
├── routes/
│   └── +page.svelte    # Main app page
└── app.html            # HTML shell
static/
├── backgrounds/        # 100+ curated background images
├── devices/            # Device frame PNGs (all sizes + colors)
│   └── manifest.json   # Apple official-bezel sync state (sync-bezels)
└── ...                 # Favicons, OG image, manifest
tools/
├── sync-bezels.mjs     # Sync frames with Apple's official Product Bezels
├── measure-bezel.mjs   # PNG alpha-channel screen-cutout measurement
└── test/               # Unit + headless end-to-end tests (npm test)
```
