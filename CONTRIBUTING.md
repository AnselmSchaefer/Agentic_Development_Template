# Contributing

Thanks for improving this template. The goal: anyone should be able to point this at
their own project and run agents safely within an afternoon.

## How to propose a change

1. Open an issue first for anything beyond a small fix: describe the scenario in your
   project that the current template doesn't cover.
2. Fork, branch (`area-what-changed`), and open a PR using the PR template
   (root cause → fix → tests, with `file:line` references).
3. CI must be green: it syntax-checks all shell scripts and builds the gate.

## What good changes look like

- **More attack cases** in `try-to-fool-check.sh` / `try-to-break.sh` /
  `try-to-escape-sandbox.sh` — real bypasses you found, each required to FAIL/SKIP-safe.
- **Generalizing** a script: anything still hardcoded to one project should become an
  env var or argument, with the case list skipping cleanly when files are absent.
- **Docs that match reality**: update docs in the same commit as the behavior change.
- **Less, not more**: prefer deleting a knob over adding one.

## What we won't take

- Anything that lets the target repo weaken `factory/` from inside.
- Loosening the gate's default (`C` on doubt) or the limits ratchet.
- Committing real credentials, tokens, repo names of private projects, or verdict-log
  entries with real data — use the `*.example` files.
