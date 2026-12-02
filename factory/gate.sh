#!/usr/bin/env bash
# Runs the gate with the right policy for a repo.
# Usage: gate.sh <repo or worktree> <base> <head>      e.g. gate.sh work/issue-12 origin/main HEAD
# Policy: GATE_POLICY if set; else factory/policies/<name>.toml whose <name> is part of the repo's name
# (one workspace, several repos); else factory/policy.toml. Prints one line per finding, REVIEW lines for
# files a strong model must review, and the class (A/B/C) on the last line. Unsure means C.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source "$here/lib/pick.sh"
repo=${1:?usage: gate.sh <repo> <base> <head>}; base=${2:?}; head=${3:?}
policy=${GATE_POLICY:-}
[ -n "$policy" ] || policy=$(pick_for_repo "$repo" "$here/policies" .toml "$here/policy.toml") || { echo C; exit 1; }
gate=$here/gate/target/release/gate
[ -x "$gate" ] || { echo "gate.sh: build the gate first: (cd $here/gate && cargo build --release)" >&2; echo C; exit 1; }
echo "  policy: ${policy#"$here"/}"
exec "$gate" "$policy" "$repo" "$base" "$head"
