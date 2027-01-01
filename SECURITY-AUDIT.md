# Security Audit

- **Last audit:** 2026-12-09 (AI-assisted, Claude, iterative loop)
- **Audited commit:** 8df6930475a4cc5648a79834d57022cdda3db998
- **Result:** clean after 2 passes
- **Method:** see AUDIT-PROMPT.md template (checklist + fix-until-clean loop)

## Findings fixed
| # | Severity | Area | Summary | Fix commit |
|---|----------|------|---------|------------|
| 1 | Low | Supply chain | ffmpeg WebAssembly core/worker loaded from unpkg without integrity. Now fetched with SRI hashes (version-pinned 0.12.6) into blob URLs; loading flag reset on failure. | 8df6930 |
| 2 | Low | Path traversal | cli/render.mjs local static server (127.0.0.1) joined decoded URL path onto the build dir without a containment check. Now rejects paths outside it. | 8df6930 |

## Accepted risks (do not re-raise)
- Overlay fonts are served by the site itself from static/fonts (src/lib/fonts.ts, scripts/fetch-fonts.mjs).
- No CSP on the app shell (SvelteKit static output, inline scripts, blob workers); the app has no {@html}/innerHTML/eval sinks, so this is a defence-in-depth gap only.
- Unsplash access key is kept in the visitor's own localStorage (user-supplied, never sent anywhere but api.unsplash.com).
- tools/sync-bezels.mjs (maintainer/CI-only) trusts download links scraped from developer.apple.com.
- Legacy import postMessage channel checks origin and source on both ends.

## Owner action required
- None.

## History
| Date | Commit | Passes | Result |
|------|--------|--------|--------|
| 2026-12-09 | 8df6930 | 2 | clean after 2 passes |
