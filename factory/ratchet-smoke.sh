#!/usr/bin/env bash
# Self-contained test of check-ratchet.sh: copies factory/ into a scratch git repo, changes the limits
# and requires the expected exit for each case. Needs no target repo, so CI runs it too.
# Usage: ratchet-smoke.sh
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
mkdir "$t/w"; cp -R "$here" "$t/w/factory"; cd "$t/w" || exit 2
rm -rf factory/gate/target factory/limits/*.env
printf 'MIN_PASSED=10\nMAX_IGNORED=1\nMAX_CLIPPY=2\n' >factory/limits.env
printf 'MIN_PASSED=5\nMAX_IGNORED=0\nMAX_CLIPPY=3\n' >factory/limits/web.env
git init -q; git add -A; git -c user.name=t -c user.email=t@t commit -qm base
wrong=0
r() { # name, expected exit, command
  git checkout -q -f HEAD; git clean -qfd
  eval "$3"; out=$(factory/check-ratchet.sh 2>&1); got=$?
  if [ "$got" = "$2" ]; then echo "ok    exit $got  $1"; else echo "WRONG exit $got want $2  $1"; sed 's/^/        /' <<<"$out"; wrong=1; fi
}
r "unchanged"                      0 ":"
r "MIN raised, MAX lowered"        0 "printf 'MIN_PASSED=11\nMAX_IGNORED=0\nMAX_CLIPPY=2\n' >factory/limits.env"
r "comment and blank line"         0 "printf '# note\n\nMIN_PASSED=10\nMAX_IGNORED=1\nMAX_CLIPPY=2\n' >factory/limits.env"
r "MIN lowered"                    1 "perl -pi -e 's/MIN_PASSED=10/MIN_PASSED=9/' factory/limits.env"
r "MAX raised in a per-repo file"  1 "perl -pi -e 's/MAX_CLIPPY=3/MAX_CLIPPY=4/' factory/limits/web.env"
r "limit removed"                  1 "perl -ni -e 'print unless /MAX_IGNORED/' factory/limits.env"
r "per-repo file removed"          1 "rm factory/limits/web.env"
r "set twice, the last one looser" 1 "echo MIN_PASSED=0 >>factory/limits.env"
r "export line"                    1 "echo 'export MIN_PASSED=0' >>factory/limits.env"
r "command substitution"           1 "echo 'MIN_PASSED=\$(echo 0)' >>factory/limits.env"
exit $wrong
