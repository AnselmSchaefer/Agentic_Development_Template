# 08 — Model routing and multi-repo orchestration

Phases 0–2 run one agent on one item in one repo. Real items often touch several repos (frontend →
gateway → backend), and most of their tokens go into typing changes that follow an earlier item of
the same kind. This chapter adds two things that came out of running the factory on such a project:

1. **Model routing**: a strong model plans, writes contracts and reviews the risky files; a mid-tier
   model does the implementation in each repo. Most of the token cost moves to the cheaper model,
   and the strong model's attention goes where a mistake would be expensive.
2. **An orchestrator workspace**: one session that plans the item across repos, hands each repo to a
   subagent in its own worktree, and runs every result through the factory before a person sees it.

The payload is in [`workspace/`](../workspace/): `AGENTS.md` (the item workflow), `ROUTING.md` (who does
what), `CONTRACTS.md` (how the repos fit together), `CLAUDE.md` (imports AGENTS.md) and `shared-CLAUDE.md`
(project-wide facts for the parent folder).

## Layout

```
~/dev/project/
├── CLAUDE.md                 # from workspace/shared-CLAUDE.md: repos, call chain, rules, learned pitfalls
├── workspace/                # created from this template: factory/, docs/, AGENTS.md, ROUTING.md, CONTRACTS.md
├── frontend/  gateway/  backend/      # main checkouts, never edited for item work
└── wt/<repo>-<ITEM>/         # one worktree per repo per item, branch <ITEM>
```

Claude Code loads every `CLAUDE.md` from the working directory upwards, so a subagent started in
`wt/backend-ISSUE-12` sees the shared facts without being told. Keep that file short; it is in every
prompt.

## Routing in one table

| | Strong model | Mid-tier model | Person |
|---|---|---|---|
| Plan, contract between repos | ✔ | | answers open questions |
| Pattern changes (precedent exists, no API change) | review risky files | ✔ implements | |
| Contract changes | writes the contract, reviews everything | ✔ implements per repo | |
| `REVIEW opus` lines from the gate | ✔ mandatory | | |
| Class C | | | ✔ makes the change |
| Ambiguous or contradictory item | | | ✔ decides (never escalated to a model to guess) |

Hand-up rule: the mid-tier model fails the same repo's check twice → the strong model takes that repo
over in the same worktree. Full rules and the subagent brief: [`workspace/ROUTING.md`](../workspace/ROUTING.md).

## The gate drives the review routing

Routing by eye fails exactly when it matters: the reviewer skims the file that changed a permission
check because it looked like config. So the policy marks those files and the gate says so:

```toml
[[path]]
class = "B"
review = "opus"
paths = ["src/auth/", "src/**/Permission*.java", "src/**/*visibility*.ts"]
why = "authentication and permissions"
```

```
$ factory/gate.sh ../wt/backend-ISSUE-12 origin/main HEAD
  policy: policies/backend.toml
  B  src/auth/TokenFilter.java: authentication and permissions
  REVIEW opus  src/auth/TokenFilter.java: authentication and permissions
  1 review line(s) above: those files need that reviewer, whoever wrote the change
B
```

With several repos, give each its own `factory/policies/<repo>.toml` and `factory/limits/<repo>.env`;
`gate.sh` and `check.sh` pick them from the repo's directory name (worktrees resolve to their main
checkout), see [`factory/lib/pick.sh`](../factory/lib/pick.sh).

## Precedent first

Step 2 of the workflow — `git log --all --oneline -i --grep='<keyword>'` in every repo — is the cheapest
step and saves the most. With a precedent, the plan is "do what ISSUE-87 did, for X", the subagent brief
lists those commits, and the mid-tier model can do the work at `medium` effort. Without one, the item is
a contract item and the strong model plans in detail.

## Learned pitfalls

Every time a review catches something a subagent got wrong because of the domain (an id that must be
unique across two files, a permission field that is AND- rather than OR-matched), add one bullet to the
shared `CLAUDE.md`. The next subagent reads it for free. This is the cheapest feedback loop in the whole
setup.

## Interactive subagents vs. `run-agent.sh`

Subagents in worktrees run with your normal permissions in an interactive session; their result goes
through `gate.sh` and `sandbox-check.sh` before anyone looks at it. For work an agent can do alone, use
`run-agent.sh` on a throwaway clone instead (05). It refuses worktrees: a worktree's `.git` lives in the
main checkout, so an agent in it could rewrite that checkout's refs, hooks and config.

## Verdicts per repo

Log one line per item **and repo** (06): `"item": "ISSUE-12/backend"`, the gate's class, and the files
from its `REVIEW` lines in `"review"`. Agreement per repo and per routed model tells you where the
mid-tier model can take more, and where it can't.
