# ROUTING.md — which model does what

<!-- ADAPT ME: model names, effort levels, the risky-change rows and the example at the bottom. -->

The orchestrator session runs on a **strong model** (e.g. Opus, `medium` effort by default) and hands
implementation to a **mid-tier model** (e.g. Sonnet, `high` effort) as subagents; a **cheap model**
(e.g. Haiku) does lookups. The strong model's tokens go where judgement is needed (planning, contracts,
risky review), the mid-tier model's tokens go to the bulk of the typing. The orchestrator applies these
rules whenever it hands out work (a native subagent with a model override, or your tool's delegate call
with model + effort).

## 1. Per item: pick the mode

| Mode | When | Who |
|---|---|---|
| **Pattern item** | An item of the same kind exists in git history (found in step 2 of AGENTS.md), changes are config / descriptors / enums / labels / i18n, no API change between repos | Strong model plans briefly → **mid-tier model implements** each repo → strong model reviews only the risky files (§2) |
| **Contract item** | New or changed endpoint / DTO / message between repos, or no precedent | **Strong model writes the contract first** (a CONTRACTS.md section in the plan) → one mid-tier subagent per repo against that contract → strong model reviews everything |

Planning and the final review are always the strong model, `high` effort.

## 2. Per file / kind of change

| Change | Implement | Review |
|---|---|---|
| Config, descriptors, enums, labels, i18n, mock responses, tests | Mid-tier, `medium` | Strong model skims |
| Permission and visibility logic (who may see or do what) | Mid-tier, `high` | **Strong model, mandatory** |
| Anything security-sensitive (auth, tokens, gateway routing, headers) | Mid-tier, `high` | **Strong model, mandatory** |
| New API contract, data migration, cross-repo refactor | **Strong model** | Strong model (fresh session) |
| Finding earlier items, code locations | Cheap or mid-tier, `low` | — |

**The gate decides, not the eye.** `factory/gate.sh <repo> <base> HEAD` prints
`REVIEW opus  <file>: <why>` for every file a policy rule marks with `review = "opus"`
(`factory/policies/<repo>.toml`). Each such line gets a strong-model review, **whoever wrote the
change**. Class **C** is not routed to any model: a person makes that change.

## 3. Handing up and stopping

- The mid-tier model fails the same repo's check **twice** → the strong model takes over that repo
  (same worktree, same branch).
- The mid-tier model reports it had to guess about the domain → the strong model checks before continuing.
- The **item itself** is ambiguous or contradicts itself → **ask the user**. Never hand it up to a
  stronger model to guess: a stronger guess is still a guess.
- Manual steps that belong to a person (a product owner updates a text, a BA configures a tool) →
  listed as "manual", not routed at all.

## 4. Brief for every subagent

Worktree path · branch · its part of the plan · the commits of the earlier item to follow · the files it
may touch · the test command · "report test counts; don't commit or push".

The subagent knows only what the brief says. A brief that can't name the files and the precedent means
the plan isn't finished.

## Example

<!-- Replace with one of your own items once you have run one. -->

ISSUE-123 (new self-service form): pattern item, precedents ISSUE-87 and ISSUE-101. The visibility rule
(only shown for one customer segment) was the risky part → strong model. Form descriptors, labels and the
mock response → mid-tier, `medium`. Final review → strong model.
