# 01 — Methodology: agents do the work, people make the calls

This template distills a working setup for agentic development of a real app, plus the
13-stage "App Factory" pipeline it was inspired by (ArtCraft's AutoCraft; full talk
summary with sources in [references/autocraft-talk-summary.pdf](references/autocraft-talk-summary.pdf)).

## The pipeline as a state machine, not chat sessions

Every work item (issue/PR) is in exactly one stage at a time. Each stage has an owner
and a "stops for a person" rule:

```
sync → triage → needs-decision → ready → fix → review → fix-up → verify → merge → post-merge review
```

- **Cheap steps first.** Small models classify, prioritise, dedupe. "8 steps · <$0.01".
- **Expensive judgement once.** A strong model reviews once, reading the whole repo, not
  just the diff.
- **Verify before merge.** CI green, or a sandboxed build when there is no CI.
- **Review twice, independently.** One review before fixing, an adversarial re-review
  before merging, and a post-merge review that files follow-up issues for what slipped through.
- **Every GitHub write goes through ONE audited function** that logs to an audit table;
  a test fails if any other file writes.

## Principles (copy these)

1. Model the work as a state machine. Each item in exactly one stage, with a human-stop rule.
2. Optimise for human attention, not token cost. Prepare every decision: summary,
   recommended pick, drafted answers. A person should only have to click.
3. Tier models by job: cheap model for volume, mid-tier for writing patches, strong model
   for judgement/review. Two cheap opinions plus a referee beats one expensive call.
4. Review twice independently (pre-fix review, adversarial pre-merge re-review), then a
   post-merge review that files follow-ups.
5. Build trust per repo and per action: labels first, then comments, then fixes, then
   merges. Kill switches and daily limits.
6. Contain the blast radius: sandbox model tools, isolate untrusted builds, one audited
   write path.
7. Agents are first-class users: expose a CLI and an MCP surface from day one.
8. Choose where humans stay by reversibility: schemas, APIs, backends, saved file formats
   stay human-gated; desktop UI and games can be agent-run.
9. Close the loop: log verdicts, measure agreement, automate only where agreement is high.

## Where this template sits

The factory in `factory/` implements the containment and verification half of this:
the policy gate (principle 8, as code), the trusted out-of-repo check, the offline
sandbox, the sandboxed agent runner, and the verdict log (principle 9). The triage
stages are deliberately left to GitHub + your own scripts — start with
[07-rollout-phases.md](07-rollout-phases.md).
