# Sourced by gate.sh and check.sh: picks the per-repo file for a repo, for workspaces with several repos.
# pick_for_repo <repo> <dir> <ext> <fallback>
#   Prints <dir>/<name><ext> where <name> is a whole word (or run of words) of the repo's directory name,
#   words split at anything but letters and digits. A worktree resolves to its main checkout, so
#   ~/wt/backend-ISSUE-12, work/agent-backend-12 and acme-backend all find "backend". No match: <fallback>.
#   More than one match: fails, so the caller can refuse (unsure means: hands off).
pick_for_repo() {
  local repo=$1 dir=$2 ext=$3 fallback=$4 common name f n words hits=()
  common=$(git -C "$repo" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || { echo "pick_for_repo: $repo is not a git repo" >&2; return 1; }
  name=$(basename "$(dirname "$common")")
  # A clone in work/ has its own .git, so its directory name counts as well.
  name="$name $(basename "$(cd "$repo" && pwd -P)")"
  words=" ${name//[^A-Za-z0-9]/ } "
  for f in "$dir"/*"$ext"; do
    [ -f "$f" ] || continue
    n=$(basename "$f" "$ext"); n=${n//[^A-Za-z0-9]/ }
    case "$words" in *" $n "*) hits+=("$f");; esac
  done
  case ${#hits[@]} in
    0) printf '%s\n' "$fallback" ;;
    1) printf '%s\n' "${hits[0]}" ;;
    *) echo "pick_for_repo: '$name' matches several files in $dir: ${hits[*]##*/}" >&2; return 1 ;;
  esac
}
