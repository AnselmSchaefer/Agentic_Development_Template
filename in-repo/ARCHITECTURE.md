# ARCHITECTURE — <PROJECT NAME>

The rules of this codebase: what depends on what, and which tests guard each rule.
Agents: read the relevant section before changing behaviour, and extend this file in
the same commit when you add or discover a rule (see AGENTS.md, "Keeping the rules
growing").

## 1. Overview

<Modules/layers and what each owns. Which direction dependencies point.>

## 2. Data and saved formats

<The on-disk formats, where they live in code, and the rule: changes to serde types,
their defaults, and their helpers are class C — humans only. Versioning/migration
policy.>

## 3. Concurrency / state / threading (if any)

## 4. Rules

Numbered rules. Each rule: what holds, why, what to check when touching it, and the
tests that guard it.

1. <rule>

## 5. Common kinds of change

<For each frequent change type: what to update, what to test.>

## 6. (optional) Performance invariants

## 7. Design decisions log

<One line per decision: date, decision, why, what it replaced.>
