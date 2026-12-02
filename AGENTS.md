# AGENTS.md — working on this template workspace

This repo is a **template for agentic development workspaces**: `factory/` is the
trusted harness that lives outside any target repo, `in-repo/` is copied into target
projects, `workspace/` is copied into an orchestrator workspace (multi-repo items, model
routing), `docs/` explains the methodology. Read [README.md](README.md) and
[factory/README.md](factory/README.md) first.

## Commands

- `bash -n factory/*.sh factory/lib/*.sh scripts/*.sh` — syntax-check all scripts (also done in CI)
- `cargo build --release` in `factory/gate/` — build the gate; `cargo test` and
  `cargo clippy --all-targets -- -D warnings` there too
- `factory/gate-smoke.sh` and `factory/ratchet-smoke.sh` — self-contained tests of the gate's
  rules and the limits ratchet (no target repo needed; also in CI)
- `factory/check-ratchet.sh` — before committing a change to `limits.env` or `limits/`
- `cargo build` in `factory/gate/` and `GATE_EXPLAIN=1 factory/gate/target/debug/gate factory/policy.toml <clone> <base> <head>` — try the gate on a real clone
- Self-tests need a target repo: clone one into `work/baseline`, then
  `BASELINE_REPO=work/baseline CHECK_REPO=owner/name factory/try-to-break.sh`
  (and `try-to-fool-check.sh`, `try-to-escape-sandbox.sh`). Adapt the example file
  names in those scripts to the target repo; cases whose files are missing are SKIPped.

## Done means

- Every shell script passes `bash -n`; the gate builds clean with no new clippy warnings.
- Docs match the scripts: if you change a flag, env var, or default in a script, update
  the matching doc in `docs/` and `factory/README.md` in the same commit.
- Never weaken `factory/` protections to make a self-test pass: the self-tests are the
  point. If a protection is wrong, fix the protection and the test together, and say why
  in the PR.
- Keep the template generic: no real repo names, paths, secrets, or personal data in
  committed files. Example values go in `*.example` files or clearly marked placeholders.

## Commit messages

`Area: what changed`, blank line, then bullets or a short paragraph.

## Rules that bite most often

1. `factory/` scripts must stay runnable **outside** the repo they check — do not add
   dependencies on files inside a target repo except via arguments/env (`BASELINE_REPO`,
   `CHECK_REPO`, `WORK_DIR`, ...).
2. The gate must print `C` on any doubt. Never make it more permissive to green a test.
3. `limits.env` is a ratchet: only tighten in this template; per-project loosening is a
   human decision in that project's workspace, not here (`check-ratchet.sh` enforces it).
4. `workspace/` files are placeholders with `<...>` and `ADAPT ME`: no real project names,
   models routed by role (strong / mid-tier / cheap), the gate's `review = "opus"` as example.
