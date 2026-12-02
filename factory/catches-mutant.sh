#!/usr/bin/env bash
# Does one test pass on the real code and fail on a mutant?
# Usage: catches-mutant.sh <repo> <mutant.patch> <test>
#   <mutant.patch>: a patch (git diff format, applied with patch -p1) that breaks the code under test,
#                   e.g. made with `git diff > work/mutant.patch` after editing one line by hand
#   <test>:         the exact test name as `cargo test -- --list` prints it, e.g. words::tests::thousands
# Both runs go through sandbox-check.sh with CHECK_ONLY_TEST, each on a throwaway copy of the working
# tree, so neither the real code nor the mutant runs outside the sandbox. Works for any change a patch can
# express (no cargo-mutants needed, no guessing which generated mutant a name means).
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
work=${WORK_DIR:-$here/../work}; mkdir -p "$work"; work=$(cd "$work" && pwd -P)
repo=$(cd "${1:?usage: catches-mutant.sh <repo> <mutant.patch> <test>}" && pwd -P) || exit 2
patch=$(cd "$(dirname "${2:?}")" && pwd -P)/$(basename "$2"); [ -f "$patch" ] || { echo "FAIL  no patch file $2"; exit 2; }
test=${3:?}
m=$work/mutant-$$; trap 'rm -rf "$m"' EXIT
cp -a "$repo/." "$m/"
run() { CHECK_ONLY_TEST=$test "$here/sandbox-check.sh" "$m" | sed 's/^/   /'; return "${PIPESTATUS[0]}"; }
echo "== real code"
if run; then echo "ok    passes on the real code"; else echo "FAIL  fails on the real code"; exit 1; fi
(cd "$m" && patch -s -p1 <"$patch") || { echo "FAIL  the mutant patch does not apply"; exit 1; }
echo "== mutant"
if run; then echo "FAIL  passes on the mutant too: not caught"; exit 1; else echo "ok    fails on the mutant: caught"; fi
