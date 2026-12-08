#!/usr/bin/env bash
# Bash guard. Usage: guard-bash.sh <role>   (hook JSON on stdin; role "" = main session)
#   everyone    : generic blocklist + config .bashBlocklist; no `gh pr merge`;
#                 no commit/push on protected branches (config .protectedBranches,
#                 default main/master); no force, delete or mirror pushes
#   subagents   : also no git commit / git push (the main session commits)
#   reviewer    : every command segment must be on the read-only allowlist
#   planner     : read-only allowlist + Spec Kit scripts
#   test-writer / implementer: may not modify config .shellProtected[role] dirs
#                 (defaults: src/ and tests/ respectively)
set -euo pipefail
here=$(dirname "$(realpath "$0")")
source "$here/lib.sh"

role=${1:-}
cmd=$(jq -r '.tool_input.command // empty')
[[ -z "$cmd" ]] && exit 0

deny() { echo "Blocked by sdd-workflow guard-bash (${role:-main}): $1" >&2; exit 2; }

# 1. Blocked for everyone
blocklist=(
  'git[[:space:]]+reset[[:space:]]+--hard'
  'git[[:space:]]+clean'
  'rm[[:space:]]+-[a-zA-Z]*(rf|fr)'
  '(^|[[:space:]/"'"'"'])\.env([[:space:].]|$)'
  '(curl|wget)[^|]*\|[[:space:]]*(ba|z)?sh'
)
mapfile -t extra < <(cfg_list '.bashBlocklist')
blocklist+=("${extra[@]}")
[[ -n "$role" ]] && blocklist+=('git[[:space:]]+(commit|push)')

for p in "${blocklist[@]}"; do
  [[ -z "$p" ]] && continue
  grep -Eq -- "$p" <<<"$cmd" && deny "command matches forbidden pattern /$p/"
done

# 1b. Branch rules for whoever may commit/push (the main session): never on a protected
#     branch, no force/delete/mirror pushes, and pull requests are merged by a human.
mapfile -t protected_branches < <(cfg_list '.protectedBranches')
(( ${#protected_branches[@]} )) || protected_branches=(main master)
current=$(git -C "$PROJECT_DIR" symbolic-ref --short -q HEAD 2>/dev/null || true)
is_protected() { local b=$1 p; for p in "${protected_branches[@]}"; do [[ "$b" == "$p" ]] && return 0; done; return 1; }

grep -Eq 'gh[[:space:]]+pr[[:space:]]+merge' <<<"$cmd" && deny "pull requests are merged by a human on GitHub"

while IFS= read -r seg; do
  read -ra words <<<"$seg"
  # "git [-C dir] [-c k=v] <sub>" as the command word (after any VAR=value prefixes)
  sub="" ; i=0
  while [[ "${words[i]:-}" == [A-Za-z_]*=* ]]; do i=$((i + 1)); done
  if [[ "${words[i]:-}" == git ]]; then
    i=$((i + 1))
    while [[ "${words[i]:-}" == -C || "${words[i]:-}" == -c ]]; do i=$((i + 2)); done
    sub=${words[i]:-}
  fi
  case "$sub" in
    commit)
      is_protected "$current" && deny "no commits on protected branch '$current'. Create a feature branch first (Spec Kit's create-new-feature.sh, or git switch -c <name>)"
      ;;
    push)
      targets=()
      for a in "${words[@]:i+1}"; do
        case "$a" in
          -f|--force|--force-with-lease*|--force-if-includes|-d|--delete|--mirror|--all|--prune)
            deny "'git push $a' is not allowed" ;;
          -*) ;;
          +*) deny "force-push refspec '$a' is not allowed" ;;
          :*) deny "deleting a remote branch ('$a') is not allowed" ;;
          *)  targets+=("$a") ;;
        esac
      done
      refspecs=("${targets[@]:1}")   # the first non-option word is the remote
      if (( ${#refspecs[@]} == 0 )) && is_protected "$current"; then
        deny "pushing protected branch '$current' is not allowed; push a feature branch and open a pull request"
      fi
      for r in "${refspecs[@]}"; do
        dst=${r##*:}; dst=${dst#refs/heads/}
        [[ "$dst" == HEAD ]] && dst=$current
        is_protected "$dst" && deny "pushing to protected branch '$dst' is not allowed; open a pull request instead"
      done
      ;;
  esac
done < <(sed -E 's/(&&|\|\||;|\|)/\n/g' <<<"$cmd")

# 2. Directories this role may not modify through the shell (closes the sed -i / > loophole)
if cfg_has ".shellProtected[\"$role\"]"; then
  mapfile -t protected < <(cfg_list ".shellProtected[\"$role\"]")
else
  case "$role" in
    test-writer) protected=('src/') ;;
    implementer) protected=('tests/') ;;
    *)           protected=() ;;
  esac
fi
for dir in "${protected[@]}"; do
  [[ -z "$dir" ]] && continue
  grep -Eq -- "(sed[[:space:]]+-i|perl[[:space:]]+-p?i|tee|>|mv|cp|rm|touch)[^;&|]*(^|[[:space:]/\"'])${dir}" <<<"$cmd" \
    && deny "the $role agent may not modify ${dir}"
done

# 3. Allowlist profiles
readonly_cmds='ls|cat|head|tail|wc|grep|rg|find|tree|sort|uniq|diff|jq|echo|pwd|git (status|diff|log|show|blame|branch|rev-parse|ls-files)'
mapfile -t extra_ro < <(cfg_list '.readonlyCommands')
for c in "${extra_ro[@]}"; do [[ -n "$c" ]] && readonly_cmds+="|$c"; done

case "$role" in
  reviewer) allowed=$readonly_cmds ;;
  planner)  allowed="$readonly_cmds|(\./)?\.specify/scripts/bash/[A-Za-z0-9_-]+\.sh" ;;
  *) exit 0 ;;
esac

grep -Eq '\$\(|`|>' <<<"$cmd" && deny "command substitution and output redirection are not allowed"

while IFS= read -r seg; do
  seg=$(sed -E 's/^[[:space:]]+//' <<<"$seg")
  [[ -z "$seg" ]] && continue
  grep -Eq "^(${allowed})([[:space:]]|$)" <<<"$seg" || deny "'$seg' is not on the $role allowlist"
done < <(sed -E 's/(&&|\|\||;|\|)/\n/g' <<<"$cmd")

exit 0
