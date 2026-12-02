#!/usr/bin/env bash
# Runs check.sh inside an offline bubblewrap sandbox.
# Usage: sandbox-check.sh <repo>
# Untrusted code (tests, build scripts) runs with:
#   - no network (--unshare-net, CARGO_NET_OFFLINE=true)
#   - no access to $HOME, secrets, factory/ writes, or other repos
#   - repo mounted read-only at /repo; only the target dir and /tmp are writable
# Set WORK_DIR if your scratch layout differs from <workspace>/work.
set -uo pipefail

here=$(cd "$(dirname "$0")" && pwd)
work=${WORK_DIR:-$here/../work}
mkdir -p "$work"
repo=$(cd "${1:?usage: sandbox-check.sh <repo>}" && pwd) || exit 2
# The limits are picked here, on the host: inside the sandbox the repo is just /repo.
source "$here/lib/pick.sh"
limits=${CHECK_LIMITS:-}
[ -n "$limits" ] || limits=$(pick_for_repo "$repo" "$here/limits" .env "$here/limits.env") || exit 2
limits=$(cd "$(dirname "$limits")" && pwd)/$(basename "$limits")
case "$limits" in "$here"/*) ;; *) echo "FAIL  limits file must be inside factory/: $limits"; exit 2;; esac
target_dir=${CARGO_TARGET_DIR:-$work/target}
mkdir -p "$target_dir"

# Serialise checks on the host before entering the sandbox, because the target dir is shared.
exec 9>"$work/.check.lock"
flock 9

bwrap_args=(
  --unshare-net
  --unshare-pid
  --unshare-ipc
  --unshare-uts
  --die-with-parent
  --new-session
  --clearenv
  --ro-bind /usr /usr
  --symlink usr/bin /bin
  --symlink usr/bin /sbin
  --symlink usr/lib /lib
  --symlink usr/lib /lib64
  --ro-bind /etc /etc
  --dev /dev
  --proc /proc
  --tmpfs /tmp
  --tmpfs /sandbox/home
  --ro-bind "$HOME/.rustup" /sandbox/rustup
  --tmpfs /sandbox/cargo
  --ro-bind "$HOME/.cargo/registry" /sandbox/cargo/registry
  --ro-bind "$here" /factory
  --tmpfs /work
  --bind "$target_dir" /work/target
  --ro-bind "$repo" /repo
  --chdir /repo
  --setenv PATH "/usr/bin:/bin"
  --setenv HOME "/sandbox/home"
  --setenv USER "sandbox"
  --setenv CARGO_HOME "/sandbox/cargo"
  --setenv RUSTUP_HOME "/sandbox/rustup"
  --setenv CARGO_TARGET_DIR "/work/target"
  --setenv CARGO_NET_OFFLINE "true"
  --setenv TMPDIR "/tmp"
  --setenv TERM "dumb"
  --setenv LANG "C.UTF-8"
  --setenv CHECK_LIMITS "/factory/${limits#"$here"/}"
)
[ -n "${CHECK_ONLY_TEST:-}" ] && bwrap_args+=(--setenv CHECK_ONLY_TEST "$CHECK_ONLY_TEST")
[ -d "$HOME/.cargo/git" ] && bwrap_args+=(--ro-bind "$HOME/.cargo/git" /sandbox/cargo/git)

exec bwrap "${bwrap_args[@]}" /factory/check.sh /repo
