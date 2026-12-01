// CI/CD status of a project's GitHub repo, fetched once at build time
// (DECISIONS.md #28, #30). Visitors never contact GitHub or the demo: the
// result is baked into the static page. Never throws: anything that goes wrong
// is 'unknown'.
//
// Environment:
//   CI_STATUS=off            no network; every repo shows 'CI unknown' (test.sh --offline)
//   CI_STATUS_FIXTURE=<file> read statuses from a JSON file instead of GitHub (tests);
//                            keys are "owner/repo", see tests/fixtures/ci-status.json
//   CI_STATUS_NOW=<iso date> the build time, for a deterministic "recently deployed" (tests)
//   GITHUB_TOKEN             optional; lifts the 60/h unauthenticated rate limit

import { readFileSync } from 'node:fs';

export type CiState = 'passing' | 'failing' | 'running' | 'unknown';
export type DeployState = 'live' | 'failed' | 'deploying' | 'unknown';

export interface CiStatus {
	repoUrl: string;
	// Absent when the repo has no check runs / no production deployments.
	ci?: CiState;
	deploy?: DeployState;
	// The production deployment shown: the one the demo serves, when it says so.
	deployedAt?: Date;
	deploySha?: string;
	// Deployed within RECENT_DAYS of the build.
	recent: boolean;
	asOf: Date;
}

export const RECENT_DAYS = 14;
const API = 'https://api.github.com';
const BUILT_AT = process.env.CI_STATUS_NOW ? new Date(process.env.CI_STATUS_NOW) : new Date();
const cache = new Map<string, Promise<CiStatus>>();

async function gh(path: string): Promise<any> {
	const headers: Record<string, string> = {
		Accept: 'application/vnd.github+json',
		'X-GitHub-Api-Version': '2022-11-28',
	};
	if (process.env.GITHUB_TOKEN) headers.Authorization = `Bearer ${process.env.GITHUB_TOKEN}`;
	const res = await fetch(`${API}${path}`, { headers, signal: AbortSignal.timeout(5000) });
	if (!res.ok) throw new Error(`GitHub ${res.status} for ${path}`);
	return res.json();
}

const FAILED = new Set(['failure', 'timed_out', 'cancelled', 'action_required', 'startup_failure']);

/**
 * Combine the check runs on a commit into one state
 */
export function ciStateOf(runs: Array<{ status: string; conclusion: string | null }>): CiState | undefined {
	if (runs.length === 0) return undefined;
	if (runs.some(r => r.conclusion && FAILED.has(r.conclusion))) return 'failing';
	if (runs.some(r => r.status !== 'completed')) return 'running';
	return runs.some(r => r.conclusion === 'success') ? 'passing' : undefined;
}

/**
 * Map a GitHub deployment status to what the card shows
 */
export function deployStateOf(state: string | undefined): DeployState {
	if (state === 'success') return 'live';
	if (state === 'failure' || state === 'error') return 'failed';
	if (state === 'pending' || state === 'queued' || state === 'in_progress') return 'deploying';
	return 'unknown';
}

/**
 * Vercel names the environment "Production", or "Production – <project>" when
 * one repo feeds several Vercel projects
 */
export function isProductionEnv(env: string | undefined): boolean {
	return env === 'Production' || /^Production [–-] /.test(env ?? '');
}

/**
 * The commit a deployed page says it was built from: <meta name="build-commit">
 * (dotfiles deploy-pipeline.md § 3)
 */
export function buildCommitOf(html: string): string | undefined {
	const m = html.match(/<meta\s+name="build-commit"\s+content="([0-9a-f]{7,40})"/i);
	return m?.[1];
}

interface Deployment { id: number; sha: string; environment: string; created_at: string }

/**
 * The production deployment to show. Newest first from GitHub. When the demo
 * says which commit it serves, the newest deployment of that commit: a build
 * whose alias Deployment Checks held is not what visitors see (DECISIONS #30).
 */
export function pickDeployment(deployments: Deployment[], servedSha?: string): Deployment | undefined {
	const prod = deployments.filter(d => isProductionEnv(d.environment));
	if (servedSha) {
		const served = prod.find(d => d.sha.startsWith(servedSha) || servedSha.startsWith(d.sha));
		if (served) return served;
	}
	return prod[0];
}

/**
 * Deployed within `days` of the build (not in the future: clock skew)
 */
export function isRecent(deployedAt: Date | undefined, builtAt: Date, days = RECENT_DAYS): boolean {
	if (!deployedAt || Number.isNaN(deployedAt.getTime())) return false;
	const age = builtAt.getTime() - deployedAt.getTime();
	return age >= -60_000 && age <= days * 86_400_000;
}

/**
 * Where the Deploy label links: the demo when it is an absolute URL, else the
 * deployed commit. Never `<repo>/deployments`, which 404s for repos without
 * GitHub deployments, nor the deployment's own URL, which is behind Vercel's login.
 */
export function deployLinkOf(status: CiStatus, demoUrl?: string): string | undefined {
	if (demoUrl && /^https?:\/\//.test(demoUrl)) return demoUrl;
	if (status.deploySha) return `${status.repoUrl}/commit/${status.deploySha}`;
	return undefined;
}

async function servedSha(demoUrl: string | undefined): Promise<string | undefined> {
	if (!demoUrl || !/^https?:\/\//.test(demoUrl)) return undefined;
	try {
		const res = await fetch(demoUrl, { signal: AbortSignal.timeout(5000) });
		return res.ok ? buildCommitOf(await res.text()) : undefined;
	} catch {
		return undefined;
	}
}

interface FixtureEntry { ci?: CiState; deploy?: DeployState; deployedAt?: string; deploySha?: string }

function fromFixture(repoUrl: string, key: string): CiStatus {
	const all = JSON.parse(readFileSync(process.env.CI_STATUS_FIXTURE!, 'utf8')) as Record<string, FixtureEntry>;
	const f = key.startsWith('_') ? undefined : all[key];
	if (!f) return { repoUrl, ci: 'unknown', recent: false, asOf: BUILT_AT };
	const deployedAt = f.deployedAt ? new Date(f.deployedAt) : undefined;
	return {
		repoUrl, ci: f.ci, deploy: f.deploy, deployedAt, deploySha: f.deploySha,
		recent: f.deploy === 'live' && isRecent(deployedAt, BUILT_AT), asOf: BUILT_AT,
	};
}

async function fetchStatus(repoUrl: string, owner: string, repo: string, demoUrl?: string): Promise<CiStatus> {
	const status: CiStatus = { repoUrl, recent: false, asOf: BUILT_AT };
	// A fixture wins over CI_STATUS=off, so --offline browser tests still see deploy data.
	if (process.env.CI_STATUS_FIXTURE) return fromFixture(repoUrl, `${owner}/${repo}`);
	if (process.env.CI_STATUS === 'off') return { ...status, ci: 'unknown' };

	try {
		const { default_branch } = await gh(`/repos/${owner}/${repo}`);
		const { check_runs } = await gh(`/repos/${owner}/${repo}/commits/${default_branch}/check-runs?per_page=100`);
		status.ci = ciStateOf(check_runs);
	} catch (e) {
		console.warn(`[ci-status] ${owner}/${repo}: ${(e as Error).message}`);
		return { ...status, ci: 'unknown' };
	}

	try {
		const [deployments, served] = await Promise.all([
			gh(`/repos/${owner}/${repo}/deployments?per_page=30`) as Promise<Deployment[]>,
			servedSha(demoUrl),
		]);
		const picked = pickDeployment(deployments, served);
		if (picked) {
			const [newest] = await gh(`/repos/${owner}/${repo}/deployments/${picked.id}/statuses?per_page=1`);
			status.deploy = deployStateOf(newest?.state);
			status.deploySha = picked.sha;
			// When it went live, not when the build started.
			status.deployedAt = new Date(newest?.state === 'success' ? newest.created_at : picked.created_at);
			status.recent = status.deploy === 'live' && isRecent(status.deployedAt, BUILT_AT);
		}
	} catch (e) {
		console.warn(`[ci-status] ${owner}/${repo} deployments: ${(e as Error).message}`);
		status.deploy = 'unknown';
	}
	return status;
}

/**
 * CI/CD status for a github.com repo URL; null for anything else. `demoUrl`
 * (absolute) is read once at build time for the commit it serves.
 */
export function getCiStatus(githubUrl: string, demoUrl?: string): Promise<CiStatus> | null {
	const m = githubUrl.match(/^https:\/\/github\.com\/([\w.-]+)\/([\w.-]+?)(?:\.git)?\/?$/);
	if (!m) return null;
	const key = `${m[1]}/${m[2]}`;
	if (!cache.has(key)) cache.set(key, fetchStatus(`https://github.com/${key}`, m[1], m[2], demoUrl));
	return cache.get(key)!;
}

/**
 * "19 Nov 2026", in UTC so the build machine's zone does not matter
 */
export function formatDeployDate(d: Date): string {
	return d.toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric', timeZone: 'UTC' });
}
