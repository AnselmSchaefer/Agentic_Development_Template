# AGENTS.md — orchestrator workspace

<!-- Copy this file, CLAUDE.md, ROUTING.md and CONTRACTS.md from workspace/ to your workspace root
     (it replaces the template's own AGENTS.md). Replace every <placeholder>. -->

This is the **orchestrator workspace** for items (issues, stories) that span several repos. It was
created from the Agentic Development Template. Shared facts for every session (repos, call chain, issue
tracker, domain pitfalls) live one folder up in `../CLAUDE.md` (from `workspace/shared-CLAUDE.md`) and are
loaded automatically; read them first.

- Routing rules (which model does what): [ROUTING.md](ROUTING.md)
- Where things live across the repos: [CONTRACTS.md](CONTRACTS.md)
- Methodology: [docs/](docs/) (gate classes A/B/C, checks, sandboxing, verdict log)

## Item workflow (start every item here, on the strong model)

1. **Fetch** the item: `<gh issue view N --json title,body,comments | your tracker's script>`.
2. **Find an item of the same kind** in the repos (`git log --all --oneline -i --grep='<keyword>'`
   in each repo) and list the files it touched per repo. That precedent decides the mode (ROUTING.md §1).
3. **Plan** (strong model): per repo the concrete changes, the API contract if the call chain is
   affected, and the item's open questions. Manual steps for a person go under "manual".
   **Stop and ask the user** if the item is ambiguous or contradicts itself — don't guess.
4. **Worktrees**: per touched repo
   `git -C ../<repo> worktree add -b <ITEM> ../wt/<repo>-<ITEM> origin/<integration branch>`
   (reuse an existing worktree or branch if one exists; check `git branch -a --list '*<ITEM>*'` first).
5. **Implement**: one subagent per repo, model and effort per [ROUTING.md](ROUTING.md), each given the
   brief from ROUTING.md §4. Repos that don't depend on each other run in parallel.
6. **Verify** in each worktree with the factory (never with a script from the repo itself):
   `factory/sandbox-check.sh ../wt/<repo>-<ITEM>` — tests and lint against the ratchet in
   `factory/limits/<repo>.env`. Report its pass/fail counts, not "looks good".
7. **Gate and review** (strong model): commit on the item branch (local only), then
   `factory/gate.sh ../wt/<repo>-<ITEM> origin/<integration branch> HEAD` per repo. Every `REVIEW opus`
   line is a mandatory strong-model review of that file; class **C** anywhere means a person makes that
   part. Then review all diffs together against the item's acceptance criteria and CONTRACTS.md.
8. **Hand back** to the user: per repo the branch, worktree, diff summary, check results, gate class and
   REVIEW lines, open points. Append one line per repo to `work/verdicts.jsonl`
   ([docs/06](docs/06-verdict-log.md)). Push or open PRs only when the user says so.

## Done means

- Every acceptance criterion is either implemented with a test, or listed as manual / open.
- `factory/sandbox-check.sh` passes in every touched repo (numbers reported).
- `factory/gate.sh` was run per repo; every `REVIEW opus` file was reviewed by the strong model.
- No secrets or tokens in any diff, log or prompt.

## This workspace

- `factory/` is the trusted harness. Changes to it are trusted-harness changes: run
  `factory/gate-smoke.sh`, `factory/ratchet-smoke.sh` and the `factory/try-to-*.sh` self-tests before
  committing them. Limits only ever get tighter by an agent (`factory/check-ratchet.sh`).
- `work/` is scratch (gitignored): baselines, throwaway clones. `work/verdicts.jsonl` is the verdict log.
- Commit messages: `Area: what changed`, blank line, bullets.
