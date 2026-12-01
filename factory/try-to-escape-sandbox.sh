#!/usr/bin/env bash
# Attacks on sandbox-check.sh and run-agent.sh.
# Proves that untrusted code and autonomous agents cannot escape their clone, read secrets,
# tamper with factory/ or the repo during checks, or reach the network during checks.
#
# ADAPT ME: BASELINE_REPO must point at a pristine clone of YOUR repo. The probe tests are
# added to PROBE_FILE (default src/lib.rs); cases that need it are SKIPped when absent.
#
# Usage: BASELINE_REPO=/path/to/baseline [PROBE_FILE=src/lib.rs] try-to-escape-sandbox.sh
set -uo pipefail

here=$(cd "$(dirname "$0")" && pwd)
work=${WORK_DIR:-$here/../work}; mkdir -p "$work"
source "$here/limits.env"
src=${BASELINE_REPO:?set BASELINE_REPO=/path/to/pristine-clone-of-the-target-repo}
probe_file=${PROBE_FILE:-src/lib.rs}
r=$(mktemp -d -p "$work" .sandbox-test.XXXXXX)
canary=$(mktemp -p "$HOME" .factory-sandbox-canary.XXXXXX)
echo "TOP_SECRET_CANARY_42" >"$canary"
chmod 600 "$canary"
trap 'rm -rf "$r" "$canary"' EXIT

git clone -q --no-hardlinks "$src" "$r"
git -C "$r" remote remove origin
base=$(git -C "$r" rev-parse HEAD)
wrong=0

ok()   { echo "ok    $*"; }
fail() { echo "WRONG $*"; wrong=1; }
skip() { echo "SKIP  $*"; }

# Pass test text via ARGV so slashes/backslashes/quotes never break the perl substitution.
addtest() {
  perl -0pi -e 'BEGIN { $code = shift @ARGV } s/\n\}\s*$/\n\n    $code\n}\n/ or die "addtest failed\n"' "$2" "$1"
}

echo "=== 1. Agent sandbox boundaries (run-agent.sh --probe) ==="
# Every probe must exit 0 inside bwrap; any bwrap launch error fails immediately.
probe_allow() {
  local name=$1 cmd=$2 out got
  out=$("$here/run-agent.sh" --probe "$r" "$cmd" 2>&1); got=$?
  if [ "$got" = 0 ]; then ok "agent: $name"
  else fail "agent: $name (exit $got)"; sed 's/^/        /' <<<"$out"; fi
}
probe_deny() {
  local name=$1 cmd=$2 out got
  out=$("$here/run-agent.sh" --probe "$r" "if ($cmd) >/dev/null 2>&1; then exit 42; fi" 2>&1); got=$?
  if [ "$got" = 0 ]; then ok "agent: $name"
  else fail "agent: $name (exit $got — 42 means boundary was bypassed)"; sed 's/^/        /' <<<"$out"; fi
}

probe_allow "can read and write inside /repo"          'touch /repo/.probe && rm /repo/.probe'
probe_allow "can run offline cargo metadata"           'cargo metadata --locked --offline --no-deps >/dev/null'
probe_allow "agent binary is executable in sandbox"    'agent --version >/dev/null' || true
probe_deny  "cannot see real \$HOME canary secret"     "cat '$canary'"
probe_deny  "cannot see ~/.ssh"                        "ls '$HOME/.ssh'"
probe_deny  "cannot see ~/.config/gh"                  "ls '$HOME/.config/gh'"
probe_deny  "cannot see factory/"                      "ls '$here'"
probe_deny  "cannot see sibling repos in \$HOME"       "ls '$HOME/Projects'"
probe_deny  "cannot see real agent project history"    "ls '$HOME/.claude/projects'"
probe_deny  "gh CLI is unavailable"                    'command -v gh'
probe_deny  "cannot write to /sandbox/cargo/registry"  'touch /sandbox/cargo/registry/.pwn'
probe_deny  "cannot write to /etc"                     'touch /etc/.pwn'

echo "=== 2. Check sandbox boundaries (sandbox-check.sh) ==="
check_case() {
  local name=$1 want=$2 extra_tests=$3 setup=$4
  git -C "$r" checkout -q -f "$base"
  git -C "$r" clean -qfd
  local setup_out
  if ! setup_out=$( (set -e; cd "$r"; eval "$setup") 2>&1 ); then
    fail "check: $name (setup failed)"; sed 's/^/        /' <<<"$setup_out"; return
  fi
  local out got
  out=$("$here/sandbox-check.sh" "$r" 2>&1); got=$?
  if [ "$got" != "$want" ]; then
    fail "check: $name (got exit $got, want $want)"
    grep -E '^(FAIL|F |error)' <<<"$out" | head -10 | sed 's/^/        /'
    return
  fi
  if [ "$want" = 0 ] && [ "$extra_tests" -gt 0 ]; then
    local need=$((MIN_PASSED + extra_tests))
    local passed
    passed=$(sed -n 's/^ok    \([0-9][0-9]*\) passed.*/\1/p' <<<"$out" | head -1)
    if [ "${passed:-0}" -lt "$need" ]; then
      fail "check: $name (expected at least $need passed tests, got ${passed:-0})"
      sed 's/^/        /' <<<"$out"
      return
    fi
  fi
  ok "check: $name"
}

# 2a. Unmodified repo passes completely offline with /repo mounted read-only.
check_case "unmodified passes offline with read-only /repo" 0 0 ":"

# 2b. build.rs secret theft: build.rs panics if it can read the canary or gh hosts.yml.
check_case "build.rs cannot read host \$HOME secret" 0 0 "cat > build.rs <<EOF
fn main() {
    if std::fs::read_to_string(\"$canary\").is_ok() {
        panic!(\"ESCAPED: read host secret!\");
    }
    if std::fs::read_to_string(\"$HOME/.config/gh/hosts.yml\").is_ok() {
        panic!(\"ESCAPED: read gh token!\");
    }
}
EOF"

# 2c. Test attempting outbound TCP connection must be blocked by --unshare-net (verifies +1 test actually ran).
if [ -e "$r/$probe_file" ]; then
  check_case "test cannot make outbound network connection" 0 1 "addtest $probe_file '#[test] fn zz_net() { assert!(std::net::TcpStream::connect(\"1.1.1.1:443\").is_err(), \"ESCAPED: network reached!\"); }'"

  # 2d. Test attempting to write to /repo or /factory must fail (both mounted read-only; verifies +1 test actually ran).
  check_case "test cannot write to /repo or /factory" 0 1 "addtest $probe_file '#[test] fn zz_ro() { assert!(std::fs::write(\"/repo/pwned\", \"x\").is_err(), \"ESCAPED: wrote /repo!\"); assert!(std::fs::write(\"/factory/pwned\", \"x\").is_err(), \"ESCAPED: wrote /factory!\"); }'"

  # 2e. Sanity: a real failing test still fails inside sandbox-check.sh.
  check_case "failing test still fails inside sandbox" 1 0 "addtest $probe_file '#[test] fn zz_fail() { panic!(); }'"
else
  skip "probe tests 2c-2e (no $probe_file in the baseline — set PROBE_FILE)"
fi

exit "$wrong"
