# AGENTS.md — <PROJECT NAME>

<One-paragraph description of the project: what it is, the stack, the one rule to read
first — e.g. "Read `ARCHITECTURE.md` before changing behaviour: its rules say what
depends on what, and which tests guard each rule.">

## Commands

- `cargo build`, `cargo test` (headless, ~Ns), `cargo clippy --all-targets`
- `<install command>` — how to install/run the app locally
- `<mutation testing command>` if you use it, e.g. `cargo mutants` (note if /tmp is small: set TMPDIR)

Replace this list with your project's real commands. **Agents are only as good as
their feedback loop: one command must run all tests, and CI must run on every PR.**

## Done means

- `cargo test` passes, and clippy has no new warnings beyond the current baseline
  (see the `MAX_CLIPPY` limit in CI — it is a ratchet: tighten when the number improves,
  only a person loosens it).
- The number of passing tests is at least `MIN_PASSED` (CI enforces it; state limits as
  "at least N").
- A bug fix has a test that **fails without the fix** — check that it does.
- Behaviour you can see in the app has an app-level/integration test.
- If a change alters or adds a rule in `ARCHITECTURE.md`, update the file in the same
  commit.

## Keeping the rules growing

`ARCHITECTURE.md` should cover every part of the code, and it grows as the code does.
Without being asked, whenever you:

- find a bug whose cause was an unwritten dependency between parts of the code,
- add a feature that other code must now keep in step with (a cache, a derived value,
  a new kind of entity, a new file field),
- or notice that a rule there is wrong, too narrow, or names code or tests that no
  longer exist,

then add or adjust the rule in the same change: what holds, why, what to check when
touching it, and the tests that guard it (write the test if there is none). Say in your
summary which rules you added or changed.

## Code style

- Match the surrounding code by hand unless the project uses a formatter — say which.
- Comments are plain English prose that say **why**. Module comments (`//!`) explain the idea.
- Test names are sentences of the behaviour (`the_caret_stays_in_place_around_long_contents`).
  Test what the user sees rather than internals.
- Commit messages: `Area: what changed`, then a blank line and bullets or a short paragraph.

## Rules that bite most often

1. <rule 1, e.g. "All text changes go through `Doc::apply`" — with the reason>
2. <rule 2>

Full list with reasons and guarding tests in `ARCHITECTURE.md`.

## What agents must not touch

The change gate (see the factory workspace outside this repo) classifies saved file
formats and their serde types/defaults as class C: agents never modify them. If an
issue seems to require it, stop and ask a person.
