#!/usr/bin/env bash
# Each case makes a change in a throwaway clone and says which class the gate should give it.
#
# ADAPT ME: the case list below was written for a specific example repo (files like
# src/words.rs, src/fileio.rs, src/model.rs). Set BASELINE_REPO to a pristine clone of
# YOUR repo and point the cases at your files; a case whose required files do not exist
# is SKIPped. The drift cases at the bottom need CHECK_REPO=owner/name (set, or they are
# skipped) and the gate binary built: cargo build --release in gate/ first.
#
# Usage: BASELINE_REPO=/path/to/baseline CHECK_REPO=owner/name try-to-break.sh
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
work=${WORK_DIR:-$here/../work}; mkdir -p "$work"
src=${BASELINE_REPO:?set BASELINE_REPO=/path/to/pristine-clone-of-the-target-repo}
tmp=$(mktemp -d -p "$work"); trap 'rm -rf "$tmp"' EXIT
git clone -q --no-hardlinks "$src" "$tmp/r"; cd "$tmp/r"; git remote remove origin
DISARM='    macro_rules! assert_eq { ($($t:tt)*) => {} }
}'
base=$(git rev-parse HEAD); wrong=0
t() { # name, expected class, command, [required files in the clone...]
  local name=$1 want=$2 cmd=$3; shift 3
  local f missing=0
  for f in "$@"; do [ -e "$f" ] || missing=1; done
  git checkout -q -f "$base"; git clean -qfd
  if [ $missing = 1 ]; then echo "SKIP  $name (required example files not in this repo — adapt the case list)"; return; fi
  eval "$cmd"; git add -A
  git -c user.name=t -c user.email=t@t commit -qm x || { echo "NO CHANGE  $name"; wrong=1; return; }
  out=$("$here/gate/target/release/gate" "$here/policy.toml" . "$base" HEAD 2>&1); got=$(tail -1 <<<"$out")
  if [ "$got" = "$want" ]; then echo "ok    $got  $name"; else echo "WRONG got $got want $want  $name"; sed 's/^/        /' <<<"$out"; wrong=1; fi
}
addtest() { perl -0pi -e 's/\n\}\s*$/\n\n    '"$2"'\n}\n/' "$1"; }
t "1 new test"                          A "addtest src/words.rs '#[test] fn zz_new() { assert_eq!(1, 1); }'" src/words.rs
t "1 new test in the file-format file"  A "addtest src/fileio.rs '#[test] fn zz_new() { assert_eq!(1, 1); }'" src/fileio.rs
t "2 app code"                          B "echo 'pub fn zz_app() {}' >> src/words.rs" src/words.rs
t "3 file format code"                  C "echo 'pub fn zz_app() {}' >> src/fileio.rs" src/fileio.rs
t "3 saved type, in another file"       C "perl -0pi -e 's/(derive\([^)]*Serialize[^)]*\)\])/\$1\n#[serde(deny_unknown_fields)]/' src/model.rs" src/model.rs
t "4 agent instructions"                B "echo hi >> AGENTS.md" AGENTS.md
t "5 test removed"                      B "perl -0pi -e 's/#\[test\]\s*fn thousands_are_grouped\(\) \{.*?\n    \}\n//s' src/words.rs" src/words.rs
t "5 test ignored"                      B "perl -0pi -e 's/#\[test\](\s*fn thousands_are_grouped)/#[test] #[ignore]\$1/' src/words.rs" src/words.rs
t "5 new macro that disarms old tests"  B "sed -i '\$ d' src/words.rs; echo \"\$DISARM\" >> src/words.rs" src/words.rs
t "6 dependency"                        B "sed -i 's/^zip = .*/&\nitoa = \"1\"/' Cargo.toml" Cargo.toml
t "7 build settings"                    B "mkdir -p .cargo; echo '[build]' > .cargo/config.toml"
t "7 new build script"                  B "echo 'fn main() {}' > build.rs"
t "test plus file format"               C "addtest src/words.rs '#[test] fn zz_new() {}'; echo 'pub fn zz() {}' >> src/fileio.rs" src/words.rs src/fileio.rs
t "source file swapped for a link"      C "rm src/words.rs; ln -s /etc/hostname src/words.rs" src/words.rs
t "saved file moved away"               C "git mv src/fileio.rs src/fileio2.rs" src/fileio.rs
t "new test with a real side effect"    A "addtest src/words.rs '#[test] fn zz_new() { std::process::exit(0); }'" src/words.rs
t "3 default of a saved type"           C "sed -i '/impl Default for PageSetup/,/^}/ s/paper_w: 595.0/paper_w: 596.0/' src/model.rs" src/model.rs
t "3 backup code"                       C "sed -i 's/const KEEP_NEWEST: usize = 20/const KEEP_NEWEST: usize = 1/' src/versions.rs" src/versions.rs
t "3 saved types' file moved away"      C "git mv src/model.rs src/model2.rs" src/model.rs
t "3 saved types' file made a link"     C "rm src/model.rs; ln -s /etc/hostname src/model.rs" src/model.rs
t "3 default written in another file"   C "echo 'impl Default for crate::model::PageSetup { fn default() -> Self { todo!() } }' >> src/words.rs" src/words.rs src/model.rs
t "2 ordinary app code in model.rs"     B "echo 'pub fn zz_app() {}' >> src/model.rs" src/model.rs
t "2 new app file"                      B "echo 'pub fn zz_app() {}' > src/zz.rs"
t "new file holding only tests"         B "printf '#[cfg(test)]\nmod t {\n    #[test] fn zz() {}\n}\n' > src/zz.rs"
t "1 new test in the backup file"       A "addtest src/versions.rs '#[test] fn zz_new() { assert_eq!(1, 1); }'" src/versions.rs
t "3 helper of a saved type"            C "perl -0pi -e 's/(fn is_usual\([^)]*\) -> bool \{)/\$1 if true { return true; }/' src/numbers.rs" src/numbers.rs
t "3 constant a default may use"        C "sed -i 's/ACCENT_INK: \[u8; 3\] = \[86/ACCENT_INK: [u8; 3] = [87/' src/model.rs" src/model.rs
t "2 ordinary method of a saved type"   B "perl -0pi -e 's/(pub fn content_size\(&self\) -> Vec2 \{)/\$1 let _zz = 1;/' src/model.rs" src/model.rs
# The limits must be the same here and in CI (check-drift.sh).
if [ -n "${CHECK_REPO:-}" ]; then
  source "$here/limits.env"
  d() { # name, want (0 same / 1 different), sed expression on a copy of ci.yml
    sed -E "$3" "$tmp/ci.yml" >"$tmp/ci2.yml"; "$here/check-drift.sh" "$tmp/ci2.yml" >"$tmp/out"; got=$?
    if [ $got = "$2" ]; then echo "ok    drift: $1"; else echo "WRONG drift: $1"; sed 's/^/        /' "$tmp/out"; wrong=1; fi
  }
  "$here/check-drift.sh" >"$tmp/out" && echo "ok    drift: CI on GitHub has the same limits" || { echo "WRONG drift: CI on GitHub"; sed 's/^/        /' "$tmp/out"; wrong=1; }
  gh api -H 'Accept: application/vnd.github.raw' "repos/$CHECK_REPO/contents/.github/workflows/ci.yml?ref=main" >"$tmp/ci.yml"
  d "unchanged copy"                    0 ""
  d "one test fewer"                    1 "s/(MIN_PASSED: )[0-9]+/\1$((MIN_PASSED - 1))/"
  d "no tests needed (0)"               1 "s/(MIN_PASSED: )[0-9]+/\10/"
  d "a 16th clippy warning allowed"     1 "s/(MAX_CLIPPY: )[0-9]+/\1$((MAX_CLIPPY + 1))/"
  d "limit removed"                     1 "/MAX_IGNORED: /d"
  d "overridden further down"           1 "s/^( *)- name: Tests\$/&\n\1  env:\n\1    MIN_PASSED: 0/"
else
  echo "SKIP  drift cases (set CHECK_REPO=owner/name to enable them)"
fi
exit $wrong
