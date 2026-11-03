#!/usr/bin/env bash
# shellcheck disable=SC2015,SC2016,SC2119,SC2120
# Test suite for claude-switch. Runs anywhere (uses the file secret backend
# and fake `claude`/`codex` binaries), so it works in CI and on Linux.
#   bash tests/run.sh
set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CSW="$ROOT/bin/claude-switch"
PASS=0; FAIL=0

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
export HOME="$T/home"
export CLAUDE_SWITCH_HOME="$HOME/.claude-switch"
export CLAUDE_SWITCH_SECRET_BACKEND=file
unset CLAUDE_SWITCH_PROFILE CLAUDE_CONFIG_DIR ANTHROPIC_API_KEY CLAUDE_CODE_OAUTH_TOKEN CODEX_HOME
mkdir -p "$HOME" "$T/bin" "$T/work/repo/sub"

# Fake tools: print the environment that matters and the arguments.
for tool in claude codex; do
  cat > "$T/bin/$tool" <<EOF
#!/usr/bin/env bash
echo "tool=$tool"
echo "profile=\${CLAUDE_SWITCH_PROFILE:-}"
echo "config=\${CLAUDE_CONFIG_DIR:-}"
echo "codex_home=\${CODEX_HOME:-}"
echo "oauth=\${CLAUDE_CODE_OAUTH_TOKEN:-}"
echo "apikey=\${ANTHROPIC_API_KEY:-}"
echo "model=\${ANTHROPIC_MODEL:-}"
echo "bedrock=\${CLAUDE_CODE_USE_BEDROCK:-}"
echo "args=\$*"
EOF
  chmod +x "$T/bin/$tool"
done
export PATH="$T/bin:$PATH"

csw() { "$CSW" "$@"; }
ok()  { PASS=$((PASS + 1)); printf '  ok   %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf '  FAIL %s\n' "$1"; [ -n "${2:-}" ] && printf '%s\n' "$2" | sed 's/^/       /'; }
has() { # DESC HAYSTACK NEEDLE
  case "$2" in *"$3"*) ok "$1" ;; *) bad "$1" "expected to contain: $3
got: $2" ;; esac
}
hasnt() {
  case "$2" in *"$3"*) bad "$1" "expected NOT to contain: $3
got: $2" ;; *) ok "$1" ;; esac
}
fails() { # DESC CMD... — expects non-zero exit
  local d="$1"; shift
  if "$@" >/dev/null 2>&1; then bad "$d" "command succeeded: $*"; else ok "$d"; fi
}
launch() { "$CSW" _launch claude "$@"; }

echo "profiles"
out="$(csw add work --desc 'Max plan' 2>&1)"; has "add login profile" "$out" "Created profile 'work'"
has "first profile becomes default" "$out" "Set as global default"
echo "tok-123_abc" | csw add personal --auth token >/dev/null
echo "sk-ant-api03-xyz" | csw add ci --auth apikey --env ANTHROPIC_MODEL=claude-haiku-5-5 >/dev/null
csw add bedrock --auth none --env CLAUDE_CODE_USE_BEDROCK=1 --env AWS_PROFILE=prod >/dev/null
csw add both --codex >/dev/null
csw add stock --use-default-config >/dev/null
fails "duplicate profile rejected" csw add work
fails "invalid name rejected" csw add 'bad/name'
fails "bad auth rejected" csw add x --auth magic
fails "empty secret rejected" bash -c "echo '' | '$CSW' add y --auth token"
[ ! -d "$CLAUDE_SWITCH_HOME/profiles/y" ] && ok "failed add leaves nothing behind" || bad "failed add leaves nothing behind"
has "ls -q lists all" "$(csw ls -q | tr '\n' ' ')" "bedrock both ci personal stock work"
[ "$(stat -c %a "$CLAUDE_SWITCH_HOME/secrets/personal" 2>/dev/null || stat -f %Lp "$CLAUDE_SWITCH_HOME/secrets/personal")" = 600 ] \
  && ok "secret file is 0600" || bad "secret file is 0600"

echo "isolation"
out="$(csw run work -p hi)"
has "login profile gets own config dir" "$out" "config=$CLAUDE_SWITCH_HOME/profiles/work/config"
has "args passed through" "$out" "args=-p hi"
out="$(ANTHROPIC_API_KEY=leaked csw run personal)"
has "token profile exports token" "$out" "oauth=tok-123_abc"
has "inherited API key is cleared" "$out" "apikey="$'\n'
out="$(csw run ci)"
has "apikey profile exports key" "$out" "apikey=sk-ant-api03-xyz"
has "env file applied" "$out" "model=claude-haiku-5-5"
out="$(csw run bedrock)"; has "env-only profile" "$out" "bedrock=1"
out="$(csw run stock)"; has "stock profile leaves CLAUDE_CONFIG_DIR unset" "$out" "config="$'\n'
out="$(csw codex both login)"
has "codex profile gets CODEX_HOME" "$out" "codex_home=$CLAUDE_SWITCH_HOME/profiles/both/codex"
out="$(csw run work -- --version)"; has "leading -- stripped" "$out" "args=--version"

echo "resolution"
out="$(cd "$T/work" && launch)"; has "global default used" "$out" "profile=work"
csw default ci >/dev/null
out="$(cd "$T/work" && launch)"; has "default switch is immediate" "$out" "profile=ci"
(cd "$T/work/repo" && csw pin bedrock >/dev/null)
out="$(cd "$T/work/repo/sub" && launch)"; has "pin applies in subdirectories" "$out" "profile=bedrock"
out="$(cd "$T/work/repo/sub" && CLAUDE_SWITCH_PROFILE=personal launch)"; has "shell 'use' beats pin" "$out" "profile=personal"
has "current explains source" "$(cd "$T/work/repo" && csw current)" "pinned"
(cd "$T/work/repo" && csw unpin >/dev/null)
out="$(cd "$T/work/repo" && launch)"; has "unpin falls back to default" "$out" "profile=ci"
csw default --clear >/dev/null
out="$(cd "$T/work" && ANTHROPIC_API_KEY=mine launch)"
has "no profile: claude untouched" "$out" "apikey=mine"
hasnt "no profile: no CLAUDE_SWITCH_PROFILE" "$out" "profile=work"
fails "missing pinned profile errors" bash -c "cd '$T/work' && CLAUDE_SWITCH_PROFILE=ghost '$CSW' _launch claude"

echo "env / exec / show"
out="$(csw env ci)"
has "env exports key" "$out" "export ANTHROPIC_API_KEY='sk-ant-api03-xyz'"
has "env unsets other auth vars" "$out" "unset CLAUDE_CODE_OAUTH_TOKEN"
has "env exports profile vars" "$out" "export ANTHROPIC_MODEL='claude-haiku-5-5'"
out="$(bash -c "eval \"\$('$CSW' env bedrock)\"; echo \$AWS_PROFILE")"; has "env output is eval-able" "$out" "prod"
out="$(csw exec ci -- sh -c 'echo key=$ANTHROPIC_API_KEY')"; has "exec runs arbitrary command" "$out" "key=sk-ant-api03-xyz"
printf 'MY_SECRET_TOKEN=hunter2\n!AWS_REGION\nexport QUOTED="a b"\n' >> "$CLAUDE_SWITCH_HOME/profiles/bedrock/env"
out="$(csw show bedrock)"; hasnt "show masks secret-looking vars" "$out" "hunter2"
out="$(AWS_REGION=x csw exec bedrock -- sh -c 'echo "r=${AWS_REGION:-unset} q=$QUOTED"')"
has "!KEY unsets, quotes stripped" "$out" "r=unset q=a b"

echo "secrets / rm"
echo "tok-new" | csw secret personal >/dev/null
has "secret rotation" "$(csw run personal)" "oauth=tok-new"
fails "secret on login profile rejected" bash -c "echo x | '$CSW' secret work"
rm -f "$CLAUDE_SWITCH_HOME/secrets/ci"
fails "missing secret is an error" csw run ci
csw default personal >/dev/null
fails "rm needs -f when not interactive" csw rm personal </dev/null
csw rm personal -f >/dev/null
[ ! -d "$CLAUDE_SWITCH_HOME/profiles/personal" ] && [ ! -f "$CLAUDE_SWITCH_HOME/secrets/personal" ] \
  && ok "rm deletes profile and secret" || bad "rm deletes profile and secret"
fails "rm clears default" csw default

echo "account detection / share"
printf '{"oauthAccount":{"emailAddress":"me@work.example","x":1}}' > "$CLAUDE_SWITCH_HOME/profiles/work/config/.claude.json"
has "ls shows account email" "$(csw ls)" "me@work.example"
mkdir -p "$HOME/.claude/commands"; echo '{}' > "$HOME/.claude/settings.json"
out="$(csw share both)"; has "share links settings" "$out" "linked settings.json"
[ -L "$CLAUDE_SWITCH_HOME/profiles/both/config/commands" ] && ok "share links commands dir" || bad "share links commands dir"

echo "sessions"
out="$(csw run work)"
sleep 0.1
has "ps cleans stale entries" "$(csw ps)" "No sessions."

echo "shell integration"
for sh in bash zsh; do
  command -v "$sh" >/dev/null 2>&1 || { echo "  skip $sh (not installed)"; continue; }
  out="$("$sh" -c "eval \"\$('$CSW' init $sh)\"; csw default work >/dev/null; cd '$T/work'; claude a; csw use both >/dev/null; claude b; codex c; csw off >/dev/null; claude d" 2>&1)"
  has "$sh: wrapper uses default" "$out" "profile=work"$'\n'"config=$CLAUDE_SWITCH_HOME/profiles/work/config"
  has "$sh: use switches this shell" "$out" "profile=both"
  has "$sh: codex wrapper" "$out" "tool=codex"$'\n'"profile=both"
  has "$sh: off restores default" "$(printf '%s' "$out" | tail -9)" "profile=work"
  fails "$sh: use of unknown profile fails" "$sh" -c "eval \"\$('$CSW' init $sh)\"; csw use ghost"
done
fails "use without hook explains" csw use work

echo
echo "$PASS passed, $FAIL failed"
[ "$FAIL" = 0 ]
