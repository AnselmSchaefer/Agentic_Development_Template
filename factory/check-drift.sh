#!/usr/bin/env bash
# Fails when the limits in limits.env and the ones CI uses are not the same.
# Usage: check-drift.sh [ci.yml]   (without a file: the one on the target repo's main branch)
# Set CHECK_REPO=owner/name to the repo whose CI is compared when no file is given.
# CHECK_LIMITS=factory/limits/<name>.env compares a per-repo limits file instead of limits.env.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
limits=${CHECK_LIMITS:-$here/limits.env}
if [ $# -ge 1 ]; then ci=$(cat "$1") || exit 2
else
  repo=${CHECK_REPO:?set CHECK_REPO=owner/name (or pass a ci.yml file)}
  ci=$(gh api -H 'Accept: application/vnd.github.raw' "repos/$repo/contents/.github/workflows/ci.yml?ref=main") || { echo "FAIL  could not read ci.yml from GitHub ($repo)"; exit 1; }
fi
fail=0
for name in MIN_PASSED MAX_IGNORED MAX_CLIPPY; do
  want=$(sed -n "s/^$name=//p" "$limits")
  # Every place that sets it counts: a second one further down would override the first.
  got=$(grep -oE "\b$name\b['\"]?[[:space:]]*[:=][[:space:]]*['\"]?[0-9]+" <<<"$ci" | grep -oE '[0-9]+$' | paste -sd, -)
  if [ -n "$want" ] && [ "$got" = "$want" ]; then echo "ok    $name is $want in both"
  else echo "FAIL  $name: limits file has '${want}', ci.yml has '${got}'"; fail=1; fi
done
exit $fail
