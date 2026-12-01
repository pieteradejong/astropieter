// Unit tests for src/utils/ci-status.ts (DECISIONS #28, #30). No network.
// Run: node --experimental-strip-types --test tests/unit/ci-status.node.ts (test.sh does). Not *.spec/*.test: Playwright would collect it.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
	ciStateOf, deployStateOf, isProductionEnv, buildCommitOf, pickDeployment,
	isRecent, deployLinkOf, formatDeployDate, RECENT_DAYS, type CiStatus,
} from '../../src/utils/ci-status.ts';

const run = (status: string, conclusion: string | null) => ({ status, conclusion });
const dep = (id: number, sha: string, environment = 'Production', created_at = '2026-01-10T00:00:00Z') =>
	({ id, sha, environment, created_at });
const NOW = new Date('2026-01-15T12:00:00Z');
const base: CiStatus = { repoUrl: 'https://github.com/o/r', recent: false, asOf: NOW };

test('ciStateOf combines check runs', () => {
	assert.equal(ciStateOf([]), undefined);
	assert.equal(ciStateOf([run('completed', 'success'), run('completed', 'skipped')]), 'passing');
	assert.equal(ciStateOf([run('completed', 'success'), run('completed', 'failure')]), 'failing');
	assert.equal(ciStateOf([run('completed', 'success'), run('in_progress', null)]), 'running');
	assert.equal(ciStateOf([run('completed', 'cancelled'), run('in_progress', null)]), 'failing');
	assert.equal(ciStateOf([run('completed', 'skipped')]), undefined);
});

test('deployStateOf maps GitHub deployment states', () => {
	assert.equal(deployStateOf('success'), 'live');
	for (const s of ['failure', 'error']) assert.equal(deployStateOf(s), 'failed');
	for (const s of ['pending', 'queued', 'in_progress']) assert.equal(deployStateOf(s), 'deploying');
	assert.equal(deployStateOf('inactive'), 'unknown');
	assert.equal(deployStateOf(undefined), 'unknown');
});

test('isProductionEnv accepts both Vercel environment names, not previews', () => {
	assert.ok(isProductionEnv('Production'));
	assert.ok(isProductionEnv('Production – padj'));
	assert.ok(isProductionEnv('Production - padj'));
	assert.ok(!isProductionEnv('Preview'));
	assert.ok(!isProductionEnv('Preview – padj'));
	assert.ok(!isProductionEnv('Productionish'));
	assert.ok(!isProductionEnv(undefined));
});

test('buildCommitOf reads the build-commit meta', () => {
	const sha = 'f14dded57c7c813bdf43a7918a651cb7f5e3358b';
	assert.equal(buildCommitOf(`<head><meta name="build-commit" content="${sha}"></head>`), sha);
	assert.equal(buildCommitOf('<meta name="build-commit" content="abc1234">'), 'abc1234');
	assert.equal(buildCommitOf('<meta name="build-commit" content="local">'), undefined);
	assert.equal(buildCommitOf('<html></html>'), undefined);
});

test('pickDeployment prefers the deployment the site serves, else the newest production one', () => {
	const list = [dep(3, 'ccc3333', 'Preview'), dep(2, 'bbb2222'), dep(1, 'aaa1111', 'Production – x')];
	assert.equal(pickDeployment(list)?.id, 2, 'newest production, previews skipped');
	assert.equal(pickDeployment(list, 'aaa1111')?.id, 1, 'served commit wins over a newer (held) build');
	assert.equal(pickDeployment(list, 'aaa1111ffffffffffffffffffffffffffffffff')?.id, 1, 'full SHA matches a short one');
	assert.equal(pickDeployment(list, 'deadbee')?.id, 2, 'served commit unknown: newest');
	assert.equal(pickDeployment([dep(9, 'x', 'Preview')]), undefined);
	assert.equal(pickDeployment([]), undefined);
});

test('isRecent: within RECENT_DAYS of the build, not invalid or in the future', () => {
	assert.equal(RECENT_DAYS, 14);
	assert.ok(isRecent(new Date('2026-01-14T09:30:00Z'), NOW));
	assert.ok(isRecent(new Date('2026-01-01T12:00:00Z'), NOW), 'exactly 14 days');
	assert.ok(!isRecent(new Date('2026-01-01T11:59:00Z'), NOW));
	assert.ok(!isRecent(new Date('2026-01-16T00:00:00Z'), NOW), 'future');
	assert.ok(!isRecent(undefined, NOW));
	assert.ok(!isRecent(new Date('nonsense'), NOW));
	assert.ok(isRecent(new Date('2026-01-10T00:00:00Z'), NOW, 7));
	assert.ok(!isRecent(new Date('2026-01-01T00:00:00Z'), NOW, 7));
});

test('deployLinkOf: demo, else commit, never /deployments or a Vercel deployment URL', () => {
	const withSha = { ...base, deploySha: 'abc1234' };
	assert.equal(deployLinkOf(withSha, 'https://x.vercel.app'), 'https://x.vercel.app');
	assert.equal(deployLinkOf(withSha, '/terra/'), 'https://github.com/o/r/commit/abc1234');
	assert.equal(deployLinkOf(withSha), 'https://github.com/o/r/commit/abc1234');
	assert.equal(deployLinkOf(base), undefined);
	assert.ok(!String(deployLinkOf(withSha)).includes('/deployments'));
});

test('formatDeployDate is UTC and day-month-year', () => {
	assert.equal(formatDeployDate(new Date('2026-11-19T23:30:00Z')), '19 Nov 2026');
	assert.equal(formatDeployDate(new Date('2026-01-01T00:10:00Z')), '1 Jan 2026');
});
