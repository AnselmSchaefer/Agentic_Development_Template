# factory/ — the trusted harness that lives OUTSIDE the repo it checks

The whole point of this directory: **an agent working in the target repo cannot weaken
its own checks**, because the checks are not in that repo. The factory runs the target's
code, classifies its changes, and runs agents in a sandbox — from the outside.

## Layout contract

```
<workspace>/
├── factory/          # this directory — the trusted harness (never inside the target repo)
└── work/             # scratch: clones, build dirs, agent homes (gitignored, disposable)
```

Override the scratch location with `WORK_DIR` if your layout differs. The target repo
itself is a normal clone anywhere — pass its path to each script.

## The pieces

| File | What it is | Runs the target's code? |
|---|---|---|
| `check.sh <repo>` | The trusted check: builds tests, runs each in its own process (exit code, not printed text), enforces the limits in `limits.env` | yes |
| `sandbox-check.sh <repo>` | `check.sh` inside an offline bubblewrap sandbox, repo mounted read-only | yes, but contained |
| `check-drift.sh [ci.yml]` | Fails if `limits.env` (or `CHECK_LIMITS`) and the target repo's CI limits differ (`CHECK_REPO=owner/name`) | no |
| `check-ratchet.sh [rev]` | Fails if a limit in `limits.env` / `limits/*.env` is looser than at `rev`, removed, set twice, or not a plain `KEY=<number>` line | no |
| `policy.toml` | The A/B/C rules the gate applies to a diff; `review = "opus"` marks files a strong model must review | no |
| `policies/<repo>.toml` | Optional per-repo policies for a workspace with several repos (picked by `gate.sh`) | no |
| `gate/` | Rust binary: `gate <policy.toml> <repo> <base> <head>` → one line per finding, `REVIEW` lines, then `A`, `B` or `C` (strictest wins; unsure → `C`). Reads code, never runs it | no |
| `gate.sh <repo> <base> <head>` | Runs the gate with the repo's policy (`GATE_POLICY`, else `policies/<repo>.toml`, else `policy.toml`) | no |
| `limits.env` | The ratchet: `MIN_PASSED`, `MAX_IGNORED`, `MAX_CLIPPY`. Tighten when numbers improve; only a person loosens | no |
| `limits/<repo>.env` | Optional per-repo limits (picked by `check.sh` / `sandbox-check.sh`, or `CHECK_LIMITS`) | no |
| `lib/pick.sh` | Picks the per-repo policy/limits file from the repo's directory name | no |
| `run-agent.sh <clone> <prompt>` | Unattended agent (Claude Code by default) in a bubblewrap sandbox: no network, no `$HOME`, no factory writes, no git remotes allowed; refuses worktrees and `work/baseline*` | agent runs, contained |
| `run-agent.sh --probe <clone> <cmd>` | Probe the sandbox boundaries without agent or credentials | no |
| `try-to-fool-check.sh` | Attacks on `check.sh`; each must FAIL (or pass, for the control cases) | yes |
| `try-to-break.sh` | Attacks on the gate; each change must get the expected class | no |
| `gate-smoke.sh` | The gate's rule mechanics on a synthetic repo (no target repo needed; runs in CI) | no |
| `ratchet-smoke.sh` | `check-ratchet.sh` on a scratch copy of `factory/` (no target repo needed; runs in CI) | no |
| `try-to-escape-sandbox.sh` | Proves secrets, network, `/repo` and `factory/` writes are blocked | yes, contained |
| `catches-mutant.sh <repo> <mutant.patch> <test>` | Does one test pass on the real code and fail with the mutant patch applied? Both runs in `sandbox-check.sh` | yes, contained |
| `verdicts.jsonl.example` | Verdict log schema + real example entries (copy to `work/verdicts.jsonl` and append) | no |

## First-time setup for a new target repo

1. `cargo build --release` in `gate/` (needs the Rust toolchain + crates.io access once).
2. Copy `policy.toml` / `limits.env` next to the scripts (they are already there) and
   adapt: point `[[path]]` rules at your saved-file-format files, set `MIN_PASSED` /
   `MAX_IGNORED` / `MAX_CLIPPY` to your repo's current counts. Keep CI's copy identical —
   see `in-repo/.github/workflows/ci.yml` in this template.
3. Make a pristine clone of the target repo for the adversarial tests:
   `git clone <target> work/baseline` and pass it as `BASELINE_REPO`.
4. Run the self-tests: `try-to-fool-check.sh`, `try-to-break.sh`, `try-to-escape-sandbox.sh`
   (adapt their example file names to your repo — cases whose files are missing are skipped).
5. Verify the check itself on a throwaway clone: `sandbox-check.sh work/some-clone`.

## Requirements

Linux with `bubblewrap` (bwrap), Rust toolchain, `cargo`, `jq`, `git`, and for
`run-agent.sh` a logged-in agent CLI (Claude Code by default; set `AGENT_BIN` to use
another CLI with compatible `-p --permission-mode --max-budget-usd` flags). `gh` is
only needed by `check-drift.sh`/`try-to-break.sh` when comparing against GitHub CI.

See `docs/` in the repo root for the methodology these scripts implement.
