#!/usr/bin/env bash
set -u

unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_PREFIX
BEGIN_MARK="# >>> ai-workflow (vendored, managed by installer) >>>"
END_MARK="# <<< ai-workflow <<<"

WORKTREE="$(git -C "${1:-.}" rev-parse --show-toplevel 2>/dev/null)" || exit 0
MAIN="$(git -C "$WORKTREE" worktree list --porcelain 2>/dev/null | sed -n '1s/^worktree //p')"
[ -n "$MAIN" ] || exit 0

listed=()
while IFS= read -r entry; do
  entry="${entry#/}"
  listed+=(":(top,literal)${entry%/}")
done < <(LC_ALL=C awk -v b="$BEGIN_MARK" -v e="$END_MARK" '$0 == b { on = 1; next } $0 == e { on = 0 } on && NF' "$MAIN/.worktreeinclude" 2>/dev/null)
if [ "${#listed[@]}" -eq 0 ]; then
  ! grep -Fxq -- "$BEGIN_MARK" "$MAIN/.gitignore" 2>/dev/null \
    || echo "ai-workflow: no workflow files copied, so checks will not run in this worktree: $MAIN/.worktreeinclude has lost the ai-workflow block. Update the workflow in $MAIN to restore it." >&2
  exit 0
fi

present() { [ -e "$WORKTREE/$1" ] || [ -L "$WORKTREE/$1" ]; }

under_a_link() {
  local parent="$1"
  while [ "$parent" != "${parent%/*}" ]; do
    parent="${parent%/*}"
    [ -L "$WORKTREE/$parent" ] && return 0
  done
  return 1
}

missing="$(mktemp)" || exit 0
trap 'rm -f "$missing"' EXIT
while IFS= read -r -d '' file; do
  present "$file" || under_a_link "$file" || printf '%s\0' "$file"
done < <(git -C "$MAIN" ls-files -z --others -- "${listed[@]}") > "$missing"

copied=0
while IFS= read -r -d '' file; do
  dir="$WORKTREE/$file"
  dir="${dir%/*}"
  [ -d "$dir" ] || mkdir -p "$dir" || continue
  cp -P "$MAIN/$file" "$WORKTREE/$file" && copied=$((copied + 1))
done < <(git -C "$WORKTREE" check-ignore -z --stdin < "$missing" 2>/dev/null)

left=0
example=""
while IFS= read -r -d '' file; do
  present "$file" && continue
  left=$((left + 1))
  example="${example:-$file}"
done < "$missing"

[ "$copied" -eq 0 ] || echo "ai-workflow: copied $copied file(s) into this worktree from $MAIN"
[ "$left" -eq 0 ] || echo "ai-workflow: $left file(s) not copied, such as $example, so some checks may not run here. Either they cannot be read, or this branch's .gitignore lacks the ai-workflow block; add it, then run: \"$MAIN/.ai-policy/scripts/provision-worktree.sh\" \"$WORKTREE\"" >&2
exit 0
