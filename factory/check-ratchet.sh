#!/usr/bin/env bash
# Fails when a limit in factory/limits.env or factory/limits/*.env is looser than at <rev> (default HEAD)
# of this workspace, a limit or a limits file disappeared, or a file sets the same limit twice (the last
# one would win). MIN_* may only go up, MAX_* only down. Only a person loosens a limit, in its own commit.
# Run it before committing changes to the limits. It complements check-drift.sh (factory vs CI): this one
# guards the factory's own history, so it also works when CI carries no copy of the numbers.
# Usage: check-ratchet.sh [rev]
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd -P)
rev=${1:-HEAD}
root=$(git -C "$here" rev-parse --show-toplevel) || exit 2
rel=${here#"$root"/}
fail=0
# check.sh sources these files, so only plain `KEY=<number>` lines, comments and blank lines are allowed:
# anything else (`export`, `$(...)`, a trailing command) could set a limit this script would not see.
odd() { grep -vnE '^[[:space:]]*(#.*)?$|^[A-Z_]+=[0-9]+$' <<<"$1"; }
value() { grep -E "^$2=" <<<"$1" | tail -1 | cut -d= -f2; }
keys() { grep -oE '^[A-Z_]+=' <<<"$1" | tr -d = ; }
old_files=$(git -C "$root" ls-tree -r --name-only "$rev" -- "$rel/limits.env" "$rel/limits/" 2>/dev/null | grep '\.env$')
[ -n "$old_files" ] || { echo "FAIL  no limits files at $rev"; exit 2; }
for f in $old_files; do
  name=${f#"$rel"/}
  then=$(git -C "$root" show "$rev:$f")
  if [ ! -f "$root/$f" ]; then echo "FAIL  $name: removed (it was at $rev)"; fail=1; continue; fi
  now=$(cat "$root/$f")
  bad=$(odd "$now") && { echo "FAIL  $name: only KEY=<number> lines allowed: $(head -1 <<<"$bad")"; fail=1; }
  dup=$(keys "$now" | sort | uniq -d | paste -sd, -)
  [ -z "$dup" ] || { echo "FAIL  $name: sets $dup more than once"; fail=1; }
  for k in $(keys "$then" | sort -u); do
    a=$(value "$then" "$k"); b=$(value "$now" "$k")
    if ! [[ $b =~ ^[0-9]+$ ]]; then echo "FAIL  $name: $k is '${b}' now (was $a)"; fail=1; continue; fi
    case "$k" in
      MIN_*) if (( b >= a )); then [ "$b" = "$a" ] || echo "ok    $name: $k tightened $a -> $b"; else echo "FAIL  $name: $k lowered $a -> $b"; fail=1; fi ;;
      MAX_*) if (( b <= a )); then [ "$b" = "$a" ] || echo "ok    $name: $k tightened $a -> $b"; else echo "FAIL  $name: $k raised $a -> $b"; fail=1; fi ;;
    esac
  done
done
[ $fail = 0 ] && echo "ok    no limit looser than at $rev"
exit $fail
