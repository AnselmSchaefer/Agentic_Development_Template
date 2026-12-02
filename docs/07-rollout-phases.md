# 07 — Rollout phases: start small, automate where agreement is high

## Phase 0 — make your repo agent-ready (day 1)

Copy `in-repo/` into the project: `AGENTS.md` (build/test/lint commands, architecture,
conventions, "done means"), `ARCHITECTURE.md` (the rules that bite, each with the tests
that guard it), `.github/` PR + issue templates and CI. One command runs all tests; CI
runs on every PR. **Agents are only as good as their feedback loop.** Design new apps
with UI separated from core logic and a CLI (+ MCP) surface so agents can drive and test
them.

## Phase 1 — human-in-the-loop agent coding (week 1)

Run agents on real issues by hand: plan, implement, tests, PR; review yourself. Require
the PR format (root cause → fix → tests, file:line). Log every verdict in
`work/verdicts.jsonl` — that log is your future eval set.

## Phase 2 — the factory (this template)

Stand up `factory/` outside the repo: policy gate, `check.sh`/`sandbox-check.sh` with
the limits ratchet, `run-agent.sh` sandboxed runs, self-tests (`try-to-*`). Stages:
triage → needs-decision → ready → fix → review → verify → merge → post-merge.

If you have a big backlog, you can run an existing open-source pipeline instead
(AutoCraft, MIT/Apache-2.0: `autocraft repos track owner/name`, read-only first, then
approve labels → comments → fixes → merges per repo, with kill switches and daily
limits). See [references/autocraft-talk-summary.pdf](references/autocraft-talk-summary.pdf)
for the full 13-stage detail.

## Phase 3 — measure, then automate more (month 2+)

- Record the human verdict for every automated judgement; compute per-category
  agreement (06-verdict-log.md).
- Add the adversarial pre-merge re-review and the post-merge review that files
  follow-up issues.
- Track cost per merged PR and wait time per stage. The bottleneck is usually your own
  decision queue — prepare decisions so a person only has to click.
- Post-training on accepted PRs only pays off at very large scale; better context files
  and eval-driven routing give most of the gain for small teams.

## Phase 2b — several repos, routed models (when items span repos)

An orchestrator workspace plans each item, a mid-tier model implements per repo in worktrees, a
strong model reviews what the gate flags with `REVIEW`. See [08](08-routing-and-orchestration.md);
copy `workspace/` into the workspace root and `workspace/shared-CLAUDE.md` one folder up.

## Starter checklist

- [ ] `AGENTS.md` / `ARCHITECTURE.md` in the target repo
- [ ] one-command tests + CI on every PR
- [ ] CLI/MCP surface for the app
- [ ] root cause → fix → tests PR template
- [ ] policy.toml classes + gate binary built
- [ ] limits.env ratchet, mirrored in CI (check-drift.sh green), guarded by check-ratchet.sh
- [ ] cheap triage (+ referee for disagreements)
- [ ] coding agent runs only via run-agent.sh (sandbox)
- [ ] strong-model review + adversarial re-review
- [ ] ROUTING.md: which model implements, which reviews; `review = "opus"` rules in the policy
- [ ] single audited write path for any GitHub writes
- [ ] verdict log → agreement metrics
