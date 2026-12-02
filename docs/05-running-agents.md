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

## Several repos, several models

For items that span repos, an orchestrator session plans and hands each repo to a subagent in
its own worktree, routed by model (strong model plans and reviews, mid-tier model implements):
see [08](08-routing-and-orchestration.md) and `workspace/ROUTING.md`. The subagent brief from
there doubles as the prompt file for `run-agent.sh`.

## Budgets and limits

- `--max-budget-usd` (env `MAX_BUDGET_USD`, default 5) caps each run.
- `AGENT_MODEL` picks the model; use a mid-tier model for writing patches, a strong one
  for review.
- One item per run, one branch per item. Never on a baseline clone: anything under
  `work/baseline*` is refused, and `BASELINE_DIR` adds another path.
- Never on a git worktree (refused): its `.git` lives in the main checkout, so the agent
  could rewrite that checkout's refs, hooks and config. Clone instead
  (`git clone --no-hardlinks <worktree> work/agent-<item>`), then fetch the result back.
- If an agent fails the same check twice, hand the item up to a stronger model or a person
  (ROUTING.md §3); if the item itself is unclear, ask a person — a stronger guess is still a guess.

## Checking that a fix's test catches the bug

```
git diff > work/mutant.patch        # after breaking the fixed line by hand (then git checkout it back)
factory/catches-mutant.sh <repo> work/mutant.patch words::tests::thousands_are_grouped
```

The test must pass on the real code and fail with the patch applied. Both runs go through
`sandbox-check.sh` on throwaway copies, so neither runs outside the sandbox.
- If the agent hits a quota mid-issue, hand the same prompt + branch to another agent —
  the gate and sandbox-check are identical, so the handoff is seamless (this happened
  in practice and worked).

## PR format (required — see in-repo/.github/PULL_REQUEST_TEMPLATE.md)

Root cause (exact `file:line` + the `git grep` evidence) → Fix (one bullet per changed
function) → Tests (which test fails without the fix). Written for humans to skim.
