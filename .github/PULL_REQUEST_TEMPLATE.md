## Root cause

<Exact `file:line` references and the `git grep` evidence that shows the cause.>

## Fix

- <one bullet per changed file/function>

## Tests

- CI (template-ci: `bash -n` on all scripts, gate build + smoke test) is green.
- If you changed a script's flags/env/defaults, the matching doc in `docs/` or
  `factory/README.md` is updated in the same PR.
