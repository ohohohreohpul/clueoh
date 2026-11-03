#!/usr/bin/env bash
# <xbar.title>Claude Switch</xbar.title>
# <xbar.version>v0.1.0</xbar.version>
# <xbar.desc>Pick the global Claude Code profile, open sessions per account, see running sessions.</xbar.desc>
# <xbar.dependencies>claude-switch</xbar.dependencies>
# <swiftbar.hideRunInTerminal>true</swiftbar.hideRunInTerminal>
# <swiftbar.hideLastUpdated>true</swiftbar.hideLastUpdated>
# <swiftbar.hideDisablePlugin>true</swiftbar.hideDisablePlugin>
#
# Menu bar plugin for SwiftBar (https://swiftbar.app) or xbar. The "5s" in the
# file name is the refresh interval. Install with: ./install.sh --menubar

export PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
CSW="${CLAUDE_SWITCH_BIN:-$(command -v claude-switch || true)}"

if [ -z "$CSW" ]; then
  echo "✳ ?"
  echo "---"
  echo "claude-switch not found in PATH | color=red"
  exit 0
fi

default="$("$CSW" default 2>/dev/null || true)"
[ "$default" = "(none)" ] && default=""
names="$("$CSW" ls -q 2>/dev/null)"
sessions="$("$CSW" ps 2>/dev/null | tail -n +2 | grep -v '^No sessions' || true)"
count=0; [ -n "$sessions" ] && count="$(printf '%s\n' "$sessions" | wc -l | tr -d ' ')"

title="✳ ${default:-none}"
[ "$count" -gt 0 ] && title="$title · $count"
echo "$title"
echo "---"
echo "Global default (new sessions in every terminal) | size=11 color=gray"

if [ -z "$names" ]; then
  echo "No profiles yet — run: csw add NAME | color=gray"
fi
for n in $names; do
  info="$("$CSW" show "$n" 2>/dev/null)"
  account="$(printf '%s\n' "$info" | sed -n 's/^account: *//p')"
  auth="$(printf '%s\n' "$info" | sed -n 's/^auth: *//p')"
  if [ "$n" = "$default" ]; then mark="●"; else mark="○"; fi
  echo "$mark $n   $account | bash=\"$CSW\" param1=default param2=$n terminal=false refresh=true"
  echo "--Open new Claude session as $n | bash=\"$CSW\" param1=open param2=$n param3=$HOME terminal=false"
  echo "--Make global default | bash=\"$CSW\" param1=default param2=$n terminal=false refresh=true"
  [ "$auth" = login ] && echo "--Log in… | bash=\"$CSW\" param1=login param2=$n terminal=true"
done
echo "---"
echo "No default (plain claude) | bash=\"$CSW\" param1=default param2=--clear terminal=false refresh=true"
echo "---"
echo "Running sessions ($count)"
if [ -n "$sessions" ]; then
  printf '%s\n' "$sessions" | while read -r pid prof tool _d _t dir; do
    echo "--$prof · $tool · $dir (pid $pid) | font=Menlo size=11"
  done
fi
echo "Refresh | refresh=true"
