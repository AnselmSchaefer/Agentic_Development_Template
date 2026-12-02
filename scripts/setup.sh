#!/usr/bin/env bash
# Scaffolds a new agentic-development workspace from this template.
#
# Usage: scripts/setup.sh <target-repo-clone> [--force]
#
# What it does:
#   1. copies in-repo/ (AGENTS.md, ARCHITECTURE.md, .github/) into the target clone
#      (existing files are kept unless --force is given)
#   2. creates work/ scratch space in this workspace
#   3. seeds work/verdicts.jsonl from factory/verdicts.jsonl.example if absent
#   4. prints the remaining manual steps (they need your project's real numbers)
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
force=0
[ "${2:-}" = "--force" ] && force=1
target=${1:?usage: setup.sh <target-repo-clone> [--force]}
target=$(cd "$target" && pwd)
git -C "$target" rev-parse --is-inside-work-tree >/dev/null || { echo "FAIL  $target is not a git repo"; exit 2; }

copy() { # src dst
  if [ -e "$target/$2" ] && [ "$force" != 1 ]; then
    echo "keep  $2 (exists; --force to overwrite)"
  else
    mkdir -p "$target/$(dirname "$2")"
    cp "$here/$1" "$target/$2"
    echo "copy  $2"
  fi
}
copy in-repo/AGENTS.md AGENTS.md
copy in-repo/ARCHITECTURE.md ARCHITECTURE.md
copy in-repo/.github/PULL_REQUEST_TEMPLATE.md .github/PULL_REQUEST_TEMPLATE.md
for t in in-repo/.github/ISSUE_TEMPLATE/*.md; do copy "$t" ".github/ISSUE_TEMPLATE/$(basename "$t")"; done
copy in-repo/.github/workflows/ci.yml .github/workflows/ci.yml

mkdir -p "$here/work"
[ -f "$here/work/verdicts.jsonl" ] || cp "$here/factory/verdicts.jsonl.example" "$here/work/verdicts.jsonl"

echo
echo "Next steps (manual — they need your project's real values):"
echo "  1. Edit $target/AGENTS.md and ARCHITECTURE.md: real commands, rules, style."
echo "  2. Edit factory/policy.toml: point the class-C [[path]] rules at your saved"
echo "     file format / versions files; adjust classes 4/6/7 to your layout."
echo "  3. Set factory/limits.env to your repo's current counts, and the SAME numbers"
echo "     in $target/.github/workflows/ci.yml (env: MIN_PASSED/MAX_IGNORED/MAX_CLIPPY)."
echo "  4. Build the gate:  (cd factory/gate && cargo build --release)"
echo "  5. Pristine baseline for the self-tests:"
echo "       git clone <target> $here/work/baseline"
echo "     then: BASELINE_REPO=$here/work/baseline CHECK_REPO=<owner/name> factory/try-to-break.sh"
echo "  6. Per issue: clone into work/, remove origin, run factory/run-agent.sh,"
echo "     then the gate and factory/sandbox-check.sh; merge per the class."
echo "  7. Items that span several repos (docs/08-routing-and-orchestration.md):"
echo "       copy workspace/AGENTS.md, CLAUDE.md, ROUTING.md, CONTRACTS.md to this workspace's root,"
echo "       workspace/shared-CLAUDE.md to the parent folder as CLAUDE.md, and add one"
echo "       factory/policies/<repo>.toml and factory/limits/<repo>.env per repo."
echo "See docs/07-rollout-phases.md."
