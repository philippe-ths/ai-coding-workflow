#!/usr/bin/env bash
set -eu

# PreToolUse hook for Claude Code.
# Blocks Bash git commands (commit, push) when on a protected branch.
# Reads tool_input and cwd from JSON on stdin.
# Exit 2 = block, exit 0 = allow.

ROOT_DIR="$(git rev-parse --show-toplevel)"
# shellcheck disable=SC1091
. "$ROOT_DIR/.ai-policy/policy.env"

INPUT="$(cat)"
COMMAND="$(printf '%s' "$INPUT" | jq -r '.tool_input.command // empty')"

# The command runs in the session's cwd, which can be a git worktree on another
# branch than the checkout the hook was started in. Every branch and tag read
# below is about the repository the command will touch, so it runs there.
SESSION_CWD="$(printf '%s' "$INPUT" | jq -r '.cwd // empty')"
if [ -n "$SESSION_CWD" ] && [ -d "$SESSION_CWD" ]; then
  cd "$SESSION_CWD"
fi

# Only check git commit and git push commands.
case "$COMMAND" in
  git\ commit*|git\ push*) ;;
  *) exit 0 ;;
esac

# Tag-only pushes do not modify a branch and are allowed on protected branches.
# The authoritative safety net is check-push-refs.sh, invoked by the pre-push
# git hook, which inspects the resolved refs git is actually about to write.
# Everything in this file is a usability-layer heuristic working from a command
# string: it fires before the command runs, so it gives a better error, but it
# can be defeated by shell constructs it cannot parse. When the two disagree,
# the pre-push check is correct.
is_tag_push() {
  local cmd="$1"
  # git commit never creates a tag push; only applies to push commands.
  case "$cmd" in
    git\ push*) ;;
    *) return 1 ;;
  esac

  # --tags or --mirror-with-tags flags → tag push if not combined with branch refs.
  case " $cmd " in
    *\ --tags\ *|*\ --tags) return 0 ;;
  esac

  # Explicit refs/tags/ refspec anywhere in the command.
  case "$cmd" in
    *refs/tags/*) return 0 ;;
  esac

  # "git push <remote> tag <name>" form.
  if printf '%s' "$cmd" | grep -Eq '\bpush\b[^|;&]*\btag\b[[:space:]]+[^[:space:]]+'; then
    return 0
  fi

  # "git push <remote> <name>" where <name> is a tag in the current repo.
  # Strip git/push and known flag-words, then take the last positional token.
  local args
  args="$(printf '%s' "$cmd" | sed -E 's/^[[:space:]]*git[[:space:]]+push[[:space:]]*//')"
  # Remove flags (tokens starting with -) to find positional args.
  local positional last=""
  for token in $args; do
    case "$token" in
      -*) continue ;;
      *) positional="$token"; last="$token" ;;
    esac
  done
  if [ -n "$last" ] && [ "$last" != "$positional" ]; then
    : # unreachable; keep shellcheck happy
  fi
  if [ -n "$last" ]; then
    if git tag -l "$last" 2>/dev/null | grep -qx "$last"; then
      # Also ensure it is not simultaneously a branch name.
      if ! git rev-parse --verify --quiet "refs/heads/$last" >/dev/null 2>&1; then
        return 0
      fi
    fi
  fi

  return 1
}

# One parse, two questions: what does this command write to, and is it only
# deleting? Both are read from the same tokens so they cannot drift apart or
# reach different conclusions about the same command.
#
# The parse works from a command string, so it is approximate: a flag taking a
# separate value shifts the positional count, and the remote and every target
# are then read one token out. The limitation belongs to the parse rather than
# to either question, which is why it is stated here once. check-push-refs.sh
# reads the refs git actually resolved and is unaffected by it; when the two
# disagree, it is correct.
#
# Sets, for a `git push` command:
#   PUSH_TARGETS    destination branch name per refspec, space-separated
#   PUSH_REFSPECS   how many refspecs were given
#   PUSH_DELETIONS  how many of those are deletions
# Anything that is not a push leaves the counts at zero and returns 1.
parse_push_command() {
  local cmd="$1"
  PUSH_TARGETS=""
  PUSH_REFSPECS=0
  PUSH_DELETIONS=0

  case "$cmd" in
    git\ push*) ;;
    *) return 1 ;;
  esac

  local args
  args="$(printf '%s' "$cmd" | sed -E 's/^[[:space:]]*git[[:space:]]+push[[:space:]]*//')"

  local delete_flag=false seen_remote=false target
  for token in $args; do
    case "$token" in
      --delete|-d) delete_flag=true; continue ;;
      -*) continue ;;
    esac

    # The first positional is the remote, not a refspec.
    if [ "$seen_remote" = false ]; then
      seen_remote=true
      continue
    fi

    PUSH_REFSPECS=$((PUSH_REFSPECS + 1))

    # Refspec forms: <dst>, <src>:<dst>, :<dst> (delete), +<src>:<dst> (force).
    target="${token#+}"
    case "$target" in
      *:*) target="${target##*:}" ;;
    esac
    PUSH_TARGETS="$PUSH_TARGETS ${target#refs/heads/}"

    # `:<dst>` with an empty source is the refspec form of a deletion.
    case "$token" in
      :?*) PUSH_DELETIONS=$((PUSH_DELETIONS + 1)) ;;
    esac
  done

  # --delete applies to the whole command, wherever in it the flag appears, so
  # it is settled after the loop rather than per token.
  if [ "$delete_flag" = true ]; then
    PUSH_DELETIONS="$PUSH_REFSPECS"
  fi

  return 0
}

# Does an explicit refspec name a protected branch as its target?
# `git push origin HEAD:main` writes to a protected branch while the current
# branch is unprotected, so the current-branch check below cannot see it.
targets_protected_branch() {
  local target protected
  for target in $PUSH_TARGETS; do
    for protected in $PROTECTED_BRANCHES; do
      if [ "$target" = "$protected" ]; then
        return 0
      fi
    done
  done

  return 1
}

# Does the command only delete refs? A deletion writes to no branch's contents,
# so the current-branch rule below does not apply to it. A deletion naming a
# protected branch was already rejected above, so what reaches here removes
# unprotected refs only. Post-merge cleanup deletes the merged branch from the
# protected branch it just switched back to; without this it is always blocked.
#
# A command naming no refspec at all is not a deletion: `git push --delete` on
# its own names nothing, and plain `git push` implies its target from the
# current branch, which is exactly what the rule below is for.
is_delete_only_push() {
  [ "$PUSH_REFSPECS" -gt 0 ] && [ "$PUSH_DELETIONS" -eq "$PUSH_REFSPECS" ]
}

refuse_protected_target() {
  targets_protected_branch || return 0
  echo "Blocked: '$1' targets protected branch." >&2
  echo "The refspec writes to a protected branch even though the current branch is not one." >&2
  if [ "${2:-}" = "whole command" ]; then
    echo "If the push names another branch, text after it was read as its target: run the push as a command of its own." >&2
  fi
  echo "Open a pull request instead; merging it is the human's decision." >&2
  exit 2
}

refuse_on_protected_branch() {
  local current protected
  current="$("$ROOT_DIR/.ai-policy/scripts/current-branch.sh")"
  for protected in $PROTECTED_BRANCHES; do
    if [ "$current" = "$protected" ]; then
      echo "Blocked: '$1' on protected branch '$current'." >&2
      echo "Create or switch to an issue-scoped branch before continuing." >&2
      exit 2
    fi
  done
}

writes_no_branch() {
  local token seen_remote=false named=0
  for token in ${1#git push}; do
    case "$token" in
      --tags) named=1; continue ;;
      -*) continue ;;
    esac
    if [ "$seen_remote" = false ]; then
      seen_remote=true
      continue
    fi
    token="${token#+}"
    named=1
    case "$token" in
      :?*|refs/tags/*|*:refs/tags/*) continue ;;
    esac
    git show-ref --verify --quiet "refs/tags/$token" || return 1
    if git show-ref --verify --quiet "refs/heads/$token"; then
      return 1
    fi
  done
  [ "$named" -eq 1 ]
}

judge_recognised_push() {
  parse_push_command "$1"
  refuse_protected_target "$1"
  if writes_no_branch "$1" || is_delete_only_push; then
    return 0
  fi
  refuse_on_protected_branch "$1"
}

judge_as_one_string() {
  if is_tag_push "$1"; then
    return 0
  fi
  parse_push_command "$1" || :
  refuse_protected_target "$1" "whole command"
  if is_delete_only_push; then
    return 0
  fi
  refuse_on_protected_branch "$1"
}

SEPARATOR="$(printf '\037')"
READING=""
case "$COMMAND" in
  git\ push*) READING="$(printf '%s\n' "$COMMAND" | LC_ALL=C awk -f "$ROOT_DIR/.ai-policy/hooks/known-commands.awk" 2>/dev/null)" || READING="" ;;
esac

RECOGNISED="no"
while IFS="$SEPARATOR" read -r KIND STEP; do
  case "$KIND" in
    known) RECOGNISED="yes" ;;
    push) judge_recognised_push "$STEP" ;;
    commit) refuse_on_protected_branch "$STEP" ;;
  esac
done < <(printf '%s\n' "$READING")

if [ "$RECOGNISED" = "no" ]; then
  judge_as_one_string "$COMMAND"
fi

exit 0
