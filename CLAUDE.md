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
- `supabase/migrations/`: SQL for the `firmware_releases` and `site_events` tables, their access rules and the `firmware` bucket (Supabase CLI layout, also pasteable into the SQL editor)
- `static/media/Quântica-User-Manual.pdf`: user manual
- `static/assets/img/quantica/`: product photos, screenshots, OG image

## Firmware releases (Supabase)
The updater loads its version lists at page load from the Supabase table `firmware_releases` (published rows only, newest `released_at` first; the first is the default selection) and downloads `.bin` files from the public `firmware` storage bucket. Project URL, anon key and bucket name are in `[extra.supabase]` in `zola.toml`, passed to the JS as `data-*` attributes on `#updaterSection` in `templates/update.html`. The anon key is public by design; RLS allows it only to read published rows.

Releasing needs no code change or JS rebuild. Use `scripts/release-firmware.sh <file.bin> <X.Y.Z> <stable|beta>`: it uploads the file as `X.Y.Z-<channel>.bin`, inserts the table row and, for a stable release, unpublishes the matching beta row. It needs the Supabase CLI logged in and linked to the project in `zola.toml`, and it refuses versions that already exist. Then add a changelog entry at the top of the Changelog card in `templates/update.html` (still hard-coded) and push.

Run Supabase CLI commands against the hosted project with `--remote`; without it, CLI v3 targets a local Docker stack.

If the list fails to load, the page shows an error and only the Custom tab works.

## Event log (Supabase)
`public.site_events` is a write-only event log. The site's anon key can insert rows (`event_type`, `firmware_filename`, `device_id` only) but cannot read, update or delete them; read them in the dashboard or with `npx supabase db query --remote --read-only`. A trigger sets `occurred_at` and `ip` (first `X-Forwarded-For` entry) server-side. Allowed `event_type` values are in a check constraint, so a new event type needs a migration.
- `firmware_flash`: sent by `recordFirmwareFlash()` in `src/js/updater.js` after a successful flash. Fire-and-forget; failures are deliberately ignored. Inserts must not request the row back (no `.select()`), because anon has no SELECT.
- `device_id` is reserved for the 64-bit device ID as 16 hex characters (lowercased by the trigger). Not collected yet: pass it as the second argument to `recordFirmwareFlash()`.

USB DFU filter: vendorId `0x4D54`, productId `0x3451`. WebUSB works only in Chromium-based browsers.
