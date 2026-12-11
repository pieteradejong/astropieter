# TODO

Older open items for this site live in `~/dev/TODO.md` § astropieter. Items from 2026-10-23 on are
kept here.

- [ ] 2026-12-11 — **Merge `deps/astro-7.5` to `main`** (DECISIONS #31): open a PR so `site / tests`
      runs (it only runs on PRs and `main`), then merge. Merging deploys production.
- [x] 2026-12-11 — **`test.sh` red on `npm audit`: new css-what advisories (moderate)**,
      GHSA-4x64-245j-54h4, GHSA-2xp8-p559-r942, GHSA-9j36-46c5-8qff. Chain: astro 7.4.14 → svgo
      4.1.0 → css-select 6.0.0 → css-what 7.0.0; fixed in css-what 8.1.0. astro 7.5.1 still wants
      svgo ^4.1.0, so the Astro bump alone may not clear it; an npm `overrides` entry would, as a
      DECISIONS entry. Done: overrides, DECISIONS #31, branch `deps/astro-7.5`.
- [ ] 2026-12-11 — **Write `src/content/blog/health-post.md`** (draft scaffold, branch `post-scaffold`):
      body, real title, description and slug are Pieter's. Then set `draft: false`, run
      `./test.sh --bless-prose` (Pieter only) and merge to `main`.
- [ ] 2026-12-01 — **Deployment Checks let a red `tests` through** (DECISIONS #26): `2c3d190` went
      to Production at 02:19:57Z while `tests` failed at 02:21:30Z (run 46794176791). The commit had
      been pushed on `feat/latest-deploy` first; its preview's `deployment_status` run left a
      *skipped* `tests` check on the same SHA (19:38Z), and Vercel reused that build and counted the
      skip as passing. Fix in `ci.yml`: don't create a `tests` check on `deployment_status` events
      (split the jobs into separate workflows or rename them), or always merge to `main` with a new
      merge commit. Then verify on a branch-first push that production waits for `tests`.
- [x] 2026-12-01 — **`@astrojs/*` integrations behind latest**: markdown-remark 7.3.1 → 7.3.10, mdx
      8.0.2 → 8.1.6, sitemap 3.7.4 → 3.7.7 (npm, 2026-12-01). rss is done (4.0.20, see CHANGELOG). Bump with exact
      pins, run `./test.sh`, then check the KaTeX fixtures. Astro itself is on 7.4.14 (`e93ea27`).
      2026-12-11 recheck (`npm outdated`): astro 7.4.14 → **7.5.1** (minor), markdown-remark → 7.4.0,
      mdx → 8.2.0, sitemap → 3.7.8. Done 2026-12-11 on `deps/astro-7.5`, test.sh green.
- [ ] 2026-11-19 — **Check `link-report` green after merging `feat/latest-deploy`**: the Deploy label
      no longer links to `/deployments` (DECISIONS #30); re-run `gh workflow run link-report.yml` on
      `main` and confirm the two 404s are gone, then tick the item below.
- [ ] 2026-11-17 — **`link-report` red on `main` (`f14dded`)**: lychee finds 2 broken links in
      `/projects/`: `github.com/pieteradejong/chokepoints-globe/deployments` and
      `.../cnc-web/deployments` → 404. Those repos show no Deployments page; drop the link when a repo
      has no GitHub deployments, or link the live URL instead. Run 43972115662.
- [ ] 2026-11-16 — **Merge the devops page** (`sync/devops-page`, tested and pushed 2026-11-17)
      into `main`, which deploys it; then check `/projects/devops/` is live. `docs/SESSIONS.md` 2026-11-16.
- [ ] 2026-11-16 — **Mobile audit FAILs** (dotfiles D75 skill `mobile-vetting`, run on the local
      `astro preview` of `/`, `/about`, `/blog`: 18 FAIL, 7 WARN; report in
      `~/dev/audit-reports/mobile-2026-11-16/audit-astro/`). (1) ~~`body-scroller`~~ fixed 2026-11-19 on `feat/latest-deploy` (`overflow-x: clip`, no fixed height; CHANGELOG § Fixed; audit of `/`, `/about/`, `/blog/` then showed 0 `body-scroller`, 8 `word-split`): `html` and `body`
      both have `overflow: auto`, so `<body>` scrolls instead of the document. iOS Safari's bars never
      collapse and tap-status-bar-to-top fails. Drop `overflow` and the fixed height from `html, body`.
      (2) `word-split` on iPhone SE: "CONTAC/T", "LINKE/DIN", "GITH/UB" in the hero buttons. The box is
      too narrow for the letter-spacing. Give the buttons `min-width: max-content`, or wrap the row.
      (3) WARN `tap-target-small`: 7 links between 24 and 44 px. Fix, then re-run
      `node ~/.claude/skills/mobile-vetting/scripts/mobile-audit.mjs http://localhost:4321/ /about /blog`
      until it exits 0.
- [ ] 2026-10-23 — **Restore the TV Show Chat GitHub link** (`githubUrl`) if `tvshowchat` goes
      public again. `DECISIONS.md` #24.
- [ ] 2026-10-25 — **Pieter: create the first prose manifest.** Read the live pages (Home, About,
      Contact, Reading, why-blog, footer) and, if that text is what you stand behind, run
      `./test.sh --bless-prose` and commit `tests/prose.sha256`. Until then § Prose integrity
      only warns. Open texts (why-blog opener, contact privacy note, CONTENT-REVIEW items) will
      each need a re-bless when they land. `DECISIONS.md` #25.
- [x] 2026-10-30 — **Ship the CI/CD row on `/projects`** (`DECISIONS.md` #28). Uncommitted;
      `./test.sh` 219 passed, 0 failed. Needs Pieter's go for: (1) commit + push (a production
      deploy); (2) optionally `vercel env add GITHUB_TOKEN` (fine-grained, public repos read-only)
      for Production and Preview, since Vercel's shared build IPs may hit the 60/h limit and show
      "unknown". After the push: `curl -s https://padj.vercel.app/projects/ | grep -c 'class="ci-status'`
      → 4, then turn #28's `NOT YET` into its Verified line.
      **Done 2026-10-30:** `a3c330d` pushed on Pieter's go, production `padj-4xhd4dli1`; 4 rows
      live; `--live` 70 passed, 1 failed (the key only). Token not needed so far. See #28 § Verified.
- [x] 2026-10-25 — **`npm audit` is red:** high advisories in transitive `undici` and `zod` (fix
      available) turn `./test.sh` red, and CI's `tests` check will fail the same way. Do a
      lockfile-only `npm audit fix`, as in `4129257`, then re-run the suite. Found by the
      `DECISIONS.md` #25 run. **Done 2026-10-28:** undici 8.12.3, zod 4.6.7;
      `npm audit --audit-level=moderate` exit 0; `./test.sh --offline` 189 passed, 0 failed.
- [x] 2026-10-25 — **Commit the prose check** (`test.sh`, `scripts/prose-blocks.mjs`,
      `docs/TESTING.md`, `CLAUDE.md`, `CHANGELOG.md`, `DECISIONS.md`, `TODO.md`): uncommitted,
      awaiting Pieter's go. It's test-only, so no site change ships when it's pushed. `DECISIONS.md` #25.
      **Done 2026-10-28:** committed as `bc4cf8d`, not pushed yet.
- [x] 2026-10-28 — **Push astropieter `main`**: the prose check (`bc4cf8d`), the lockfile fix,
      and the `portfolio-games` branch (the cnc-web page, DECISIONS #26). This is the first push
      gated by Deployment Checks. Verify: `gh run list --workflow ci.yml --limit 2` green, `vercel
      ls padj` shows it as production, `./test.sh --live https://padj.vercel.app` passes, and
      `/projects/cnc-web/` answers. Then turn #26's `NOT YET` into its Verified line. Needs
      Pieter's go. **Done 2026-10-28:** pushed on Pieter's go; see #26 § Verified.
- [x] 2026-10-28 — **`sync-projects.sh` does not add `aiGenerated`**, which the schema requires
      (#23). A `portfolio.md` without it syncs fine and then fails the build. Either check for it
      in the script (exit 1, as with other invalid fields) or document it in `docs/PORTFOLIO.md`
      § Publishing a project. `DECISIONS.md` #20. **Done 2026-10-28:** both. The script refuses
      it (fixture: exit 1), and `docs/PORTFOLIO.md` names the field.
- [x] 2026-10-29 — **Commit and push the KaTeX bundling** (`DECISIONS.md` #27). It is uncommitted;
      `./test.sh` 216 passed, 0 failed. The push is a production deploy and needs Pieter's go. After it,
      run `./test.sh --live https://padj.vercel.app`, which should fail only on the known Web3Forms key,
      then turn #27's `NOT YET` into its Verified line. Terra keeps Google Fonts: Pieter wants it left
      untouched as creative content (2026-10-29). **Done 2026-10-29:** `5d493a7` pushed on Pieter's go,
      production `padj-g6kwtbsuk`; `--live` 69 passed, 1 failed (the key only). See #27 § Verified.
- [x] 2026-10-23 — **Check the live TV Show Chat page** after the `d4d75e5` deploy: no GitHub
      link, page still listed. `DECISIONS.md` #24. **Done 2026-10-29:** `/projects/tv-show-chat/`
      → 200, and the only GitHub link on it is the profile, not the repo.
