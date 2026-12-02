# 06 — The verdict log: your eval set

Append one JSON line per reviewed item to `work/verdicts.jsonl` (schema below; started
from `factory/verdicts.jsonl.example`):

```json
{"date": "YYYY-MM-DD", "item": "owner/repo#N", "commit": "<sha>", "kind": "bugfix|feature|tests|ci|polish",
 "author": "agent|agent+other|person", "gate": "A|B|C", "ci": "green|red",
 "verdict": "accepted|rejected|fixed-first", "reason": "...", "reviewer": "person|none",
 "tried_in_app": true, "lesson": "..."}
```

All fields except `lesson`/`tried_in_app` should always be present; add fields freely —
it is a log, not a database.

With several repos per item (08), log one line per **item and repo**: `"item": "ISSUE-12/backend"`,
`"commit"` = the item branch's head in that repo, `"gate"` = the last line of `factory/gate.sh`,
`"review": ["<file>", ...]` for its `REVIEW` lines, `"model": "<who implemented it>"`, and `"ci"` =
the result of `factory/sandbox-check.sh` (counts in `"check"`). Agreement per `model` tells you
where the cheaper model can take more work.

## Why

Every automated judgement should be comparable to the human verdict later. Compute
agreement per `kind` (the AutoCraft classifier slide: concrete categories like `infra`
and `bugfix` agree ~77–92%, judgement categories like `missing feature` ~50%). Only
automate the categories where agreement is high; route the rest to a person.

## Lessons worth keeping (from the real runs — see the example file)

- State limits as "at least N", never "fewer than N".
- Review the finished diff, not the permission prompts — an issue text can contradict
  itself; the agent asking in planning is not the answer.
- A tests-only class-A PR in a class-C file (`code_only = true`) killed 20/20 targeted
  surviving mutants with zero production edits — let agents strengthen tests everywhere.
- Mutation re-checks catch what plain tests miss; verify the fix with `catches-mutant.sh`.
- Conservative rules fire false positives (a new serde enum → class C even when saved
  files were untouched). Allow once after review, then consider narrowing the rule.
- Manual in-app testing catches what harness tests miss (small per-frame gesture steps).
- Quota handoffs between agents are seamless when both go through the same gate.
- Find an item of the same kind in git history before planning; with a precedent the mid-tier
  model can implement at medium effort and the strong model only reviews the risky files.
- Write each domain pitfall a review catches into the shared CLAUDE.md, so the next subagent
  doesn't repeat it.
- An ambiguous item goes to a person, not to a stronger model.
