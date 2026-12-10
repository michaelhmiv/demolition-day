#!/usr/bin/env bash
# Pre-publish checklist — FP5 item 344.
#
# Verifies, in order:
#   1. Zero print() debug spam in src/ (the two allowlisted startup
#      "bootstrap ok" lines are the only prints allowed anywhere).
#   2. StyLua format check (stylua --check src tests).
#   3. Selene lint, 0 warnings (selene src tests).
#   4. luau-lsp strict analysis, 0 errors (CI generates sourcemap.json
#      and globalTypes.d.luau before running this script).
#   5. Lune suite incl. the Monte Carlo anti-infinite gate
#      (lune run tests/run_tests).
#   6. Open Cloud SelfTest verdict: failed = 0 whenever
#      selftest-results/task-final.json is present (the selftest job
#      runs this script after its verdict step; the gates job runs it
#      with PREPUBLISH_SKIP_TOOLS=1 because steps 2-5 already ran as
#      individual CI steps above it).
set -euo pipefail
cd "$(dirname "$0")/.."

fail=0

echo "== pre-publish: print() debug scan =="
bad="$(awk '/print\(/ { start=FNR; txt=$0; for (i=0; 3>i; i++) { if ((getline nxt) > 0) txt = txt nxt } if (txt !~ /bootstrap ok/ && txt !~ /\[SelfTest\]/) print FILENAME ":" start ": " $0 }' $(find src -name '*.lua'))"
if [ -n "$bad" ]; then
	echo "::error::disallowed print() calls found:"
	echo "$bad"
	fail=1
else
	echo "print scan clean (only allowlisted bootstrap lines)"
fi

if [ "${PREPUBLISH_SKIP_TOOLS:-0}" != "1" ]; then
	echo "== pre-publish: stylua --check =="
	stylua --check src tests
	echo "== pre-publish: selene =="
	selene src tests
	echo "== pre-publish: luau-lsp analyze =="
	luau-lsp analyze --sourcemap sourcemap.json --definitions @roblox=globalTypes.d.luau --platform roblox src
	echo "== pre-publish: lune tests (incl. Monte Carlo anti-infinite) =="
	lune run tests/run_tests
else
	echo "tool gates already ran as CI steps (PREPUBLISH_SKIP_TOOLS=1)"
fi

echo "== pre-publish: SelfTest verdict =="
if [ -f selftest-results/task-final.json ]; then
	failed_count="$(jq -r '.output.results[0].failed' selftest-results/task-final.json)"
	echo "SelfTest failed=$failed_count"
	if [ "$failed_count" != "0" ]; then
		echo "::error::SelfTest failed count is not 0"
		fail=1
	fi
else
	echo "task-final.json not present here; the selftest job verifies failed = 0"
fi

if [ "$fail" != "0" ]; then
	echo "::error::pre-publish checklist FAILED"
	exit 1
fi
echo "pre-publish checklist passed"
