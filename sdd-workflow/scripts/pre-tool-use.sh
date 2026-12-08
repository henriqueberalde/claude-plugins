#!/usr/bin/env bash
# PreToolUse dispatcher. Plugin agents can't carry their own hooks, so this one hook
# reads agent_type from the input and applies the matching role's guards.
set -euo pipefail
here=$(dirname "$(realpath "$0")")
source "$here/lib.sh"

input=$(cat)
tool=$(jq -r '.tool_name // empty' <<<"$input")
role=$(role_of "$(jq -r '.agent_type // empty' <<<"$input")")

case "$tool" in
  Bash)
    "$here/guard-bash.sh" "$role" <<<"$input"
    ;;
  Write|Edit|MultiEdit|NotebookEdit)
    [[ -z "$role" ]] && exit 0   # main session and other agents: no path scope
    "$here/guard-paths.sh" "$role" <<<"$input"
    ;;
esac
exit 0
