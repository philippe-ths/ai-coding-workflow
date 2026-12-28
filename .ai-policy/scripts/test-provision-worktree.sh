#!/usr/bin/env bash
set -u

ROOT_DIR="$(git rev-parse --show-toplevel)"
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_PREFIX
SANDBOX="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$SANDBOX"' EXIT

pass=0
fail=0
check() {
  local label="$1"
  shift
  if "$@"; then pass=$((pass + 1)); echo "  PASS: $label"; else fail=$((fail + 1)); echo "  FAIL: $label" >&2; fi
}
is_clean() { [ -z "$(git -C "$1" status --porcelain)" ]; }
absent() { [ ! -e "$1" ] && [ ! -L "$1" ]; }
holds() { [ "$(cat "$1" 2>/dev/null)" = "$2" ]; }

MAIN="$SANDBOX/ma in"
mkdir -p "$MAIN"
cd "$MAIN" || exit 1
git init -q -b main
git config user.email t@example.test
git config user.name t
git config core.hooksPath .githooks
printf '%s\n' .ai-policy/ .githooks/ .claude/ .worktreeinclude .env ai-workflow.md > .gitignore
git add .gitignore
git commit -qm seed
mkdir -p .ai-policy/scripts .ai-policy/hooks .ai-policy/state .githooks .claude/skills/one ".claude/worktrees"
cp "$ROOT_DIR/.ai-policy/scripts/provision-worktree.sh" .ai-policy/scripts/ 2>/dev/null
cp "$ROOT_DIR/.githooks/post-checkout" .githooks/ 2>/dev/null
echo hook > .ai-policy/hooks/guard.sh
chmod +x .ai-policy/hooks/guard.sh
echo passed > .ai-policy/state/validation.status
echo settings > .claude/settings.json
echo local > .claude/settings.local.json
echo one > ".claude/skills/one/with space.txt"
echo workflow > ai-workflow.md
echo secret > .env
printf '%s\n' .env \
  "# >>> ai-workflow (vendored, managed by installer) >>>" \
  /ai-workflow.md /.ai-policy/hooks/ /.ai-policy/scripts/ /.githooks/ /.claude/settings.json /.claude/skills/ \
  "# <<< ai-workflow <<<" > .worktreeinclude

echo "a worktree made by git gets the workflow files:"
git worktree add -q .claude/worktrees/a -b a >/dev/null 2>&1
W="$MAIN/.claude/worktrees/a"
check "policy hook copied" holds "$W/.ai-policy/hooks/guard.sh" hook
check "policy hook still executable" test -x "$W/.ai-policy/hooks/guard.sh"
check "git hooks copied" test -x "$W/.githooks/post-checkout"
check "agent settings copied" holds "$W/.claude/settings.json" settings
check "a path with a space copied" holds "$W/.claude/skills/one/with space.txt" one
check "workflow file copied" holds "$W/ai-workflow.md" workflow
check "recorded validation pass left behind" absent "$W/.ai-policy/state/validation.status"
check "local settings left behind" absent "$W/.claude/settings.local.json"
check "other worktrees not nested" absent "$W/.claude/worktrees"
check "the repository's own list lines left to Claude Code" absent "$W/.env"
check "worktree is clean" is_clean "$W"

echo "every way git makes one:"
( cd "$W" && git worktree add -q --detach "$SANDBOX/b" >/dev/null 2>&1 )
check "from inside another worktree" test -f "$SANDBOX/b/.ai-policy/hooks/guard.sh"
( cd "$SANDBOX" && git -C "$MAIN" worktree add -q --detach "$SANDBOX/c" >/dev/null 2>&1 )
check "from outside the repository" test -f "$SANDBOX/c/.ai-policy/hooks/guard.sh"

echo "what a worktree already has is kept:"
echo mine > "$SANDBOX/c/.claude/settings.json"
rm "$SANDBOX/c/ai-workflow.md" "$SANDBOX/c/.ai-policy/hooks/guard.sh"
ln -s nowhere "$SANDBOX/c/.ai-policy/hooks/guard.sh"
bash "$MAIN/.ai-policy/scripts/provision-worktree.sh" "$SANDBOX/c" >/dev/null 2>&1
check "a link to nowhere kept" test -L "$SANDBOX/c/.ai-policy/hooks/guard.sh"
check "changed file kept" holds "$SANDBOX/c/.claude/settings.json" mine
check "missing file restored by hand run" holds "$SANDBOX/c/ai-workflow.md" workflow
git worktree add -q --no-checkout --detach "$SANDBOX/d" >/dev/null 2>&1
git -C "$SANDBOX/d" reset -q --hard >/dev/null 2>&1
rm -rf "$SANDBOX/d/.ai-policy"
printf '%s\n' .ai-policy >> .git/info/exclude
ln -s "$MAIN/.ai-policy" "$SANDBOX/d/.ai-policy"
bash "$MAIN/.ai-policy/scripts/provision-worktree.sh" "$SANDBOX/d" >/dev/null 2>&1
check "linked folder left as a link" test -L "$SANDBOX/d/.ai-policy"
check "files beside a linked folder still copied" test -f "$SANDBOX/d/.claude/settings.json"

echo "a branch that commits a link where a workflow folder goes:"
mkdir "$SANDBOX/outside"
git checkout -q -b linked
printf '%s\n' .ai-policy .githooks/ .worktreeinclude .env ai-workflow.md .claude/worktrees/ > .gitignore
mv .claude "$SANDBOX/claude-aside"
ln -s "$SANDBOX/outside" .claude
git add .gitignore .claude
git commit -qm linked
git checkout -q main
rm -rf .claude
mv "$SANDBOX/claude-aside" .claude
git worktree add -q "$SANDBOX/i" linked >/dev/null 2>&1
check "nothing written through the link" test -z "$(ls -A "$SANDBOX/outside")"
check "the other files still copied" test -x "$SANDBOX/i/.githooks/post-checkout"

echo "a branch that does not ignore a path:"
git checkout -q -b unignored
printf '%s\n' .ai-policy/ .githooks/ .worktreeinclude .env ai-workflow.md .claude/worktrees/ .claude/settings.local.json > .gitignore
git commit -qam unignored
git checkout -q main
out="$(git worktree add -q "$SANDBOX/e" unignored 2>&1)"
check "unignored file not left as clutter" absent "$SANDBOX/e/.claude/settings.json"
check "worktree is clean" is_clean "$SANDBOX/e"
( cd "$SANDBOX/e" && printf '%s\n' .claude/ >> .gitignore && eval "$(sed -n 's/.*then run: //p' <<< "$out")" ) >/dev/null 2>&1
check "the printed command repairs it once the branch ignores the path" test -f "$SANDBOX/e/.claude/settings.json"
check "the gap is named" grep -q '.claude/settings.json' <<< "$out"
check "in one line" test "$(grep -c 'not copied' <<< "$out")" -eq 1

echo "a git environment left over from another repository:"
git init -q "$SANDBOX/other"
rm "$SANDBOX/c/ai-workflow.md"
GIT_DIR="$SANDBOX/other/.git" bash "$MAIN/.ai-policy/scripts/provision-worktree.sh" "$SANDBOX/c" >/dev/null 2>&1
check "is ignored" holds "$SANDBOX/c/ai-workflow.md" workflow

echo "never in the way:"
echo changed > "$MAIN/.ai-policy/hooks/later.sh"
git -C "$SANDBOX/b" checkout -q -b switched >/dev/null 2>&1
check "a branch switch copies nothing" absent "$SANDBOX/b/.ai-policy/hooks/later.sh"
mv .worktreeinclude list.off
check "no list: worktree still made" git worktree add -q --detach "$SANDBOX/f"
check "no list: the script itself succeeds" bash .ai-policy/scripts/provision-worktree.sh "$SANDBOX/f"
cp .gitignore ignore.off
echo "# >>> ai-workflow (vendored, managed by installer) >>>" >> .gitignore
echo .env > .worktreeinclude
out="$(git worktree add -q --detach "$SANDBOX/j" 2>&1)"
check "a replaced list: worktree still made" test -d "$SANDBOX/j"
check "a replaced list is reported" grep -q 'has lost the ai-workflow block' <<< "$out"
mv ignore.off .gitignore
mv list.off .worktreeinclude
mv .ai-policy/scripts/provision-worktree.sh script.off
check "no script: worktree still made" git worktree add -q --detach "$SANDBOX/g"
mv script.off .ai-policy/scripts/provision-worktree.sh
chmod 000 .ai-policy/hooks/guard.sh
check "unreadable file: worktree still made" git worktree add -q --detach "$SANDBOX/h" 2>/dev/null
check "unreadable file: the rest copied" test -f "$SANDBOX/h/.claude/settings.json"
chmod 755 .ai-policy/hooks/guard.sh
bash .ai-policy/scripts/provision-worktree.sh "$MAIN" >/dev/null 2>&1
check "main checkout untouched" holds "$MAIN/.claude/settings.json" settings

echo
echo "Results: $pass passed, $fail failed."
[ "$fail" -eq 0 ]
