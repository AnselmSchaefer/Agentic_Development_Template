# CONTRACTS.md — how the repos fit together

<!-- ADAPT ME: your repos, the call chain, and where each kind of feature lives. Verify against your
     integration branch and date it: a stale map sends subagents to the wrong files. -->

```
frontend-a ─┐
            ├─► gateway ─► backend ─► external systems
frontend-b ─┘                          ▲
                        mock ──────────┘ (simulates them locally)
```

## Where things live (verified against `<integration branch>`, YYYY-MM)

### <Feature kind 1, e.g. request forms>
- **backend** `path/to/templates.json`: one entry per form (id, name, permissions, ...).
  Served by `TemplateController` (`/api/...`).
- **backend** `path/to/Registry.java`: every id must be listed here (startup fails otherwise).
- **frontend-a** `path/to/loader.service.ts`: turns templates into UI descriptors; duplicate ids are dropped.
- Tests that pin it: `TemplateControllerTest`, `loader.service.spec.ts`.

### <Feature kind 2>
- ...

## Contract changes

When an item changes an endpoint, DTO or message along the chain, the plan adds a section here
**before** implementation: endpoint, request/response shape, which repo changes first, and how the mock
is updated. The subagents implement against that section, not against each other's code.
