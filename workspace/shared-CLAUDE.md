# <Project> — shared facts for every agent session under <~/dev/project>

<!-- Copy to the folder that contains the workspace, the repos and the worktrees (e.g. ~/dev/project/CLAUDE.md).
     Claude Code loads every CLAUDE.md from the working directory up, so the orchestrator, sessions in a repo
     and subagents in a worktree all see this file. Keep it short and project-wide; workflow details belong
     in the workspace's AGENTS.md. -->

Loaded automatically by sessions started anywhere below this folder: the orchestrator workspace
`<workspace>/`, the repos, and item worktrees under `wt/`.

## Repos and call chain

- `<frontend-a>`, `<frontend-b>`: <framework> (`<test command>`, `<lint command>`)
- `<gateway>`: <framework> (auth, routing, tokens) — security-sensitive
- `<backend>`: <framework> (`<test command>`)
- `<mock>`: simulates the backend's external systems for local runs
- Call chain: **frontends → gateway → backend**. Integration branch: `<main|dev>`.

## Items (issues / stories)

- Fetch an item with `<command>` (read-only). Never print, log or commit a token.
- Branch name per item: `<ITEM>` in every repo it touches; commits start with `<ITEM> `.
- Find an item of the same kind before planning: `git log --all --oneline -i --grep='<keyword>'` across
  the repos (e.g. `<ITEM-1> <kind>`, `<ITEM-2> <kind>`).
- Steps a person does by hand (texts, tool configuration) are listed as "manual"; they don't block the
  code part.

## Working rules

- One worktree per repo per item under `<~/dev/project>/wt/<repo>-<ITEM>`. Never do item work in the
  main checkouts.
- Do not push, open PRs or merge without the user's explicit OK.
- Model routing for multi-repo items: see `<workspace>/ROUTING.md`.

## Domain pitfalls (learned)

<!-- Add one bullet each time a review or a failed run teaches you something a subagent would get wrong
     again. These are the cheapest tokens you will ever spend. Examples of the kind of thing that belongs here: -->
- Ids in `<registry>` must be unique: `<Reader>` builds a map on the id, and the frontend drops duplicates.
- "Visible only to group X or Y" is `<anyOf-field>`, **not** `<allOf-field>` (the latter is AND-matched).
