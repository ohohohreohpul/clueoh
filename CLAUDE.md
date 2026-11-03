# claude-switch

macOS tool for running multiple Claude Code / Codex accounts side by side (per-process isolation via CLAUDE_CONFIG_DIR, Keychain-stored secrets, per-shell / per-directory / global profile selection).

- `bin/claude-switch` — the whole CLI. Must run on macOS `/bin/bash` 3.2: no associative arrays, `mapfile`, `${var,,}`, `declare -n`, or `${!name+x}`.
- `menubar/claude-switch.5s.sh` — SwiftBar/xbar plugin. `install.sh` — installer.
- Before committing: `bash tests/run.sh` and `shellcheck bin/claude-switch install.sh menubar/*.sh tests/run.sh`.
- Never pass secrets on argv (Keychain writes go through `security -i` on stdin).
