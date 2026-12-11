#!/usr/bin/env bash
# Comprehensive test suite for the astropieter Astro site.
#
# Covers: environment and dependency health, production build integrity,
# content collections, RSS/draft filtering, KaTeX rendering, generated routes,
# a live dev-server smoke test, and — the portfolio-specific half — theme
# integrity against the terracotta token system, WCAG AA contrast for both
# palettes, project-entry content quality, accessibility, metadata/SEO,
# payload weight, repository hygiene, and outbound link integrity.
#
# Three verdicts. A FAIL is broken and fails its step, so the run exits non-zero.
# A WARN is a real gap that is known and accepted for now — it is reported every
# run (listed again before the step table) and never fails the build, so the suite
# does not cry wolf. A SKIP could not be determined (usually no network).
# Each original section is one step; the steps after "build" read dist/ as built.
#
#   ./test.sh                every step
#   ./test.sh -v|--verbose   stream each step's full output as it runs (the default under CI)
#   ./test.sh -q|--quiet     a passing step shows only its last line of output
#   ./test.sh --offline      skip the checks that need the network (CI runs this)
#   ./test.sh --live <url>   check only the deployed site at <url> (routes, canonical
#                            host, analytics, browser rendering of every post)
#   ./test.sh --bless-prose  build, then rewrite tests/prose.sha256 from it — only on
#                            Pieter's word for that change (DECISIONS #25)
#   ./test.sh --list         print each step and what it proves; run nothing
#   ./test.sh <step>         run one step by name
#   ./test.sh -h|--help      this text
#
# A run prints a preamble (project, branch @ commit, mode, tool versions, log dir, the plan), then
# for each step "[n/N] ▶ name  what it proves", the command, a heartbeat every HEARTBEAT seconds
# (default 10, 0 turns it off) and a result line with the time and the step's last lines of
# output. A failure shows its last 40 lines, the full log and the command that reruns it. Every
# step runs even after an earlier failure; a table of all of them and the counts end the run.
# The runner is ~/dev/skills/test-sh/references/verbose-test.sh (dotfiles D111).
# Colour on a terminal or under CI; NO_COLOR=1 turns it off, FORCE_COLOR=1 on.
# Emoji are on; NO_EMOJI=1 turns them off. They sit beside ✓ ✗ ▷ ▶, never instead of them.
#
# bash 3.2 compatible.
set -uo pipefail
cd "$(dirname "$0")" || exit 1

PROJECT="astropieter"   # the name in the preamble
TOOLS="bash git node npm python3 curl"   # the tools whose versions the preamble prints

OFFLINE=0; LIVE_URL=""; BLESS_PROSE=0; LIST=0; ONLY=""; VERBOSE="${VERBOSE:-}"; TAIL=3; ARGS="$*"
USAGE="usage: ./test.sh [--offline] [--live <url>] [--bless-prose] [-v|-q] [--list] [<step>]"
while [ $# -gt 0 ]; do
    case "$1" in
        --offline) OFFLINE=1 ;;
        --bless-prose) BLESS_PROSE=1 ;;
        --live)
            [ $# -ge 2 ] || { echo "--live needs a URL ($USAGE)"; exit 2; }
            LIVE_URL="${2%/}"; shift ;;
        --list) LIST=1 ;;
        -v|--verbose) VERBOSE=1 ;;
        -q|--quiet) VERBOSE=0; TAIL=1 ;;
        -h|--help) awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"; exit 0 ;;
        -*) echo "unknown option: $1 ($USAGE)"; exit 2 ;;
        *) ONLY="$1" ;;
    esac
    shift
done
# Offline, the /projects CI/CD row shows 'unknown' instead of asking GitHub (DECISIONS #28).
[ "$OFFLINE" -eq 1 ] && export CI_STATUS=off
# A CI log is read after the run, by someone who was not watching: stream everything there.
if [ -z "$VERBOSE" ]; then
    if [ "${CI:-}" = true ] || [ "${GITHUB_ACTIONS:-}" = true ]; then VERBOSE=1; else VERBOSE=0; fi
fi

# Colour, decided once: off for NO_COLOR, on for FORCE_COLOR or GitHub Actions, else a terminal.
if [ -n "${NO_COLOR:-}" ]; then COLOR=0
elif [ "${FORCE_COLOR:-0}" != 0 ] || [ "${GITHUB_ACTIONS:-}" = true ]; then COLOR=1
elif [ -t 1 ] && [ "${TERM:-dumb}" != dumb ]; then COLOR=1
else COLOR=0; fi
if [ "$COLOR" -eq 1 ]; then
    BOLD=$'\033[1m'; DIM=$'\033[2m'; RED=$'\033[31m'; GREEN=$'\033[32m'
    YELLOW=$'\033[33m'; BLUE=$'\033[34m'; CYAN=$'\033[36m'; RESET=$'\033[0m'
else
    BOLD=''; DIM=''; RED=''; GREEN=''; YELLOW=''; BLUE=''; CYAN=''; RESET=''
fi
# Emoji, decided once: state only (claude/CLAUDE.md § Progress), next to the symbol, never alone.
if [ -n "${NO_EMOJI:-}" ]; then
    E_SUITE=''; E_RUN=''; E_WAIT=''; E_PASS=''; E_FAIL=''; E_SKIP=''; E_GREEN=''; E_RED=''; E_YELLOW=''
else
    E_SUITE='🧪 '; E_RUN='🔵 '; E_WAIT='⏳ '; E_PASS='✅ '; E_FAIL='❌ '; E_SKIP='⚠️  '
    E_GREEN='🟢 '; E_RED='🔴 '; E_YELLOW='🟡 '
fi
HEARTBEAT="${HEARTBEAT:-10}"
case "$HEARTBEAT" in ''|*[!0-9]*) HEARTBEAT=10 ;; esac

# Parallel indexed arrays (bash 3.2 has no associative arrays).
NAMES=(); RESULTS=(); SECONDS_TAKEN=()
record() { NAMES+=("$1"); RESULTS+=("$2"); SECONDS_TAKEN+=("$3"); }

# What each step proves, in one line: shown as the step starts and by --list.
step_what() {
    case "$1" in
        env)      echo "Node.js meets Astro's >=22.12 and node_modules is installed" ;;
        deps)     echo "npm audit, exact pins, installed = declared, npm ls, every dep imported, the math pipeline and Astro 7 config rules" ;;
        build)    echo "npm run build succeeds with no [ERROR], deprecation or missing-route-handler lines" ;;
        pages)    echo "every expected page is generated, the build-commit stamp is HEAD, and no draft is built" ;;
        rss)      echo "rss.xml is well-formed, has no drafts and no 'undefined' values" ;;
        katex)    echo "published math renders KaTeX and the bundled stylesheet matches the renderer's katex" ;;
        theme)    echo "the built CSS stays on the terracotta palette and the three --pub-font-* roles; dark palette ships" ;;
        contrast) echo "both palettes meet WCAG AA (the bright accent is held to 3:1 non-text)" ;;
        projects) echo "every project entry carries evidence: no generated filler, real links, an AI-authorship note" ;;
        bio)      echo "the settled biography facts agree on every page (career start, no stale year counts)" ;;
        prose)    echo "Pieter's prose matches the signed-off hashes in tests/prose.sha256" ;;
        privacy)  echo "the contact form has its honeypot, posts only to Web3Forms, and visitors are told what happens" ;;
        a11y)     echo "every <img> has alt, <html> has lang, and every contact field has a label" ;;
        links)    echo "every same-site href/src resolves in dist/ and every #fragment names an id" ;;
        seo)      echo "site: is declared, canonical URLs point at it, and pages carry their metadata" ;;
        weight)   echo "no shipped file over 1 MB, the total build size, and no starter placeholder images" ;;
        hygiene)  echo ".vercel/ is ignored, no .env is tracked, no SiteGround host, no source in ignored dirs" ;;
        pipeline) echo "ci.yml and the sync workflow keep what the first CI runs taught (DECISIONS #11-#14, #29)" ;;
        deploy)   echo "the ci-status logic under node --test and the deploy status in the real build (DECISIONS #30)" ;;
        sync)     echo "scripts/sync-projects.sh against fixtures in a scratch tree: dry-run, writes, refusals" ;;
        outbound) echo "every project and page outbound link answers (needs the network)" ;;
        dev)      echo "the dev server detaches, serves every route and drafts, then the browser suites and deploy fixture pass" ;;
        live)     echo "the deployed site: routes, canonical host, build commit, contact form, analytics, prose, browser suites" ;;
        *)     echo "(no description: add one to step_what)" ;;
    esac
}

# suite() runs twice: PHASE=plan counts the steps for [n/N] and the preamble, then PHASE=run runs
# them (or PHASE=list prints them). wanted <name> <skip reason or "">: true when the step runs now.
PHASE=plan; TOTAL=0; STEP_N=0; PLANNED=""; PLAN_SKIPS=0
wanted() {
    [ -z "$ONLY" ] || [ "$ONLY" = "$1" ] || return 1
    case "$PHASE" in
        plan) TOTAL=$((TOTAL + 1)); PLANNED="$PLANNED $1"
              [ -z "$2" ] || PLAN_SKIPS=$((PLAN_SKIPS + 1)); return 1 ;;
        list) printf '%s%-10s%s %s%s\n' "$BOLD" "$1" "$RESET" "$(step_what "$1")" \
                  "${2:+  ${YELLOW}(skipped: $2)${RESET}}"; return 1 ;;
    esac
    STEP_N=$((STEP_N + 1))
}

info() { printf '   %s%-7s%s %s\n' "$DIM" "$1" "$RESET" "$2"; }

tool_version() {
    [ "$1" = bash ] && { echo "$BASH_VERSION"; return; }
    command -v "$1" > /dev/null 2>&1 || { echo "not installed"; return; }
    "$1" --version 2>&1 | grep -oE '[0-9]+(\.[0-9]+)+' | head -n 1
}

# What is about to be tested, and where: enough to tell two runs' logs apart.
preamble() {
    local here t tools="" branch sha dirty
    here="$(pwd -P)"
    # shellcheck disable=SC2088 # a literal ~ for display, not a path to expand
    case "$here" in "$HOME"/*) here="~/${here#"$HOME"/}" ;; esac
    printf '%s%s%s%s  test suite\n' "$BOLD" "$E_SUITE" "$PROJECT" "$RESET"
    if git rev-parse --is-inside-work-tree > /dev/null 2>&1; then
        branch="$(git rev-parse --abbrev-ref HEAD 2>/dev/null)"
        sha="$(git rev-parse --short HEAD 2>/dev/null || echo 'no commits')"
        dirty="$(git status --porcelain 2>/dev/null | wc -l | tr -d ' ')"
        info repo "$here  ($branch @ $sha, $dirty uncommitted)"
    else
        info repo "$here  (not a git repo)"
    fi
    if [ "$VERBOSE" -eq 1 ]; then info mode "${ARGS:-default} · verbose: streaming every step"
    else info mode "${ARGS:-default} · pass -v to stream every step's output"; fi
    for t in $TOOLS; do tools="$tools${tools:+ · }$t $(tool_version "$t")"; done
    info tools "$tools"
    info logs "$LOG_DIR"
    if [ "$PLAN_SKIPS" -gt 0 ]; then info plan "$TOTAL step(s):$PLANNED  ($PLAN_SKIPS to be skipped)"
    else info plan "$TOTAL step(s):$PLANNED"; fi
}

# run_step <name> <command...>: announces the step, runs it with its output in a log (streamed with
# -v), keeps a heartbeat while it is quiet, and reports the result. Never aborts the script.
run_step() {
    local name="$1"; shift
    wanted "$name" "" || return 0
    local log="$LOG_DIR/$name.log" start rc took last size prev=-1 a cmd=""
    printf '\n%s%s[%s/%s] ▶ %s%s  %s\n' "$BOLD$CYAN" "$E_RUN" "$STEP_N" "$TOTAL" "$name" "$RESET" "$(step_what "$name")"
    if [ "$(type -t "$1")" = function ]; then
        printf '  %sƒ %s  (a function in test.sh)%s\n' "$DIM" "$1" "$RESET"
    else
        for a in "$@"; do case "$a" in *[[:space:]]*) cmd="$cmd '$a'" ;; *) cmd="$cmd $a" ;; esac; done
        printf '  %s$%s%s\n' "$DIM" "$cmd" "$RESET"
    fi
    start=$SECONDS
    : > "$log"
    if [ "$VERBOSE" -eq 1 ]; then
        ( ( "$@" ) 2>&1 | tee "$log" | sed "s/^/    ${DIM}│${RESET} /"; exit "${PIPESTATUS[0]}" ) &
    else
        ( "$@" ) > "$log" 2>&1 &
    fi
    local pid=$! next=$((SECONDS + HEARTBEAT))
    while kill -0 "$pid" 2>/dev/null; do
        sleep 0.2
        if [ "$HEARTBEAT" -gt 0 ] && [ "$SECONDS" -ge "$next" ] && kill -0 "$pid" 2>/dev/null; then
            size="$(wc -c < "$log" | tr -d ' ')"
            # Streamed lines are progress already; the heartbeat speaks when the step is quiet.
            if [ "$VERBOSE" -eq 0 ] || [ "$size" = "$prev" ]; then
                last="$(awk 'NF { l = $0 } END { print l }' "$log" | cut -c1-80)"
                printf '  %s%s… [%s/%s] still running %s (%ss)%s%s\n' "$BLUE" "$E_WAIT" "$STEP_N" "$TOTAL" \
                    "$name" "$((SECONDS - start))" "$RESET" "${last:+  ${DIM}· ${last}${RESET}}"
            fi
            prev="$size"; next=$((SECONDS + HEARTBEAT))
        fi
    done
    wait "$pid"; rc=$?
    took=$((SECONDS - start))
    if [ "$rc" -eq 0 ]; then
        record "$name" PASS "$took"
        printf '  %s%s✓ pass%s  %s%s in %ss%s\n' "$GREEN" "$E_PASS" "$RESET" "$DIM" "$name" "$took" "$RESET"
        # Not streamed: the step's last lines of output, which is what it concluded.
        if [ "$VERBOSE" -eq 0 ]; then
            if [ -s "$log" ]; then
                awk 'NF' "$log" | tail -n "$TAIL" | cut -c1-120 | sed "s/^/    ${DIM}│ /; s/\$/${RESET}/"
            else
                printf '    %s│ (no output)%s\n' "$DIM" "$RESET"
            fi
        fi
    else
        record "$name" FAIL "$took"
        KEEP_LOGS=1
        printf '  %s%s✗ FAIL%s  %s exited %s after %ss; last 40 lines:\n' "$BOLD$RED" "$E_FAIL" "$RESET" "$name" "$rc" "$took"
        tail -n 40 "$log" | sed "s/^/    ${RED}│${RESET} /"
        printf '    %sfull log: %s\n    rerun:    ./test.sh %s%s\n' "$DIM" "$log" "$name" "$RESET"
    fi
}

# skip_step <name> <reason>: the reason names the flag or the tool that would enable the step.
skip_step() {
    wanted "$1" "$2" || return 0
    printf '\n%s%s[%s/%s] ▷ %s%s  %s\n  %sskipped: %s%s\n' "$YELLOW" "$E_SKIP" "$STEP_N" "$TOTAL" "$1" "$RESET" \
        "$(step_what "$1")" "$DIM" "$2" "$RESET"
    record "$1" "SKIP: $2" 0
}

summary() {
    local i=0 failed=0 skipped=0 color mark total reruns=""
    printf '\n%s%-10s %-6s %s%s\n' "$BOLD" STEP TIME RESULT "$RESET"
    while [ "$i" -lt "${#NAMES[@]}" ]; do
        case "${RESULTS[$i]}" in
            PASS) color="$GREEN"; mark="$E_GREEN" ;;
            FAIL) color="$RED"; mark="$E_RED"; failed=$((failed + 1)); reruns="$reruns ./test.sh ${NAMES[$i]};" ;;
            *)    color="$YELLOW"; mark="$E_YELLOW"; skipped=$((skipped + 1)) ;;
        esac
        printf '%-10s %-6s %s%s%s%s\n' "${NAMES[$i]}" "${SECONDS_TAKEN[$i]}s" "$color" "$mark" "${RESULTS[$i]}" "$RESET"
        i=$((i + 1))
    done
    total=$((SECONDS - T0))
    if [ "$failed" -gt 0 ]; then
        printf '\n%s%s✗ %s of %s step(s) failed%s in %ss (%s passed, %s skipped). Logs kept in %s\n' \
            "$BOLD$RED" "$E_RED" "$failed" "${#NAMES[@]}" "$RESET" "$total" \
            "$((${#NAMES[@]} - failed - skipped))" "$skipped" "$LOG_DIR"
        printf '  %srerun:%s%s\n' "$DIM" "${reruns%;}" "$RESET"
        return 1
    fi
    if [ "$skipped" -gt 0 ]; then mark="$E_YELLOW"; else mark="$E_GREEN"; fi
    printf '\n%s%s✓ All checks passed%s  %s%s step(s), %s skipped, in %ss%s\n' \
        "$BOLD$GREEN" "$mark" "$RESET" "$DIM" "${#NAMES[@]}" "$skipped" "$total" "$RESET"
}

# --- step bodies ----------------------------------------------------------------------------------
# The original sections, one function each. pass/fail/warn/skip count checks inside a step; a step
# fails when any of its checks fails. Steps after "build" read dist/ as the build step left it.

NC="$RESET"
PASS_COUNT=0; FAIL_COUNT=0; WARN_COUNT=0; SKIP_COUNT=0
pass() { echo -e "  ${GREEN}✓${NC} $1"; PASS_COUNT=$((PASS_COUNT + 1)); }
fail() { echo -e "  ${RED}✗${NC} $1"; FAIL_COUNT=$((FAIL_COUNT + 1)); }
warn() { echo -e "  ${YELLOW}!${NC} $1"; WARN_COUNT=$((WARN_COUNT + 1)); echo "! $1" >> "$LOG_DIR/notes"; }
skip() { echo -e "  ${YELLOW}-${NC} $1 (skipped)"; SKIP_COUNT=$((SKIP_COUNT + 1)); echo "- $1 (skipped)" >> "$LOG_DIR/notes"; }
section() { echo -e "\n${BLUE}== $1 ==${NC}"; }

cleanup() {
	# The dev server runs as a detached background process (`--background`),
	# so it must be torn down via `astro dev stop`, not by killing a wrapper PID.
	npx astro dev stop >/dev/null 2>&1
}

# verdict: the step's own counts, then its result. WARN never fails a step; FAIL does.
verdict() {
	echo "$PASS_COUNT passed, $FAIL_COUNT failed, $WARN_COUNT warnings, $SKIP_COUNT skipped"
	echo "$PASS_COUNT $FAIL_COUNT $WARN_COUNT $SKIP_COUNT" >> "$LOG_DIR/counts"
	[ "$FAIL_COUNT" -eq 0 ]
}

# notes: every WARN and SKIP line of the run, and the check counts, before the step table.
notes() {
	local p=0 f=0 w=0 s=0 a b c d
	if [ -s "$LOG_DIR/counts" ]; then
		while read -r a b c d; do p=$((p + a)); f=$((f + b)); w=$((w + c)); s=$((s + d)); done < "$LOG_DIR/counts"
	fi
	if [ -s "$LOG_DIR/notes" ]; then
		printf '\n%s%s⚠ Warnings and skipped checks%s  known gaps, not breakage: they do not fail the run\n' "$YELLOW" "$E_SKIP" "$RESET"
		sed 's/^/  /' "$LOG_DIR/notes"
	fi
	printf '\n%s checks: %s passed, %s failed, %s warnings, %s skipped\n' "$PROJECT" "$p" "$f" "$w" "$s"
}

# Main routes, checked on the dev server and on the live site.
ROUTES=(
	"/"
	"/about/"
	"/blog/"
	"/blog/why-blog/"
	"/projects/"
	"/projects/tv-show-chat"
	"/contact/"
	"/reading/"
	"/qr/"
	"/rss.xml"
)

# check_routes <base-url>: every route must end in a 200 on the same host.
# Redirects are followed, but one that leaves the host (a login wall such as
# Vercel deployment protection) fails: its 200 is not this site.
check_routes() {
	local base="$1" host route out code final
	host=$(echo "$base" | sed -E 's#https?://([^/]+).*#\1#')
	for route in "${ROUTES[@]}"; do
		out=$(curl -s -o /dev/null -L --max-time 15 -w "%{http_code} %{url_effective}" "${base}${route}")
		code=${out%% *}
		final=$(echo "${out#* }" | sed -E 's#https?://([^/]+).*#\1#')
		if [ "$final" != "$host" ]; then
			fail "GET $route redirected off-site to $final (login wall or wrong host)"
		elif [ "$code" = "200" ]; then
			pass "GET $route -> 200"
		else
			fail "GET $route -> $code (expected 200)"
		fi
	done
}

# run_browser_tests <base-url> [grep]: run tests/content.spec.ts against
# <base-url> (optionally only tests matching grep) and report each test as
# one pass/fail line.
run_browser_tests() {
	local base="$1" grep_arg=() pw_json results verdict msg
	[ -n "${2:-}" ] && grep_arg=(-g "$2")
	pw_json=$(mktemp)
	BASE_URL="$base" PLAYWRIGHT_JSON_OUTPUT_NAME="$pw_json" \
		npx playwright test --reporter=json ${grep_arg[@]+"${grep_arg[@]}"} >/dev/null 2>&1
	results=$(node -e "
		let r; try { r = JSON.parse(require('fs').readFileSync(process.argv[1], 'utf8')); } catch { console.log('ERR\tno Playwright report'); process.exit(); }
		if (r.errors?.length) { console.log('ERR\t' + r.errors[0].message.split('\n')[0]); }
		const walk = (s, pre) => {
			const name = [pre, s.title].filter(Boolean).join(' › ');
			for (const sp of s.specs ?? []) for (const t of sp.tests) {
				if (t.status === 'skipped') continue;
				const res = t.results.at(-1) ?? {};
				const ok = t.status === 'expected';
				const why = ok ? '' : (res.errors ?? [res.error]).filter(Boolean).map(e => (e.message ?? '').replace(/\x1b\[[0-9;]*m/g, '').split('\n').find(l => l.trim()) ).join(' | ');
				console.log((ok ? 'PASS' : 'FAIL') + '\t' + name + ' › ' + sp.title + (why ? ' — ' + why.trim() : ''));
			}
			for (const c of s.suites ?? []) walk(c, s.file ? '' : name);
		};
		(r.suites ?? []).forEach(s => walk(s, ''));
	" "$pw_json")
	rm -f "$pw_json"
	if [ -z "$results" ]; then
		fail "browser tests produced no results (run: BASE_URL=$base npx playwright test)"
		return
	fi
	while IFS=$'\t' read -r verdict msg; do
		[ -z "$verdict" ] && continue
		case "$verdict" in
			PASS) pass "$msg" ;;
			FAIL) fail "$msg" ;;
			ERR)
				if echo "$msg" | grep -iE "executable doesn't exist|distribution .* is not found|playwright install" >/dev/null; then
					skip "browser tests: no Chrome found (set CHROME_PATH, or run npx playwright install chromium)"
				else
					fail "browser tests could not run: $msg"
				fi
				;;
		esac
	done <<< "$results"
}

# report_lines: read "PASS\t<msg>" / "FAIL\t<msg>" lines on stdin (the
# contract of tests/deploy-status-check.mjs) and report each one. No lines at
# all is a failure: the checker did not run.
report_lines() {
	local what="$1" verdict msg n=0
	while IFS=$'\t' read -r verdict msg; do
		case "$verdict" in
			PASS) pass "$msg"; n=$((n + 1)) ;;
			FAIL) fail "$msg"; n=$((n + 1)) ;;
		esac
	done
	[ "$n" -gt 0 ] || fail "$what produced no results"
}

# Invented deploy states for the dev server and the browser tests (DECISIONS
# #30). The clock is pinned so "Recently deployed" is the same on every run.
DEPLOY_FIXTURE="$PWD/tests/fixtures/ci-status.json"
DEPLOY_NOW="2026-01-15T12:00:00Z"

# Pieter's prose, pinned by hash (DECISIONS #25). Project descriptions are
# AI-written and labeled (#23), so they are not in the list; drafts are never
# built. One line per block: route, sha256 of its visible text, a snippet.
PROSE_MANIFEST=${PROSE_MANIFEST:-tests/prose.sha256}
prose_routes() {
	printf '%s\n' / /about/ /contact/ /reading/
	grep -LE '^draft:[[:space:]]*true' src/content/blog/*.md src/content/blog/*.mdx 2>/dev/null \
		| sed -E 's#.*/##; s#\.mdx?$##' | tr '[:upper:]' '[:lower:]' | sed 's#.*#/blog/&/#'
}

# prose_lines <dist-dir|base-url>: the manifest lines for what that source
# holds. A page that can't be read yields a "missing" line, so it shows up as
# a difference instead of passing silently.
prose_lines() {
	local src="$1" route html
	while IFS= read -r route; do
		case "$src" in
			http*) html=$(curl -s --max-time 15 "${src}${route}") ;;
			*) html=$(cat "${src}${route}index.html" 2>/dev/null) ;;
		esac
		echo "$html" | node scripts/prose-blocks.mjs "$route" 2>/dev/null \
			|| printf '%s\tmissing\t(page not found or has no <main>)\n' "$route"
	done <<< "$(prose_routes)"
	case "$src" in
		http*) html=$(curl -s --max-time 15 "${src}/") ;;
		*) html=$(cat "${src}/index.html" 2>/dev/null) ;;
	esac
	echo "$html" | node scripts/prose-blocks.mjs footer --footer 2>/dev/null \
		|| printf 'footer\tmissing\t(no <footer> on Home)\n'
}

# check_prose <dist-dir|base-url>: compare with the signed-off manifest. A
# reworded block shows up as one line gone and one line new.
check_prose() {
	local current gone new route
	if [ ! -f "$PROSE_MANIFEST" ]; then
		warn "no $PROSE_MANIFEST yet — prose is not pinned (Pieter signs off with ./test.sh --bless-prose)"
		return
	fi
	current=$(prose_lines "$1")
	gone=$(comm -23 <(grep -v '^#' "$PROSE_MANIFEST" | cut -f1,2 | sort) <(echo "$current" | cut -f1,2 | sort))
	new=$(comm -13 <(grep -v '^#' "$PROSE_MANIFEST" | cut -f1,2 | sort) <(echo "$current" | cut -f1,2 | sort))
	if [ -z "$gone$new" ]; then
		pass "prose on $(prose_routes | wc -l | tr -d ' ') pages and the footer matches the signed-off hashes"
		return
	fi
	for route in $( (echo "$gone"; echo "$new") | cut -f1 | grep . | sort -u); do
		fail "prose on $route differs from $PROSE_MANIFEST (reworded, added or removed text):"
		# At most 8 lines per page: a missing page would otherwise list every block.
		{
			echo "$gone" | awk -F'\t' -v r="$route" '$1 == r {print $2}' | while IFS= read -r sha; do
				echo "      - $(grep -F "$route	$sha	" "$PROSE_MANIFEST" | head -1 | cut -f3)…"
			done
			echo "$new" | awk -F'\t' -v r="$route" '$1 == r {print $2}' | while IFS= read -r sha; do
				echo "      + $(echo "$current" | grep -F "$route	$sha	" | head -1 | cut -f3)…"
			done
		} | awk 'NR <= 8 {print} END {if (NR > 8) printf "      … and %d more\n", NR - 8}'
	done
}

sec_live() {
	section "Live site: $LIVE_URL"
	check_routes "$LIVE_URL"

	# Canonical URLs must name the host being served; a stale `site` in
	# astro.config.mjs sends every search engine to the old address.
	LIVE_HOST=$(echo "$LIVE_URL" | sed -E 's#https?://([^/]+).*#\1#')
	CANON=$(curl -s --max-time 15 "$LIVE_URL/" | grep -oE '<link rel="canonical" href="[^"]+"' | sed -E 's/.*href="([^"]+)"/\1/')
	if [ -z "$CANON" ]; then
		fail "no canonical link on $LIVE_URL/"
	elif echo "$CANON" | grep "://$LIVE_HOST/" >/dev/null; then
		pass "canonical URL uses the live host ($CANON)"
	else
		fail "canonical URL is $CANON, not on $LIVE_HOST — update site in astro.config.mjs"
	fi

	# The build stamp says which commit production serves. Two finished commits
	# once sat unpushed for a session while this suite was green (DECISIONS
	# #15), so production lagging origin/main is a failure here, and local work
	# that is not what production serves is a warning.
	LIVE_COMMIT=$(curl -s --max-time 15 "$LIVE_URL/" | grep -oE '<meta name="build-commit" content="[0-9a-f]{40}"' | sed -E 's/.*content="([0-9a-f]+)"/\1/')
	REMOTE_MAIN=$(git ls-remote --quiet origin refs/heads/main 2>/dev/null | cut -f1)
	[ -n "$REMOTE_MAIN" ] || REMOTE_MAIN=$(git rev-parse origin/main 2>/dev/null)
	if [ -z "$LIVE_COMMIT" ]; then
		fail "no build-commit stamp on $LIVE_URL/ — BaseHead.astro must emit <meta name=\"build-commit\">"
	elif [ -z "$REMOTE_MAIN" ]; then
		skip "production commit ${LIVE_COMMIT:0:7} vs origin/main (origin/main not known here)"
	elif [ "$LIVE_COMMIT" = "$REMOTE_MAIN" ]; then
		pass "production serves origin/main (${LIVE_COMMIT:0:7})"
	else
		fail "production serves ${LIVE_COMMIT:0:7} but origin/main is ${REMOTE_MAIN:0:7} — deploy missing, failed or still building"
	fi
	LOCAL_HEAD=$(git rev-parse HEAD 2>/dev/null)
	if [ -n "$LIVE_COMMIT" ] && [ -n "$LOCAL_HEAD" ] && [ "$LOCAL_HEAD" != "$LIVE_COMMIT" ]; then
		warn "local HEAD ${LOCAL_HEAD:0:7} is not what production serves — unpushed or undeployed work"
	fi

	for u in press software; do
		if curl -s --max-time 15 "$LIVE_URL/$u/" | grep 'url=/about/' >/dev/null; then
			pass "/$u/ redirects to /about/"
		else
			fail "/$u/ does not redirect to /about/ on $LIVE_URL"
		fi
	done
	if curl -s --max-time 15 "$LIVE_URL/contact/" | grep 'name="botcheck"' >/dev/null; then
		pass "live contact form carries the botcheck honeypot"
	else
		fail "live contact form has no botcheck honeypot"
	fi

	# The Web3Forms key is baked in at build time. Without it the page still
	# renders and looks fine, but no message can be sent (DECISIONS #19).
	KEY_INPUT=$(curl -s --max-time 15 "$LIVE_URL/contact/" | grep -o '<input[^>]*name="access_key"[^>]*>')
	if echo "$KEY_INPUT" | grep -E 'value="[^"]+"' >/dev/null; then
		pass "contact form carries a Web3Forms access key"
	else
		fail "contact form has no Web3Forms access key — set PUBLIC_WEB3FORMS_KEY on the Vercel project (Production) and redeploy"
	fi

	# Analytics needs the script served AND Web Analytics enabled on the
	# project. Vercel serves the script either way, so a 200 alone proved
	# nothing (it passed here while analytics was off); ask the API as well.
	code=$(curl -s -o /dev/null --max-time 15 -w "%{http_code}" "$LIVE_URL/_vercel/insights/script.js")
	if [ "$code" = "200" ]; then
		pass "Vercel Web Analytics script is served"
	else
		fail "/_vercel/insights/script.js -> $code"
	fi
	PROJECT_ID=$(node -p "require('./.vercel/project.json').projectId" 2>/dev/null)
	TEAM_ID=$(node -p "require('./.vercel/project.json').orgId" 2>/dev/null)
	if [ -z "$PROJECT_ID" ] || ! command -v vercel >/dev/null 2>&1; then
		skip "Web Analytics enabled check (needs the vercel CLI and a vercel link)"
	else
		# Hobby only serves the last 31 days, and windows round to whole days, so
		# ask for [30 days ago, tomorrow) — "until now" rounds down to midnight.
		VA_SINCE=$(node -p "new Date(Date.now() - 30*864e5).toISOString().slice(0,10)")
		VA_UNTIL=$(node -p "new Date(Date.now() + 864e5).toISOString().slice(0,10)")
		VA=$(vercel api "/v1/query/web-analytics/visits/count?projectId=$PROJECT_ID&teamId=$TEAM_ID&since=${VA_SINCE}T00:00:00Z&until=${VA_UNTIL}T00:00:00Z" 2>&1 | sed 's/\x1b\[[0-9;]*m//g')
		if echo "$VA" | grep -i "not enabled" >/dev/null; then
			fail "Web Analytics is not enabled on the Vercel project — nothing is recorded (dashboard: Analytics → Enable)"
		elif echo "$VA" | grep -E '"(count|total|visits|pageviews)"' >/dev/null; then
			pass "Web Analytics is enabled and queryable"
		else
			skip "Web Analytics enabled check (unexpected API reply: $(echo "$VA" | tail -1 | cut -c1-80))"
		fi

		# Push-to-deploy only holds while the project is linked to this repo's
		# main branch. In October a second project was briefly linked to the
		# repo too (DECISIONS #13); this reads the link back from Vercel.
		LINK=$(vercel api "/v9/projects/$PROJECT_ID?teamId=$TEAM_ID" 2>/dev/null | node -e "let d='';process.stdin.on('data',c=>d+=c);process.stdin.on('end',()=>{try{const l=JSON.parse(d).link||{};console.log([l.type,l.org,l.repo,l.productionBranch].join(' '))}catch(e){console.log('err')}})")
		if [ "$LINK" = "github pieteradejong astropieter main" ]; then
			pass "Vercel project is linked to github pieteradejong/astropieter, production branch main"
		elif [ "$LINK" = "err" ] || [ -z "$LINK" ]; then
			skip "Vercel project link check (API reply not understood)"
		else
			fail "Vercel project link is '$LINK', expected 'github pieteradejong astropieter main' — pushes will not deploy"
		fi
	fi

	section "Prose integrity on the live site"
	check_prose "$LIVE_URL"

	section "Content rendering on the live site (browser)"
	# Fixtures are drafts and never deployed, so only the every-post, projects
	# and mobile tests apply.
	run_browser_tests "$LIVE_URL" "Every blog post|Projects|Mobile"
	verdict
}

# Environment
sec_env() {

NODE_VERSION=$(node -v | sed 's/^v//')
NODE_MAJOR=$(echo "$NODE_VERSION" | cut -d. -f1)
NODE_MINOR=$(echo "$NODE_VERSION" | cut -d. -f2)
if [ "$NODE_MAJOR" -gt 22 ] || { [ "$NODE_MAJOR" -eq 22 ] && [ "$NODE_MINOR" -ge 12 ]; }; then
	pass "Node.js $NODE_VERSION meets Astro's >=22.12 requirement"
else
	fail "Node.js $NODE_VERSION is below Astro's >=22.12 requirement"
fi

if [ -d node_modules ]; then
	pass "node_modules present"
else
	fail "node_modules missing — run npm install"
fi
	verdict
}

# Dependency health
sec_deps() {

# Moderate and above fail. Low advisories warn: the open one (katex, via
# rehype-katex 7) has no non-breaking fix, and a suite that always fails is a
# suite nobody reads (docs/TESTING.md). Revisit when rehype-katex moves on.
AUDIT_JSON=$(npm audit --json 2>/dev/null)
AUDIT_COUNTS=$(echo "$AUDIT_JSON" | node -e "let d='';process.stdin.on('data',c=>d+=c);process.stdin.on('end',()=>{try{const v=JSON.parse(d).metadata.vulnerabilities;console.log([v.total,v.critical+v.high+v.moderate,v.low+v.info].join(' '))}catch(e){console.log('err')}})")
if [ "$AUDIT_COUNTS" = "err" ]; then
	skip "npm audit output could not be parsed"
else
	set -- $AUDIT_COUNTS
	AUDIT_TOTAL=$1; AUDIT_SERIOUS=$2; AUDIT_LOW=$3
	if [ "$AUDIT_TOTAL" = "0" ]; then
		pass "npm audit reports 0 vulnerabilities"
	elif [ "$AUDIT_SERIOUS" != "0" ]; then
		fail "npm audit reports $AUDIT_SERIOUS moderate-or-worse vulnerabilities (run npm audit; try npm audit fix)"
	else
		AUDIT_LOW_PKGS=$(echo "$AUDIT_JSON" | node -e "let d='';process.stdin.on('data',c=>d+=c);process.stdin.on('end',()=>{const j=JSON.parse(d);console.log(Object.keys(j.vulnerabilities).join(', '))})")
		warn "npm audit: $AUDIT_LOW low-severity advisories with no non-breaking fix ($AUDIT_LOW_PKGS)"
	fi
fi

# Exact pins only (workspace rule): a caret range lets a fresh install pull a
# different version than the one this suite last passed against.
RANGED=$(node -e "const p=require('./package.json');const d={...p.dependencies,...p.devDependencies};console.log(Object.entries(d).filter(([,v])=>!/^\d+\.\d+\.\d+(-[\w.]+)?$/.test(v)).map(([k,v])=>k+'@'+v).join(' '))")
if [ -z "$RANGED" ]; then
	pass "every dependency is pinned to an exact version"
else
	fail "dependency not pinned exactly: $RANGED"
fi

# What is on disk must be what package.json declares — otherwise every other
# check in this suite is testing a different site than the one you think.
DRIFT=$(node -e "const p=require('./package.json');const d={...p.dependencies,...p.devDependencies};const out=[];for(const [k,v] of Object.entries(d)){let i;try{i=require('./node_modules/'+k+'/package.json').version}catch(e){i='missing'}if(i!==v)out.push(k+' declared '+v+', installed '+i)}console.log(out.join('; '))")
if [ -z "$DRIFT" ]; then
	pass "installed versions match package.json"
else
	fail "node_modules out of sync (run npm install): $DRIFT"
fi

# npm ls exits non-zero on missing, invalid or unmet (non-optional) peer deps.
if npm ls --all >/dev/null 2>&1; then
	pass "dependency tree is consistent (npm ls)"
else
	fail "npm ls reports problems in the dependency tree (run npm ls --all)"
fi

# A dependency nothing imports is upgrade surface with no benefit, and its
# version number misleads: bumping it changes nothing on the site. (katex and
# @astrojs/react were both installed and unused until 2026-09.)
UNUSED=""
for dep in $(node -e "const p=require('./package.json');console.log(Object.keys({...p.dependencies,...p.devDependencies}).join(' '))"); do
	if ! grep -rqE "(from|import)\s*['\"]$dep(/[^'\"]*)?['\"]" astro.config.mjs playwright.config.ts src tests 2>/dev/null; then
		UNUSED="$UNUSED $dep"
	fi
done
if [ -z "$UNUSED" ]; then
	pass "every dependency is imported somewhere"
else
	fail "dependency never imported (remove it):$UNUSED"
fi

# The math pipeline: remark-math finds $…$ and $$…$$, rehype-katex renders
# them. Drop either from the config and math silently becomes literal text.
for plugin in remarkMath rehypeKatex; do
	if grep -qE "(remark|rehype)Plugins:[^]]*\b$plugin\b" astro.config.mjs; then
		pass "$plugin is wired into the markdown pipeline"
	else
		fail "$plugin is not in astro.config.mjs remark/rehype plugins — LaTeX will not render"
	fi
done

# `$$x$$` on one line is *inline* math to remark-math. Display equations need
# the delimiters on lines of their own. Code blocks are skipped.
LONE=$(awk 'FNR==1{fence=0} /^[[:space:]]*(```|~~~)/{fence=!fence; next} !fence && /^[[:space:]]*\$\$.+\$\$[[:space:]]*$/{print FILENAME":"FNR}' src/content/blog/*.md src/content/blog/*.mdx 2>/dev/null)
if [ -z "$LONE" ]; then
	pass "display math uses \$\$ on their own lines"
else
	fail "single-line \$\$…\$\$ renders inline, not as display math: $(echo $LONE)"
fi

if [ -f src/content/config.ts ]; then
	fail "legacy src/content/config.ts still present (should be src/content.config.ts)"
else
	pass "legacy content config removed"
fi

if [ -f src/content.config.ts ]; then
	pass "src/content.config.ts (Content Layer API) present"
else
	fail "src/content.config.ts missing"
fi

if grep -q "@astrojs/tailwind" package.json 2>/dev/null; then
	fail "unused @astrojs/tailwind dependency still in package.json"
else
	pass "no unused @astrojs/tailwind dependency"
fi

# Astro v7 requires uppercase HTTP method exports in endpoint files
BAD_HANDLERS=$(grep -rlE "export (async )?function (get|post|put|patch|del|delete)\(" src/pages 2>/dev/null)
if [ -z "$BAD_HANDLERS" ]; then
	pass "no lowercase API route handlers (get/post/...)"
else
	fail "lowercase API route handler(s) found in: $BAD_HANDLERS"
fi

# CSS custom properties are invalid inside @media conditions (LightningCSS now hard-errors on this)
BAD_MEDIA=$(grep -rlE "@media[^{]*var\(--" src 2>/dev/null)
if [ -z "$BAD_MEDIA" ]; then
	pass "no CSS custom properties used inside @media conditions"
else
	fail "var() used inside @media condition in: $BAD_MEDIA"
fi
	verdict
}

# Production build
sec_build() {

rm -rf dist
BUILD_LOG=$(mktemp)
if npm run build > "$BUILD_LOG" 2>&1; then
	pass "npm run build exits successfully"
else
	fail "npm run build failed (see $BUILD_LOG)"
fi

if grep -qiE "\[ERROR\]|error:" "$BUILD_LOG"; then
	fail "build output contains an [ERROR] line"
else
	pass "build output has no [ERROR] lines"
fi

if grep -qi "deprecated" "$BUILD_LOG"; then
	fail "build output contains a deprecation warning"
else
	pass "build output has no deprecation warnings"
fi

if grep -qi "No API Route handler exists" "$BUILD_LOG"; then
	fail "build output reports a missing/mismatched API route handler"
else
	pass "no missing API route handler warnings"
fi
	verdict
}

# Build output — expected pages
sec_pages() {

EXPECTED_FILES=(
	"dist/index.html"
	"dist/about/index.html"
	"dist/blog/index.html"
	"dist/contact/index.html"
	"dist/reading/index.html"
	"dist/projects/index.html"
	"dist/rss.xml"
	"dist/sitemap-index.xml"
)
for f in "${EXPECTED_FILES[@]}"; do
	if [ -f "$f" ]; then
		pass "$f generated"
	else
		fail "$f missing"
	fi
done

# The build stamp (astro.config.mjs → BaseHead.astro). Locally it must be HEAD;
# on Vercel it is VERCEL_GIT_COMMIT_SHA. `--live` compares it with origin/main.
BUILT_COMMIT=$(grep -oE '<meta name="build-commit" content="[0-9a-f]{40}"' dist/index.html | sed -E 's/.*content="([0-9a-f]+)"/\1/')
EXPECT_COMMIT="${VERCEL_GIT_COMMIT_SHA:-$(git rev-parse HEAD 2>/dev/null)}"
if [ -z "$BUILT_COMMIT" ]; then
	fail "dist/index.html carries no build-commit stamp (40-hex <meta name=\"build-commit\">)"
elif [ "$BUILT_COMMIT" = "$EXPECT_COMMIT" ]; then
	pass "build-commit stamp is HEAD (${BUILT_COMMIT:0:7})"
else
	fail "build-commit stamp is ${BUILT_COMMIT:0:7}, HEAD is ${EXPECT_COMMIT:0:7}"
fi

# Every non-draft blog post and every project should get a detail page
for src_file in src/content/blog/*.md src/content/blog/*.mdx; do
	[ -f "$src_file" ] || continue
	is_draft=$(grep -qE "^draft:\s*true" "$src_file" && echo yes || echo no)
	slug=$(basename "$src_file" | sed -E 's/\.(md|mdx)$//')
	if [ "$is_draft" = "yes" ]; then
		if [ -d "dist/blog/$slug" ]; then
			fail "draft post '$slug' was built into dist/blog/$slug"
		else
			pass "draft post '$slug' correctly excluded from production build"
		fi
	else
		if [ -d "dist/blog/$slug" ]; then
			pass "published post '$slug' has a detail page"
		else
			fail "published post '$slug' is missing its detail page"
		fi
	fi
done

# Test fixtures are drafts; nothing from them may reach the production site,
# its RSS feed or its sitemap.
FIXTURE_LEAK=$(grep -rl "test-fixture" dist 2>/dev/null | head -3)
if [ -z "$FIXTURE_LEAK" ]; then
	pass "no test fixture leaked into the production build"
else
	fail "test fixture referenced in production build: $(echo $FIXTURE_LEAK)"
fi

for src_file in src/content/projects/*.md src/content/projects/*.mdx; do
	[ -f "$src_file" ] || continue
	slug=$(basename "$src_file" | sed -E 's/\.(md|mdx)$//')
	if [ -d "dist/projects/$slug" ]; then
		pass "project '$slug' has a detail page"
	else
		fail "project '$slug' is missing its detail page"
	fi
done

# Demo flag (DECISIONS.md #3-#5): demoUrl is the only demo field, and the
# projects page badges exactly the projects that list one.
if grep -l '^deploymentUrl:' src/content/projects/*.md >/dev/null 2>&1; then
	fail "deploymentUrl is retired — use demoUrl: $(grep -l '^deploymentUrl:' src/content/projects/*.md | tr '\n' ' ')"
else
	pass "no project uses the retired deploymentUrl field"
fi
if [ -f dist/projects/index.html ]; then
	N_PROJECTS=$(ls src/content/projects/*.md src/content/projects/*.mdx 2>/dev/null | wc -l | tr -d ' ')
	N_DEMO_SRC=$(grep -l '^demoUrl:' src/content/projects/*.md 2>/dev/null | wc -l | tr -d ' ')
	N_BADGE_YES=$(grep -o 'demo-badge-yes' dist/projects/index.html | wc -l | tr -d ' ')
	N_ITEMS=$(grep -oE 'data-demo="(yes|no)"' dist/projects/index.html | wc -l | tr -d ' ')
	if [ "$N_BADGE_YES" = "$N_DEMO_SRC" ]; then
		pass "projects page shows $N_BADGE_YES 'Live demo' badge(s), matching $N_DEMO_SRC demoUrl entries"
	else
		fail "projects page shows $N_BADGE_YES 'Live demo' badge(s) but $N_DEMO_SRC projects list a demoUrl"
	fi
	if [ "$N_ITEMS" = "$N_PROJECTS" ]; then
		pass "every project card ($N_ITEMS) carries a data-demo flag"
	else
		fail "$N_ITEMS of $N_PROJECTS project cards carry a data-demo flag"
	fi
	N_DETAILS=$(grep -oE 'href="/projects/[^"]+" class="secondary-link"' dist/projects/index.html | sort -u | wc -l | tr -d ' ')
	if [ "$N_DETAILS" = "$N_PROJECTS" ]; then
		pass "every project card links to its detail page"
	else
		fail "$N_DETAILS of $N_PROJECTS project cards link to their detail page"
	fi
	# CI/CD row (DECISIONS #28): one per card with a GitHub repo, and a build
	# that could not reach GitHub degrades to 'unknown' instead of failing.
	N_REPO_SRC=$(grep -l '^githubUrl:\s*"https://github.com/' src/content/projects/*.md 2>/dev/null | wc -l | tr -d ' ')
	N_CI_ROWS=$(grep -o 'class="ci-status' dist/projects/index.html | wc -l | tr -d ' ')
	if [ "$N_CI_ROWS" = "$N_REPO_SRC" ]; then
		pass "projects page shows $N_CI_ROWS CI/CD status row(s), one per card with a GitHub repo"
	else
		fail "projects page shows $N_CI_ROWS CI/CD status row(s) but $N_REPO_SRC projects list a github.com githubUrl"
	fi
	N_CI_UNKNOWN=$(grep -oE 'ci-unknown' dist/projects/index.html | wc -l | tr -d ' ')
	if [ "${CI_STATUS:-}" = "off" ] || [ "$N_CI_UNKNOWN" = 0 ]; then
		pass "CI/CD status fetched for every repo (or skipped: CI_STATUS=off)"
	else
		warn "$N_CI_UNKNOWN CI/CD status(es) are 'unknown': GitHub API unreachable or rate-limited (set GITHUB_TOKEN)"
	fi
fi

# Hero images: each entry's hero is on its card and its detail page, with
# alt text, served through astro:assets (rasters converted to WebP) rather
# than as the original file.
for src_file in src/content/projects/*.md src/content/projects/*.mdx; do
	[ -f "$src_file" ] || continue
	grep -q '^hero:' "$src_file" || continue
	slug=$(basename "$src_file" | sed -E 's/\.(md|mdx)$//')
	card=$(tr '\n' ' ' < dist/projects/index.html 2>/dev/null | grep -oE "href=\"/projects/$slug\" class=\"project-hero\"[^>]*> *<img[^>]*>")
	detail=$(tr '\n' ' ' < "dist/projects/$slug/index.html" 2>/dev/null | grep -oE '<figure class="project-hero"[^>]*> *<img[^>]*>')
	bad=""
	for img in "$card" "$detail"; do
		where=$([ "$img" = "$card" ] && echo card || echo "detail page")
		if [ -z "$img" ]; then bad="$bad; no hero on the $where"; continue; fi
		echo "$img" | grep -E 'alt="[^"]+"' >/dev/null || bad="$bad; empty alt on the $where"
		echo "$img" | grep -E 'src="/_astro/[^"]+\.(webp|avif|svg)"' >/dev/null || bad="$bad; $where hero is not an optimized asset"
	done
	if [ -z "$bad" ]; then
		pass "project '$slug' shows its hero on the card and the detail page"
	else
		fail "project '$slug' hero: ${bad#; }"
	fi
done
	verdict
}

# RSS feed
sec_rss() {

if [ -f dist/rss.xml ]; then
	if command -v xmllint >/dev/null 2>&1; then
		if xmllint --noout dist/rss.xml 2>/dev/null; then
			pass "rss.xml is well-formed XML"
		else
			fail "rss.xml failed XML validation"
		fi
	else
		skip "xmllint not available to validate rss.xml"
	fi

	DRAFT_SLUGS=$(grep -lE '^draft:[[:space:]]*true' src/content/blog/*.md src/content/blog/*.mdx 2>/dev/null \
		| sed -E 's#.*/##; s#\.mdx?$##' | tr '[:upper:]' '[:lower:]' | paste -sd'|' -)
	if [ -n "$DRAFT_SLUGS" ] && grep -qiE "<link>[^<]*/blog/($DRAFT_SLUGS)/" dist/rss.xml; then
		fail "draft post(s) leaked into rss.xml"
	else
		pass "no draft posts present in rss.xml"
	fi

	if grep -q "undefined" dist/rss.xml; then
		fail "rss.xml contains literal 'undefined' (likely a broken field mapping)"
	else
		pass "rss.xml has no 'undefined' values"
	fi
else
	fail "dist/rss.xml not generated — skipping RSS content checks"
	SKIP_COUNT=$((SKIP_COUNT + 2))
fi
	verdict
}

# KaTeX / math rendering
sec_katex() {

# Any published post that uses math must have rendered it. With no published
# math post (latex_test is a draft) this only warns: the browser fixtures still
# exercise the pipeline on the dev server.
KATEX_PAGE=$(grep -rl 'class="katex"' dist/blog --include=index.html 2>/dev/null | head -1)
if [ -n "$KATEX_PAGE" ]; then
	pass "published post renders KaTeX markup (${KATEX_PAGE#dist})"
else
	warn "no published post exercises KaTeX in the build — covered by the draft fixtures in the browser tests only"
fi

# The markup comes from whichever katex rehype-katex resolves; the stylesheet
# is bundled from the direct `katex` dependency (BaseHead.astro, DECISIONS #27).
# If the two versions differ, math renders with the wrong spacing and fonts
# while every markup check still passes.
RENDER_KATEX=$(node -e "console.log(require(require.resolve('katex/package.json',{paths:[require.resolve('rehype-katex')]})).version)" 2>/dev/null)
PINNED_KATEX=$(node -p "require('./package.json').dependencies.katex || ''" 2>/dev/null)
CSS_KATEX=$(node -p "require('katex/package.json').version" 2>/dev/null)
if [ -z "$PINNED_KATEX" ]; then
	fail "katex is not a direct dependency in package.json — BaseHead.astro bundles its stylesheet"
elif [ "$PINNED_KATEX" = "$RENDER_KATEX" ] && [ "$CSS_KATEX" = "$RENDER_KATEX" ]; then
	pass "bundled KaTeX stylesheet ($CSS_KATEX) matches the renderer's katex ($RENDER_KATEX)"
else
	fail "KaTeX stylesheet is v$CSS_KATEX (pinned $PINNED_KATEX) but rehype-katex renders with v$RENDER_KATEX — set the katex pin in package.json to $RENDER_KATEX"
fi

if grep -q 'cdn.jsdelivr.net' src/components/BaseHead.astro; then
	fail "BaseHead.astro loads from jsDelivr again — bundle the stylesheet instead (DECISIONS #27)"
fi

# The bundled stylesheet must ship with its fonts, or math falls back to the body face.
KATEX_CSS=$(grep -l '\.katex{' dist/_astro/*.css 2>/dev/null | head -1)
if [ -z "$KATEX_CSS" ]; then
	fail "no bundled KaTeX stylesheet in dist/_astro/"
else
	KATEX_FONT=$(grep -oE '/_astro/KaTeX_Main-Regular[^)]*\.woff2' "$KATEX_CSS" | head -1)
	if [ -n "$KATEX_FONT" ] && [ -f "dist$KATEX_FONT" ]; then
		pass "bundled KaTeX stylesheet and its fonts are in dist/_astro/"
	else
		fail "bundled KaTeX stylesheet does not reference a KaTeX_Main woff2 that exists in dist/_astro/"
	fi
fi

# The build must come from the Astro that is installed — catches a stale dist/
# or a global astro shadowing the local one.
ASTRO_INSTALLED=$(node -p "require('./node_modules/astro/package.json').version" 2>/dev/null)
ASTRO_BUILT=$(grep -ohE '<meta name="generator" content="Astro v[^"]+"' dist/index.html 2>/dev/null | sed -E 's/.*Astro v//; s/"$//')
if [ -z "$ASTRO_BUILT" ]; then
	skip "no Astro generator meta in dist/index.html"
elif [ "$ASTRO_BUILT" = "$ASTRO_INSTALLED" ]; then
	pass "dist/ was built by the installed Astro v$ASTRO_INSTALLED"
else
	fail "dist/ was built by Astro v$ASTRO_BUILT but v$ASTRO_INSTALLED is installed"
fi
	verdict
}

# Theme integrity
sec_theme() {
# The site is a single-theme design system. Every color and face in the shipped
# bundle should trace back to a --pub-* token; anything else is drift that will
# not follow the palette when it changes (and did not follow it into dark mode).

DIST_CSS=$(cat dist/_astro/*.css 2>/dev/null)

if [ -z "$DIST_CSS" ]; then
	skip "no built CSS found — run npm run build"
else
	# The eight terracotta tokens, light and dark, plus transparent.
	PALETTE='#2b2724|#faf7f0|#f2ede3|#fdfbf6|#c15f3c|#8f3e23|#d9d0c1|#6b635b'
	PALETTE="$PALETTE"'|#ede6da|#1c1917|#26221f|#232019|#e08d6b|#f0ac8e|#3d3833|#a39a8d'
	PALETTE="$PALETTE"'|#0000'
	STRAY=$(echo "$DIST_CSS" | grep -oiE '#[0-9a-f]{3,8}' | tr 'A-F' 'a-f' | sort -u \
		| grep -vE "^($PALETTE)$" || true)
	if [ -z "$STRAY" ]; then
		pass "built CSS contains no color outside the terracotta palette"
	else
		fail "built CSS has off-palette colors: $(echo "$STRAY" | tr '\n' ' ')"
	fi

	if echo "$DIST_CSS" | grep -iE '(Avenir|Helvetica Neue|Georgia|Times New Roman)[,;}]' >/dev/null \
		&& ! echo "$DIST_CSS" | grep -iE 'var\(--pub-font' >/dev/null; then
		fail "built CSS falls back to a pre-restyle face outside the --pub-font-* roles"
	else
		pass "type is confined to the three --pub-font-* roles"
	fi

	if echo "$DIST_CSS" | grep 'prefers-color-scheme:dark' >/dev/null; then
		pass "dark palette ships in the bundle"
	else
		fail "dark palette missing from the bundle (is it commented out again?)"
	fi

	if echo "$DIST_CSS" | grep 'color-scheme:light dark' >/dev/null; then
		pass "color-scheme declared, so native UI follows the palette"
	else
		fail "color-scheme not declared — scrollbars and form controls will stay light"
	fi

	# BRIEF forbids shadows and gradients. --box-shadow/--gray-gradient are kept
	# as no-ops, so only a real value is a violation.
	if echo "$DIST_CSS" | grep -oE 'box-shadow:[^;}]*' | grep -vE 'box-shadow:\s*(none|var\()' >/dev/null; then
		fail "built CSS has a live box-shadow (BRIEF: no shadows)"
	else
		pass "no shadows in the bundle"
	fi
	if echo "$DIST_CSS" | grep -E '(linear|radial|conic)-gradient\(' >/dev/null; then
		fail "built CSS has a gradient (BRIEF: no gradients)"
	else
		pass "no gradients in the bundle"
	fi
fi

# Source-side: a raw hex in a scoped <style> is the failure mode that kept dark
# mode disabled for as long as it was. Catch it before it reaches the bundle.
SRC_HEX=$(grep -rn '#[0-9a-fA-F]\{3,8\}' src --include='*.astro' --include='*.css' \
	| grep -v 'pub-core.css\|pub-fonts.css\|pub-theme-' || true)
if [ -z "$SRC_HEX" ]; then
	pass "no raw hex colors in components or pages"
else
	fail "raw hex color in source (use a token): $(echo "$SRC_HEX" | head -1 | cut -c1-80)"
fi

for sheet in pub-core.css pub-fonts.css pub-theme-terracotta.css; do
	if [ -f "src/styles/$sheet" ]; then
		pass "token sheet present: $sheet"
	else
		fail "token sheet missing: $sheet"
	fi
done

for layout in src/layouts/Default.astro src/layouts/BlogPost.astro; do
	if grep -q 'data-pub-theme="terracotta"' "$layout"; then
		pass "$(basename "$layout") scopes the theme on <html>"
	else
		fail "$(basename "$layout") is missing data-pub-theme — the palette will not apply"
	fi
done

WOFF_COUNT=$(ls dist/fonts/*.woff2 2>/dev/null | wc -l | tr -d ' ')
FACE_COUNT=$(echo "$DIST_CSS" | grep -o '@font-face' | wc -l | tr -d ' ')
if [ "$WOFF_COUNT" = "8" ]; then
	pass "all 8 self-hosted woff2 faces ship"
else
	fail "expected 8 woff2 files in dist/fonts, found $WOFF_COUNT"
fi
if [ "$FACE_COUNT" -ge 8 ]; then
	pass "$FACE_COUNT @font-face rules in the bundle"
else
	fail "only $FACE_COUNT @font-face rules (expected at least 8)"
fi
# Vendored fonts must carry their license. Workspace rule, and OFL requires it.
if [ -f public/fonts/NOTICE.md ]; then
	pass "vendored fonts ship their OFL notice"
else
	fail "public/fonts/NOTICE.md missing — vendored fonts must carry their license"
fi
	verdict
}

# Color contrast (WCAG AA)
sec_contrast() {
# Both palettes are checked. The bright accent is knowingly below AA for text
# and is restricted to decoration, so it is held to the 3:1 non-text threshold
# instead — see the note in pub-theme-terracotta.css.

CONTRAST_OUT=$(python3 - <<'PYCONTRAST' 2>/dev/null
import re, sys

def parse(path, dark):
    src = open(path).read()
    blocks = re.split(r'@media\s*\(prefers-color-scheme:\s*dark\)', src)
    block = blocks[1] if dark and len(blocks) > 1 else blocks[0]
    return {m.group(1): m.group(2)
            for m in re.finditer(r'--pub-(ink|paper|paper-2|paper-3|accent|accent-deep|rule|muted):\s*(#[0-9A-Fa-f]{6})', block)}

def lum(h):
    h = h.lstrip('#')
    ch = [int(h[i:i+2], 16) / 255 for i in (0, 2, 4)]
    f = lambda c: c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4
    r, g, b = map(f, ch)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b

def ratio(a, b):
    l1, l2 = sorted((lum(a), lum(b)), reverse=True)
    return (l1 + 0.05) / (l2 + 0.05)

path = 'src/styles/pub-theme-terracotta.css'
for label, dark in (('light', False), ('dark', True)):
    t = parse(path, dark)
    if len(t) < 8:
        print(f'FAIL|{label} palette incomplete — parsed {len(t)}/8 tokens')
        continue
    worst_name, worst = None, 99.0
    for ground in ('paper', 'paper-2', 'paper-3'):
        for fg in ('ink', 'muted', 'accent-deep'):
            r = ratio(t[fg], t[ground])
            if r < worst:
                worst_name, worst = f'{fg} on {ground}', r
    if worst >= 4.5:
        print(f'PASS|{label}: all text pairs clear AA (worst {worst_name} at {worst:.2f}:1)')
    else:
        print(f'FAIL|{label}: {worst_name} is {worst:.2f}:1, below the 4.5:1 AA threshold')
    d = ratio(t['accent'], t['paper'])
    if d >= 3.0:
        print(f'PASS|{label}: decoration accent {d:.2f}:1 clears the 3:1 non-text threshold')
    else:
        print(f'FAIL|{label}: decoration accent {d:.2f}:1 is below 3:1')
PYCONTRAST
)
while IFS='|' read -r verdict msg; do
	[ -z "$verdict" ] && continue
	case "$verdict" in
		PASS) pass "$msg" ;;
		FAIL) fail "$msg" ;;
		WARN) warn "$msg" ;;
	esac
done <<< "$CONTRAST_OUT"
	verdict
}

# Project content quality
sec_projects() {
# A portfolio entry earns its slot with evidence. These checks catch the two
# ways an entry stops carrying its weight: generated filler, and a link that
# does not go anywhere.

CONTENT_OUT=$(python3 - <<'PYCONTENT'
import os, re, glob

# Phrases that assert competence instead of showing it. Every one of these was
# taken from an entry actually in this repo.
BANNED = [
    'demonstrates', 'showcasing', 'showcases', 'comprehensive',
    'cutting-edge', 'state-of-the-art', 'seamless', 'robust solution',
    'leverages', 'utilizing', 'best practices', 'modern techniques',
    'ability to build', 'expertise with',
]

def frontmatter(path):
    text = open(path).read()
    if not text.startswith('---'):
        return None, ''
    end = text.index('\n---', 3)
    return text[3:end], text[end + 4:]

files = sorted(glob.glob('src/content/projects/*.md'))
if not files:
    print('FAIL|no project entries found')

for path in files:
    name = os.path.basename(path)
    fm, body = frontmatter(path)
    if fm is None:
        print(f'FAIL|{name}: no frontmatter')
        continue

    hits = sorted({w for w in BANNED if re.search(r'\b' + re.escape(w), fm + body, re.I)})
    if hits:
        print(f'WARN|{name}: filler phrasing ({", ".join(hits[:3])}) — assert less, show more')
    else:
        print(f'PASS|{name}: no filler phrasing')

    m = re.search(r'^description:\s*"?(.*?)"?\s*$', fm, re.M)
    desc = m.group(1) if m else ''
    if len(desc) < 40:
        print(f'WARN|{name}: description is {len(desc)} chars — too thin to scan from the index')

    if not body.strip():
        print(f'FAIL|{name}: empty body — the detail page would render blank')

    # A portfolio of visual work that ships no images shows the reader nothing.
    # Every entry has one since the hero field landed, so a new one must too.
    if not re.search(r'^hero:', fm, re.M):
        print(f'FAIL|{name}: no hero image — the entry is text-only')

    # A shown project links its source (docs/PORTFOLIO.md § Showcase criteria).
    # A warning, not a failure: one entry is a recorded exception while its
    # repo is private, and the rule is Pieter's to settle, not the suite's.
    if not re.search(r'^githubUrl:', fm, re.M):
        print(f'WARN|{name}: no githubUrl — a shown project links its source; record the exception in docs/PORTFOLIO.md')
PYCONTENT
)
while IFS='|' read -r verdict msg; do
	[ -z "$verdict" ] && continue
	case "$verdict" in
		PASS) pass "$msg" ;;
		FAIL) fail "$msg" ;;
		WARN) warn "$msg" ;;
	esac
done <<< "$CONTENT_OUT"

# Every project page says at the bottom whether its description was generated
# by AI (DECISIONS #23). The schema requires the field; this checks the page
# shows what the field says.
AUTHOR_BAD=""; AUTHOR_N=0
for md in src/content/projects/*.md; do
	slug=$(basename "$md" .md)
	want=$(grep -m1 -E '^aiGenerated:' "$md" | sed -E 's/^aiGenerated:[[:space:]]*//')
	page="dist/projects/$slug/index.html"
	[ -f "$page" ] || continue
	AUTHOR_N=$((AUTHOR_N + 1))
	got=$(grep -oE 'class="authorship"[^>]*data-ai-generated="(true|false)"' "$page" | grep -oE '(true|false)"$' | tr -d '"')
	if [ -z "$want" ] || [ "$got" != "$want" ]; then
		AUTHOR_BAD="$AUTHOR_BAD $slug(field=${want:-none},page=${got:-none})"
	elif [ "$want" = "true" ] && ! grep -q 'class="ai-icon"' "$page"; then
		AUTHOR_BAD="$AUTHOR_BAD $slug(no-ai-icon)"
	fi
done
if [ -z "$AUTHOR_BAD" ]; then
	pass "all $AUTHOR_N project pages state whether the description was generated by AI"
else
	fail "project page authorship note missing or wrong:$AUTHOR_BAD"
fi
	verdict
}

# Biography consistency
sec_bio() {
# The same facts sat on several pages and drifted apart (docs/CONTENT-REVIEW.md,
# settled 2026-10-23). These pin the settled answers so an edit to one page
# cannot quietly contradict another.

CAREER_START=2011
BIO_FILES=$(find src/pages src/components -name '*.astro' 2>/dev/null)
# shellcheck disable=SC2086 # BIO_FILES is a list of generated-safe paths
YEARS=$(grep -ohiE '(experience|professionally|engineer) since (19|20)[0-9]{2}' $BIO_FILES 2>/dev/null | grep -oE '[0-9]{4}' | sort -u | tr '\n' ' ')
if [ "$YEARS" = "$CAREER_START " ]; then
	pass "every page dates the career from $CAREER_START"
elif [ -z "$YEARS" ]; then
	fail "no page states the career start year (expected 'since $CAREER_START' on Home)"
else
	fail "pages disagree on the career start year: $YEARS(expected $CAREER_START only)"
fi
# shellcheck disable=SC2086
if grep -qiE 'over [0-9]+ years|[0-9]+\+? years of experience' $BIO_FILES 2>/dev/null; then
	fail "a page counts years of experience — that goes stale; say 'since $CAREER_START'"
else
	pass "no page counts years of experience (they go stale)"
fi

# Claims Pieter retired. Each one was live on the site until 2026-10-23.
RETIRED=0
for claim in 'Georgia Tech' 'Teaching Assistant' 'Lab instructor' '\[Your content here\]'; do
	HITS=$(grep -rlE "$claim" dist --include='*.html' 2>/dev/null | sed 's#^dist/##' | tr '\n' ' ')
	if [ -n "$HITS" ]; then
		fail "retired or placeholder text '$claim' is published: $HITS"
		RETIRED=$((RETIRED + 1))
	fi
done
[ "$RETIRED" = "0" ] && pass "no retired claim in the build"

if [ -f dist/index.html ]; then
	grep -q 'Senior Software Engineer' dist/index.html \
		&& pass "Home states the current title" \
		|| fail "Home does not say 'Senior Software Engineer'"
fi

# Every interest in the footer is named on Contact too. Matching on the first
# six letters of the first word lets the prose inflect ("mathematician").
if [ -f src/components/Footer.astro ] && [ -f dist/contact/index.html ]; then
	CONTACT_TEXT=$(sed -n '/class="intro-text"/,/<\/div>/p' dist/contact/index.html | tr '[:upper:]' '[:lower:]')
	NOT_ON_CONTACT=""
	while IFS= read -r interest; do
		[ -z "$interest" ] && continue
		stem=$(echo "$interest" | awk '{print tolower($1)}' | cut -c1-6)
		echo "$CONTACT_TEXT" | grep "$stem" >/dev/null || NOT_ON_CONTACT="$NOT_ON_CONTACT '$interest'"
	done <<< "$(sed -n '/class="interests"/,/<\/div>/p' src/components/Footer.astro | grep -oE '<span>[^<]+</span>' | sed -E 's#</?span>##g')"
	if [ -z "$NOT_ON_CONTACT" ]; then
		pass "every footer interest is named on Contact"
	else
		fail "footer interest(s) missing from the Contact intro:$NOT_ON_CONTACT"
	fi
fi
	verdict
}

# Prose integrity
sec_prose() {
# Every page but the project descriptions is Pieter's (DECISIONS #23). The
# visible text of each block is hashed, so markup and styling can change
# freely while any reworded sentence fails until Pieter signs it off (#25).
check_prose dist
	verdict
}

# Privacy and form safety
sec_privacy() {
# privacy-by-design §6–§7: visitors are told what the form and analytics do,
# and the README lists every processor (DECISIONS #22).

if [ -f dist/contact/index.html ]; then
	if grep -o '<input[^>]*name="botcheck"[^>]*>' dist/contact/index.html | grep 'type="checkbox"' >/dev/null \
		&& grep -o '<input[^>]*name="botcheck"[^>]*>' dist/contact/index.html | grep 'display: none' >/dev/null; then
		pass "contact form carries the hidden botcheck honeypot"
	else
		fail "contact form has no hidden botcheck checkbox — the form is an open spam relay"
	fi
	# The note is Pieter's to write (docs/PORTFOLIO.md § Content and voice);
	# until it exists this only warns. Once written it must cover all three.
	NOTE=$(sed -n '/class="privacy-note"/,/<\/p>/p' dist/contact/index.html)
	if [ -z "$NOTE" ]; then
		warn "Contact has no privacy note yet — Pieter writes it: Web3Forms, analytics, how to get a message deleted (privacy-by-design §7)"
	elif echo "$NOTE" | grep 'Web3Forms' >/dev/null && echo "$NOTE" | grep 'Analytics' >/dev/null && echo "$NOTE" | grep -i 'delete' >/dev/null; then
		pass "Contact tells visitors where their message goes, about analytics, and how to have it deleted"
	else
		fail "Contact privacy note is incomplete (must name Web3Forms, analytics and deletion)"
	fi
	# The form must post only to Web3Forms; any other endpoint is an unlisted processor.
	POST_HOSTS=$(grep -oE "fetch\('https://[^/']+" dist/contact/index.html | sed "s#fetch('https://##" | sort -u | tr '\n' ' ')
	if [ "$POST_HOSTS" = "api.web3forms.com " ]; then
		pass "contact form posts only to api.web3forms.com"
	else
		fail "contact form posts to: ${POST_HOSTS:-nothing} (expected api.web3forms.com only)"
	fi
fi

# Third-party scripts phone home; only Vercel's first-party analytics is allowed.
EXT_SCRIPTS=$(grep -rhoE '<script[^>]+src="https?://[^"]+"' dist --include='*.html' 2>/dev/null | sed -E 's/.*src="([^"]+)".*/\1/' | sort -u | tr '\n' ' ')
if [ -z "$EXT_SCRIPTS" ]; then
	pass "no third-party <script src> in the build"
else
	fail "third-party script(s) in the build: $EXT_SCRIPTS — add them to the README processor list or remove them"
fi

# Third-party stylesheets and fonts leak each visitor's IP the same way. A
# warning, not a failure: /terra/ still loads Google Fonts (TODO.md).
EXT_CSS=$(grep -rhoE '<link[^>]+href="https?://[^"]+"' dist --include='*.html' 2>/dev/null | grep -E 'rel="(stylesheet|preconnect)"' | sed -E 's/.*href="https?:\/\/([^/"]+).*/\1/' | sort -u | tr '\n' ' ')
if [ -z "$EXT_CSS" ]; then
	pass "no third-party stylesheet or font in the build"
else
	warn "third-party stylesheet/font host(s): $EXT_CSS — self-host them (public/fonts/)"
fi

if [ -f README.md ]; then
	MISSING_PROC=""
	for proc in 'Vercel (hosting)' 'Vercel Web Analytics' 'Web3Forms'; do
		grep -qF "| $proc" README.md || MISSING_PROC="$MISSING_PROC '$proc'"
	done
	[ -z "$MISSING_PROC" ] && pass "README processor table lists hosting, analytics and the form backend" \
		|| fail "README processor table is missing:$MISSING_PROC"
fi
	verdict
}

# Accessibility
sec_a11y() {

MISSING_ALT=0
# shellcheck disable=SC2044 # dist/ paths are generated, never contain spaces
for f in $(find dist -name '*.html' 2>/dev/null); do
	# <img> tags with no alt attribute at all
	n=$(grep -o '<img[^>]*>' "$f" 2>/dev/null | grep -cv 'alt=' || true)
	MISSING_ALT=$((MISSING_ALT + n))
done
if [ "$MISSING_ALT" = "0" ]; then
	pass "every <img> in the build has an alt attribute"
else
	fail "$MISSING_ALT <img> tags are missing alt text"
fi

if [ -f dist/index.html ] && grep -q '<html lang=' dist/index.html; then
	pass "<html> declares a lang"
else
	fail "<html> has no lang attribute"
fi

if [ -f dist/contact/index.html ]; then
	INPUTS=$(grep -o '<input[^>]*type="\(text\|email\)"' dist/contact/index.html | wc -l | tr -d ' ')
	INPUTS=$((INPUTS + $(grep -o '<textarea' dist/contact/index.html | wc -l | tr -d ' ')))
	LABELS=$(grep -o '<label' dist/contact/index.html | wc -l | tr -d ' ')
	if [ "$LABELS" -ge "$INPUTS" ]; then
		pass "contact form has a label for every visible field"
	else
		fail "contact form has $INPUTS fields but only $LABELS labels"
	fi
	# Only a warning: CI and fresh clones build without the key, and the page
	# then renders the form disabled. --live is where a missing key fails.
	if grep -o '<input[^>]*name="access_key"[^>]*>' dist/contact/index.html | grep -E 'value="[^"]+"' >/dev/null; then
		pass "contact form carries a Web3Forms access key"
	else
		warn "contact form built without PUBLIC_WEB3FORMS_KEY — the form renders disabled (set it in .env to test sending)"
	fi
fi
	verdict
}

# Internal links
sec_links() {
# Every same-site href/src in the build must resolve to a file in dist/, and a
# #fragment must name an id on the target page. Offline and fast; the network
# link checks are in "Outbound link integrity" and the weekly lychee job.

INTERNAL_OUT=$(python3 - <<'PYLINKS'
import os, re, glob
from urllib.parse import urlsplit, unquote
site = re.search(r"site:\s*'([^']+)'", open('astro.config.mjs').read())
site_host = urlsplit(site.group(1)).netloc if site else ''
ids_cache = {}
def ids(path):
    if path not in ids_cache:
        ids_cache[path] = set(re.findall(r'\bid="([^"]+)"', open(path, errors='ignore').read()))
    return ids_cache[path]
def resolve(path):
    p = 'dist' + unquote(path)
    for c in ([p + 'index.html'] if p.endswith('/') else [p, p + '/index.html', p + '.html']):
        if os.path.isfile(c):
            return c
    return None
broken, frag_bad, n = [], [], 0
for page in glob.glob('dist/**/*.html', recursive=True):
    html = open(page, errors='ignore').read()
    if 'http-equiv="refresh"' in html:
        continue
    for attr, url in re.findall(r'\b(href|src)="([^"]+)"', html):
        u = urlsplit(url)
        if u.scheme in ('mailto', 'tel', 'javascript', 'data'):
            continue
        if u.scheme and u.netloc != site_host:
            continue
        if not u.path and u.fragment:
            target, frag = page, u.fragment
        elif u.path.startswith('/'):
            target, frag = resolve(u.path), u.fragment
        else:
            continue  # relative links: none are generated; lychee covers them
        n += 1
        rel = page[len('dist'):]
        if target is None:
            broken.append(f'{rel} -> {url}')
        elif frag and target.endswith('.html') and frag not in ids(target):
            frag_bad.append(f'{rel} -> {url}')
print(f'N {n}')
for b in sorted(set(broken)): print(f'BROKEN {b}')
for f in sorted(set(frag_bad)): print(f'FRAG {f}')
PYLINKS
)
N_INTERNAL=$(echo "$INTERNAL_OUT" | awk '/^N /{print $2}')
if echo "$INTERNAL_OUT" | grep '^BROKEN ' >/dev/null; then
	echo "$INTERNAL_OUT" | sed -n 's/^BROKEN /  /p' | head -20
	fail "$(echo "$INTERNAL_OUT" | grep -c '^BROKEN ') internal link(s) point at nothing in the build"
else
	pass "all ${N_INTERNAL:-0} internal links resolve to a file in the build"
fi
if echo "$INTERNAL_OUT" | grep '^FRAG ' >/dev/null; then
	echo "$INTERNAL_OUT" | sed -n 's/^FRAG /  /p' | head -20
	fail "$(echo "$INTERNAL_OUT" | grep -c '^FRAG ') link(s) to a #fragment that is not an id on the target page"
else
	pass "every internal #fragment names an id on its target page"
fi
	verdict
}

# Metadata and SEO
sec_seo() {

SITE_URL=$(grep -oE "site:\s*'[^']+'" astro.config.mjs | sed "s/.*'\(.*\)'/\1/")
if [ -n "$SITE_URL" ]; then
	pass "astro.config declares site: $SITE_URL"
	SITE_HOST=$(echo "$SITE_URL" | sed -E 's#https?://([^/]+).*#\1#')
	BAD_CANON=$(grep -rho '<link rel="canonical" href="[^"]*"' dist --include='*.html' 2>/dev/null \
		| grep -vc "$SITE_HOST" || true)
	if [ "$BAD_CANON" = "0" ]; then
		pass "every canonical URL points at $SITE_HOST"
	else
		fail "$BAD_CANON canonical URLs do not point at $SITE_HOST"
	fi
else
	fail "astro.config.mjs declares no site: — canonical URLs and the sitemap will be wrong"
fi

NO_DESC=0
NO_TITLE=0
STATIC_NO_DESC=""
# shellcheck disable=SC2044 # dist/ paths are generated, never contain spaces
for f in $(find dist -name 'index.html' 2>/dev/null); do
	# Redirect stubs (astro.config.mjs `redirects`) are not landing pages.
	grep -q 'http-equiv="refresh"' "$f" && continue
	if grep -q 'name="generator" content="Astro' "$f"; then
		# Rendered through BaseHead — metadata is ours to get right.
		grep -q '<meta name="description"' "$f" || NO_DESC=$((NO_DESC + 1))
		grep -q '<title>' "$f" || NO_TITLE=$((NO_TITLE + 1))
	else
		# Served verbatim from public/ — still a landing page, still needs metadata,
		# but the fix is in the source file, not in a layout.
		grep -q '<meta name="description"' "$f" || STATIC_NO_DESC="$STATIC_NO_DESC ${f#dist/}"
	fi
done
[ "$NO_TITLE" = "0" ] && pass "every Astro page has a <title>" || fail "$NO_TITLE Astro pages have no <title>"
[ "$NO_DESC" = "0" ] && pass "every Astro page has a meta description" || fail "$NO_DESC Astro pages have no meta description"
if [ -n "$STATIC_NO_DESC" ]; then
	warn "static page(s) served from public/ have no meta description:$STATIC_NO_DESC"
else
	pass "static pages carry their own metadata"
fi

# Open Graph: every share of a page without these renders as a bare URL.
if grep -rq 'property="og:' dist --include='*.html' 2>/dev/null; then
	pass "Open Graph tags present"
else
	warn "no Open Graph tags — every shared link renders without a title, blurb or image"
fi
if grep -rq 'name="twitter:card"' dist --include='*.html' 2>/dev/null; then
	pass "Twitter card tags present"
else
	warn "no Twitter card tags"
fi

[ -f dist/sitemap-index.xml ] && pass "sitemap generated" || fail "no sitemap in dist"
# The unlisted page (DECISIONS.md #9) is built but must not be advertised, and
# the deleted /press/ and /software/ (#21) must neither be advertised nor 404.
UNLISTED_IN_MAP=$(grep -ohE '/(press|software|qr)/' dist/sitemap-*.xml 2>/dev/null | sort -u | tr '\n' ' ')
if [ -z "$UNLISTED_IN_MAP" ]; then
	pass "/qr/, /press/ and /software/ are out of the sitemap"
else
	fail "unlisted or deleted page(s) in the sitemap: $UNLISTED_IN_MAP — see astro.config.mjs"
fi
[ -f dist/qr/index.html ] && pass "unlisted page still builds: /qr/" || fail "unlisted page missing from the build: /qr/"
for u in press software; do
	if grep -q 'http-equiv="refresh" content="0;url=/about/"' "dist/$u/index.html" 2>/dev/null; then
		pass "/$u/ redirects to /about/"
	else
		fail "/$u/ does not redirect to /about/ — old links 404 (redirects in astro.config.mjs)"
	fi
	if [ -f "src/pages/$u.astro" ]; then
		fail "src/pages/$u.astro is back — it shadows the /$u/ redirect (DECISIONS #21)"
	fi
done
	verdict
}

# Payload weight
sec_weight() {
# The README names loading speed a top priority, so weight is a test, not a note.

HEAVY=$(find dist -type f -size +1M 2>/dev/null | sort)
if [ -z "$HEAVY" ]; then
	pass "no single shipped file exceeds 1 MB"
else
	while read -r f; do
		[ -z "$f" ] && continue
		sz=$(du -h "$f" | cut -f1 | tr -d ' ')
		warn "heavy asset: ${f#dist/} ($sz)"
	done <<< "$HEAVY"
fi

TOTAL_KB=$(du -sk dist 2>/dev/null | cut -f1)
if [ -n "$TOTAL_KB" ]; then
	if [ "$TOTAL_KB" -lt 12000 ]; then
		pass "total build is $((TOTAL_KB / 1024)) MB"
	else
		warn "total build is $((TOTAL_KB / 1024)) MB — large for a static personal site"
	fi
fi

# Stock scaffolding assets that shipped with the Astro starter in 2023.
STOCK=$(ls dist/blog-placeholder-*.jpg dist/placeholder-about.jpg 2>/dev/null | wc -l | tr -d ' ')
if [ "$STOCK" = "0" ]; then
	pass "no starter placeholder images in the build"
else
	warn "$STOCK Astro starter placeholder image(s) still shipping"
fi
	verdict
}

# Repository hygiene
sec_hygiene() {

if git rev-parse --git-dir >/dev/null 2>&1; then
	if git check-ignore -q .vercel/project.json 2>/dev/null; then
		pass ".vercel/ (local Vercel link) is gitignored"
	else
		fail ".vercel/ is NOT gitignored — it is per-machine CLI state"
	fi
	TRACKED_ENV=$(git ls-files | grep -E '(^|/)\.env($|\.)' | grep -v '\.example$' || true)
	if [ -z "$TRACKED_ENV" ]; then
		pass "no .env file is tracked"
	else
		fail ".env file(s) tracked — they hold credentials: $(echo $TRACKED_ENV)"
	fi
	if grep -q "sg-host.com" astro.config.mjs; then
		fail "site in astro.config.mjs still points at the cancelled SiteGround host"
	else
		pass "site in astro.config.mjs is not a SiteGround address"
	fi

	# The preview-terracotta lesson: a gitignored directory holding real source
	# is work that exists in exactly one place and is invisible to every tool.
	SHADOW=$(git status --porcelain --ignored 2>/dev/null | awk '$1=="!!"{print $2}' \
		| grep -vE '^(node_modules|dist|\.astro|\.DS_Store|\.env|\.vercel|test-results|playwright-report)' || true)
	for d in $SHADOW; do
		if [ -d "$d" ] && [ -n "$(find "$d" -name '*.astro' -o -name '*.ts' 2>/dev/null | head -1)" ]; then
			warn "ignored directory holds source and is not in git: $d"
		fi
	done
	[ -z "$SHADOW" ] && pass "no ignored directory is hiding source from git"

	UNCOMMITTED=$(git status --porcelain 2>/dev/null | wc -l | tr -d ' ')
	if [ "$UNCOMMITTED" = "0" ]; then
		pass "working tree is clean"
	else
		warn "$UNCOMMITTED uncommitted change(s) — not live until committed and pushed to main"
	fi

	# shellcheck disable=SC1083 # @{u} is git's upstream shorthand, not a brace expression
	AHEAD=$(git rev-list --count @{u}..HEAD 2>/dev/null || echo 0)
	if [ "$AHEAD" = "0" ]; then
		pass "branch is level with its remote"
	else
		warn "$AHEAD commit(s) not pushed — not live yet (pushing main deploys)"
	fi
fi

if [ -f LICENSE ]; then
	pass "LICENSE present"
else
	fail "no LICENSE file"
fi
	verdict
}

# Deployment pipeline
sec_pipeline() {
# What the first real CI runs taught (DECISIONS #11-#14): everything that made
# them hang, skip or fail is pinned here so it cannot come back unnoticed.

CI_YML=.github/workflows/ci.yml
if [ -f "$CI_YML" ]; then
	pass "$CI_YML present"
	# Vercel names the GitHub environment `Production` with one linked project
	# and `Production – <project>` with several; the live job must accept both.
	if grep -q "environment == 'Production'" "$CI_YML" && grep -q "environment == 'Production – padj'" "$CI_YML"; then
		pass "ci.yml live job accepts both Vercel environment names"
	else
		fail "ci.yml live job must accept environment 'Production' and 'Production – padj' (DECISIONS #13)"
	fi
	if grep -q "deployment_status.state == 'success'" "$CI_YML"; then
		pass "ci.yml live job waits for a successful deployment_status"
	else
		fail "ci.yml live job does not require deployment_status.state == 'success'"
	fi
	CI_JOBS=$(awk '/^jobs:/{f=1;next} f && /^  [a-z_-]+:$/{n++} END{print n+0}' "$CI_YML")
	CI_TIMEOUTS=$(grep -c 'timeout-minutes:' "$CI_YML")
	if [ "$CI_JOBS" -gt 0 ] && [ "$CI_JOBS" = "$CI_TIMEOUTS" ]; then
		pass "every ci.yml job has a timeout-minutes ($CI_JOBS)"
	else
		fail "ci.yml: $CI_JOBS job(s) but $CI_TIMEOUTS timeout-minutes — a hung job must fail, not run to GitHub's 6h cap"
	fi
	if grep -q 'test.sh --offline' "$CI_YML" && grep -q 'test.sh --live' "$CI_YML"; then
		pass "ci.yml runs test.sh --offline on push and test.sh --live after deploy"
	else
		fail "ci.yml must run ./test.sh --offline (tests job) and ./test.sh --live (live job)"
	fi
	ENGINES_NODE=$(node -p "(require('./package.json').engines||{}).node||''" 2>/dev/null)
	CI_NODE=$(grep -oE 'node-version: *[0-9]+' "$CI_YML" | head -1 | grep -oE '[0-9]+$')
	if [ -n "$ENGINES_NODE" ] && [ "${ENGINES_NODE%%.*}" = "$CI_NODE" ]; then
		pass "package.json engines ($ENGINES_NODE) and ci.yml node-version ($CI_NODE) agree; engines also wins on Vercel"
	else
		fail "package.json engines '$ENGINES_NODE' and ci.yml node-version '$CI_NODE' disagree — CI and Vercel would build on different Node majors"
	fi
else
	fail "$CI_YML missing — the site's health is a GitHub check (DECISIONS #10)"
fi

# Third-party actions pinned by commit SHA (supply-chain policy). Reusable
# workflows from this account's own repos may track a branch.
UNPINNED=$(grep -hE '^\s*-?\s*uses:' .github/workflows/*.yml 2>/dev/null | grep -vE '@[0-9a-f]{40}' | grep -vE 'uses: *(\./|pieteradejong/)' || true)
if [ -z "$UNPINNED" ]; then
	pass "every third-party action in .github/workflows is pinned by commit SHA"
else
	fail "unpinned action(s): $(echo "$UNPINNED" | sed -E 's/^\s*-?\s*uses: *//' | tr '\n' ' ')"
fi

# This script itself: the dev server must be started detached, or the suite
# blocks forever on a runner (it did; DECISIONS #12).
if grep -q 'npx astro dev --background --port' test.sh; then
	pass "test.sh starts the dev server with --background"
else
	fail "test.sh must start the dev server with 'npx astro dev --background --port …' (DECISIONS #12)"
fi

# The retired SiteGround host (DECISIONS #11) may be named in the decision log
# and the deployment doc, nowhere that ships or that a reader follows.
OLD_HOST_REFS=$(grep -rlE 'sg-host|siteground' src public astro.config.mjs README.md CLAUDE.md 2>/dev/null || true)
if [ -z "$OLD_HOST_REFS" ]; then
	pass "no reference to the retired SiteGround host in src/, public/, config, README or CLAUDE.md"
else
	fail "retired SiteGround host referenced in: $(echo $OLD_HOST_REFS) (DECISIONS #11)"
fi

# Production waits for the GitHub checks `tests`, `security / gitleaks` and
# `security / gate` (Vercel Deployment Checks, DECISIONS #26). Vercel matches
# them by name: rename a job and the check never reports, so production never
# moves again.
if grep -qE '^  tests:$' "$CI_YML" 2>/dev/null && ! awk '/^  tests:$/{f=1;next} f && /^  [a-z_-]+:$/{exit} f && /^    name:/{print}' "$CI_YML" | grep -v 'name: *tests$' >/dev/null; then
	pass "ci.yml has the job 'tests' that production waits for"
else
	fail "ci.yml must keep a job named 'tests': Vercel's Deployment Check waits for that name (DECISIONS #26)"
fi
if grep -qE '^  security:$' .github/workflows/security.yml 2>/dev/null \
	&& grep -q 'uses: pieteradejong/dotfiles/.github/workflows/security-reusable.yml@' .github/workflows/security.yml; then
	pass "security.yml calls security-reusable.yml as job 'security' (checks 'security / gitleaks', 'security / gate')"
else
	fail "security.yml must call security-reusable.yml as job 'security': production waits for 'security / gitleaks' and 'security / gate' (DECISIONS #26)"
fi
# The weekly portfolio sync (DECISIONS #29) opens PRs with GITHUB_TOKEN, which
# start no CI of their own: the suite must run in the sync job before the PR,
# write permissions stay on the job, and the token stays out of .git.
SYNC_YML=.github/workflows/sync-projects.yml
if [ -f "$SYNC_YML" ]; then
	if awk '/^jobs:/{exit} {print}' "$SYNC_YML" | grep -E 'contents: *write|pull-requests: *write' >/dev/null; then
		fail "$SYNC_YML grants write at workflow level; keep it on the sync job (DECISIONS #29)"
	else
		pass "$SYNC_YML: write permissions only at job level"
	fi
	if grep -q 'timeout-minutes:' "$SYNC_YML" && grep -q 'persist-credentials: false' "$SYNC_YML"; then
		pass "$SYNC_YML has a timeout and keeps the token out of .git"
	else
		fail "$SYNC_YML needs timeout-minutes and checkout persist-credentials: false (DECISIONS #29)"
	fi
	TEST_LINE=$(grep -n 'run: ./test.sh --offline' "$SYNC_YML" | head -1 | cut -d: -f1)
	PR_LINE=$(grep -nE '^ +gh pr create' "$SYNC_YML" | head -1 | cut -d: -f1)
	if [ -n "$TEST_LINE" ] && [ -n "$PR_LINE" ] && [ "$TEST_LINE" -lt "$PR_LINE" ]; then
		pass "$SYNC_YML runs ./test.sh --offline before it opens the PR"
	else
		fail "$SYNC_YML must run ./test.sh --offline before gh pr create: the PR gets no CI (DECISIONS #29)"
	fi
else
	fail "$SYNC_YML missing (DECISIONS #29)"
fi
# The live settings, where the vercel CLI is logged in (this Mac, not CI).
if [ "$OFFLINE" -eq 1 ]; then
	skip "vercel-project check (offline)"
elif ! command -v vercel-project >/dev/null 2>&1 || ! vercel whoami >/dev/null 2>&1; then
	skip "vercel-project check (needs dotfiles bin/ on PATH and a vercel login)"
elif VP_OUT=$(vercel-project check 2>&1); then
	pass "vercel-project check: padj matches the pipeline settings, Deployment Checks included"
else
	fail "vercel-project check reports drift: $(echo "$VP_OUT" | grep '✗' | sed 's/^ *//' | tr '\n' ' ')"
fi
	verdict
}

# Deploy status
sec_deploy() {
# The latest production deploy on the card, the detail page and as "Recently
# deployed" (DECISIONS #30). Three layers: the pure logic of
# src/utils/ci-status.ts under node --test (no network); the real build's link
# targets and card/detail agreement (tests/deploy-status-check.mjs dist); and,
# in the dev-server section below, exact fixture-driven rendering.
UNIT_TAP=$(node --experimental-strip-types --no-warnings --test --test-reporter=tap tests/unit/ci-status.node.ts 2>&1)
UNIT_RC=$?
while IFS= read -r l; do pass "ci-status unit: ${l#ok * - }"; done < <(grep -E '^ok [0-9]+ - ' <<< "$UNIT_TAP")
while IFS= read -r l; do fail "ci-status unit: ${l#not ok * - }"; done < <(grep -E '^not ok [0-9]+ - ' <<< "$UNIT_TAP")
if [ "$UNIT_RC" != 0 ] && ! grep -qE '^not ok' <<< "$UNIT_TAP"; then
	fail "ci-status unit tests could not run: $(head -3 <<< "$UNIT_TAP" | tr '\n' ' ')"
elif ! grep -qE '^ok [0-9]+ - ' <<< "$UNIT_TAP"; then
	fail "ci-status unit tests reported nothing"
fi
if [ -f dist/projects/index.html ]; then
	# Process substitution, not a pipe: a pipe runs report_lines in a subshell
	# and its pass/fail counts would be lost.
	report_lines "deploy-status-check (dist)" < <(node tests/deploy-status-check.mjs dist dist)
else
	skip "deploy status of the build: no dist/projects/index.html"
fi
# The checker and the unit tests must cover the functions the pages use.
for fn in pickDeployment isRecent deployLinkOf isProductionEnv buildCommitOf formatDeployDate; do
	if grep -q "$fn" tests/unit/ci-status.node.ts; then
		pass "ci-status unit tests cover $fn"
	else
		fail "ci-status unit tests do not cover $fn"
	fi
done
	verdict
}

# Portfolio sync
sec_sync() {
# scripts/sync-projects.sh against fixtures (SYNC_FROM_DIR), run from a copy in
# a scratch tree so the real pages are never touched (DECISIONS #20).
SY=$(mktemp -d)
mkdir -p "$SY/scripts" "$SY/src/content/projects" "$SY/src/assets/projects" "$SY/fx"
cp scripts/sync-projects.sh "$SY/scripts/"
sy_fixture() {  # sy_fixture <repo> <extra frontmatter lines...>
	local d="$SY/fx/$1"; shift
	mkdir -p "$d/docs" && printf 'png' > "$d/docs/hero.png"
	{ echo '---'; for l in "$@"; do echo "$l"; done
	  echo 'title: "Fixture"'; echo 'githubUrl: "https://github.com/pieteradejong/fixture"'
	  echo '---'; echo 'Body.'; } > "$d/portfolio.md"
}
sy_run() { (cd "$SY" && SYNC_FROM_DIR="$SY/fx" scripts/sync-projects.sh "$@") > "$SY/out" 2>&1; }
sy_fixture good 'public: true' 'aiGenerated: true' 'hero: "docs/hero.png"'
sy_fixture hidden 'public: false' 'aiGenerated: true'
sy_fixture maybe 'public: maybe' 'aiGenerated: true'
sy_fixture noai 'public: true'
sy_fixture escape 'public: true' 'aiGenerated: true' 'hero: "../secret.png"'
sy_fixture handmade 'public: true' 'aiGenerated: false'
sy_fixture squote 'public: true' 'aiGenerated: true' "demoUrl: 'https://example.com'"
printf -- '---\ntitle: "Hand-written"\n---\nMine.\n' > "$SY/src/content/projects/handmade.md"
cp "$SY/src/content/projects/handmade.md" "$SY/handmade.orig"
# A page generated earlier for a repo whose file is now invalid: it must stay.
printf -- '---\ntitle: "Old"\nsyncedFrom: "noai@0000000"\n---\nOld.\n' > "$SY/src/content/projects/noai.md"

sy_run --dry-run; rc=$?
if [ "$rc" = 1 ] && grep -q 'would write src/content/projects/good.md' "$SY/out" && [ ! -e "$SY/src/content/projects/good.md" ]; then
	pass "sync --dry-run reports the write, writes nothing, exits 1 on the invalid fixtures"
else
	fail "sync --dry-run (rc=$rc): $(tr '\n' ' ' < "$SY/out")"
fi
sy_run; rc=$?
P="$SY/src/content/projects"
if [ "$rc" = 1 ] && grep -q '^syncedFrom: "good@' "$P/good.md" 2>/dev/null && grep -q '^hero: "../../assets/projects/good.png"' "$P/good.md" \
	&& [ -f "$SY/src/assets/projects/good.png" ] && ! grep -qE '^(public|#)' "$P/good.md"; then
	pass "sync writes a public: true page with syncedFrom and its hero, dropping public and comments"
else
	fail "sync did not write good.md as expected (rc=$rc)"
fi
for c in "hidden:" "maybe:public must be true or false" "noai:aiGenerated must be true or false" \
	"escape:hero must be a path inside the repo" "handmade:is a hand-written page" "squote:must be double-quoted"; do
	repo=${c%%:*}; msg=${c#*:}
	if [ "$repo" = hidden ]; then
		[ ! -e "$P/hidden.md" ] && pass "sync: public: false is not listed" || fail "sync listed a public: false repo"
	elif grep -q "✗ $repo: .*$msg" "$SY/out"; then
		pass "sync refuses '$repo' ($msg)"
	else
		fail "sync did not refuse '$repo' with '$msg'"
	fi
done
cmp -s "$P/handmade.md" "$SY/handmade.orig" && pass "sync leaves a hand-written page alone" || fail "sync changed a hand-written page"
grep -q 'noai@0000000' "$P/noai.md" 2>/dev/null && pass "sync keeps a generated page whose repo now fails validation" \
	|| fail "sync removed or rewrote the page of a repo that failed validation"
[ ! -e "$P/escape.md" ] && [ ! -e "$P/maybe.md" ] && [ ! -e "$P/squote.md" ] \
	&& pass "sync writes no page for a refused repo" || fail "sync wrote a page for a refused repo"
sy_run --repo good
grep -q '= good unchanged' "$SY/out" && pass "sync rerun: unchanged page reported, not rewritten" || fail "sync rerun did not report good unchanged"
sed -i.bak 's/^public: true/public: false/' "$SY/fx/good/portfolio.md"
sy_run --repo good
if [ ! -e "$P/good.md" ] && [ ! -e "$SY/src/assets/projects/good.png" ]; then
	pass "sync: public: false removes the generated page and its hero"
else
	fail "sync left good.md or its hero after public: false"
fi
rm -rf "$SY"
	verdict
}

# Outbound link integrity
sec_outbound() {
# A dead source link on a project entry is worse than no link. This section is
# the one that needs the network; pass --offline to skip it.

if [ "$OFFLINE" = "1" ]; then
	skip "outbound link checks (--offline)"
else
	URLS=$(grep -rhoE '^(githubUrl|demoUrl):\s*"[^"]+"' src/content/projects/*.md \
		| sed 's/.*"\(.*\)"/\1/' | sort -u)
	# A listed demo must work (DECISIONS.md #4): a demo that hangs fails, where a
	# slow source link only warns.
	DEMO_URLS=$(grep -rhoE '^demoUrl:\s*"[^"]+"' src/content/projects/*.md \
		| sed 's/.*"\(.*\)"/\1/' | sort -u)
	# Probe the network once up front: URLs are checked in sorted order, so a dead
	# demo that sorts before the first reachable host must not read as "no network".
	NET_OK=0
	curl -s -o /dev/null --max-time 8 https://github.com 2>/dev/null && NET_OK=1
	if [ -z "$URLS" ]; then
		skip "no project URLs to check"
	else
		for url in $URLS; do
			case "$url" in
				/*)
					# Internal demo — must exist as a real page in the build.
					if [ -f "dist${url}index.html" ] || [ -f "dist${url%/}.html" ] || [ -f "dist${url%/}/index.html" ]; then
						pass "internal demo exists in build: $url"
					else
						fail "internal demo has no page in the build: $url"
					fi
					;;
				http*)
					code=$(curl -s -o /dev/null -w "%{http_code}" -L --max-time 12 "$url" 2>/dev/null || echo 000)
					code=${code: -3}
					if [ "$code" = "000" ]; then
						# Distinguish "the network is down" from "this one host did not
						# answer". A demo link that hangs is a real defect — free-tier
						# hosts cold-start slowly, and a visitor will not wait either.
						if [ "$NET_OK" = "1" ]; then
							if printf '%s\n' $DEMO_URLS | grep -xF "$url" >/dev/null; then
								fail "demo $url did not respond within 12s — a listed demo must work; remove its demoUrl"
							else
								warn "$url did not respond within 12s (cold start or down)"
							fi
						else
							skip "$url (no network)"
						fi
					elif [ "$code" -lt 400 ]; then
						NET_OK=1
						pass "$url -> $code"
					else
						fail "$url -> $code (dead link on a project entry)"
					fi
					;;
			esac
		done
	fi

	# Book, lyric and bio links on the hand-written pages. The weekly lychee job
	# (link-report.yml) is the backstop; this catches a dead one before Monday.
	# Hosts that wall off bots are skipped the same way the workflow excludes them.
	PAGE_URLS=$(grep -ohE 'href="https?://[^"]+"' dist/reading/index.html dist/about/index.html 2>/dev/null \
		| sed 's/href="\(.*\)"/\1/' | grep -vE '^https://([a-z]+\.)?(linkedin\.com|genius\.com)/' | sort -u)
	if [ -z "$PAGE_URLS" ]; then
		skip "no outbound links on /reading/ or /about/"
	elif [ "$NET_OK" != "1" ]; then
		skip "page outbound links (no network)"
	else
		PAGE_DEAD=0; PAGE_SLOW=0; PAGE_N=0
		for url in $PAGE_URLS; do
			PAGE_N=$((PAGE_N + 1))
			code=$(curl -s -o /dev/null -w "%{http_code}" -L --max-time 12 \
				-A "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0 Safari/537.36" \
				"$url" 2>/dev/null || echo 000)
			code=${code: -3}
			if [ "$code" = "000" ]; then
				PAGE_SLOW=$((PAGE_SLOW + 1)); warn "$url did not respond within 12s"
			elif [ "$code" -ge 400 ] && [ "$code" != "429" ]; then
				PAGE_DEAD=$((PAGE_DEAD + 1)); fail "$url -> $code (dead link on /reading/ or /about/)"
			fi
		done
		[ "$PAGE_DEAD" = "0" ] && pass "$PAGE_N outbound links on /reading/ and /about/ answer (${PAGE_SLOW} slow)"
	fi
fi
	verdict
}

# Dev server smoke test
sec_dev() {

# Start the dev server as a background process with an explicit flag. Astro 7
# only backgrounds on its own when it detects an AI agent as the parent
# process (am-i-vibing); in a plain shell or on a CI runner `astro dev` stays
# in the foreground and this script would block until the job timeout. Stop
# any stale instance holding the port first.
npx astro dev stop >/dev/null 2>&1

DEV_LOG=$(mktemp)
# The dev server renders the deploy fixture, not GitHub (DECISIONS #30): the
# browser tests and the fixture checks below then know every state in advance.
CI_STATUS_FIXTURE="$DEPLOY_FIXTURE" CI_STATUS_NOW="$DEPLOY_NOW" \
	npx astro dev --background --port 4322 > "$DEV_LOG" 2>&1 &
DEV_START_PID=$!
# `--background` returns once the server is up. If the command is still
# running after 60s it did not detach, and the suite would hang (it did, in
# CI: DECISIONS #12). Fail instead.
for _ in $(seq 1 120); do
	kill -0 "$DEV_START_PID" 2>/dev/null || break
	sleep 0.5
done
if kill -0 "$DEV_START_PID" 2>/dev/null; then
	kill "$DEV_START_PID" 2>/dev/null
	fail "astro dev did not return within 60s — it must detach with --background (DECISIONS #12)"
fi
wait "$DEV_START_PID" 2>/dev/null

READY=0
for _ in $(seq 1 20); do
	if curl -s -o /dev/null "http://localhost:4322/"; then
		READY=1
		break
	fi
	sleep 0.5
done

if [ "$READY" = "1" ]; then
	pass "dev server came up on :4322"

	check_routes "http://localhost:4322"

	# In dev mode draft posts should still be reachable for authoring/preview
	draft_code=$(curl -s -o /dev/null -w "%{http_code}" "http://localhost:4322/blog/test-fixture-markdown/")
	if [ "$draft_code" = "200" ]; then
		pass "draft post is reachable in dev mode -> 200"
	else
		fail "draft post not reachable in dev mode -> $draft_code (expected 200)"
	fi

	# -----------------------------------------------------------------------
	section "Content rendering (browser)"
	# -----------------------------------------------------------------------
	# tests/content.spec.ts drives headless Chrome against this dev server:
	# Markdown/GFM constructs, LaTeX in .md and .mdx, the KaTeX stylesheet and
	# fonts actually applied, phone-width overflow, and every blog post free of
	# math errors, leaked LaTeX and console errors, and every project hero
	# loading on the index and its detail page. Each test is one line here.
	# DEPLOY_FIXTURE tells the deploy-status tests what the server renders;
	# against a live site it is unset and they skip.
	DEPLOY_FIXTURE="$DEPLOY_FIXTURE" DEPLOY_NOW="$DEPLOY_NOW" run_browser_tests "http://localhost:4322"

	# -----------------------------------------------------------------------
	section "Deploy status (fixture)"
	# -----------------------------------------------------------------------
	report_lines "deploy-status-check (fixture)" \
		< <(node tests/deploy-status-check.mjs fixture "http://localhost:4322/" "$DEPLOY_FIXTURE" "$DEPLOY_NOW")
else
	fail "dev server did not respond on :4322 within 10s (see $DEV_LOG)"
	SKIP_COUNT=$((SKIP_COUNT + 14))
fi

cleanup
	verdict
}

# --- the suite ------------------------------------------------------------------------------------

suite() {
    local s why=""
    [ -n "$LIVE_URL" ] && why="--live checks only the deployed site"
    for s in env deps build pages rss katex theme contrast projects bio prose privacy a11y links seo weight hygiene pipeline deploy sync outbound dev; do
        if [ -n "$why" ]; then skip_step "$s" "$why"
        elif [ "$s" = outbound ] && [ "$OFFLINE" -eq 1 ]; then skip_step outbound "--offline (needs the network)"
        else run_step "$s" "sec_$s"; fi
    done
    if [ -n "$LIVE_URL" ]; then run_step live sec_live
    else skip_step live "pass --live <url>"; fi
}

suite
[ "$TOTAL" -gt 0 ] || { echo "No step named '$ONLY' (see ./test.sh --list)"; exit 2; }
if [ "$LIST" -eq 1 ]; then PHASE=list; suite; exit 0; fi

# ---------------------------------------------------------------------------
# --bless-prose: rebuild and sign off on the current prose, then stop.
# ---------------------------------------------------------------------------
if [ "$BLESS_PROSE" = "1" ]; then
	npm run build > /dev/null 2>&1 || { echo "build failed; nothing signed off"; exit 1; }
	{
		echo "# Signed-off prose: route, sha256 of the block's visible text, a snippet."
		echo "# Regenerate only on Pieter's word: ./test.sh --bless-prose (DECISIONS #25)."
		prose_lines dist
	} > "$PROSE_MANIFEST"
	echo "Wrote $PROSE_MANIFEST ($(grep -vc '^#' "$PROSE_MANIFEST") blocks). Changes since the last commit:"
	git --no-pager diff -U0 -- "$PROSE_MANIFEST" | grep -E '^[+-][^+-]' | cut -f1,3 || echo "  (none, or the file is new)"
	exit 0
fi

LOG_DIR="$(mktemp -d "${TMPDIR:-/tmp}/$PROJECT-test.XXXXXX")"
KEEP_LOGS=0   # a failed step sets this: its full log is worth reading
# cleanup stops the dev server the dev step starts (Astro 7 runs it as a background daemon).
trap 'cleanup; [ "$KEEP_LOGS" -eq 1 ] || rm -rf "$LOG_DIR"' EXIT
T0=$SECONDS
preamble
PHASE=run; suite
notes
summary
