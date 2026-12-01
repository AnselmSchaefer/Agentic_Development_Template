# 05 — Running agents on an issue, end to end

## The prompt pattern

Give the agent an isolated clone and the full issue text, and point it at the repo's
instruction files:

```
You are working in an isolated clone of <PROJECT> on branch `issue-<N>-<slug>`.
Implement GitHub issue #<N> completely, following AGENTS.md and ARCHITECTURE.md.

Here is the issue:

<gh issue view N --json title,state,author,labels,body ... (or the raw body)>
```

Keep prompts in files (e.g. `work/issue-<N>-prompt.txt`) so runs are reproducible and
reviewable, and pass the file to the runner:

```
git clone <target> work/issue-<N> && git -C work/issue-<N> remote remove origin
git -C work/issue-<N> checkout -b issue-<N>-<slug>
factory/run-agent.sh work/issue-<N> work/issue-<N>-prompt.txt
```

The agent commits as `Factory Agent <agent@local>`; push the branch yourself (or let a
trusted wrapper do it) after the gate + check pass.

## The loop per item

1. Triage yourself (or with a cheap model): type, priority, duplicate?
2. `run-agent.sh` on a throwaway clone with the issue prompt → branch + PR.
3. `gate policy.toml <clone> <base> <head>` → class A/B/C.
4. `sandbox-check.sh <clone>` (or CI) → green required.
5. Class A + green → merge automatically. Class B → a person reviews the PR
   (root cause → fix → tests, file:line references) and approves. Class C → a person
   does the change.
6. Append one line to the verdict log (see 06). That log is your eval set.

## Budgets and limits

- `--max-budget-usd` (env `MAX_BUDGET_USD`, default 5) caps each run.
- `AGENT_MODEL` picks the model; use a mid-tier model for writing patches, a strong one
  for review.
- One item per run, one branch per item. Never run on the baseline clone
  (`BASELINE_DIR` guard).
- If the agent hits a quota mid-issue, hand the same prompt + branch to another agent —
  the gate and sandbox-check are identical, so the handoff is seamless (this happened
  in practice and worked).

## PR format (required — see in-repo/.github/PULL_REQUEST_TEMPLATE.md)

Root cause (exact `file:line` + the `git grep` evidence) → Fix (one bullet per changed
function) → Tests (which test fails without the fix). Written for humans to skim.
