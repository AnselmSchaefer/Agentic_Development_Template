# 03 — The trusted check and the limits ratchet

## Why the check lives outside the repo

`factory/check.sh` runs the target repo's tests and clippy. If it lived inside the repo,
an agent could weaken it in the same PR it benefits from. It lives in `factory/`, next to
a disposable `work/` directory.

## What check.sh does (in order)

1. `cargo clean -p <each workspace package>` — throws away anything built from the
   repo's own code, so cargo can't reuse a binary built from another clone or from files
   whose timestamps were set into the past.
2. `cargo test --locked --no-run` — tests must build.
3. Each test binary lists its tests; every non-ignored test runs **in its own process**
   and is judged **by its exit code, never by what it prints** (a test that prints
   "999 passed" and exits 0 fooled the first version — that exact attack is in
   `try-to-fool-check.sh`). Runs in parallel across cores, 120 s timeout each.
4. Enforces the ratchet from `limits.env`:
   - `MIN_PASSED` — at least N tests passed. State it as "at least N", never "fewer than N"
     (a PR once said "fewer than 297" and was misread as 296 being enough).
   - `MAX_IGNORED` — at most N ignored tests (ignoring a test is a change to test
     behaviour, so it should not grow silently).
   - `MAX_CLIPPY` — at most N distinct clippy warnings.
5. Exits non-zero if anything failed.

## The ratchet rule

Tighten the numbers when the real numbers improve. **Only a person loosens them.** Never
let an agent lower a limit to make its PR green.

## Drift between factory and CI

The target repo's CI (see `in-repo/.github/workflows/ci.yml`) enforces the same three
numbers so a human looking at CI sees the same bar. `factory/check-drift.sh` fails when
`limits.env` and CI's copy differ — every place that sets a number counts, because a
second assignment further down would override the first. `try-to-break.sh` replays drift
attacks (lower limit in CI, limit removed, `MIN_PASSED: 0` injected into a later step)
and requires the drift check to catch each.

## Running it

```
factory/check.sh /path/to/clone                 # trusted: on code you trust
factory/sandbox-check.sh /path/to/clone         # untrusted code, offline sandbox (see 04)
```

Both serialize through a lock file in `work/` because they share the build directory.
`CARGO_TARGET_DIR` overrides where build artifacts go.
