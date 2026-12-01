# Security policy

## The threat model this template addresses

Coding agents and untrusted code (contributor PRs, build scripts of new dependencies)
must not be able to: read your SSH keys, `gh` token, or other secrets; reach the network
during checks; write to the repo or to `factory/` during a check; or weaken the checks
themselves. The sandboxes and the out-of-repo layout exist for exactly this; the
`try-to-*` scripts prove the boundaries and should be run after any change to them.

## Reporting a vulnerability

If you find a way to escape `run-agent.sh` or `sandbox-check.sh` (read a host secret,
reach the network, write outside the allowed paths), or to make the gate return A/B for
a change that should be C, please report it privately: open a security advisory on
GitHub ("Security → Advisories → Report a vulnerability") or email the repo owner.
Do not open a public issue with a working exploit.

## Scope

- The sandboxes require Linux + bubblewrap. On other platforms, treat `run-agent.sh`
  and `sandbox-check.sh` as unavailable and run checks only on code you trust.
- `run-agent.sh` copies the agent credentials into an ephemeral sandbox home; anyone
  who can read that file while a run is active can use those credentials. Keep the
  workspace machine private and locked.
