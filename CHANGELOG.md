# Changelog

All notable changes to this site. Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
The site is unversioned (every push to `main` deploys), so entries are grouped by the session
that shipped them; `[Unreleased]` is what is on `main` but not yet deployed or not yet confirmed
live.

## [Unreleased]

### Added
- Latest deploy on project pages (DECISIONS #30): the `/projects` card reads "Deploy live · <date>", the detail page has a "Latest deploy" block (state, date, commit, Visit), and a live deploy within 14 days of the build is marked "Recently deployed" on both. The deploy shown is the one the demo's `build-commit` meta says it serves; `Production – <project>` environments count as production.
- Weekly portfolio sync: `.github/workflows/sync-projects.yml` runs `scripts/sync-projects.sh` on Mondays (or on demand, with `dry_run`). When project pages change, it runs `./test.sh --offline` and opens or updates one PR from `sync/projects`; merging stays manual (DECISIONS #29).
- Project page "devops", synced from `pieteradejong/devops` (`portfolio.md`, `public: true`), with a screenshot (`src/assets/projects/devops.png`), on branch `sync/devops-page` (2026-11-16).
- Project page "Chokepoints", synced from `chokepoints-globe` (`portfolio.md`, `public: true`), with its live demo at https://chokepoints-globe.vercel.app (2026-11-14).

### Changed
- The card's Deploy label links to the live demo (or the deployed commit), no longer to `<repo>/deployments`, which 404s for repos without GitHub deployments. Fixes the `link-report` failure on `/projects/` (TODO 2026-11-17).
- Live Emoji Reactions links to `pieteradejong/crowd-pulse`, the renamed `go-service` repo (2026-11-10); the page slug is unchanged.

### Fixed
- The page scrolls as the document again, not inside `<body>`: `html, body` drop `height: 100%` and use `overflow-x: clip` instead of `hidden`. On iOS Safari the bars now collapse and tap-to-top works (mobile-vetting `body-scroller`, TODO 2026-11-16).

### Security
- `astro` 7.4.14 → 7.5.1, `@astrojs/markdown-remark` 7.3.1 → 7.4.0, `@astrojs/mdx` 8.0.2 → 8.2.0, `@astrojs/sitemap` 3.7.4 → 3.7.8 (exact pins). `package.json` `overrides` pin `css-select` 7.0.0 and `css-what` 8.1.0 under svgo, for three moderate css-what advisories that had turned `test.sh`'s `npm audit` red (DECISIONS #31, 2026-12-11).
- `@astrojs/rss` 4.0.19 → 4.0.20 (exact pin), which pulls `fast-xml-parser` 5.12.1 for GHSA-474x-hrwr-fgx4 and GHSA-7cfw-w2rf-f3jc (moderate DoS). The new advisory turned `tests` red on `main` (`2c3d190`, run 46794176791) through `test.sh`'s `npm audit --audit-level=moderate` (2026-12-01).
- `astro` 7.4.12 → 7.4.14 (exact pin), the latest stable patch release; `./test.sh` 313 passed, 0 failed (2026-12-01).
- `astro` 7.3.5 → 7.4.12 (exact pin) for GHSA-mh32-jxcr-mh9f (XSS via attribute injection in dynamic tag names, moderate, affects ≤ 7.4.6), which failed `test.sh`'s `npm audit --audit-level=moderate`. The math pipeline is unchanged: the KaTeX browser fixtures pass on 7.4.12 (2026-11-14).

## 2026-10-30 — CI/CD status on project cards

Live on padj.vercel.app as of 2026-10-30 (`a3c330d`; `./test.sh --live` 70 passed, 1 failed: the
Web3Forms key).

### Added
- `/projects` cards with a GitHub repo end in a small CI/CD row. "CI passing / failing / running" comes from the check runs on the default branch's head commit; "Deploy live / failed / deploying" from the latest Production deployment, where the repo has one. It is fetched from the GitHub API at build time, so visitors never contact GitHub, and shows "unknown" when offline or rate-limited. `./test.sh --offline` builds with `CI_STATUS=off` (DECISIONS #28).

## 2026-10 — Site review follow-ups, portfolio sync, CI-gated deploys

Live on padj.vercel.app as of 2026-10-29 (`5d493a7`; `./test.sh --live` 69 passed, 1 failed: the
Web3Forms key, which only Pieter can set).

### Added
- `test.sh` § Portfolio sync: thirteen fixture checks of `scripts/sync-projects.sh` (writes, refusals, hand-written pages, kept pages, rerun, removal), run from a scratch copy. § Deployment pipeline checks that the GitHub jobs production waits for keep their names, and runs `vercel-project check` where the CLI is logged in (DECISIONS #20, #26).
- `scripts/sync-projects.sh` refuses a `portfolio.md` without `aiGenerated: true|false` (exit 1, the page is kept as is). Before, such a file synced and then failed the build (DECISIONS #20).
- The `Command & Conquer in the browser` project page (`cnc-web`), synced from that repo's `portfolio.md`, with a live demo at https://cnc-web-padj.vercel.app (DECISIONS #20).
- Production waits for CI. A push to `main` goes live only after `tests`, `security / gitleaks` and `security / gate` pass (Vercel Deployment Checks). A red check keeps the previous build live (DECISIONS #26).
- `test.sh` § Prose integrity: Pieter's prose is pinned by hash. These pages are covered: Home, About, Contact, Reading, every published post, and the footer. Each block of visible text is hashed into `tests/prose.sha256`, so markup and styling can change freely while a reworded sentence fails, and the failure shows the old and new snippets. `--live` runs the same check against production. Pieter signs off on a change with `./test.sh --bless-prose` (DECISIONS #25).
- Each project page ends with a note saying whether its description was generated by AI, with a sparkle icon when it was. `aiGenerated` is a required project field, and all five current descriptions are AI-written (DECISIONS #23).
- The README has a table of the processors that receive visitor data (DECISIONS #22).
- `test.sh` checks more:
  - every internal link and `#fragment` in the build resolves
  - the settled biography facts (§ Biography consistency)
  - the contact form's privacy and spam guards
  - the AI authorship note on every project page
  - no third-party scripts
  - with `--live`, the /press and /software redirects and the honeypot.
- `scripts/sync-projects.sh`: project pages come from each public repo's `portfolio.md`. Its `public: true|false` flag decides whether the project is listed on `/projects`; hosting is separate. Generated pages carry `syncedFrom`, and hand-written pages are never touched. `docs/PORTFOLIO.md` § Publishing a project describes the new flow (DECISIONS #20).

### Security
- Vite (pulled in by Astro) moved from 8.3.1 to 8.3.5 in the lockfile, fixing the high-severity
  dev-server advisories (GHSA-9jrq-w75r-8gcw, GHSA-rq7h-c2jc-7f22, GHSA-vfpm-58rq-9qcg and the
  `launch-editor` ones) that had turned `./test.sh`'s `npm audit` check red. The built site was
  never affected: Vite only serves the dev server here.
- Lockfile only: `undici` 8.10.2 → 8.12.3 and `zod` 4.5.4 → 4.6.7, clearing two high advisories
  (including GHSA-mrhx-c7xc-m3w5) that had turned `./test.sh`'s `npm audit` check, and CI's
  `tests` check, red.

### Changed
- The KaTeX stylesheet and its fonts are bundled into the site instead of loaded from jsDelivr, so no page sends visitors' IP addresses to a CDN. `katex` is now a direct, exact-pinned dependency, and `test.sh` checks that it matches `rehype-katex`'s katex and that the fonts are in `dist/_astro/` (DECISIONS #27).
- The TV Show Chat page no longer links to its GitHub repo, which went private on 2026-10-23 while the personal data in its history is dealt with (tvshowchat DECISIONS #21). `test.sh`'s outbound-link check had turned red on the 404.
- The biography facts agree: experience since 2011 and Senior Software Engineer on Home; on About, the WePay entry moves to 2011 in Palo Alto, Hack Reactor says "Hacker in Residence", and the CodePath TA entry is gone. The footer interests add Linguistics. The Georgia Tech MSc claim is gone (DECISIONS #21).
- `/press/` and `/software/` are deleted and redirect to `/about/` (DECISIONS #21).

### Removed
- AI-written text outside the project pages, at Pieter's request (DECISIONS #23):
  - the why-blog deployment sentence is back to his original
  - the two AI-written draft posts are deleted
  - the `/qr/` hint line is gone
  - the contact form's "temporarily unavailable" message is gone; without a key the button is
    simply disabled

### Fixed
- The contact form has a hidden `botcheck` honeypot, so Web3Forms drops bot submissions (DECISIONS #22).
- `/terra/` loads three.js from the site itself (`public/terra/vendor/`), not from jsDelivr with no integrity hash (DECISIONS #22).
- Typos fixed on `/software` and in the "Why Blog" post.
- The contact form no longer fails silently when the site is built without
  `PUBLIC_WEB3FORMS_KEY`: the button renders disabled instead of
  posting a request Web3Forms rejects. `./test.sh --live` now fails when production serves the
  form without a key (production does today; the key must be set on the Vercel project), and the
  offline build warns. `DEPLOYMENT.md` documents the variable (DECISIONS #19).
- The Terra demo (`public/terra/index.html`) now honours `prefers-reduced-motion: reduce`: no auto
  orbit, and about four redraws a second instead of one per animation frame. Its browser tests run
  under that setting; on the CI runner's software WebGL the full-rate loop starved the main thread
  and the 375px test timed out (DECISIONS #14).
- `test.sh` started the dev server in the foreground and only passed when an AI agent was the
  parent process (Astro backgrounds on agent detection); in CI it blocked until the 20-minute
  timeout. The server is now started with `astro dev --background` (DECISIONS #12).
- Four "View on Amazon" links on `/reading/` pointed at pages that no longer exist (404); replaced
  with the publisher ISBN product pages. A dead link to a third-party blog was removed from the
  LaTeX test post. The weekly link report had failed every run since 2026-09-27 on these.
- Blog post body styles (`.prose` in `BlogPost.astro`) never reached rendered Markdown, because
  scoped styles do not match `<Content />` output. They are now global, so code blocks scroll,
  images fit and headings scale inside posts.
- Three pages nested a second `<main>` inside the layout's `<main>` (invalid HTML, double gutter).
- Project cards on `/projects/` were wider than a 320–375px screen (the grid's `1fr` min-content
  floor); five pages added a second gutter by reusing `.content-container` inside the layout.
- Contact form inputs were about 269px wide on a 375px phone (four nested paddings); the form now
  gets the full column, the message box has a real height, and the submit button spans the width
  on phones.
- The homepage hid the photo, name, Contact button and LinkedIn/GitHub links entirely under 768px.
  They now stack above the bio.

### Changed
- `./run.sh test [flags]` delegates to `./test.sh`; `--help` on all three scripts prints the header before anything installs; `test.sh` runs under `/usr/bin/env bash` and is shellcheck-clean (repo-standards § Scripts).
- **Desktop nav on one row.** The header's column is 960px wide (the prose measure stays 720px),
  link padding and gaps are tighter, labels never break inside, and from 1024px the row cannot
  wrap; Contact no longer drops to a second line. The phone dropdown's box border no longer shows
  on desktop. `tests/mobile.spec.ts` asserts one row at 1024 and 1280px (DECISIONS #16).
- **Homepage profile block.** Name, Contact button and the LinkedIn/GitHub links are spaced on
  the house scale, the button has real padding, and the two links sit side by side in the label
  face instead of stacking as two serif lines.
- **Mobile layout pass** (DECISIONS #8). One phone breakpoint (`≤767px`) replaces the mix of
  375/480/768/1023. The blanket `div { overflow-x: auto }` rule is gone; code, tables and display
  math scroll inside their own box and long words wrap. Nav dropdown items, footer links, project
  links, book/lyric links and the card expand button are ≥44px tap targets. The dropdown opens
  under the header, truncates the name on 320px screens, moves focus into the menu and back on
  Escape. The About timeline stacks date-over-event on phones. Hover lifts only apply on devices
  that hover. Tags and the draft badge have a 12px floor.
- **Terra demo on phones** (`public/terra/index.html`): the chokepoint card is a bottom sheet
  instead of a 300px box over the title; the layer panel starts collapsed behind a 44px "Layers"
  button; HUD text has a 12px floor; a tap picks a cable (hover-only before); the tooltip stays on
  screen; the hint says "pinch to zoom" on touch devices.
- `/blog/latex_test/` is a draft (rendering test, not an essay). `/press/`, `/software/` and `/qr/`
  are built but excluded from the sitemap (DECISIONS #9).
- `.github/workflows/link-report.yml` excludes `genius.com` (403 bot wall in CI, 200 in a browser).
- `site / live` (`ci.yml`) was skipped on the first real deployment: Vercel names the GitHub
  environment `Production`, not `Production – padj`, once only one project is linked. The job
  now accepts both names.
- `DEPLOYMENT.md` records the retired SiteGround address (serves a June 2025 build until the plan
  ends in November 2026; nothing deploys there), the Node version precedence on Vercel, and the
  one-deployment-per-push check.
- `init.sh` checks Node ≥ 22.12, installs with `npm ci`, creates `.env` from `.env.example` and
  reports whether a Chrome for the browser tests was found. `run.sh` gained `build`, `preview` and
  `stop`.

### Added
- **Portfolio rules in one place: `docs/PORTFOLIO.md`.** Surfaces, showcase criteria (folded in from the
  retired `pieteram` notes), the publish checklist, content and voice rules, and the satellite repo
  policy. Pointers from `CLAUDE.md` and `README.md`; per-repo status lives in the private workspace
  register (DECISIONS #17).
- `./test.sh` warns when a project entry has no `githubUrl` (a shown project links its source;
  the one current exception is recorded in `docs/PORTFOLIO.md`). A warning, not a failure.
- **`scripts/vet-projects.sh`**: read-only mechanical pass over every directory under
  `~/dev/projects`, scoring each against the showcase musts (8 points) behind a gate for
  third-party, satellite, retired, take-home, archived and must-stay-private repos. Writes
  `portfolio-vet-<date>.{tsv,md}` to `~/dev/audit-reports/`, mode 600, never inside a git repo.
  Method and verdict scale documented in `docs/PORTFOLIO.md` § Vetting the pool (DECISIONS #18).
- **Build stamp.** Every page carries `<meta name="build-commit">` (Vercel's commit SHA, or
  `git rev-parse HEAD` locally). `./test.sh` checks the build is stamped with HEAD; `./test.sh
  --live` fails when production does not serve `origin/main` and warns when local HEAD is not what
  production serves (DECISIONS #15).
- **Deployment pipeline checks** in `test.sh`: `ci.yml` present, its live job accepts both Vercel
  environment names and waits for a successful `deployment_status`, every job has a timeout, both
  `test.sh` modes are wired, `engines.node` and CI's `node-version` agree, third-party actions are
  pinned by SHA, the dev server is started with `--background`, and nothing in `src/`, `public/`,
  config, README or CLAUDE.md names the retired SiteGround host. Under `--live`, the Vercel project
  must be linked to `pieteradejong/astropieter` on `main`.
- `test.sh` fails instead of hanging when `astro dev` does not detach within 60 s.
- Browser tests for Terra's reduced-motion mode: auto orbit off and at most a few redraws a second
  under `prefers-reduced-motion`, auto orbit on without it.
- `.github/workflows/ci.yml` (DECISIONS #10): `site / tests` runs `./test.sh --offline` on every
  push and pull request; `site / live` runs `./test.sh --live https://padj.vercel.app` after Vercel
  reports a successful production deployment (and on demand with a URL). README badges for the
  three workflows.
- `/qr/`: a QR code for the site to show on a phone (DECISIONS #7). `public/qr.svg` is static,
  generated once with `qrencode`.
- `tests/mobile.spec.ts`: every route at 320/375/414px with no horizontal overflow, no text under
  12px, ≥44px chrome controls, ≥16px inputs; hamburger open/close/focus; horizontal nav at
  768/900/1024; Terra's phone layout. Runs in `./test.sh` and under `--live`.
- `test.sh`: outbound links on `/reading/` and `/about/` are fetched (fail on 4xx/5xx); unlisted
  pages must be out of the sitemap and still built; `/qr/` is a main route.
- `.env.example` (the one variable: `PUBLIC_WEB3FORMS_KEY`).
- `docs/CONTENT-REVIEW.md`: biography and wording inconsistencies for Pieter to settle.

### Removed
- `pbcopy` (a stray file holding an SSH public key for the cancelled SiteGround host).

## 2026-09 — Dependency refresh and content tests

- **Upgraded** `astro` 7.3.1 → 7.3.5, `@astrojs/mdx` 8.0.0 → 8.0.2, `@astrojs/markdown-remark`
  7.3.0 → 7.3.1. Every dependency is pinned exactly (no `^`).
- **Removed unused `katex` and `@astrojs/react`**; math is rendered by `rehype-katex`'s own katex.
- **KaTeX stylesheet fixed**: `BaseHead.astro` loaded the 0.15.1 stylesheet while math was
  rendered by 0.16.47. Now matched, with a verified SRI hash.
- **Display math fixed** in `LaTeX_test.md` and the information-theory draft (single-line `$$…$$`
  rendered inline).
- **Removed the `chrome-bookmarks` GitHub link** (private repo, visitors got a 404).
- **Added Playwright browser tests** (`tests/content.spec.ts`) and stronger dependency,
  math-pipeline and fixture-leak checks in `test.sh`.
- Hosting moved to Vercel (DECISIONS #1, #2); projects got hero images, a demo badge and filter
  (DECISIONS #3–#5); weekly link report (DECISIONS #6).

## 2026-08 — Astro 5 → 7 upgrade

- Upgraded from Astro 5.15.5 to 7.2.2 via `npx @astrojs/upgrade` and resolved every breaking
  change: removed unused `@astrojs/tailwind`; migrated content collections to the Content Layer
  API (`src/content.config.ts`, `glob()` loaders, `entry.id`, `render(entry)`); moved the
  remark/rehype KaTeX pipeline into `unified()` from `@astrojs/markdown-remark`.
- Fixed invalid `var()` inside `@media` conditions (LightningCSS hard-fails on them); several
  responsive breakpoints had been silently dead.
- Fixed `rss.xml.js` (`get` → `GET`; drafts were leaking into the feed).
- `npm audit fix` to 0 vulnerabilities. Local pre-commit hook rewritten to exact-match filenames.
- Added `test.sh`. Deploy credentials separated from the checked-in templates.
