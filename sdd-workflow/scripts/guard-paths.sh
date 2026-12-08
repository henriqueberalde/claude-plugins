#!/usr/bin/env bash
# Allows a write only when the target path, relative to the project root, matches one of
# the role's globs: config .writable[role], or the defaults below.
# Usage: guard-paths.sh <role>   (hook JSON on stdin)
set -euo pipefail
here=$(dirname "$(realpath "$0")")
source "$here/lib.sh"

role=$1
input=$(cat)
path=$(jq -r '.tool_input.file_path // .tool_input.notebook_path // empty' <<<"$input")
[[ -z "$path" ]] && exit 0

if cfg_has ".writable[\"$role\"]"; then
  mapfile -t globs < <(cfg_list ".writable[\"$role\"]")
else
  case "$role" in
    planner)     globs=('specs/*') ;;
    test-writer) globs=('tests/*') ;;
    implementer) globs=('src/*' 'specs/*/tasks.md') ;;
    *)           globs=() ;;   # reviewer: read-only
  esac
fi

root=$(realpath -m -- "$PROJECT_DIR")
abs=$(realpath -m -- "$path")
if [[ "$abs" != "$root"/* ]]; then
  echo "Blocked: $path is outside the project." >&2
  exit 2
fi

rel=${abs#"$root"/}
for pattern in "${globs[@]}"; do
  # shellcheck disable=SC2053  # intentional glob match
  [[ "$rel" == $pattern ]] && exit 0
done

echo "Blocked: the $role agent may only write to [${globs[*]:-nothing}]; '$rel' is outside its scope. Report the needed change in your handoff instead." >&2
exit 2
