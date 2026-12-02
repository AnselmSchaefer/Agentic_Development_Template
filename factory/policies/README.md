# Per-repo policies (optional)

One workspace can serve several repos (e.g. a frontend, a gateway and a backend). Put one policy per
repo here, named after a part of the repo's directory name: `policies/backend.toml` is used for
`backend`, `~/wt/backend-ISSUE-12` (a worktree resolves to its main checkout) and `work/agent-backend-12`.
`factory/gate.sh` picks it; with no match it uses `factory/policy.toml`. Two matches → the gate refuses (C).

Same format as `factory/policy.toml`. Mark the files a strong model must review with `review = "opus"`
(or whichever reviewer you route to, see ROUTING.md): the gate prints `REVIEW opus  <file>: <why>`.
