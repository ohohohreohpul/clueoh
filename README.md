# claude-switch

Run **several Claude Code accounts and environments at the same time** on macOS: a work Max account in one terminal, a personal Pro account in another, an API key for scripts, and Bedrock for a client, all without logging out and back in. It handles Codex CLI accounts too.

```
$ csw ls
   PROFILE          AUTH    ACCOUNT
 * work             login   jira@clueone.de [codex]
 > personal         login   me@gmail.com [~/.claude]
   ci               apikey  API key
   client-bedrock   none    CLAUDE_CODE_USE_BEDROCK=1 AWS_PROFILE=client

 * global default   > what `claude` uses here (pinned (~/code/side-project/.claude-profile))
```

## Why not just swap the Keychain login?

Menu bar switchers such as [Symbioose/claude-account-switcher](https://github.com/Symbioose/claude-account-switcher) back up and restore the single global `Claude Code-credentials` Keychain entry. That means **one account at a time for the whole Mac**, and switching changes it under every terminal.

claude-switch isolates each account **per process** instead:

| | Global swap | claude-switch |
|---|---|---|
| Two accounts running at once | ✗ | ✓ every session picks its own |
| Switch without touching running sessions | ✗ | ✓ |
| Per-project account | ✗ | ✓ `.claude-profile` pin |
| API keys, Bedrock/Vertex, gateways, custom env | ✗ | ✓ |
| Separate history/settings per account | ✗ | ✓ (or share them with `--share`) |

Each profile gets its own `CLAUDE_CONFIG_DIR`, which holds its own login, `.claude.json`, history and projects. Tokens and API keys are stored in the macOS Keychain (service `claude-switch`) and injected only into the process that needs them. They never sit in your shell environment.

## Install

```bash
git clone https://github.com/ohohohreohpul/clueoh.git claude-switch
cd claude-switch
./install.sh               # CLI → ~/.local/bin, adds the hook to ~/.zshrc
./install.sh --menubar     # optional: menu bar plugin (needs SwiftBar: brew install --cask swiftbar)
```

Open a new terminal, then run `csw doctor`. Make sure `~/.local/bin` is on your `PATH`.

## Quick start

```bash
# Keep your current login as-is
csw add personal --use-default-config

# Add a second subscription account, isolated, sharing your settings/commands/agents
csw add work --share
csw login work                      # browser opens: sign in with the work account

# Long-lived token (from `claude setup-token`), API key, or env-only profiles
csw add team --auth token           # paste token (hidden input, stored in Keychain)
csw add ci --auth apikey --env ANTHROPIC_MODEL=claude-sonnet-5-5
csw add client --auth none --env CLAUDE_CODE_USE_BEDROCK=1 --env AWS_PROFILE=client
```

## Switching: three levels

`claude` (and `codex`) become thin wrappers that pick a profile **each time they start**:

| Level | Command | Scope |
|---|---|---|
| 1. shell | `csw use work` / `csw off` | this terminal tab only |
| 2. directory | `csw pin client` / `csw unpin` | this folder and below (`.claude-profile`) |
| 3. global | `csw default personal` | every terminal; takes effect on the next `claude` |

The first match wins. With none of them set, `claude` runs exactly as if claude-switch weren't installed. `csw current` tells you which profile `claude` would use here and why.

**"Real time":** changing the default or running `use` applies to the next `claude` you start, in any terminal, immediately. Sessions that are already running keep their account, which is what lets several accounts work side by side. To move a running session to another account, exit it and start `claude --continue` under the new profile. Your conversation history lives in the profile's config dir, so use `--share` or the same profile if you need to continue the same chat.

## Running sessions

```bash
csw run work                 # one-off: claude as work, whatever the default is
csw run ci -p "summarize"    # extra args go straight to claude
csw open client ~/code/acme  # new Terminal/iTerm window running claude as client
csw exec work -- some-tool   # any command with the work environment
eval "$(csw env ci)"         # export a profile into the current shell (for SDKs, scripts)
csw ps                       # running sessions and their profiles
csw run work auth status     # who is this profile logged in as?
```

Set `CLAUDE_SWITCH_TERMINAL=iTerm` to make `csw open` use iTerm2. It does this automatically when launched from iTerm.

## Codex

```bash
csw add work --codex       # profile also gets its own CODEX_HOME
csw login work --codex     # codex login inside that home
codex                      # follows the same use/pin/default rules
```

## Menu bar

With [SwiftBar](https://swiftbar.app) (or xbar) and `./install.sh --menubar`, the menu bar shows `✳ <default> · <running sessions>`. Click a profile to make it the global default. Each profile has a submenu to open a new Claude session as that account or to log it in. The menu also lists the running sessions.

## Profile env files

`csw edit NAME` opens `~/.claude-switch/profiles/NAME/env`:

```bash
ANTHROPIC_MODEL=claude-opus-5-5
ANTHROPIC_BASE_URL=https://llm-gateway.example.com
CLAUDE_CODE_USE_BEDROCK=1
AWS_PROFILE=client
!AWS_REGION              # "!KEY" removes a variable inherited from your shell
```

Lines are parsed, not executed. Before a profile is applied, the auth variables `ANTHROPIC_API_KEY`, `ANTHROPIC_AUTH_TOKEN`, `CLAUDE_CODE_OAUTH_TOKEN`, `CLAUDE_CONFIG_DIR`, `CODEX_HOME` and `OPENAI_API_KEY` are cleared, so a key exported in your `.zshrc` can't silently override a profile.

## Layout

```
~/.claude-switch/
├── default                     global default profile name
├── profiles/<name>/
│   ├── profile.conf            auth=login|token|apikey|none, config_dir=, codex=1
│   ├── env                     extra environment
│   ├── config/                 CLAUDE_CONFIG_DIR (login, history, settings)
│   └── codex/                  CODEX_HOME (with --codex)
└── run/<pid>                   session registry for `csw ps`
Keychain: service "claude-switch", account "<name>"   tokens / API keys
```

## Other commands

`csw show NAME`, `csw secret NAME` (rotate a token or key), `csw share NAME` (symlink `settings.json`, `CLAUDE.md`, `commands`, `agents`, `skills`, `output-styles` from `~/.claude`), `csw rm NAME`, `csw help`.

## Development

Plain bash, compatible with macOS `/bin/bash` 3.2. No dependencies.

```bash
bash tests/run.sh      # uses fake claude/codex binaries and a file secret backend
shellcheck bin/claude-switch install.sh menubar/*.sh tests/run.sh
```

Uninstall with `./install.sh --uninstall`. This keeps `~/.claude-switch`; delete that folder and the `claude-switch` Keychain items to remove everything.
