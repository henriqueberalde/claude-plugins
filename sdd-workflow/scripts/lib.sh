#!/usr/bin/env bash
# Shared helpers for the sdd-workflow hooks.
# Per-project settings live in <project>/.claude/sdd-workflow/config.json (see templates/config.json).

PROJECT_DIR=${CLAUDE_PROJECT_DIR:-$PWD}
CONFIG_FILE="$PROJECT_DIR/.claude/sdd-workflow/config.json"

# cfg_list <role-or-key> <jq path>: prints one value per line; nothing if unset.
cfg_list() {
  [[ -f "$CONFIG_FILE" ]] || return 0
  jq -r "$1 // empty | if type == \"array\" then .[] else . end" "$CONFIG_FILE"
}

# cfg_has <jq path>: true when the key exists in the config (even as an empty array).
cfg_has() {
  [[ -f "$CONFIG_FILE" ]] && jq -e "$1 != null" "$CONFIG_FILE" >/dev/null
}

# role_of <agent_type>: maps an agent type to one of this plugin's roles, or "" (main session / other agents).
role_of() {
  local t=${1#sdd-workflow:}
  case "$t" in
    planner|test-writer|implementer|reviewer) echo "$t" ;;
    *) echo "" ;;
  esac
}
