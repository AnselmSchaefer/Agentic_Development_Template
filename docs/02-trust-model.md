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

`[[path]]` rules match an exact path, a directory (`dir/` matches the tree below it), a file
name in any directory (a pattern without `/`, e.g. `*.pem`), or a glob (`*` within one path
segment, `**` across segments). **Every matching rule applies** and the strictest wins, so a
narrow C rule (`.github/workflows/release.yml`) cannot be shadowed by a broader B rule
(`.github/`) listed before it. Links and submodules are always C.

`code_only = true` means: plain modifications to that source file still get the rule's class,
but a diff that is *only new tests* in that file is judged by the normal source rules
(so it can be class A). This is what lets agents strengthen tests for a class-C file
format without a human. On a file the gate cannot parse (e.g. a JSON schema), a
`code_only` rule always applies.

`review = "opus"` (any name) makes the gate print `REVIEW opus  <file>: <why>` for a
matching file, in addition to its class: that file needs that reviewer, whoever wrote the
change. This is how the routing rules in [08](08-routing-and-orchestration.md) are enforced
instead of remembered.

Unknown keys in the policy are an error, so the gate prints C: a typo like `code-only`
cannot silently turn a rule into something else.

For a workspace with several repos, put one policy per repo in `factory/policies/<repo>.toml`
and run `factory/gate.sh <repo> <base> <head>`: it picks the policy from the repo's directory
name (a worktree resolves to its main checkout), falls back to `factory/policy.toml`, and
refuses (C) when two policies match.

## The gate binary

`factory/gate` is a small Rust program. Usage:

```
gate <policy.toml> <repo> <base> <head>
```

It prints one line per finding (`<CLASS>  <path>: <why>`), a `REVIEW <who>  <path>: <why>`
line for each finding from a rule with `review`, and the final class on the last line. It **reads code and never runs it**: it parses `src/**/*.rs` with `syn`,
compares token streams (so layout and comments don't count), learns which types are
serde types and which functions/constants they depend on, and classifies each changed
file. Files added, removed, or replaced by a symlink are treated as if empty on that
side — so moving a saved-format file away is still class C. **On any error or doubt it
prints `C`** ("unsure means: hands off"). Set `GATE_EXPLAIN=1` to also print the learned
saved-type set.

Limitations: the source-level rules understand **Rust** (`src/**/*.rs`). Other languages
fall back to the `[[path]]` rules and `default`. Extend `gate/src/main.rs` for more.

## Attack-testing the gate

`factory/gate-smoke.sh` needs no target repo: it builds a synthetic repo and checks the
rule mechanics (new test A, app code B, saved type C, `code_only`, overlapping rules,
`REVIEW` lines, file-name rules in subdirectories, a file swapped for a link, a policy
typo). CI runs it on every push.

`factory/try-to-break.sh` (with `BASELINE_REPO` pointing at a pristine clone) replays
real attack cases — new test in the file-format file, disarming macro, symlink swap,
default of a saved type written in another file, dependency addition, CI limit drift —
and requires the gate to return the expected class for each. Adapt the case list to your
repo's files; cases whose files are missing are skipped.
