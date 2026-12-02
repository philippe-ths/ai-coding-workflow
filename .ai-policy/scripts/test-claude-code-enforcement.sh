#!/usr/bin/env bash
set -eu

# Tests for Claude Code agent-level protected branch enforcement.
# Covers Path 1 (Shell/Bash) and Path 2 (MCP).

ROOT_DIR="$(git rev-parse --show-toplevel)"
TMPDIR_TEST=""
REAL_SCRIPT="$ROOT_DIR/.ai-policy/scripts/current-branch.sh"

cleanup() {
  if [ -n "$TMPDIR_TEST" ] && [ -f "$TMPDIR_TEST/current-branch-backup.sh" ]; then
    cp "$TMPDIR_TEST/current-branch-backup.sh" "$REAL_SCRIPT"
  fi
  if [ -n "$TMPDIR_TEST" ] && [ -d "$TMPDIR_TEST" ]; then
    rm -rf "$TMPDIR_TEST"
  fi
}
trap cleanup EXIT
PASS=0
FAIL=0

assert_blocked() {
  local label="$1"
  local exit_code="$2"
  if [ "$exit_code" -eq 2 ]; then
    PASS=$((PASS + 1))
    echo "  PASS: $label"
  else
    FAIL=$((FAIL + 1))
    echo "  FAIL: $label (expected exit 2, got $exit_code)"
  fi
}

assert_allowed() {
  local label="$1"
  local exit_code="$2"
  if [ "$exit_code" -eq 0 ]; then
    PASS=$((PASS + 1))
    echo "  PASS: $label"
  else
    FAIL=$((FAIL + 1))
    echo "  FAIL: $label (expected exit 0, got $exit_code)"
  fi
}

MCP_HOOK="$ROOT_DIR/.ai-policy/hooks/block-protected-branch-mcp.sh"
BASH_HOOK="$ROOT_DIR/.ai-policy/hooks/block-protected-branch-bash.sh"
MERGE_HOOK="$ROOT_DIR/.ai-policy/hooks/block-pr-merge.sh"

# ── Path 2: MCP tool blocking ──

echo "Path 2 — MCP tool blocking:"

# Test 1: push_files targeting protected branch → blocked
rc=0
printf '{"tool_name":"mcp__github__push_files","tool_input":{"branch":"main","owner":"x","repo":"y","files":[],"message":"m"}}' \
  | "$MCP_HOOK" >/dev/null 2>&1 || rc=$?
assert_blocked "push_files to main" "$rc"

# Test 2: create_or_update_file targeting protected branch → blocked
rc=0
printf '{"tool_name":"mcp__github__create_or_update_file","tool_input":{"branch":"master","owner":"x","repo":"y","path":"f","content":"c","message":"m"}}' \
  | "$MCP_HOOK" >/dev/null 2>&1 || rc=$?
assert_blocked "create_or_update_file to master" "$rc"

# Test 3: delete_file targeting protected branch → blocked
rc=0
printf '{"tool_name":"mcp__github__delete_file","tool_input":{"branch":"main","owner":"x","repo":"y","path":"f","message":"m"}}' \
  | "$MCP_HOOK" >/dev/null 2>&1 || rc=$?
assert_blocked "delete_file on main" "$rc"

# Test 4: create_pull_request with base=main → allowed (PRs target a branch for review, not a direct write)
rc=0
printf '{"tool_name":"mcp__github__create_pull_request","tool_input":{"base":"main","head":"feature/x","owner":"x","repo":"y","title":"t"}}' \
  | "$MCP_HOOK" >/dev/null 2>&1 || rc=$?
assert_allowed "create_pull_request base=main" "$rc"

# Test 5: push_files targeting non-protected branch → allowed
rc=0
printf '{"tool_name":"mcp__github__push_files","tool_input":{"branch":"feature/foo","owner":"x","repo":"y","files":[],"message":"m"}}' \
  | "$MCP_HOOK" >/dev/null 2>&1 || rc=$?
assert_allowed "push_files to feature/foo" "$rc"

# Test 6: merge_pull_request names no branch, so the branch hook cannot judge
# it and allows it. block-pr-merge.sh is what blocks it. Both are asserted:
# the first records why the branch hook alone was never sufficient.
rc=0
printf '{"tool_name":"mcp__github__merge_pull_request","tool_input":{"owner":"x","repo":"y","pullNumber":1}}' \
  | "$MCP_HOOK" >/dev/null 2>&1 || rc=$?
assert_allowed "merge_pull_request passes the branch hook (names no branch)" "$rc"

rc=0
printf '{"tool_name":"mcp__github__merge_pull_request","tool_input":{"owner":"x","repo":"y","pullNumber":1}}' \
  | "$MERGE_HOOK" >/dev/null 2>&1 || rc=$?
assert_blocked "merge_pull_request blocked by block-pr-merge" "$rc"

# Test 6c: the shell route to the same end state.
rc=0
printf '{"tool_name":"Bash","tool_input":{"command":"gh pr merge 12 --squash --delete-branch"}}' \
  | "$MERGE_HOOK" >/dev/null 2>&1 || rc=$?
assert_blocked "gh pr merge blocked by block-pr-merge" "$rc"

# Test 6a: create_ref with tag ref → allowed (tags do not modify a branch)
rc=0
printf '{"tool_name":"mcp__github__create_ref","tool_input":{"ref":"refs/tags/v1.0.0","sha":"abc","owner":"x","repo":"y"}}' \
  | "$MCP_HOOK" >/dev/null 2>&1 || rc=$?
assert_allowed "create_ref refs/tags/v1.0.0" "$rc"

# Test 6b: create_ref with branch ref pointing to protected branch → blocked
rc=0
printf '{"tool_name":"mcp__github__create_ref","tool_input":{"ref":"refs/heads/main","sha":"abc","owner":"x","repo":"y"}}' \
  | "$MCP_HOOK" >/dev/null 2>&1 || rc=$?
assert_blocked "create_ref refs/heads/main" "$rc"

# ── Path 1: Shell/Bash blocking ──

echo "Path 1 — Shell/Bash blocking:"

CURRENT_BRANCH="$(git rev-parse --abbrev-ref HEAD)"

if [ "$CURRENT_BRANCH" = "main" ] || [ "$CURRENT_BRANCH" = "master" ]; then
  # On a protected branch — commit and push should be blocked.

  # Test 7: git commit on protected branch → blocked
  rc=0
  printf '{"tool_name":"Bash","tool_input":{"command":"git commit -m test"}}' \
    | "$BASH_HOOK" >/dev/null 2>&1 || rc=$?
  assert_blocked "git commit on $CURRENT_BRANCH" "$rc"

  # Test 8: git push on protected branch → blocked
  rc=0
  printf '{"tool_name":"Bash","tool_input":{"command":"git push origin main"}}' \
    | "$BASH_HOOK" >/dev/null 2>&1 || rc=$?
  assert_blocked "git push on $CURRENT_BRANCH" "$rc"

  # Test 9: non-git command on protected branch → allowed
  rc=0
  printf '{"tool_name":"Bash","tool_input":{"command":"ls -la"}}' \
    | "$BASH_HOOK" >/dev/null 2>&1 || rc=$?
  assert_allowed "ls on $CURRENT_BRANCH" "$rc"

else
  # On a non-protected branch — all should be allowed.

  # Test 7: git commit on non-protected branch → allowed
  rc=0
  printf '{"tool_name":"Bash","tool_input":{"command":"git commit -m test"}}' \
    | "$BASH_HOOK" >/dev/null 2>&1 || rc=$?
  assert_allowed "git commit on $CURRENT_BRANCH" "$rc"

  # Test 8: git push on non-protected branch → allowed
  rc=0
  printf '{"tool_name":"Bash","tool_input":{"command":"git push origin feature/x"}}' \
    | "$BASH_HOOK" >/dev/null 2>&1 || rc=$?
  assert_allowed "git push on $CURRENT_BRANCH" "$rc"

  # Test 9: non-git command on non-protected branch → allowed
  rc=0
  printf '{"tool_name":"Bash","tool_input":{"command":"ls -la"}}' \
    | "$BASH_HOOK" >/dev/null 2>&1 || rc=$?
  assert_allowed "ls on $CURRENT_BRANCH" "$rc"
fi

# Test 10: Bash hook blocks git commit when current-branch.sh returns a protected name.
# We override the PATH to inject a fake current-branch.sh that returns "main".
TMPDIR_TEST="$(mktemp -d)"
cat > "$TMPDIR_TEST/current-branch.sh" <<'FAKE'
#!/usr/bin/env bash
echo "main"
FAKE
chmod +x "$TMPDIR_TEST/current-branch.sh"

# Temporarily replace the real script with the fake one.
cp "$REAL_SCRIPT" "$TMPDIR_TEST/current-branch-backup.sh"
cp "$TMPDIR_TEST/current-branch.sh" "$REAL_SCRIPT"

rc=0
printf '{"tool_name":"Bash","tool_input":{"command":"git commit -m test"}}' \
  | "$BASH_HOOK" >/dev/null 2>&1 || rc=$?

assert_blocked "git commit when current-branch returns main (simulated)" "$rc"

# ── Tag-push cases (simulated main branch still active) ──

echo "Tag-push cases on simulated main:"

rc=0
printf '{"tool_name":"Bash","tool_input":{"command":"git push --tags"}}' \
  | "$BASH_HOOK" >/dev/null 2>&1 || rc=$?
assert_allowed "git push --tags on main" "$rc"

rc=0
printf '{"tool_name":"Bash","tool_input":{"command":"git push origin --tags"}}' \
  | "$BASH_HOOK" >/dev/null 2>&1 || rc=$?
assert_allowed "git push origin --tags on main" "$rc"

rc=0
printf '{"tool_name":"Bash","tool_input":{"command":"git push origin refs/tags/v1.0.0"}}' \
  | "$BASH_HOOK" >/dev/null 2>&1 || rc=$?
assert_allowed "git push origin refs/tags/v1.0.0 on main" "$rc"

rc=0
printf '{"tool_name":"Bash","tool_input":{"command":"git push origin tag v1.0.0"}}' \
  | "$BASH_HOOK" >/dev/null 2>&1 || rc=$?
assert_allowed "git push origin tag v1.0.0 on main" "$rc"

# Branch-push via explicit refspec to protected branch must still block.
rc=0
printf '{"tool_name":"Bash","tool_input":{"command":"git push origin HEAD:main"}}' \
  | "$BASH_HOOK" >/dev/null 2>&1 || rc=$?
assert_blocked "git push origin HEAD:main on main" "$rc"

# ── Branch-deletion cases (simulated main branch still active) ──
#
# Post-merge cleanup deletes the merged branch while standing on main, so the
# deletion must be allowed from there. The exemption is for deletions only: an
# ordinary push of the same branch from main stays blocked.

echo "Branch-deletion cases on simulated main:"

rc=0
printf '{"tool_name":"Bash","tool_input":{"command":"git push origin --delete feature/x"}}' \
  | "$BASH_HOOK" >/dev/null 2>&1 || rc=$?
assert_allowed "git push origin --delete feature/x on main" "$rc"

rc=0
printf '{"tool_name":"Bash","tool_input":{"command":"git push origin :feature/x"}}' \
  | "$BASH_HOOK" >/dev/null 2>&1 || rc=$?
assert_allowed "git push origin :feature/x on main" "$rc"

rc=0
printf '{"tool_name":"Bash","tool_input":{"command":"git push origin --delete main"}}' \
  | "$BASH_HOOK" >/dev/null 2>&1 || rc=$?
assert_blocked "git push origin --delete main on main" "$rc"

rc=0
printf '{"tool_name":"Bash","tool_input":{"command":"git push origin feature/x"}}' \
  | "$BASH_HOOK" >/dev/null 2>&1 || rc=$?
assert_blocked "git push origin feature/x on main (not a deletion)" "$rc"

# A refspec list mixing a deletion with an ordinary push is not delete-only:
# the second refspec writes to a branch, so the current-branch rule applies.
rc=0
printf '{"tool_name":"Bash","tool_input":{"command":"git push origin :feature/x feature/y"}}' \
  | "$BASH_HOOK" >/dev/null 2>&1 || rc=$?
assert_blocked "git push origin :feature/x feature/y on main (mixed)" "$rc"

# --delete applies to the whole command wherever the flag sits, so a trailing
# flag must read the same as a leading one.
rc=0
printf '{"tool_name":"Bash","tool_input":{"command":"git push origin feature/x --delete"}}' \
  | "$BASH_HOOK" >/dev/null 2>&1 || rc=$?
assert_allowed "git push origin feature/x --delete on main (trailing flag)" "$rc"

# ── Planning off the task's branch ──

echo ""
echo "Planning off the task's branch:"

PLAN_HOOK="$ROOT_DIR/.ai-policy/hooks/block-planning-off-task.sh"
PLAN_REPO="$(mktemp -d)"
git -C "$PLAN_REPO" init -q -b main
git -C "$PLAN_REPO" -c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -q --allow-empty -m init

plan_rc() {
  rc=0
  printf '{"tool_name":"Skill","cwd":"%s","tool_input":{"skill":"%s"}}' "$PLAN_REPO" "$1" \
    | "$PLAN_HOOK" >/dev/null 2>&1 || rc=$?
}

plan_rc aiw-planning
assert_blocked "aiw-planning on main" "$rc"

plan_rc projectSettings:aiw-planning
assert_blocked "namespaced aiw-planning on main" "$rc"

plan_rc aiw-github
assert_allowed "aiw-github on main (the skill that creates the branch)" "$rc"

git -C "$PLAN_REPO" checkout -q --detach
plan_rc aiw-planning
assert_blocked "aiw-planning on a detached HEAD" "$rc"

git -C "$PLAN_REPO" checkout -q -b feat/1-thing
plan_rc aiw-planning
assert_allowed "aiw-planning on a task branch" "$rc"

rm -rf "$PLAN_REPO"

# ── Worktree sessions ──
# Claude Code runs a hook in the project root, but the session's command runs
# in its own cwd, which in a git worktree is on a different branch. The hook
# must judge the branch the command will run on, read from the input's cwd.

echo ""
echo "Worktree sessions:"

# Test 10 left a fake current-branch.sh in place; these cases need the real one.
cp "$TMPDIR_TEST/current-branch-backup.sh" "$REAL_SCRIPT"

WT_BASE="$(mktemp -d)"
WT_MAIN="$WT_BASE/main-checkout"
WT_FEATURE="$WT_BASE/feature-worktree"
git init -q -b main "$WT_MAIN"
git -C "$WT_MAIN" -c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -q --allow-empty -m init
git -C "$WT_MAIN" worktree add -q -b feat/1-thing "$WT_FEATURE"
# Claude Code calls the hook from the main checkout, so the policy layer lives there.
cp -R "$ROOT_DIR/.ai-policy" "$WT_MAIN/.ai-policy"
WT_HOOK="$WT_MAIN/.ai-policy/hooks/block-protected-branch-bash.sh"

# The hook runs in the main checkout; the session is in the worktree.
wt_rc() {
  rc=0
  printf '{"tool_name":"Bash","cwd":"%s","tool_input":{"command":"%s"}}' "$1" "$2" \
    | (cd "$WT_MAIN" && "$WT_HOOK") >/dev/null 2>&1 || rc=$?
}

# No cwd in the input: the hook's own directory decides, as before.
rc=0
printf '{"tool_name":"Bash","tool_input":{"command":"git push"}}' \
  | (cd "$WT_MAIN" && "$WT_HOOK") >/dev/null 2>&1 || rc=$?
assert_blocked "push without a cwd in the input, hook run on main" "$rc"

wt_rc "$WT_FEATURE" "git push -u origin feat/1-thing"
assert_allowed "push of the worktree's feature branch, hook run in a checkout on main" "$rc"

wt_rc "$WT_FEATURE" "git commit -m test"
assert_allowed "commit in the worktree on a feature branch, hook run in a checkout on main" "$rc"

wt_rc "$WT_FEATURE" "git push origin HEAD:main"
assert_blocked "push to main by refspec from a worktree" "$rc"

# Reverse the layout: the worktree is on main, the hook runs on a feature branch.
git -C "$WT_MAIN" checkout -q -b feat/2-other
git -C "$WT_FEATURE" checkout -q main

wt_rc "$WT_FEATURE" "git push"
assert_blocked "push from a worktree on main, hook run in a checkout on a feature branch" "$rc"

wt_rc "$WT_FEATURE" "git commit -m test"
assert_blocked "commit in a worktree on main, hook run in a checkout on a feature branch" "$rc"

rm -rf "$WT_BASE"

# ── Summary ──

echo ""
echo "Results: $PASS passed, $FAIL failed out of $((PASS + FAIL)) tests."

if [ "$FAIL" -gt 0 ]; then
  exit 1
fi
exit 0
