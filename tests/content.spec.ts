import { test, expect, type Page } from '@playwright/test';
import { readFileSync } from 'node:fs';

// Content rendering in a real browser. The markup checks in test.sh prove
// KaTeX *ran*; these prove the result is what a reader sees: the stylesheet
// and fonts load, the MathML fallback is hidden, and nothing overflows.
//
// Fixtures are draft posts (src/content/blog/test-fixture-*), served in dev
// and never built for production.

const MD_FIXTURE = '/blog/test-fixture-markdown/';
const MDX_FIXTURE = '/blog/test-fixture-mdx/';

// Collect console errors and failed requests, so a missing stylesheet or font
// (a 404 in dist/_astro/) fails the test instead of silently unstyling the math.
async function openClean(page: Page, path: string) {
	const problems: string[] = [];
	page.on('console', (m) => {
		if (m.type() === 'error') problems.push(`console: ${m.text()}`);
	});
	page.on('pageerror', (e) => problems.push(`pageerror: ${e.message}`));
	page.on('response', (r) => {
		if (r.status() >= 400) problems.push(`${r.status()} ${r.url()}`);
	});
	page.on('requestfailed', (r) => problems.push(`failed: ${r.url()}`));
	// networkidle: on a cold dev server Vite optimizes deps on first load and
	// reloads the page, which would destroy the context under an assertion.
	const res = await page.goto(path, { waitUntil: 'networkidle' });
	expect(res?.status(), `GET ${path}`).toBe(200);
	await page.evaluate(() => document.fonts.ready);
	return problems;
}

// Visible text outside code blocks. Raw `$$` or `\frac` here means math
// leaked through unrendered.
const proseText = (page: Page) =>
	page.locator('article').first().evaluate((el) => {
		const clone = el.cloneNode(true) as HTMLElement;
		clone.querySelectorAll('pre, code, .katex').forEach((n) => n.remove());
		return clone.innerText;
	});

test.describe('Markdown fixture', () => {
	test('renders every Markdown and GFM construct', async ({ page }) => {
		const problems = await openClean(page, MD_FIXTURE);
		const a = page.locator('article').first();

		await expect(a.locator('h2#second-level-heading')).toHaveText('Second-level heading');
		await expect(a.locator('h3#third-level-heading')).toHaveText('Third-level heading');
		await expect(a.locator('strong', { hasText: 'bold' })).toHaveCount(1);
		await expect(a.locator('em', { hasText: 'italic' })).toHaveCount(1);
		await expect(a.locator('del', { hasText: 'strikethrough' })).toHaveCount(1);
		await expect(a.locator('p code', { hasText: 'inline code' })).toHaveCount(1);
		await expect(a.locator('a[href="/about/"]')).toHaveText('relative link');
		await expect(a.locator('a[href="https://example.com"]')).toHaveCount(1);
		await expect(a.locator('ul ul li', { hasText: 'nested item' })).toHaveCount(1);
		await expect(a.locator('ol:not([data-footnotes] ol) > li')).toHaveCount(2); // footnotes are an <ol> too
		await expect(a.locator('input[type="checkbox"]')).toHaveCount(2);
		await expect(a.locator('input[type="checkbox"]:checked')).toHaveCount(1);
		await expect(a.locator('blockquote')).toContainText('A blockquote.');
		await expect(a.locator('table tbody tr')).toHaveCount(2);
		await expect(a.locator('table th').nth(1)).toHaveCSS('text-align', /right$/); // Chrome reports align="right" as -webkit-right
		await expect(a.locator('hr')).not.toHaveCount(0);
		await expect(a.locator('img[alt="Fixture image alt text"]')).toBeVisible();
		await expect(a.locator('[data-footnote-ref]')).toHaveCount(1);
		await expect(a.locator('[data-footnotes]')).toContainText('The footnote text.');
		expect(problems).toEqual([]);
	});

	test('highlights fenced code and leaves $$ inside it alone', async ({ page }) => {
		await openClean(page, MD_FIXTURE);
		const pre = page.locator('article pre.astro-code').first();
		await expect(pre).toContainText('def entropy(p):');
		await expect(pre).toContainText('# $$ not math in code');
		await expect(pre.locator('.katex')).toHaveCount(0);
		// Shiki colours tokens with inline styles; plain text would have none.
		expect(await pre.locator('span[style*="color"]').count()).toBeGreaterThan(3);
	});

	test('renders inline and display math with no errors', async ({ page }) => {
		const problems = await openClean(page, MD_FIXTURE);
		const a = page.locator('article').first();
		await expect(a.locator('.katex-display')).toHaveCount(3);
		await expect(a.locator('.katex')).toHaveCount(4); // 3 display + 1 inline
		await expect(a.locator('p > .katex')).toHaveCount(1); // the inline one sits in its sentence
		await expect(a.locator('.katex-error')).toHaveCount(0);
		await expect(a.locator('.katex .katex-mathml math')).toHaveCount(4); // screen-reader MathML
		await expect(a.locator('.katex-display .mtable, .katex-display .delimsizing').first()).toBeAttached(); // matrix
		const prose = await proseText(page);
		expect(prose).toContain('it costs $5.'); // escaped dollar stays literal
		expect(prose).not.toMatch(/\$\$|\\frac|\\int|\\begin/);
		expect(problems).toEqual([]);
	});

	test('KaTeX stylesheet and fonts are applied', async ({ page }) => {
		const problems = await openClean(page, MD_FIXTURE);
		const katex = page.locator('article .katex').first();
		// Only katex.css sets this font; without the stylesheet it inherits the body font.
		expect(await katex.evaluate((el) => getComputedStyle(el).fontFamily)).toContain('KaTeX_Main');
		expect(await page.evaluate(() => document.fonts.check('16px KaTeX_Main'))).toBe(true);
		// Without the stylesheet the MathML copy is visible too and every formula shows twice.
		await expect(page.locator('article .katex-mathml').first()).toHaveCSS('position', 'absolute');
		await expect(page.locator('article .katex-display').first()).toHaveCSS('text-align', 'center');
		expect(problems).toEqual([]);
	});

	test('no horizontal page overflow at phone width', async ({ page }) => {
		await page.setViewportSize({ width: 375, height: 800 });
		await openClean(page, MD_FIXTURE);
		const { scroll, client } = await page.evaluate(() => ({
			scroll: document.documentElement.scrollWidth,
			client: document.documentElement.clientWidth,
		}));
		expect(scroll, 'page is wider than the viewport').toBeLessThanOrEqual(client);
	});
});

test.describe('MDX fixture', () => {
	test('renders inline and display math in .mdx posts', async ({ page }) => {
		const problems = await openClean(page, MDX_FIXTURE);
		const a = page.locator('article').first();
		await expect(a.locator('.katex-display')).toHaveCount(1);
		await expect(a.locator('.katex')).toHaveCount(2);
		await expect(a.locator('.katex-error')).toHaveCount(0);
		expect(await a.locator('.katex').first().evaluate((el) => getComputedStyle(el).fontFamily)).toContain('KaTeX_Main');
		expect(await proseText(page)).not.toMatch(/\$\$|\\frac/);
		expect(problems).toEqual([]);
	});
});

// Every image that decoded has a natural width; a broken src leaves it at 0.
const brokenImages = (page: Page, selector: string) =>
	page.locator(selector).evaluateAll((imgs) =>
		(imgs as HTMLImageElement[]).filter((i) => !i.complete || i.naturalWidth === 0).map((i) => i.currentSrc || i.src),
	);

test.describe('Projects', () => {
	test('every card hero loads, and the index fits a phone', async ({ page }) => {
		await page.setViewportSize({ width: 375, height: 800 });
		const problems = await openClean(page, '/projects/');
		const heroes = page.locator('.project-hero img');
		expect(await heroes.count(), 'no hero images on /projects/').toBeGreaterThan(0);
		// Card heroes are lazy; scroll each into view so it actually loads.
		for (const img of await heroes.all()) {
			await img.scrollIntoViewIfNeeded();
			await expect(img).toHaveJSProperty('complete', true);
		}
		expect(await brokenImages(page, '.project-hero img')).toEqual([]);
		const { scroll, client } = await page.evaluate(() => ({
			scroll: document.documentElement.scrollWidth,
			client: document.documentElement.clientWidth,
		}));
		expect(scroll, 'page is wider than the viewport').toBeLessThanOrEqual(client);
		expect(problems).toEqual([]);
	});

	test('CI/CD row sits at the bottom of each card with a repo, and only there', async ({ page }) => {
		await openClean(page, '/projects/');
		for (const item of await page.locator('.project-item').all()) {
			const hasRepo = (await item.locator('a', { hasText: 'Source Code' }).count()) > 0;
			const row = item.locator('.project-content > .ci-status');
			if (!hasRepo) {
				await expect(row).toHaveCount(0);
				continue;
			}
			await expect(row).toBeVisible();
			await expect(row).toContainText(/CI (passing|failing|running|unknown)/);
			// Last visible child of the card body, so it reads as the card's footer.
			const isLast = await row.evaluate((el) => el === el.parentElement?.lastElementChild);
			expect(isLast, 'ci-status is not the last element of the card').toBe(true);
		}
	});

	test('every detail page renders its hero with no console errors', async ({ page }) => {
		const index = await (await page.request.get('/projects/')).text();
		const hrefs = [...new Set([...index.matchAll(/href="(\/projects\/[^/"]+\/?)"/g)].map((m) => m[1]))];
		expect(hrefs.length, 'no projects linked from /projects/').toBeGreaterThan(0);
		for (const href of hrefs) {
			const problems = await openClean(page, href);
			const hero = page.locator('figure.project-hero img');
			expect.soft(await hero.count(), `${href}: no hero`).toBe(1);
			expect.soft(await brokenImages(page, 'figure.project-hero img'), `${href}: hero did not load`).toEqual([]);
			expect.soft(problems, `${href}: console or network errors`).toEqual([]);
			page.removeAllListeners();
		}
	});
});

// Latest deploy (DECISIONS #30). test.sh starts the dev server with
// CI_STATUS_FIXTURE and passes the same file as DEPLOY_FIXTURE, so the states
// here are known. Against a live site DEPLOY_FIXTURE is unset: skipped.
test.describe('Latest deploy (fixture)', () => {
	type Entry = { ci?: string; deploy?: string; deployedAt?: string; deploySha?: string };
	const file = process.env.DEPLOY_FIXTURE;
	const now = Date.parse(process.env.DEPLOY_NOW ?? '');
	const fixture: Record<string, Entry> = file ? JSON.parse(readFileSync(file, 'utf8')) : {};
	const deployed = Object.entries(fixture).filter(([k, f]) => !k.startsWith('_') && f.deploy);
	const recent = (f: Entry) =>
		f.deploy === 'live' && now - Date.parse(f.deployedAt!) >= 0 && now - Date.parse(f.deployedAt!) <= 14 * 86_400_000;
	test.skip(!file, 'DEPLOY_FIXTURE not set (live site)');

	// The card whose Source Code link points at the repo.
	const cardFor = (page: Page, repo: string) =>
		page.locator('.project-item').filter({ has: page.locator(`a[href="https://github.com/${repo}"]`) });

	for (const width of [320, 1000]) {
		test(`/projects/ marks exactly the recently deployed cards at ${width}px`, async ({ page }) => {
			await page.setViewportSize({ width, height: 900 });
			const problems = await openClean(page, '/projects/');
			for (const [repo, f] of deployed) {
				const card = cardFor(page, repo);
				if ((await card.count()) === 0) continue;
				await expect(card.locator('.recent-deploy'), `${repo} marker`).toHaveCount(recent(f) ? 1 : 0);
				if (recent(f)) await expect(card.locator('.recent-deploy')).toBeVisible();
				const label = card.locator('.ci-deploy');
				await expect(label).toBeVisible();
				await expect(label).toContainText(`Deploy ${f.deploy}`);
			}
			const total = deployed.filter(([, f]) => recent(f)).length;
			expect(await page.locator('.project-item .recent-deploy').count()).toBeLessThanOrEqual(total);
			const [scroll, client] = await page.evaluate(() => [document.documentElement.scrollWidth, document.documentElement.clientWidth]);
			expect(scroll, 'page is wider than the viewport').toBeLessThanOrEqual(client);
			expect(problems).toEqual([]);
		});
	}

	for (const scheme of ['light', 'dark'] as const) {
		test(`detail pages show the Latest deploy block at 320px (${scheme})`, async ({ page }) => {
			await page.emulateMedia({ colorScheme: scheme });
			await page.setViewportSize({ width: 320, height: 900 });
			const index = await (await page.request.get('/projects/')).text();
			let seen = 0;
			for (const [repo, f] of deployed) {
				// The detail link of the card that names this repo.
				const card = index.split('class="project-item"').find((c) => c.includes(`href="https://github.com/${repo}"`));
				const path = card?.match(/href="(\/projects\/[^"/]+)"/)?.[1];
				if (!path) continue;
				seen++;
				const problems = await openClean(page, path + '/');
				const block = page.locator('.latest-deploy');
				await expect(block, `${path}`).toBeVisible();
				await expect(block).toContainText(new RegExp(`^Latest deploy\\s*${f.deploy}`, 'i'));
				await expect(block.locator('code')).toHaveText(f.deploySha!.slice(0, 7));
				await expect(page.locator('.project-header .recent-deploy')).toHaveCount(recent(f) ? 1 : 0);
				// Readable and tappable on a phone, and visibly distinct in both themes.
				const report = await block.evaluate((el) => {
					const small = [...el.querySelectorAll<HTMLElement>('*')]
						.filter((e) => e.childNodes.length && [...e.childNodes].some((n) => n.nodeType === 3 && n.textContent!.trim()))
						.filter((e) => !e.closest('.sr-only') && parseFloat(getComputedStyle(e).fontSize) < 12)
						.map((e) => `${e.tagName} ${getComputedStyle(e).fontSize}`);
					const short = [...el.querySelectorAll<HTMLElement>('a')]
						.filter((a) => a.getBoundingClientRect().height < 44)
						.map((a) => `${a.textContent!.trim()} ${a.getBoundingClientRect().height}px`);
					const cs = getComputedStyle(el);
					const r = el.getBoundingClientRect();
					return { small, short, color: getComputedStyle(el.querySelector('p')!).color, bg: cs.backgroundColor, right: r.right };
				});
				expect(report.small, 'text under 12px').toEqual([]);
				expect(report.short, 'links under 44px tall').toEqual([]);
				expect(report.color, 'text colour equals background').not.toBe(report.bg);
				expect(report.right, 'block wider than the viewport').toBeLessThanOrEqual(320);
				expect(problems).toEqual([]);
			}
			expect(seen, 'no fixture repo has a page on the site').toBeGreaterThan(0);
		});
	}
});

test.describe('Every blog post', () => {
	test('renders cleanly: no math errors, no leaked LaTeX, no console errors', async ({ page }) => {
		// Read the index as HTML rather than a live page, so a dev-server reload
		// cannot interrupt it. In dev the index lists drafts too, so they get checked.
		const index = await (await page.request.get('/blog/')).text();
		const hrefs = [...new Set([...index.matchAll(/href="(\/blog\/[^/"]+\/?)"/g)].map((m) => m[1]))];
		expect(hrefs.length, 'no posts linked from /blog/').toBeGreaterThan(0);

		// Soft assertions: one run reports every broken post, not just the first.
		for (const href of hrefs) {
			const problems = await openClean(page, href);
			const a = page.locator('article').first();
			expect.soft(await a.locator('.katex-error').count(), `${href}: KaTeX parse error`).toBe(0);
			expect.soft(await proseText(page), `${href}: unrendered LaTeX in prose`).not.toMatch(/\$\$|\\frac|\\int|\\begin\{/);
			// (Single-line `$$x$$`, which renders inline, is caught from the source
			// in test.sh: the HTML cannot tell it apart from intended `$x$`.)
			expect.soft(problems, `${href}: console or network errors`).toEqual([]);
			page.removeAllListeners();
		}
	});
});
