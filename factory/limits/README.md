# Per-repo limits (optional)

`limits/<name>.env`, picked like `policies/<name>.toml` (part of the repo's directory name; see
`factory/lib/pick.sh`). With no match `factory/check.sh` uses `factory/limits.env`. Same keys
(`MIN_PASSED`, `MAX_IGNORED`, `MAX_CLIPPY`). `factory/check-ratchet.sh` guards these files too:
an agent may only tighten them.
