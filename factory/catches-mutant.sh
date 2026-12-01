#!/usr/bin/env bash
# Does a test pass on the real code and fail on one mutant?
# cargo-mutants 27.1 runs "delete field" mutants whatever -F says, so the verdict is read for the one mutant by name.
# Usage: catches-mutant.sh <repo> <file> <mutant (regex)> <test name>      Runs the repo's code: no sandbox yet.
# Set WORK_DIR if your scratch layout differs from <workspace>/work.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
work=${WORK_DIR:-$here/../work}; mkdir -p "$work"
cd "${1:?}" || exit 2; file=${2:?} mutant=${3:?} test=${4:?}
out=$work/mutant-check; rm -rf "$out"; mkdir -p "$out/tmp"; trap 'rm -rf "$out/tmp"' EXIT
export CARGO_TARGET_DIR=$work/mutant-target
name=$(cargo mutants --list -f "$file" -F "$mutant" 2>/dev/null | grep -E -- "$mutant"); n=$(grep -c . <<<"$name")
[ "$n" = 1 ] || { echo "FAIL  $n mutants match, need exactly 1"; exit 1; }
for p in $(cargo metadata --locked --no-deps --format-version 1 | jq -r '.packages[].name'); do cargo clean -q -p "$p"; done
cargo test --locked "$test" >"$out/real.log" 2>&1; real=$?
ran=$(awk '/^test result:/ {n+=$4+$6} END {print n+0}' "$out/real.log")
[ "$ran" = 1 ] || { echo "FAIL  $ran tests match '$test', need exactly 1"; grep -E '^error' -A4 "$out/real.log" | head -12; exit 1; }
[ $real = 0 ] && echo "ok    passes on the real code" || { echo "FAIL  fails on the real code"; grep -A3 panicked "$out/real.log"; exit 1; }
unset CARGO_TARGET_DIR
TMPDIR=$out/tmp cargo mutants -f "$file" -F "$mutant" -j 1 --timeout 120 -o "$out" -- --locked "$test" >"$out/mutant.log" 2>&1; code=$?
said() { grep -qxF -- "$name" "$out/mutants.out/$1.txt" 2>/dev/null; }
if said caught; then echo "ok    fails on the mutant: caught"
elif said missed; then echo "FAIL  passes on the mutant too: not caught"; exit 1
elif said timeout; then echo "FAIL  timed out: don't know"; exit 1
else echo "FAIL  cargo mutants gave no verdict (exit $code)"; tail -5 "$out/mutant.log"; exit 1; fi
