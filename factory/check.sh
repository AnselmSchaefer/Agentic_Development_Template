#!/usr/bin/env bash
# The trusted check. Usage: check.sh <repo>
# Lives outside the repo it checks, so an agent working there cannot weaken it.
# It RUNS the repo's code (tests, build scripts): use sandbox-check.sh to run it
# on code you do not trust yet.
#
# Layout contract: this script lives in <workspace>/factory/ and scratch space is
# <workspace>/work/ (override with WORK_DIR). Set WORK_DIR if your layout differs.
#
# Limits: CHECK_LIMITS if set; else factory/limits/<name>.env whose <name> is part of the repo's name;
# else factory/limits.env (see lib/pick.sh).
# CHECK_ONLY_TEST=<exact test name> runs just that test (for catches-mutant.sh): the ratchet and clippy
# are skipped, and the test must have run and passed.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
work=${WORK_DIR:-$here/../work}
mkdir -p "$work"
source "$here/lib/pick.sh"
repo=${1:?usage: check.sh <repo>}
limits=${CHECK_LIMITS:-}
[ -n "$limits" ] || limits=$(pick_for_repo "$repo" "$here/limits" .env "$here/limits.env") || exit 2
source "$limits" || exit 2
only=${CHECK_ONLY_TEST:-}
cd "$repo" || exit 2
export CARGO_TARGET_DIR=${CARGO_TARGET_DIR:-$work/target}
# One check at a time: they share the build folder.
exec 9>"$work/.check.lock"; flock 9
log=$(mktemp); trap 'rm -f "$log" "$log".*' EXIT
fail=0
bad() { echo "FAIL  $*"; fail=1; }
ok()  { echo "ok    $*"; }

# Throw away everything built from this repo's own code (not its dependencies). Cargo decides by file dates and
# can reuse a program built from another clone, or from before a change whose files were given old dates.
for pkg in $(cargo metadata --locked --no-deps --format-version 1 2>/dev/null | jq -r '.packages[].name'); do
  cargo clean -q --locked -p "$pkg" 2>/dev/null || bad "could not clean $pkg"
done

# Each test runs in its own process and is judged by that process's exit code, never by what it prints.
# (A test that printed "999 passed" and quit fooled the first version.)
if cargo test --locked --no-run --message-format=json 2>"$log" >"$log.json"; then ok "tests build"; else bad "tests do not build"; grep -E '^error' "$log" | head -5; fi
passed=0; ignored=0
while read -r bin; do
  "$bin" --list --ignored --format terse 2>/dev/null | sed -n 's/: test$//p' | sort >"$log.ign"
  "$bin" --list --format terse 2>/dev/null | sed -n 's/: test$//p' | sort | comm -23 - "$log.ign" >"$log.all"
  if [ -n "$only" ]; then grep -qxF -- "$only" "$log.all" && printf '%s\n' "$only" >"$log.all" || : >"$log.all"; : >"$log.ign"; fi
  export bin
  xargs -r -d '\n' -P "$(nproc)" -I{} sh -c 'if timeout 120 "$bin" --exact "$1" >/dev/null 2>&1; then echo "P $1"; else echo "F $1"; fi' _ {} <"$log.all" >"$log.res"
  passed=$((passed + $(grep -c '^P ' "$log.res"))); ignored=$((ignored + $(wc -l <"$log.ign")))
  if grep -q '^F ' "$log.res"; then bad "failing tests:"; grep '^F ' "$log.res" | head -8; fi
done < <(jq -r 'select(.profile.test==true and .executable!=null) | .executable' "$log.json")
if [ -n "$only" ]; then
  if (( passed >= 1 )) && [ $fail = 0 ]; then ok "$only passed"; elif [ $fail = 0 ]; then bad "no test named $only ran"; fi
  exit $fail
fi
echo "      limits: ${limits#"$here"/}"
if (( passed >= MIN_PASSED )); then ok "$passed passed (at least $MIN_PASSED)"; else bad "$passed passed, need at least $MIN_PASSED"; fi
if (( ignored <= MAX_IGNORED )); then ok "$ignored ignored (at most $MAX_IGNORED)"; else bad "$ignored ignored, at most $MAX_IGNORED"; fi

if warnings=$(cargo clippy --locked --all-targets --message-format=json 2>"$log" | jq -r 'select(.reason=="compiler-message") | .message | select(.level=="warning") | .code.code as $c | [.spans[]? | select(.is_primary)][0] | "\($c) \(.file_name):\(.line_start):\(.column_start)"' | sort -u | grep -c . ; exit "${PIPESTATUS[0]}"); then
  if (( warnings <= MAX_CLIPPY )); then ok "$warnings clippy warnings (at most $MAX_CLIPPY)"; else bad "$warnings clippy warnings, at most $MAX_CLIPPY"; fi
else bad "cargo clippy"; tail -3 "$log"; fi
exit $fail
