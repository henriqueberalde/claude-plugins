#!/usr/bin/env bash
# SubagentStop for the implementer: it cannot finish while the build or tests are red.
# Commands come from config .build / .test; if neither is set, this hook does nothing.
# Gives up after 3 blocked attempts so it can't loop forever; the reviewer then sees the failures.
set -euo pipefail
here=$(dirname "$(realpath "$0")")
source "$here/lib.sh"

input=$(cat)
agent_type=$(jq -r '.agent_type // empty' <<<"$input")
if [[ -n "$agent_type" && "$(role_of "$agent_type")" != implementer ]]; then
  exit 0
fi

build=$(cfg_list '.build')
test=$(cfg_list '.test')
[[ -z "$build" && -z "$test" ]] && exit 0

key=$(jq -r '[.session_id, .agent_id] | map(select(. != null)) | join("-") | if . == "" then "default" else . end' <<<"$input")
counter="${TMPDIR:-/tmp}/sdd-workflow-require-green-${key}"
attempts=$(( $(cat "$counter" 2>/dev/null || echo 0) + 1 ))
echo "$attempts" >"$counter"

if (( attempts > 3 )); then
  rm -f "$counter"
  exit 0
fi

cd "$PROJECT_DIR"

if [[ -n "$build" ]] && ! out=$(bash -c "$build" 2>&1); then
  printf 'Build is failing (attempt %d/3). Fix it before finishing:\n%s\n' \
    "$attempts" "$(tail -40 <<<"$out")" >&2
  exit 2
fi

if [[ -n "$test" ]] && ! out=$(bash -c "$test" 2>&1); then
  printf 'Tests are failing (attempt %d/3). Fix production code, not tests:\n%s\n' \
    "$attempts" "$(tail -40 <<<"$out")" >&2
  exit 2
fi

rm -f "$counter"
exit 0
