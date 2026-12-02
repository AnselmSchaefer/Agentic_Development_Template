# Agentic Development Template

A GitHub template for developing software with coding agents — **agents do the work,
people make the calls**. It packages a battle-tested setup: a policy gate that sorts
every change into "agent may merge" / "human approves" / "hands off", a trusted check
that lives *outside* your repo so agents can't weaken it, offline bubblewrap sandboxes
for untrusted code and agents, a limits ratchet enforced identically in CI, and a
verdict log that becomes your eval set.

Inspired by ArtCraft's AutoCraft "App Factory" pipeline (13 stages turning GitHub issues
and PRs into reviewed, merged code); full talk summary with sources in
[docs/references/autocraft-talk-summary.pdf](docs/references/autocraft-talk-summary.pdf).

## Use this template

Click **Use this template → Create a new repository** on GitHub, then:

1. `git clone` your new repo — it is your *workspace*.
2. `scripts/setup.sh /path/to/your-project-clone` — copies `in-repo/` (AGENTS.md,
   ARCHITECTURE.md skeleton, PR/issue templates, CI) into your project and prepares
   `work/` scratch space.
3. Adapt `factory/policy.toml` and `factory/limits.env` to your project (mark your
   saved-file-format files as class C, set the ratchet to your current test/clippy
   counts). Mirror the limits in your project's CI (the copied workflow already has
   the placeholders).
4. Build the gate: `cargo build --release` in `factory/gate/`.
5. Per issue: clone the project into `work/`, remove its remote, and run
   `factory/run-agent.sh work/issue-N work/issue-N-prompt.txt`, then
   `factory/gate ...`, then `factory/sandbox-check.sh ...`, then merge per the class.

See [docs/07-rollout-phases.md](docs/07-rollout-phases.md) for the full rollout
(phase 0: make the repo agent-ready → phase 1: human-in-the-loop → phase 2: this
factory → phase 3: measure and automate more).

## What's inside

```
├── factory/                  # the trusted harness — lives OUTSIDE the target repo
│   ├── check.sh              #   trusted check: per-process test exit codes + limits ratchet
│   ├── sandbox-check.sh      #   check.sh in an offline bwrap sandbox, repo read-only
│   ├── check-drift.sh        #   limits.env must equal CI's limits
│   ├── check-ratchet.sh      #   no limit may get looser than in git history
│   ├── policy.toml           #   A/B/C rules for every change (+ review = "opus" routing)
│   ├── policies/ limits/     #   optional per-repo policies and limits (several repos)
│   ├── limits.env            #   MIN_PASSED / MAX_IGNORED / MAX_CLIPPY ratchet
│   ├── gate/                 #   Rust: gate <policy> <repo> <base> <head> → A|B|C (unsure = C)
│   ├── gate.sh               #   the gate with the repo's policy; prints REVIEW lines
│   ├── run-agent.sh          #   unattended agent in a bwrap sandbox (--probe tests boundaries)
│   ├── try-to-fool-check.sh  #   attacks that check.sh must catch
│   ├── try-to-break.sh       #   attacks the gate must classify correctly (+ CI drift)
│   ├── try-to-escape-sandbox.sh # proves secrets/network/repo writes are blocked
│   ├── gate-smoke.sh ratchet-smoke.sh # self-contained tests, run in CI
│   ├── catches-mutant.sh     #   one test vs one mutant patch, sandboxed
│   └── verdicts.jsonl.example
├── in-repo/                  # copy this INTO each target project
│   ├── AGENTS.md             #   agent instructions: commands, done-means, style
│   ├── ARCHITECTURE.md       #   skeleton for the rules that bite + guarding tests
│   └── .github/              #   PR template (root cause → fix → tests), issue templates, CI
├── workspace/                # copy into an ORCHESTRATOR workspace for multi-repo items
│   ├── AGENTS.md             #   item workflow: fetch → precedent → plan → worktrees → subagents → verify → gate → hand back
│   ├── ROUTING.md            #   strong model plans/reviews, mid-tier model implements; hand-up and stop rules
│   ├── CONTRACTS.md          #   how the repos fit together, where each feature lives
│   └── shared-CLAUDE.md      #   project-wide facts + learned pitfalls, for the parent folder
├── docs/                     # methodology, trust model, checks, sandboxing, agents, log, rollout, routing
├── scripts/setup.sh          # scaffolds a new workspace + target repo from this template
└── .github/workflows/        # CI for this template repo itself (builds gate, syntax-checks scripts)
```

## The core idea in one paragraph

Every change is classed by the **gate** (strictest wins, unsure = C): `A` = tests-only,
agent merges after green CI; `B` = agent proposes, human approves; `C` = saved file
formats and their serde types/defaults/helpers — agents never touch. The **check**
runs outside the repo, judges tests by exit code (not printed text), and enforces a
ratchet (`at least N passed`, `at most M ignored`, `at most K clippy warnings`) that only
humans loosen, mirrored in CI and drift-checked. **Agents and untrusted code run only
in bubblewrap sandboxes** — no network, no `$HOME`, read-only repo — proven by the
`try-to-*` attack scripts. Every human verdict is appended to `verdicts.jsonl`;
agreement per category tells you what to automate next. To spend fewer tokens, a **strong
model plans and reviews while a mid-tier model implements**; the gate prints `REVIEW opus`
for the files the strong model must look at, so that routing is enforced, not remembered
([08](docs/08-routing-and-orchestration.md)).

## Requirements

Linux, `bubblewrap`, Rust toolchain + `cargo`, `jq`, `git`; for agent runs a logged-in
agent CLI (Claude Code by default, or set `AGENT_BIN`); `gh` for the CI-drift checks.
The gate's source-level rules currently parse **Rust** (`src/**/*.rs`); other languages
use the path rules + default class.

## Docs

- [01 Methodology](docs/01-methodology.md) — pipeline stages, principles
- [02 Trust model & the gate](docs/02-trust-model.md) — A/B/C classes, path rules
- [03 Checks & limits](docs/03-checks-and-limits.md) — check.sh, ratchet, drift
- [04 Sandboxing](docs/04-sandboxing.md) — what's blocked, the probes
- [05 Running agents](docs/05-running-agents.md) — prompt pattern, budgets, loop
- [06 Verdict log](docs/06-verdict-log.md) — schema, agreement metrics, lessons
- [07 Rollout phases](docs/07-rollout-phases.md) — day 1 → month 2+
- [08 Routing & orchestration](docs/08-routing-and-orchestration.md) — strong model plans and reviews, cheaper model implements; several repos per item

## License

MIT — see [LICENSE](LICENSE). Change it if your project needs something else.
