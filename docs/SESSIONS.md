# Sessions

Newest first. Earlier sessions are recorded in `CHANGELOG.md` and `DECISIONS.md` only.

## 2026-12-11 — Astro 7.5.1, css-what override, draft post scaffold (branches `deps/astro-7.5`, `post-scaffold`)

- `deps/astro-7.5` (`bf82f89`): astro 7.4.14 → 7.5.1 and the three `@astrojs/*` integrations to
  latest. New css-what advisories (moderate) had turned `test.sh` red, and no upstream release
  fixes them, so `overrides` pin css-select 7.0.0 and css-what 8.1.0 (DECISIONS #31). `./test.sh`:
  314 passed, 0 failed. svgo was checked directly on the override.
- `post-scaffold` (`c175e5e`, built on the deps branch): `src/content/blog/health-post.md`,
  frontmatter only, `draft: true`, neutral title because the repo is public. The text is Pieter's.
- CI: `security` is green on both branches. `site / tests` runs only on push to `main` or on a PR, so
  it has not run on these branches. Open: TODO 2026-12-11 (merge).

## 2026-12-01 — Commit, push, Astro 7.4.14 (branch `feat/latest-deploy`)

- Committed the Latest deploy work (`3beb1e8`) and upgraded `astro` 7.4.12 → 7.4.14, the npm
  `latest` (`e93ea27`). `./test.sh` passed on both: 313 passed, 0 failed, 14 warnings.
- Pushed `feat/latest-deploy` to origin. Not `main`, so there is no production deploy. Before the
  push: `github-security-sweep.sh --check` exit 0. The 2026-11-30 audit lists 3 FAILs for this
  repo, all from before this push: gitleaks finds keys only in the gitignored `.env` files, a tracked
  image is over 5 MB, and old commits carry a non-noreply committer email.
- Fast-forwarded `main` to `2c3d190` and pushed: a production deploy. `tests` went red in CI
  because a new `fast-xml-parser` advisory (moderate) failed `npm audit`. Production was promoted
  anyway, because the branch-first push left a skipped `tests` check that Vercel's Deployment
  Checks counted as passing (TODO 2026-12-01). `live` against production: 68 passed, 1 failed (the
  known Web3Forms key). Fix: `@astrojs/rss` 4.0.20, pushed straight to `main`.
- Open: `@astrojs/*` integration bumps (TODO 2026-12-01). The merge to `main` and the link-report
  check are still open (TODO 2026-11-19).

## 2026-11-19 — Latest deploy on project pages (branch `feat/latest-deploy`)

- Plan: one command from a local project to GitHub, Vercel and padj (`deploy-project`, dotfiles),
  plus the latest deploy on the card, the detail page and as "Recently deployed". This repo's half
  is done; `deploy-project` is built in a dotfiles worktree (its own records).
- Built DECISIONS #30. The deploy shown is the one the demo serves. The Deploy label links to the
  demo, which fixes the lychee 404s. Two findings changed the plan: the deployment's own URL is
  behind the Vercel login, and environments can be `Production – <project>`.
- Fixed the site-wide `body-scroller` mobile FAIL (TODO 2026-11-16, item 1).
- Tests: 8 unit tests, dist and fixture checks, 4 browser tests. A mutation run proved they fail
  (7 failed, exit 1), and caught one wiring bug that hid failures. `./test.sh` → 313 passed,
  0 failed.
- Branched from `sync/devops-page`, so merging this also merges the devops page. Not pushed.

## 2026-11-16 — devops page

- Synced the "devops" project page from `devops/portfolio.md` (`public: true`) with its screenshot,
  staged on branch `sync/devops-page`. Ran the mobile-vetting audit on `/`, `/about`, `/blog`:
  18 FAIL, 7 WARN, written to `TODO.md`.
- Verified 2026-11-17: `./test.sh` → 231 passed, 0 failed, 14 warnings. Committed on
  `sync/devops-page`; merging to `main` (which deploys) is the open item in `TODO.md`.

## 2026-11-14 — Chokepoints page; astro 7.4.12

- Synced the "Chokepoints" project page from `chokepoints-globe` (`scripts/sync-projects.sh --repo
  chokepoints-globe`, after a `--dry-run` that would write only that page), on branch
  `sync/chokepoints-globe`.
- The full `./test.sh` then failed on one check: `npm audit` found a new moderate advisory against
  astro 7.3.5 (GHSA-mh32-jxcr-mh9f). Pinned `astro` to 7.4.12. Astro 7.4 changed its markdown
  internals, but the KaTeX browser fixtures pass. The low katex and fast-xml-parser advisories
  stay warnings, as before.
- Verified: `./test.sh` → 227 passed, 0 failed, 14 warnings; `npm audit --audit-level=moderate` → exit 0.
- Pushed `main` `845a4e2`. Production serves it, `/projects/chokepoints-globe/` → 200, and
  `site / tests` and `security` are green. `site / live` is red only on the Web3Forms key, as it has
  been on every deploy since 2026-10-30 (`./test.sh --live` → 70 passed, 1 failed). That item is
  in the workspace TODO, not this one.
