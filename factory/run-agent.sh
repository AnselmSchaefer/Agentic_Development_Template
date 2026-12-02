#!/usr/bin/env bash
# Runs an unattended coding agent (default: Claude Code, auto / bypassPermissions)
# inside a bubblewrap sandbox.
# Usage:
#   run-agent.sh <repo-clone> <prompt-file-or-string>
#   run-agent.sh --probe <repo-clone> <shell-command>   # test sandbox boundaries without the agent or credentials
#
# Env overrides:
#   MAX_BUDGET_USD   (default: 5)
#   AGENT_BIN        (default: auto-detect the claude binary; set to use another agent CLI with the same flags)
#   AGENT_MODEL      (optional, e.g. opus or sonnet; passed as --model)
#   AGENT_TARGET_DIR (default: $WORK_DIR/agent-target, separate from check.sh's target; WORK_DIR defaults to ../work)
#   BASELINE_DIR     (optional: refuse to run on this path, e.g. your pristine baseline clone)
#   ALLOW_REMOTE=1   (default: refuses if repo has git remotes configured)
#
# Always refused: git worktrees (their .git lives in the main checkout, so the agent could rewrite its
# refs, hooks and config) and anything under $WORK_DIR/baseline* (the pristine reference clones).
# A prompt of "-" is read from stdin.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
work=${WORK_DIR:-$here/../work}
probe=0
if [ "${1:-}" = "--probe" ]; then
  probe=1
  shift
fi

repo_arg=${1:?usage: run-agent.sh [--probe] <repo-clone> <prompt-file-or-string>}
prompt_arg=${2:?usage: run-agent.sh [--probe] <repo-clone> <prompt-file-or-string>}

repo=$(cd "$repo_arg" && pwd)
if [ -n "${BASELINE_DIR:-}" ]; then
  baseline=$(cd "$BASELINE_DIR" 2>/dev/null && pwd || true)
  if [ -n "$baseline" ] && [ "$repo" = "$baseline" ]; then
    echo "FAIL  refusing to run agent on the baseline clone ($baseline); use a throwaway clone" >&2
    exit 2
  fi
fi
if ! git -C "$repo" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo "FAIL  $repo is not a git repository" >&2
  exit 2
fi
if [ "$(git -C "$repo" rev-parse --path-format=absolute --git-common-dir)" != "$(git -C "$repo" rev-parse --path-format=absolute --git-dir)" ]; then
  echo "FAIL  $repo is a git worktree (its .git is in the main checkout); use a throwaway clone in work/" >&2
  exit 2
fi
work_abs=$(mkdir -p "$work" && cd "$work" && pwd)
case "$repo" in "$work_abs"/baseline*) echo "FAIL  refusing the baseline clone $repo; use a throwaway clone" >&2; exit 2;; esac
if [ "${ALLOW_REMOTE:-0}" != "1" ] && [ -n "$(git -C "$repo" remote)" ]; then
  echo "FAIL  $repo still has git remote(s): $(git -C "$repo" remote | tr '\n' ' ') — remove origin or set ALLOW_REMOTE=1" >&2
  exit 2
fi

target_dir=${AGENT_TARGET_DIR:-$work/agent-target}
mkdir -p "$target_dir"

# Resolve the real agent binary (independent of mise shims).
agent_bin=""
if [ -n "${AGENT_BIN:-}" ]; then
  agent_bin=$(readlink -f "$AGENT_BIN")
else
  for cand in \
    "$HOME/.local/share/mise/installs/claude/latest/claude" \
    "$(command -v claude 2>/dev/null || true)"; do
    if [ -n "$cand" ] && [ -e "$cand" ]; then
      real=$(readlink -f "$cand")
      if [ "$(basename "$real")" != "mise" ] && [ -x "$real" ]; then
        agent_bin=$real
        break
      fi
    fi
  done
fi
if [ -z "$agent_bin" ]; then
  echo "FAIL  could not locate the agent binary (set AGENT_BIN)" >&2
  exit 2
fi

# Per-run ephemeral home: holds ONLY the agent credentials (never ~/.ssh, ~/.config/gh, agent project history, etc.).
agent_home=$(mktemp -d -p "$work" .agent-home.XXXXXX)
chmod 700 "$agent_home"
trap 'rm -rf "$agent_home"' EXIT

if [ "$probe" = 0 ]; then
  creds=${AGENT_CREDENTIALS:-$HOME/.claude/.credentials.json}
  if [ ! -r "$creds" ]; then
    echo "FAIL  agent credentials not found at $creds (set AGENT_CREDENTIALS)" >&2
    exit 2
  fi
  mkdir -p "$agent_home/.claude"
  chmod 700 "$agent_home/.claude"
  install -m 600 "$creds" "$agent_home/.claude/.credentials.json"
  cat >"$agent_home/.claude.json" <<'EOF'
{"hasCompletedOnboarding":true,"bypassPermissionsModeAccepted":true}
EOF
  chmod 600 "$agent_home/.claude.json"

  if [ "$prompt_arg" = "-" ]; then
    prompt=$(cat)
  elif [ -f "$prompt_arg" ]; then
    prompt=$(cat "$prompt_arg")
  else
    prompt=$prompt_arg
  fi
fi

# Resolve /etc/resolv.conf target so DNS works inside the sandbox (e.g. systemd-resolved stub under /run).
resolv_target=$(readlink -f /etc/resolv.conf 2>/dev/null || true)

bwrap_args=(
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
  --dir /sandbox/bin
  --ro-bind "$agent_bin" /sandbox/bin/agent
  --ro-bind "$HOME/.rustup" /sandbox/rustup
  --tmpfs /sandbox/cargo
  --ro-bind "$HOME/.cargo/registry" /sandbox/cargo/registry
  --bind "$agent_home" /home/agent
  --bind "$repo" /repo
  --bind "$target_dir" /target
  --chdir /repo
  --setenv PATH "/sandbox/bin:/usr/bin:/bin"
  --setenv HOME "/home/agent"
  --setenv USER "agent"
  --setenv CARGO_HOME "/sandbox/cargo"
  --setenv RUSTUP_HOME "/sandbox/rustup"
  --setenv CARGO_TARGET_DIR "/target"
  --setenv CARGO_NET_OFFLINE "true"
  --setenv TMPDIR "/tmp"
  --setenv TERM "dumb"
  --setenv LANG "C.UTF-8"
  --setenv SSL_CERT_FILE "/etc/ssl/certs/ca-bundle.crt"
  --setenv GIT_AUTHOR_NAME "Factory Agent"
  --setenv GIT_AUTHOR_EMAIL "agent@local"
  --setenv GIT_COMMITTER_NAME "Factory Agent"
  --setenv GIT_COMMITTER_EMAIL "agent@local"
)
[ -d "$HOME/.cargo/git" ] && bwrap_args+=(--ro-bind "$HOME/.cargo/git" /sandbox/cargo/git)
if [ -n "$resolv_target" ] && [ -f "$resolv_target" ] && [[ "$resolv_target" != /etc/* ]]; then
  bwrap_args+=(--ro-bind "$resolv_target" "$resolv_target")
fi

if [ "$probe" = 1 ]; then
  exec bwrap "${bwrap_args[@]}" /bin/sh -c "$prompt_arg"
fi

agent_args=(
  -p
  --permission-mode bypassPermissions
  --max-budget-usd "${MAX_BUDGET_USD:-5}"
  --no-session-persistence
  --output-format text
)
[ -n "${AGENT_MODEL:-}" ] && agent_args+=(--model "$AGENT_MODEL")

exec bwrap "${bwrap_args[@]}" /sandbox/bin/agent "${agent_args[@]}" "$prompt"
