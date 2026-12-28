#!/usr/bin/env bash
set -u

unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_PREFIX
BEGIN_MARK="# >>> ai-workflow (vendored, managed by installer) >>>"
END_MARK="# <<< ai-workflow <<<"

WORKTREE="$(git -C "${1:-.}" rev-parse --show-toplevel 2>/dev/null)" || exit 0
MAIN="$(git -C "$WORKTREE" worktree list --porcelain 2>/dev/null | sed -n '1s/^worktree //p')"
[ -n "$MAIN" ] && [ -f "$MAIN/.worktreeinclude" ] || exit 0
[ "$MAIN" -ef "$WORKTREE" ] && exit 0

listed=()
while IFS= read -r entry; do
  listed+=(":(top,literal)${entry%/}")
done < <(LC_ALL=C awk -v b="$BEGIN_MARK" -v e="$END_MARK" '$0 == b { on = 1; next } $0 == e { on = 0 } on && NF' "$MAIN/.worktreeinclude")
[ "${#listed[@]}" -gt 0 ] || exit 0

missing="$(mktemp)" || exit 0
trap 'rm -f "$missing"' EXIT
while IFS= read -r -d '' file; do
  [ -e "$WORKTREE/$file" ] || [ -L "$WORKTREE/$file" ] || printf '%s\0' "$file"
done < <(git -C "$MAIN" ls-files -z --others -- "${listed[@]}") > "$missing"

copied=0
while IFS= read -r -d '' file; do
  mkdir -p "$WORKTREE/$(dirname "$file")" && cp -pP "$MAIN/$file" "$WORKTREE/$file" && copied=$((copied + 1))
done < <(git -C "$WORKTREE" check-ignore -z --stdin < "$missing" 2>/dev/null)

skipped=""
while IFS= read -r -d '' file; do
  [ -e "$WORKTREE/$file" ] || [ -L "$WORKTREE/$file" ] || skipped="$skipped $file"
done < "$missing"

[ "$copied" -eq 0 ] || echo "ai-workflow: copied $copied file(s) into this worktree from $MAIN"
[ -z "$skipped" ] || echo "ai-workflow: not copied, because they cannot be read or this branch does not ignore them:$skipped" >&2
exit 0
