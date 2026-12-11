# This Machine website (orukusaki.github.io)

Static site for This Machine Ltd (Eurorack modules). Main product: **Quântica** (quantizer/sequencer/arpeggiator). Includes a browser-based WebUSB/DFU firmware updater.

## Stack
- **Zola** static site generator (v0.22.1 locally and in CI), theme `zola-grayscale` (Bootstrap 5.3.3) vendored in `themes/`.
- **esbuild** bundles `src/js/updater.js` (+ `dfu` npm package) into `static/js/updater.js`.
- Deployed to GitHub Pages by `.github/workflows/zola.yml` on every push to `main`. There is no staging; pushing to `main` publishes.

## Commands
- `npm run serve`: bundle JS, then `zola serve`
- `npm run build:site`: bundle JS, then `zola build` (output in `public/`, gitignored)
- `npm run watch:js`: rebuild the updater bundle on change

## Gotchas
- **CI does not run npm/esbuild.** `static/js/updater.js` and its `.map` are committed build output. After editing `src/js/updater.js`, run `npm run build:js` and commit the bundle too, or the live site won't change.
- Never edit `static/js/updater.js` by hand.
- Use the `â` in "Quântica" in user-facing text; "Quantica" (no accent) only in slugs, paths and keywords.
- Pages use templates in `templates/` that extend the project's own `templates/layout.html` (not the theme's `index.html`). Theme macros (`macros/head.html`, `analytics.html`, `debug.html`) and `js/scripts.js` / `css/custom.css` still come from the theme.
- `sass/css/styles.scss` overrides the theme's stylesheet and imports theme partials by relative path; put variable overrides in `sass/css/_variables.scss` and `sass/css/variables/`.
- Top nav comes from `navigation.toml` at the repo root.
- There is no `content/_index.md`; the home page is `templates/index.html`.

## Layout
- `content/products/quantica.md` → `/products/quantica` (template `quantica.html`)
- `content/update.md` → `/update` (template `update.html`, loads `js/updater.js`)
- `static/firmware/*.bin`: firmware images served at `/firmware/...`
- `static/media/Quântica-User-Manual.pdf`: user manual
- `static/assets/img/quantica/`: product photos, screenshots, OG image

## Firmware release workflow
Release lists are hard-coded at the top of `src/js/updater.js` (`STABLE_RELEASES`, `BETA_RELEASES`, newest first; the first entry is the default selection).
1. **New beta:** add `static/firmware/X.Y.Z-beta.bin` and an entry to `BETA_RELEASES`.
2. **Promote to stable:** add `static/firmware/X.Y.Z-stable.bin`, add it to the top of `STABLE_RELEASES`, and remove the beta entry (the old beta `.bin` has sometimes been left in `static/firmware/`).
3. Add a changelog entry at the top of the Changelog card in `templates/update.html`.
4. `npm run build:js` and commit the source, the bundle, the `.map` and the `.bin` together.

USB DFU filter: vendorId `0x4D54`, productId `0x3451`. WebUSB works only in Chromium-based browsers.
