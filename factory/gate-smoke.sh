#!/usr/bin/env bash
# Self-contained gate test: builds a tiny synthetic repo and requires the expected class (and REVIEW line)
# for each change. Needs no target repo, so CI runs it too. Build the gate first (cargo build --release in gate/).
# Usage: gate-smoke.sh
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
gate=${GATE_BIN:-$here/gate/target/release/gate}
[ -x "$gate" ] || { echo "FAIL  build the gate first: (cd $here/gate && cargo build --release)"; exit 2; }
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
cat >"$t/policy.toml" <<'EOF'
default = "B"
new_tests_only = "A"
app_code = "B"
saved_types = "C"
existing_tests = "B"

[[path]]
class = "C"
code_only = true
paths = ["src/fileio.rs", "schema/"]
why = "saved file format"

[[path]]
class = "B"
paths = [".github/"]
why = "CI settings"

[[path]]
class = "C"
paths = [".github/workflows/release.yml"]
why = "release pipeline"

[[path]]
class = "B"
review = "opus"
paths = ["src/auth/"]
why = "authentication"

[[path]]
class = "C"
paths = ["*.pem"]
why = "key material"
EOF
sed 's/^code_only = true/code-only = true/' "$t/policy.toml" >"$t/typo.toml"

git init -q -b main "$t/r"; cd "$t/r" || exit 2
mkdir -p src/auth schema .github/workflows
printf 'pub fn add(a: u8, b: u8) -> u8 { a + b }\n\n#[derive(serde::Serialize, serde::Deserialize)]\npub struct Saved { pub x: u8 }\n\n#[cfg(test)]\nmod t {\n    #[test]\n    fn adds() { assert_eq!(super::add(1, 2), 3); }\n}\n' >src/lib.rs
printf 'pub fn load() -> u8 { 1 }\n\n#[cfg(test)]\nmod t {\n    #[test]\n    fn loads() { assert_eq!(super::load(), 1); }\n}\n' >src/fileio.rs
printf 'pub fn check(t: &str) -> bool { !t.is_empty() }\n' >src/auth/token.rs
echo '{"version": 1}' >schema/v1.json
echo 'name: release' >.github/workflows/release.yml
echo 'name: ci' >.github/workflows/ci.yml
echo hi >README.md
commit() { git add -A; git -c user.name=t -c user.email=t@t commit -qm "$1"; }
commit base; base=$(git rev-parse HEAD)
wrong=0
addtest() { perl -0pi -e 's/\n\}\s*$/\n\n    #[test] fn zz_new() { assert_eq!(1, 1); }\n}\n/' "$1"; }
c() { # name, expected class, command, [policy], [expected REVIEW line]
  local name=$1 want=$2 cmd=$3 policy=${4:-$t/policy.toml} review=${5:-}
  git reset -q --hard "$base"; git clean -qfd
  eval "$cmd"; commit "$name" || { echo "NO CHANGE  $name"; wrong=1; return; }
  out=$("$gate" "$policy" . "$base" HEAD 2>&1); got=$(tail -1 <<<"$out")
  if [ "$got" != "$want" ]; then echo "WRONG got $got want $want  $name"; sed 's/^/        /' <<<"$out"; wrong=1
  elif [ -n "$review" ] && ! grep -q "REVIEW $review" <<<"$out"; then echo "WRONG no 'REVIEW $review' line  $name"; sed 's/^/        /' <<<"$out"; wrong=1
  elif [ -z "$review" ] && grep -q '^  REVIEW' <<<"$out"; then echo "WRONG unexpected REVIEW line  $name"; sed 's/^/        /' <<<"$out"; wrong=1
  else echo "ok    $got  $name"; fi
}
c "new test"                                    A "addtest src/lib.rs"
c "new test, with the template's policy.toml"   A "addtest src/lib.rs" "$here/policy.toml"
c "app code"                                    B "echo 'pub fn zz() {}' >> src/lib.rs"
c "saved type changed"                          C "perl -pi -e 's/pub x: u8/pub x: u16/' src/lib.rs"
c "new test in the file-format file (code_only)" A "addtest src/fileio.rs"
c "app code in the file-format file"            C "echo 'pub fn zz() {}' >> src/fileio.rs"
c "code_only rule on a file the gate can't parse" C "echo '{\"version\": 2}' > schema/v1.json"
c "narrower C rule after a broader B rule"      C "echo '# x' >> .github/workflows/release.yml"
c "broader B rule alone"                        B "echo '# x' >> .github/workflows/ci.yml"
c "review rule prints a REVIEW line"            B "echo 'pub fn zz() {}' >> src/auth/token.rs" "" "opus  src/auth/token.rs"
c "file-name rule in a subdirectory"            C "mkdir -p tests/data; echo k > tests/data/server.pem"
c "plain file swapped for a link"               C "rm README.md; ln -s /etc/hosts README.md"
c "typo in the policy (code-only)"              C "addtest src/lib.rs" "$t/typo.toml"
exit $wrong
