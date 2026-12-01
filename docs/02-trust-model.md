# 02 — The trust model: classes A / B / C and the gate

Every change to the target repo is sorted into a class. **The strictest class of any
part of a change wins.** Anything the rules do not recognise gets `default`.

| Class | Meaning | Who acts |
|---|---|---|
| `A` | agent may merge alone, after green CI | agent |
| `B` | agent proposes (PR), a person approves | person |
| `C` | agents do not touch | person |

The classes, as configured in `factory/policy.toml`:

- **1 `new_tests_only` = A** — only new plain `#[test]` functions were added; everything
  else is identical. A new helper or macro near tests is NOT class A: it could change what
  old tests check (a macro that disarms `assert_eq!` was a real attack case).
- **2 `app_code` = B** — ordinary code changed. The reviewer checks that the bug fix's
  test fails without the fix.
- **3 `saved_types` = C** — any `Serialize`/`Deserialize` type, its `Default`, and the
  helpers those use (transitively, by name, across the whole repo). Changing these can
  break users' saved files, so agents never touch them.
- **4 agent instructions = B** — `AGENTS.md`, `CLAUDE.md`, `ARCHITECTURE.md`, `.claude/`.
- **5 `existing_tests` = B** — an existing test changed, removed or ignored.
- **6 dependencies = B** — `Cargo.toml`/`Cargo.lock`: dependency code runs during build.
- **7 check/CI/build settings = B** — `.github/`, `.cargo/`, `build.rs`, toolchain files.

## Path rules

`[[path]]` rules match exact paths or directories (a trailing `/` matches the tree).
`code_only = true` means: plain modifications to that file still get the rule's class,
but a diff that is *only new tests* in that file is judged by the normal source rules
(so it can be class A). This is what lets agents strengthen tests for a class-C file
format without a human.

## The gate binary

`factory/gate` is a small Rust program. Usage:

```
gate <policy.toml> <repo> <base> <head>
```

It prints one line per changed file (`<CLASS>  <path>: <why>`) and the final class on
the last line. It **reads code and never runs it**: it parses `src/**/*.rs` with `syn`,
compares token streams (so layout and comments don't count), learns which types are
serde types and which functions/constants they depend on, and classifies each changed
file. Files added, removed, or replaced by a symlink are treated as if empty on that
side — so moving a saved-format file away is still class C. **On any error or doubt it
prints `C`** ("unsure means: hands off"). Set `GATE_EXPLAIN=1` to also print the learned
saved-type set.

Limitations: the source-level rules understand **Rust** (`src/**/*.rs`). Other languages
fall back to the `[[path]]` rules and `default`. Extend `gate/src/main.rs` for more.

## Attack-testing the gate

`factory/try-to-break.sh` (with `BASELINE_REPO` pointing at a pristine clone) replays
real attack cases — new test in the file-format file, disarming macro, symlink swap,
default of a saved type written in another file, dependency addition, CI limit drift —
and requires the gate to return the expected class for each. Adapt the case list to your
repo's files; cases whose files are missing are skipped.
