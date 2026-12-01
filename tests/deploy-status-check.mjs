// Checks the latest-deploy rendering (DECISIONS #30) in built or served HTML.
// Prints one "PASS\t<msg>" or "FAIL\t<msg>" line per check; test.sh reports them.
//
//   node tests/deploy-status-check.mjs dist <distDir>          the real build
//   node tests/deploy-status-check.mjs fixture <baseUrl> <fixture.json> <nowIso>
//
// dist: link targets and card/detail agreement, whatever GitHub said (or
// 'unknown' with CI_STATUS=off: then no deploy element may render at all).
// fixture: the dev server runs with CI_STATUS_FIXTURE, so every state, date,
// SHA and "Recently deployed" marker is known in advance and checked exactly.
// The expectations are recomputed here, not imported from src/, so a bug in
// src/utils/ci-status.ts cannot also hide in its test.
import { readFileSync, readdirSync, existsSync } from 'node:fs';
import { join } from 'node:path';

const [mode, where, fixturePath, nowIso] = process.argv.slice(2);
const out = (ok, msg) => console.log(`${ok ? 'PASS' : 'FAIL'}\t${msg}`);

// ── Sources: every project page with its githubUrl and demoUrl ─────────────
const DIR = 'src/content/projects';
const projects = readdirSync(DIR)
	.filter((f) => /\.mdx?$/.test(f))
	.map((f) => {
		const src = readFileSync(join(DIR, f), 'utf8');
		const get = (k) => src.match(new RegExp(`^${k}:\\s*"([^"]+)"`, 'm'))?.[1];
		return { slug: f.replace(/\.mdx?$/, ''), githubUrl: get('githubUrl'), demoUrl: get('demoUrl') };
	})
	.filter((p) => p.githubUrl?.startsWith('https://github.com/'));

async function page(path) {
	if (mode === 'dist') {
		const f = join(where, path, 'index.html');
		return existsSync(f) ? readFileSync(f, 'utf8') : '';
	}
	const res = await fetch(new URL(path + '/', where)).catch(() => null);
	return res?.ok ? res.text() : '';
}

const index = await page('projects');
if (!index) {
	out(false, `deploy status: /projects/ not readable in ${where}`);
	process.exit(0);
}
// One card per .project-item, found by its detail link.
const cards = index.split('class="project-item"').slice(1);
const cardOf = (slug) => cards.find((c) => c.includes(`href="/projects/${slug}"`)) ?? '';
const deployEl = (html) => html.match(/<(a|span)\b[^>]*class="ci-item ci-deploy[^"]*"[^>]*>([\s\S]*?)<\/\1>/);
const hrefOf = (tag) => tag?.[0].match(/href="([^"]+)"/)?.[1];
const text = (s) => (s ?? '').replace(/<[^>]+>/g, '').replace(/\s+/g, ' ').trim();
const hasRecent = (html) => /class="[^"]*\brecent-deploy\b/.test(html);
const latestBlock = (html) => html.match(/<section class="latest-deploy[\s\S]*?<\/section>/)?.[0];

// ── Checks on every page, both modes ───────────────────────────────────────
const allHtml = [index];
for (const p of projects) {
	const detail = await page(`projects/${p.slug}`);
	allHtml.push(detail);
	const card = cardOf(p.slug);
	if (!card || !detail) {
		out(false, `deploy status: '${p.slug}' card or detail page missing`);
		continue;
	}
	const el = deployEl(card);
	const href = hrefOf(el);
	const commitRe = new RegExp(`^${p.githubUrl.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}/commit/[0-9a-f]{7,40}$`);
	if (el) {
		const absDemo = p.demoUrl && /^https?:\/\//.test(p.demoUrl) ? p.demoUrl : undefined;
		const ok = absDemo ? href === absDemo : href === undefined || commitRe.test(href);
		out(ok, `'${p.slug}' card Deploy label links to ${absDemo ? 'its demoUrl' : 'its commit'} (got ${href ?? 'no link'})`);
	}
	const block = latestBlock(detail);
	out(Boolean(el) === Boolean(block), `'${p.slug}' detail page has a Latest deploy block exactly when its card shows Deploy (${Boolean(block)})`);
	out(hasRecent(card) === hasRecent(detail), `'${p.slug}' "Recently deployed" agrees on card and detail page (${hasRecent(card)})`);
	if (block) {
		const c = block.match(/href="([^"]+\/commit\/[^"]+)"/)?.[1];
		out(!c || commitRe.test(c), `'${p.slug}' Latest deploy commit link points into its repo (${c ?? 'none'})`);
		const dt = block.match(/<time datetime="([^"]+)"/)?.[1];
		out(!dt || !Number.isNaN(Date.parse(dt)), `'${p.slug}' Latest deploy date parses (${dt ?? 'none'})`);
	}
}
const joined = allHtml.join('\n');
out(!/href="https:\/\/github\.com\/[^"]+\/deployments"/.test(joined), 'no project page links to a GitHub /deployments page (404 without deployments)');
out(!/href="https:\/\/[^"]+-pieteradejongs-projects\.vercel\.app/.test(joined), 'no project page links to a per-deployment Vercel URL (behind the Vercel login)');

if (mode === 'dist' && process.env.CI_STATUS === 'off') {
	const any = /ci-deploy|class="latest-deploy|recent-deploy/.test(joined);
	out(!any, 'CI_STATUS=off: no Deploy label, Latest deploy block or "Recently deployed" marker renders');
}

// ── Fixture mode: exact expectations ───────────────────────────────────────
if (mode === 'fixture') {
	const fx = JSON.parse(readFileSync(fixturePath, 'utf8'));
	const now = Date.parse(nowIso);
	const month = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
	const fmt = (iso) => { const d = new Date(iso); return `${d.getUTCDate()} ${month[d.getUTCMonth()]} ${d.getUTCFullYear()}`; };
	let covered = 0, recent = 0;
	for (const p of projects) {
		const key = p.githubUrl.replace('https://github.com/', '');
		const f = fx[key];
		const card = cardOf(p.slug);
		const detail = await page(`projects/${p.slug}`);
		const ciText = text(card.match(/class="ci-item ci-(?!deploy)[^"]*"[^>]*>([\s\S]*?)<\/a>/)?.[1]);
		if (!f) {
			out(ciText === 'CI unknown', `fixture: '${p.slug}' (not in the fixture) shows CI unknown (got '${ciText}')`);
			continue;
		}
		covered++;
		out(ciText === `CI ${f.ci}`, `fixture: '${p.slug}' shows CI ${f.ci} (got '${ciText}')`);
		const el = deployEl(card);
		if (!f.deploy) {
			out(!el && !latestBlock(detail), `fixture: '${p.slug}' has no deployments, so no Deploy label and no Latest deploy block`);
			continue;
		}
		const want = `Deploy ${f.deploy} · ${fmt(f.deployedAt)}`;
		out(text(el?.[2]) === want, `fixture: '${p.slug}' card reads '${want}' (got '${text(el?.[2])}')`);
		const block = latestBlock(detail) ?? '';
		out(new RegExp(`<code\\b[^>]*>${f.deploySha.slice(0, 7)}</code>`).test(block) && block.includes(`/commit/${f.deploySha}"`),
			`fixture: '${p.slug}' Latest deploy shows commit ${f.deploySha.slice(0, 7)} linked to the full SHA`);
		const age = now - Date.parse(f.deployedAt);
		const isRecent = f.deploy === 'live' && age >= 0 && age <= 14 * 86_400_000;
		if (isRecent) recent++;
		out(hasRecent(card) === isRecent, `fixture: '${p.slug}' ${isRecent ? 'is' : 'is not'} marked "Recently deployed" (${f.deploy}, ${Math.round(age / 86_400_000)} days)`);
		const visit = /class="ld-visit"/.test(block);
		const absDemo = p.demoUrl && /^https?:\/\//.test(p.demoUrl);
		out(visit === Boolean(f.deploy === 'live' && absDemo), `fixture: '${p.slug}' Latest deploy has a Visit link only when live with an absolute demoUrl (${visit})`);
	}
	out(covered >= 2, `fixture covers ${covered} project page(s) on the site (need 2+: update tests/fixtures/ci-status.json if pages were removed)`);
	const marks = (index.match(/class="[^"]*\brecent-deploy\b/g) ?? []).length;
	out(marks === recent, `fixture: /projects/ shows ${marks} "Recently deployed" marker(s), expected ${recent}`);
}
