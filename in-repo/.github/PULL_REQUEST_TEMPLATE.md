## Root cause

<Exact `file:line` references and the `git grep` evidence that shows the cause.>

## Fix

- <one bullet per changed function>

## Tests

- <which test fails without the fix; how to run it>
- `cargo test` passes; no new clippy warnings (limits: at least MIN_PASSED tests, at most MAX_IGNORED ignored, at most MAX_CLIPPY warnings)

## Gate

- Change class (A tests-only / B needs approval / C hands off): <class> — `gate policy.toml . <base> <head>` from the factory workspace
- CI: <green/red>
