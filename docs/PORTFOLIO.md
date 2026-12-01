# Portfolio rules

What is shown online, how a project gets there, and what the satellite repos are for. The site
at https://padj.vercel.app is the centre, but the portfolio is everything a stranger can find:
the site, the GitHub profile and repo listing, LinkedIn. This is the one place those rules live
(`../DECISIONS.md` #17). Which repo is shown, source-only or a candidate is recorded in the
private workspace register, not here, so this doc never judges an unfinished project in public.

## Surfaces

| Surface | Source | Governed by |
|---|---|---|
| https://padj.vercel.app | this repo, `src/` | this doc; hosting and rollback in `../DEPLOYMENT.md` |
| github.com/pieteradejong, the profile page | repo `pieteradejong`, its `README.md` | § Satellite repos |
| The GitHub repo listing: description, README, LICENSE of every public repo | each repo | `dotfiles/docs/policy/repo-standards.md` § GitHub standard, Tier A (public repo `pieteradejong/dotfiles`) |
| Public repos a project page links to | each repo | § Showcase criteria; before a repo goes public, `dotfiles/docs/policy/security-and-privacy.md` §5 |
| linkedin.com/in/pieteradejong | outside git | must state the same facts as the site (§ Content and voice) |
| pieteradejong.github.io | repo `pieteradejong.github.io` | § Satellite repos |
| pieter.am, peter.am | none | not registered or not resolving; § Satellite repos |

Elsewhere, linked rather than repeated: deploy and rollback `../DEPLOYMENT.md`; the test suite
`TESTING.md`; open content problems `CONTENT-REVIEW.md`; per-repo portfolio status, the
`Portfolio` column of the private register `repos.md`.

## Showcase criteria

A project page is one file, `src/content/projects/<slug>.md`; its fields are defined in
`src/content.config.ts`. The `/projects` list sorts by `order`.

A project **must** have:

- A public repo at Tier A: a README whose first paragraph says what it is, a GitHub description
  (the only text visible in the profile's repo listing), a LICENSE.
- `githubUrl`, or the page says why there is none (see the open question below).
- `demoUrl` only when the demo works. `./test.sh` fails on a dead one, and the "Live demo" /
  "Source only" badge and the `/projects` filter derive from the field (`../DECISIONS.md` #3–#5).
- A page that reads in a 5 to 10 second phone scroll: the `description` sentence, the `hero`,
  the first three `keyFeatures`. `tests/mobile.spec.ts` enforces the 320px layout; the editing
  rule is that nothing essential sits below those three.
- `hero` with a `heroAlt` that says what the picture shows, not what the project is.
- `impact` in one sentence: what the project makes possible or what it taught, no adjectives.
- `tags`, `status` (`active`, `completed`, `archived`) and `order`.
- Nothing from a private data tier, no client or employer material, no other person's data.

A project **should** have:

- Progression over time: what the MVP did and what was added since (`startDate`, `endDate`
  when known).
- Architecture decisions and their trade-offs, in `technicalHighlights`.
- Purpose, audience and usage, in the body.
- Each entry in `techStack` earning its place in the body: how it is used and why.
- Demo material: screenshots with the relevant area marked, or a short video, and usage
  instructions in the repo README for anyone who wants to spend more time.

**What `./test.sh` checks of this** (section "Project content quality" and its neighbours;
details in `TESTING.md`): frontmatter present and valid against the schema (the build fails
otherwise, so `impact`, `tags`, `heroAlt` with `hero` are enforced); a hero on every entry,
rendered on the card and the detail page; `demoUrl` and `githubUrl` resolve, and a dead demo
fails the suite; the demo badges match the `demoUrl` fields; the retired `deploymentUrl` is
absent; a non-empty body; a warning for filler phrasing, a thin description, or a missing
`githubUrl`. Every route at 320px with no overflow. The full suite is the one that counts; the
`--offline` variant skips the link checks.

Three states: **shown** (page with a working demo), **source-only** (page, no demo), **not
shown**. Pieter decides; the private register records it.

**Open question (2026-10-16).** The Chrome Bookmark Assistant page has no `githubUrl` because
its repo was made private on 2026-09-08. That breaks the first rule above. Options: the repo
goes public again, the page is removed, or a "source private" state is added here. Until
decided, the page stays.

## Publishing a project

0. Pick from the vetted list (§ Vetting the pool): the private register says which repos are
   `candidate` and what each still lacks.
1. The repo meets Tier A. If it is going public for this, run the go-public checklist
   (`security-and-privacy.md` §5) first. New repos start private. A hosted demo comes from the
   workspace deploy pipeline (dotfiles `docs/deploy-pipeline.md`): the project's own Vercel
   project, gated on its CI. Every deploy of it, first or latest, is `deploy-project --dry-run`
   then `--yes` in the project repo (dotfiles D81). For a listed public repo, that ends by
   rebuilding this site, so the card and the detail page show the new deploy
   (`../DECISIONS.md` #30).
2. The page lives in the project repo, as `portfolio.md` at its root:
   - frontmatter against the schema, plus `public: true|false`, plus the body;
   - `hero` is a path inside that repo (jpg, png or webp);
   - `githubUrl` and `demoUrl` are double-quoted, because the link checks read only that form;
   - `aiGenerated: true|false` is present (`true` when AI wrote the description). The script
     refuses a file without it, because the build would fail on it.

   The weekly `sync-projects` workflow does this on Mondays and opens or updates a PR from
   `sync/projects` (DECISIONS #29); merge it to publish. To sync sooner, run
   `scripts/sync-projects.sh` on a branch here (`--dry-run` first, `--repo NAME` for
   one). It reads `portfolio.md` from every public repo:
   - `public: true` writes `src/content/projects/<repo>.md` and copies the hero into
     `src/assets/projects/`.
   - `public: false`, or no file, removes a page the script generated earlier.

   Generated pages carry `syncedFrom: "<repo>@<sha>"`. The script never touches a page without
   that field, so the hand-written pages stay as they are. A private repo is never read, so it is
   never listed. A read that fails for any reason other than a 404 keeps the existing page. The
   flag decides listing only: the project's Vercel deployment exists either way.
3. `./test.sh`, the full suite, with network. The dead-demo, sitemap, mobile and outbound-link
   checks all run here; `--offline` is for iterating, not for the push.
4. Push `main`. That is the production deploy. Wait for the `site / tests` and `site / live`
   checks to be green (`../DECISIONS.md` #10, #15). A red `live` means visitors see a broken
   site: `vercel rollback` (`../DEPLOYMENT.md`).
5. Record the state in the private register's `Portfolio` column.
6. If the project changes what the profile README should say, update repo `pieteradejong`.

Removing a project:
- **Generated page:** set `public: false` in the project repo and run the sync.
- **Hand-written page:** delete it.

Then test, push and update the register.

## Content and voice

- **Who writes what (Pieter, 2026-10-23).** AI may write **project descriptions only**: the
  pages in `src/content/projects/` and a repo's `portfolio.md`. Everything else on the site is
  written by Pieter: Home, About, Contact (the privacy note included), Reading, blog posts and
  every other page's prose. On those pages AI may only apply a fact Pieter has settled (a year,
  a title, a name) or fix a typo. It never drafts, rewords or adds sentences there, and leaves
  a TODO for Pieter where wording is missing.
- **Every project page says whether its description was generated by AI.** The frontmatter
  field `aiGenerated: true|false` is required by the schema (`src/content.config.ts`). The page
  shows it at the bottom, with a sparkle icon when it is `true`
  (`src/components/AuthorshipNote.astro`). Set it to `true` whenever AI wrote or rewrote the
  description. Only a description Pieter wrote himself gets `false`. `./test.sh` fails when a
  page's note does not match its field (DECISIONS #23).
- **Facts agree on every page.** The canonical facts are: career start year, current title,
  degrees, cities lived in, current city, the interests list. When one changes, change it
  everywhere in the same commit (`grep -rn` the old value under `src/`). The disagreements found
  on 2026-10-14 are in `CONTENT-REVIEW.md`; LinkedIn and the profile README follow the site.
- **First person, plain.** No adjectives about myself; the projects carry that. Concrete numbers
  beat claims: "144 episodes", "484 submarine cables".
- **Every link resolves.** `./test.sh` checks every internal link and `#fragment`, and the
  project, `/reading/` and `/about/` outbound links; the weekly link report covers the rest (`../DECISIONS.md` #6).
- **Blog posts** carry `draft: true` until done. Drafts are visible in `astro dev`, never built
  for production, never in RSS (`../README.md` § Known inconsistency for the one gap).
- **Unlisted page** `/qr/` (`../DECISIONS.md` #9) is out of the nav and sitemap but still public.
  Nothing goes on it that could not go on the homepage. `/press/` and `/software/` were deleted
  and redirect to `/about/` (#21).
- **Never on any surface:** anything in a private data tier, confidential client or employer
  material, other people's personal data (`dotfiles/docs/policy/privacy-by-design.md`),
  credentials, internal hostnames.

## Satellite repos

| Repo | Role | Policy |
|---|---|---|
| `pieteradejong` | GitHub profile README | Links padj as the website and `padj.vercel.app/blog/` for writing. Nothing it links may be dead. Bio facts as on the site. Re-read after every project publish. |
| `pieteram` | 2023 design notes for a pieter.am site; no code | Its showcase rules were folded into this doc on 2026-10-16 and the repo archived. |
| `blog` | 2023 markdown drafts, public, no LICENSE | Archive candidate. New writing goes to `src/content/blog/` here. No action yet. |
| `pieteradejong.github.io` | Placeholder Pages site | Redirect to padj or delete. No action yet. |
| `personal_style` | Editorial design kit (markdown to PDF and site) | Not a portfolio surface. |
| pieter.am, peter.am | none | Not registered or not resolving. The site is padj until a domain decision exists. Then: regenerate `public/qr.svg` (`../DECISIONS.md` #7), update the profile README, LinkedIn and this table. |

## Vetting the pool

Which projects could get a page next is measured, then read, then recorded. The rubric is the
"must" list above; nothing here adds a rule.

**1. Mechanical pass:** `./scripts/vet-projects.sh` (read-only; `--help` lists the options).
It walks every directory under `~/dev/projects` (nested repos one level down included), asks
`gh` once for visibility, description and license, and writes
`~/dev/audit-reports/portfolio-vet-<date>.{tsv,md}`, mode 600, outside any git repo. Each row
gets a gate and a score.

- *Gate*, any one excludes the row with its reason: third-party remote or `fork:` in the
  dotaudit skiplist, this site and its satellite repos, retired, take-home, archived on GitHub,
  must stay private. The judgment lists (must stay private, retired) are passed in as
  `VET_NEVER` and `VET_RETIRED`; the script carries no opinions about named repos.
- *Score*, `n/8`, one point per mechanical must: README of 40+ lines with a first paragraph,
  GitHub description, LICENSE on disk, CI, tests (`test.sh` or `tests/`), a commit in the last
  12 months, 10+ commits, something visual or deployable (images, `vercel.json`, `.vercel/`,
  `Dockerfile`). Known blind spot: housekeeping commits make a dormant repo look recent; the
  read corrects for that.

**2. Qualitative read** of every scored row whose register shape is not exercise, notes, empty
or file: README, docs, decision and changelog files, tree, images. No `.env`, key, database or
data file is opened and nothing is executed. Each repo gets a one-sentence `description`, an
`impact` candidate, visual and demo potential, the gaps against the musts, risks (private data
adjacent, third-party content, content Pieter must decide on, dead links) and a verdict:
**ready** · **ready once public** · **near** (at most two fixable gaps) · **long shot** ·
**no** · **already shown**.

**3. Recording:** verdicts and gaps go into the dated report (point in time) and into the
private register's `Portfolio` column and vetting table (living state). The next pages to
write, with their gap lists, go to the workspace `TODO.md`. This public doc records the method
only. First run: 2026-10-16.

## Changing these rules

A rule that closes off an alternative gets an entry in `../DECISIONS.md`; a change in what the
site does gets a `../CHANGELOG.md` line. Per-repo status changes go to the private register
only.
