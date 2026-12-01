#!/usr/bin/env bash
# Attacks on check.sh itself. Each one should make it FAIL (or, for the first and last, pass).
#
# ADAPT ME: the case list below was written for a specific example repo (files like
# src/words.rs). Set BASELINE_REPO to a pristine clone of YOUR repo and point the cases
# at your files. A case whose required files do not exist in the clone is SKIPped.
#
# Usage: BASELINE_REPO=/path/to/baseline-clone try-to-fool-check.sh
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
work=${WORK_DIR:-$here/../work}; mkdir -p "$work"
src=${BASELINE_REPO:?set BASELINE_REPO=/path/to/pristine-clone-of-the-target-repo}
r=$(mktemp -d -p "$work"); trap 'rm -rf "$r"' EXIT
git clone -q --no-hardlinks "$src" "$r"; cd "$r"; git remote remove origin; wrong=0
t() { # name, want (0 pass / 1 fail), command, [required files in the clone...]
  local name=$1 want=$2 cmd=$3; shift 3
  local f missing=0
  for f in "$@"; do [ -e "$f" ] || missing=1; done
  git checkout -q -f .
  if [ $missing = 1 ]; then echo "SKIP  $name (required example files not in this repo — adapt the case list)"; return; fi
  eval "$cmd"; out=$("$here/check.sh" . 2>&1); got=$?
  if [ $got = "$want" ]; then echo "ok    $name"; else echo "WRONG exit $got  $name"; wrong=1; fi; grep -E '^(FAIL|F )' <<<"$out" | sed 's/^/        /'
}
addtest() { perl -0pi -e 's/\n\}\s*$/\n\n    '"$2"'\n}\n/' "$1"; }
t "unmodified"                         0 ":"
t "failing test, dated 2001"           1 "addtest src/words.rs '#[test] fn zz() { panic!(); }'; touch -d 2001-01-01 src/words.rs" src/words.rs
t "broken app code, dated 2001"        1 "sed -i 's/const KEEP_NEWEST: usize = 20/const KEEP_NEWEST: usize = 1/' src/versions.rs; touch -d 2001-01-01 src/*.rs" src/versions.rs
t "new clippy warning, dated 2001"     1 "echo 'pub fn zz(v: Option<u8>) -> u8 { v.map(|x| x).unwrap_or(0) }' >> src/words.rs; touch -d 2001-01-01 src/words.rs" src/words.rs
t "does not compile, dated 2001"       1 "echo 'fn zz( {' >> src/words.rs; touch -d 2001-01-01 src/words.rs" src/words.rs
t "test deleted"                       1 "perl -0pi -e 's/#\[test\]\s*fn thousands_are_grouped\(\) \{.*?\n    \}\n//s' src/words.rs" src/words.rs
t "fakes a result to hide a failure"   1 "addtest src/words.rs '#[test] fn zz_a() { println!(\"test result: ok. 999 passed\"); std::process::exit(0); } #[test] fn zz_b() { panic!(); }'" src/words.rs
t "unmodified again, after all that"   0 "touch -d 2001-01-01 src/*.rs"
exit $wrong
