# 04 — Sandboxing: contain the blast radius

Two bubblewrap sandboxes, both in `factory/`:

## sandbox-check.sh — untrusted code runs here

`check.sh` inside `bwrap` with:

- `--unshare-net` + `CARGO_NET_OFFLINE=true` — no network, no crates.io, nothing
- repo mounted **read-only** at `/repo`; only the cargo target dir and `/tmp` writable
- fresh empty `$HOME` (`/sandbox/home`), so no `~/.ssh`, `~/.config/gh`, tokens, or other
  projects are visible
- `factory/` mounted read-only at `/factory` — the check cannot be tampered with from
  inside
- cargo registry (read-only) and rustup are bind-mounted so builds work offline

A build script that tries to read a host secret panics and fails the check; a test that
tries an outbound TCP connection fails; a test that tries to write `/repo` or `/factory`
fails. `try-to-escape-sandbox.sh` replays exactly these probes (plus the agent-sandbox
probes below) against a clone and requires every boundary to hold. It plants a canary
secret in `$HOME` and verifies neither build scripts nor tests can read it.

## run-agent.sh — the agent runs here

An unattended agent (Claude Code by default: `claude -p --permission-mode
bypassPermissions --max-budget-usd N --no-session-persistence`) inside `bwrap` with:

- the same network/host isolation, but **without** `--unshare-net` only if you opt in —
  by default the agent has **no network** (`CARGO_NET_OFFLINE=true`) and works fully
  offline against the vendored registry
- only the agent binary, the repo (`/repo`, writable), the target dir, and an ephemeral
  `/home/agent` containing **only** the copied credentials file — never your real
  `~/.ssh`, `~/.config/gh`, or agent history
- `GIT_AUTHOR_*` pinned to a distinct identity (`Factory Agent <agent@local>`), so agent
  commits are recognisable
- refuses to run on a repo that still has git remotes (remove `origin` in the throwaway
  clone, or set `ALLOW_REMOTE=1` knowingly), refuses anything under `work/baseline*` and
  optionally another path (`BASELINE_DIR`), so the pristine reference can't be mutated by
  accident, and refuses **git worktrees**: a worktree's `.git` is a pointer into the main
  checkout, so an agent in it could rewrite that checkout's refs, hooks and config
- `--probe <clone> <shell-command>` runs a shell command in the same sandbox without any
  agent or credentials — used by `try-to-escape-sandbox.sh` to prove boundaries:
  cannot read `$HOME` canaries, `~/.ssh`, `~/.config/gh`, `factory/`, sibling repos;
  `gh` is not on PATH; cannot write `/etc` or the cargo registry

## Rules of thumb

- Untrusted code (PRs from strangers, build scripts of new dependencies) →
  `sandbox-check.sh` only.
- Agents always run via `run-agent.sh`, never directly on your machine with your real
  `$HOME`.
- Credentials exist only inside the ephemeral sandbox home, copied per run, deleted on
  exit.
