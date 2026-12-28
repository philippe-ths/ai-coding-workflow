#!/usr/bin/env bash
set -eu

ROOT_DIR="$(git rev-parse --show-toplevel)"
BODY_HOOK="$ROOT_DIR/.ai-policy/hooks/check-pr-verification.sh"
PUSH_HOOK="$ROOT_DIR/.ai-policy/hooks/block-protected-branch-bash.sh"

PASS=0
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

GIT="git -c user.email=t@example.com -c user.name=t"
REPO="$TMP/repo"
mkdir -p "$REPO"
( cd "$REPO" && git init -q -b main . && echo x > app.py && $GIT add -A && $GIT commit -qm base \
  && git tag v1.0.0 && git checkout -q -b work && echo y >> app.py && $GIT commit -qam change )

expect() {
  local want="$1" hook="$2" label="$3" command="$4" rc=0 payload
  payload="$(jq -n --arg c "$command" --arg d "$REPO" '{tool_name:"Bash",cwd:$d,tool_input:{command:$c}}')"
  ( cd "$RUN_IN" && printf '%s' "$payload" | "$hook" >/dev/null 2>&1 ) || rc=$?
  if [ "$rc" -eq "$want" ]; then
    PASS=$((PASS + 1)); echo "  PASS: $label"
  else
    FAIL=$((FAIL + 1)); echo "  FAIL: $label (expected exit $want, got $rc)"
  fi
}

RUN_IN="$REPO"
body_allowed() { expect 0 "$BODY_HOOK" "$1" "$2"; }
body_blocked() { expect 2 "$BODY_HOOK" "$1" "$2"; }

GOOD_BODY='## Request

> fix the export button

## Verification

Ran the suite, green. It covers the "quoted" case, `code` and $5 (all of it).'
BAD_BODY='## Summary

Fixes the header.'
GOOD="$TMP/good.md"
BAD="$TMP/bad.md"
reset_files() {
  printf '%s\n' "$GOOD_BODY" > "$GOOD"
  printf '%s\n' "$BAD_BODY" > "$BAD"
}
reset_files
GOOD_IN_DOUBLE="$(printf '%s' "$GOOD_BODY" | sed 's/["`$]/\\&/g')"
APOSTROPHE="'\\''"
GOOD_IN_SINGLE="${GOOD_BODY/export button/export${APOSTROPHE}s button}"

judged_on_body() {
  body_allowed "$1, body fine" "$2"
  body_blocked "$1, body lacking" "$3"
}

echo "A pull request command is judged on the body it carries:"

judged_on_body "a body file followed by a semicolon" \
  "gh pr create --title x --body-file $GOOD; git status" \
  "gh pr create --title x --body-file $BAD; git status"
judged_on_body "a body file inside a command substitution" \
  "url=\$(gh pr create --title x --body-file $GOOD); echo \$url" \
  "url=\$(gh pr create --title x --body-file $BAD); echo \$url"
judged_on_body "a pull request edit, then an issue comment with its own body file" \
  "gh pr edit 5 --body-file $GOOD && gh issue comment 6 --body-file $BAD" \
  "gh pr edit 5 --body-file $BAD && gh issue comment 6 --body-file $GOOD"
judged_on_body "two pull requests in one command" \
  "gh pr edit 5 --body-file $GOOD && gh pr edit 6 --body-file $GOOD" \
  "gh pr edit 5 --body-file $BAD && gh pr edit 6 --body-file $GOOD"
judged_on_body "a multi-line double-quoted body" \
  "gh pr create --title x --body \"$GOOD_IN_DOUBLE\" | tail -1" \
  "gh pr create --title x --body \"$BAD_BODY\" | tail -1"
judged_on_body "a multi-line single-quoted body" \
  "gh pr create --body '$GOOD_IN_SINGLE' --title x" \
  "gh pr create --body '$BAD_BODY' --title x"
judged_on_body "a body from a here-document in a substitution" \
  "gh pr create --title x --body \"\$(cat <<'EOF'
$GOOD_BODY
EOF
)\" 2>&1 | tail -1" \
  "gh pr create --title x --body \"\$(cat <<'EOF'
$BAD_BODY
EOF
)\" 2>&1 | tail -1"
judged_on_body "a body file the same command writes with a here-document" \
  "cat > $TMP/new-good.md <<'EOF'
$GOOD_BODY
EOF
gh pr create --title x --body-file $TMP/new-good.md" \
  "cat > $TMP/new-bad.md <<'EOF'
$BAD_BODY
EOF
gh pr create --title x --body-file $TMP/new-bad.md"
judged_on_body "a here-document written over an older body file" \
  "cat <<'EOF' > $BAD
$GOOD_BODY
EOF
gh pr create --title x --body-file $BAD" \
  "cat <<'EOF' > $GOOD
$BAD_BODY
EOF
gh pr create --title x --body-file $GOOD"
judged_on_body "a here-document added to an existing body file" \
  "cat >> $BAD <<'EOF'
$GOOD_BODY
EOF
gh pr create --title x --body-file $BAD" \
  "cat >> $BAD <<'EOF'
$BAD_BODY
EOF
gh pr create --title x --body-file $BAD"
judged_on_body "a here-document on the command's own standard input" \
  "gh pr create --title x --body-file - <<'EOF'
$GOOD_BODY
EOF" \
  "gh pr create --title x --body-file - <<'EOF'
$BAD_BODY
EOF"
judged_on_body "a path starting with a variable the command sets to a literal" \
  "S=$TMP && gh pr create --title x --body-file \$S/good.md" \
  "S=$TMP && gh pr create --title x --body-file \"\${S}/bad.md\""

write_good() { printf "cat > %s <<'EOF'\n%s\nEOF\n" "$1" "$GOOD_BODY"; }
write_bad() { printf "cat > %s <<'EOF'\n%s\nEOF\n" "$1" "$BAD_BODY"; }
NEW="$TMP/new.md"
TAB="$(printf '\t')"

for flag in "-F" "--body-file=" "-F="; do
  space=" "; case "$flag" in *=) space="" ;; esac
  judged_on_body "the flag $flag" \
    "gh pr create --title x $flag$space$GOOD; date" "gh pr create --title x $flag$space$BAD; date"
done
for flag in "-b " "--body="; do
  judged_on_body "the flag $flag with several lines" \
    "gh pr create --title x $flag'$GOOD_IN_SINGLE'" "gh pr create --title x $flag'$BAD_BODY'"
done
judged_on_body "a body in dollar quotes" \
  "gh pr create --title x --body \$'## Request\\n\\n> it\\'s broken\\n\\n## Verification\\nRan it.'; date" \
  "gh pr create --title x --body \$'## Summary\\n\\nit\\'s the header.'; date"
judged_on_body "a tab-stripped here-document" \
  "cat > $NEW <<-'EOF'
$TAB## Request
$TAB> fix it
$TAB## Verification
$TAB""Ran it.
${TAB}EOF
gh pr create --title x --body-file $NEW" \
  "cat > $NEW <<-'EOF'
$TAB""Fixes it.
${TAB}EOF
gh pr create --title x --body-file $NEW"
judged_on_body "a here-document through cat -" \
  "$(write_good "- > $NEW" | sed 's/^cat > -/cat -/')
gh pr create --title x --body-file $NEW" \
  "$(write_bad "- > $NEW" | sed 's/^cat > -/cat -/')
gh pr create --title x --body-file $NEW"
judged_on_body "a here-document, then a commit and a push" \
  "$(write_good "$NEW")
git commit -qm x && git push -q 2>&1 | tail -1; gh pr create --title x --body-file $NEW" \
  "$(write_bad "$NEW")
git commit -qm x && git push -q 2>&1 | tail -1; gh pr create --title x --body-file $NEW"
judged_on_body "a body that names the pull request command" \
  "$(write_good "$NEW" | sed 's/^Ran the suite/Under bash, gh pr create ran/')
gh pr create --title x --body-file $NEW" \
  "$(write_bad "$NEW" | sed 's/^Fixes/Under bash, gh pr create fixes/')
gh pr create --title x --body-file $NEW"
judged_on_body "an unquoted here-document with nothing to expand" \
  "cat > $NEW <<EOF
## Request
> costs \\\$5
## Verification
Ran it.
EOF
gh pr create --title x --body-file $NEW" \
  "cat > $NEW <<EOF
Costs \\\$5
EOF
gh pr create --title x --body-file $NEW"
judged_on_body "a body held in a variable set once" \
  "BODY='$GOOD_IN_SINGLE'
gh pr create --title x --body \"\$BODY\"" \
  "BODY='$BAD_BODY'
gh pr create --title x --body \"\$BODY\""
judged_on_body "a title that looks like a flag" \
  "gh pr create --title --body --body-file $GOOD; date" \
  "gh pr create --title --body --body-file $BAD; date"

body_allowed "an edit without a body, beside an issue comment with one" \
  "gh pr edit 5 --add-label ready && gh issue comment 6 --body-file $BAD"

echo "A body that cannot be read is still refused:"

body_blocked "a variable the command never sets" \
  "gh pr create --title x --body-file \$S/good.md"
body_blocked "a variable the command sets twice" \
  "S=/nowhere; S=$TMP; gh pr create --title x --body-file \$S/good.md"
body_blocked "a variable changed between writing the file and naming it" \
  "S=$TMP/a; cat > \$S.md <<'EOF'
$GOOD_BODY
EOF
S=$TMP/bad; gh pr create --title x --body-file \$S.md"
body_blocked "a variable set only for another command" \
  "S=$TMP true; gh pr create --title x --body-file \$S/good.md"
body_blocked "a variable set from a command" \
  "S=\$(pwd); gh pr create --title x --body-file \$S/good.md"
body_blocked "a loop variable" \
  "for S in $TMP; do gh pr create --title x --body-file \$S/good.md; done"
body_blocked "a variable set after the pull request command" \
  "gh pr create --title x --body-file \$S/good.md; S=$TMP"
body_blocked "a variable named in single quotes" \
  "S=$TMP; gh pr create --title x --body-file '\$S/good.md'"
body_blocked "a here-document written after the pull request command" \
  "gh pr create --title x --body-file $TMP/after.md
cat > $TMP/after.md <<'EOF'
$GOOD_BODY
EOF"
body_blocked "a here-document filtered on its way to the body file" \
  "sed 1,9d > $TMP/filtered.md <<'EOF'
$GOOD_BODY
EOF
gh pr create --title x --body-file $TMP/filtered.md"
body_blocked "a body from another command's output" \
  "gh pr create --title x --body \"\$(cat $BAD)\""
body_blocked "a lacking body inside a shell run from a string" \
  "gh pr edit 5 --add-label x; bash -c 'gh pr create --title x --body-file $BAD'"
body_blocked "a lacking body in backticks" \
  "url=\`gh pr create --title x --body-file $BAD\`"
body_blocked "a lacking body beside an unfinished quote" \
  "gh pr create --title x --body-file $BAD; echo 'oops"
body_blocked "a lacking body beside a shell comment naming a good one" \
  "gh pr create --title x --body-file $BAD # --body-file $GOOD"
body_blocked "a lacking body in a loop" \
  "for n in 1 2; do gh pr edit \$n --body-file $BAD; done"
body_blocked "a command wrapped by another" \
  "timeout 60 gh pr create --title x --body-file $BAD"
reset_files
only_new_text_is_good() {
  reset_files; rm -f "$NEW"
  body_blocked "$1" "$2"
}
only_new_text_is_good "a here-document body file edited afterwards" \
  "$(write_good "$NEW")
sed -i '' '/Request/d' $NEW
gh pr create --title x --body-file $NEW"
only_new_text_is_good "a here-document body file copied over" \
  "$(write_good "$NEW")
cp $BAD $NEW
gh pr create --title x --body-file $NEW"
only_new_text_is_good "a here-document body file overwritten by another command's output" \
  "$(write_good "$NEW")
head -1 $BAD > $NEW
gh pr create --title x --body-file $NEW"
only_new_text_is_good "a here-document, then a script that could change anything" \
  "$(write_good "$NEW")
./tidy.sh
gh pr create --title x --body-file $NEW"
only_new_text_is_good "a here-document that runs only if the file is missing" \
  "[ -f $BAD ] || $(write_good "$BAD")
gh pr create --title x --body-file $BAD"
only_new_text_is_good "a here-document inside an if" \
  "if [ ! -f $BAD ]; then
$(write_good "$BAD")
fi
gh pr create --title x --body-file $BAD"
only_new_text_is_good "a here-document in a function" \
  "f() {
$(write_good "$BAD")
}
gh pr create --title x --body-file $BAD"
only_new_text_is_good "a here-document to a relative path, then another folder" \
  "$(write_good n.md)
cd /tmp && gh pr create --title x --body-file n.md"
only_new_text_is_good "a here-document that expands a variable" \
  "$(write_good "$NEW" | sed "s/'EOF'/EOF/; s/^> fix.*/> \$REQ/")
gh pr create --title x --body-file $NEW"
only_new_text_is_good "a here-document replaced by a later input redirect" \
  "gh pr create --title x --body-file - <<'EOF' < $BAD
$GOOD_BODY
EOF"
only_new_text_is_good "cat with a file beside its here-document" \
  "cat $BAD > $NEW <<'EOF'
$GOOD_BODY
EOF
gh pr create --title x --body-file $NEW"
only_new_text_is_good "a here-document written by a command that rewrites it" \
  "$(write_good "$NEW" | sed 's/^cat >/rev >/')
gh pr create --title x --body-file $NEW"
only_new_text_is_good "a here-document body file moved over by git" \
  "$(write_good "$NEW")
git mv -f $BAD $NEW
gh pr create --title x --body-file $NEW"
only_new_text_is_good "a good file copied over, at a path held in a variable" \
  "S=$TMP; cp \$S/bad.md \$S/good.md; gh pr create --title x --body-file \$S/good.md"
only_new_text_is_good "a standard-input here-document that expands a variable" \
  "gh pr create --title x --body-file - <<EOF
## Request
> \$REQ
## Verification
Ran it.
EOF"
only_new_text_is_good "a body variable read again from elsewhere" \
  "BODY='$GOOD_IN_SINGLE'; read BODY < x
gh pr create --title x --body \"\$BODY\""
only_new_text_is_good "a body variable set in a loop that may not run" \
  "while false; do
BODY='$GOOD_IN_SINGLE'
done
gh pr create --title x --body \"\$BODY\""
reset_files
body_allowed "a note added to a body file that is already fine" \
  "$(write_bad "$GOOD" | sed 's/^cat >/cat >>/')
gh pr create --title x --body-file $GOOD"
body_blocked "a here-document piped through a filter inside the body" \
  "gh pr create --title x --body \"\$(cat <<'EOF' | sed 1,5d
$GOOD_BODY
EOF
)\""
body_blocked "a here-document reversed inside the body" \
  "gh pr create --title x --body \"\$(rev <<'EOF'
$GOOD_BODY
EOF
)\""
body_blocked "a here-document counted inside the body" \
  "gh pr create --title x --body \"\$(wc -l <<'EOF'
$GOOD_BODY
EOF
)\""
body_blocked "a good outline around another command's output" \
  "gh pr create --title x --body \"## Request

> \$(cat $BAD)

## Verification
Ran it.\""
body_blocked "a here-document that never ends" \
  "gh pr create --title x --body-file - <<'EOF'
$GOOD_BODY"
body_blocked "a good body text beside a lacking body file" \
  "gh pr create --title x --body-file $BAD --body '$GOOD_IN_SINGLE'"
body_blocked "a lacking body file in a flag cluster" \
  "gh pr create -t x -dF $BAD --body '$GOOD_IN_SINGLE'"
for change in "printf -v S %s $TMP/bad" ". ./env.sh" "eval S=$TMP/bad" "read S < x" "unset S" "S+=x"; do
  body_blocked "a variable changed out of sight: $change" \
    "S=$TMP/good; $change
gh pr create --title x --body-file \$S.md"
done
body_blocked "a variable set in a subshell" \
  "(S=$TMP/good); gh pr create --title x --body-file \$S.md"
body_blocked "a variable set only on failure" \
  "true || S=$TMP/good; gh pr create --title x --body-file \$S.md"

echo "One good pull request command does not excuse another:"
body_blocked "good, then lacking" "gh pr edit 5 --body-file $GOOD && gh pr edit 6 --body-file $BAD"
body_blocked "a label edit, then lacking" "gh pr edit 5 --add-label x; gh pr edit 6 --body-file $BAD; date"
for wrapped in "echo 'gh pr edit 6 --body-file $BAD' | bash" "bash -c 'gh pr edit 6 --body-file $BAD'" \
  "python3 -c \"import os; os.system('gh pr edit 6 --body-file $BAD')\"" \
  "x=\"\$(case a in a) gh pr edit 6 --body-file $BAD;; esac)\""; do
  body_blocked "good, then $wrapped" "gh pr edit 5 --body-file $GOOD; $wrapped"
done
body_blocked "a label edit, then lacking in a shell's here-document" "gh pr edit 5 --add-label x
bash <<'EOF'
gh pr edit 6 --body-file $BAD
EOF"
body_blocked "a label edit, then lacking in a script it writes and runs" "gh pr edit 5 --add-label x
cat > x.sh <<'EOF'
gh pr edit 6 --body-file $BAD
EOF
bash x.sh"
body_blocked "no body at all" \
  "gh pr create --fill; echo done"

RUN_IN="$ROOT_DIR"
push_allowed() { expect 0 "$PUSH_HOOK" "$1" "$2"; }
push_blocked() { expect 2 "$PUSH_HOOK" "$1" "$2"; }

echo "A push is judged on its own arguments:"

push_allowed "a push, then a pull request against main" \
  "git push -u origin work 2>&1 | tail -3 && gh pr create --base main --title x --body-file $GOOD"
push_allowed "a push on one line and a pull request against main on the next" \
  "git push -u origin work
gh pr create --base main --title x --body-file $GOOD"
push_allowed "a push, then a comparison with main" "git push origin work; git log main..work"
push_allowed "a deletion with its output redirected" "git push origin :old 2>&1 | tail -1"
push_blocked "a push to main, piped" "git push origin HEAD:main 2>&1 | tail -3"
push_blocked "a push to main after a push of the branch" "git push origin work && git push origin work:main"
push_blocked "a push to main with a tag flag on a later command" "git push origin HEAD:main; git log --tags"
push_blocked "a quoted push to main" "git push origin \"HEAD:main\""
for wrapped in "command git push origin main" "env git push origin HEAD:main" "SKIP=1 git push origin main" \
  "git -C . push origin main" "git -c a.b=c push origin main" "time git push origin main" "timeout 9 git push origin main" \
  "if git push origin main; then date; fi" "x=\$(git push origin main)" "git push -f origin +HEAD:refs/heads/main; date"; do
  push_blocked "a push of the branch, then $wrapped" "git push origin work && $wrapped"
done
push_blocked "a push to main in a shell's here-document" "git push origin work
bash <<'EOF'
git push origin main
EOF"
push_blocked "a push after switching to main" "git push -u origin work && git switch main && git push"
push_blocked "a push after merging into main" "git push origin work && git checkout -q main && git merge work && git push"
push_blocked "a deletion, then a push to main" "git push origin :old && git push origin main"
push_allowed "a push after switching to main and back" "git push origin work && git switch main && git switch work && git push"
push_allowed "a new branch started from main, then pushed" "git push origin work; git checkout -b next main && git push -u origin next"
push_allowed "a merged branch deleted after switching to main" "git push origin work; git switch main && git push origin --delete old"
push_allowed "a push, then text that names main" "git push origin work; echo main"
push_blocked "a push to main in a later group" "git push origin work; (git push origin HEAD:main)"

( cd "$REPO" && git checkout -q main )
push_blocked "the branch pushed while standing on main" \
  "git push origin work 2>&1 | tail -1 && gh pr create --base dev"
push_blocked "a bare push from main, piped" "git push 2>&1 | tail -1"
push_blocked "a tag, then a bare push from main" "git push origin v1.0.0 && git push"
push_allowed "a tag pushed from main, piped" "git push origin v1.0.0 2>&1 | tail -1"
push_allowed "a merged branch deleted from main, piped" "git push origin --delete work 2>&1 | tail -1"

echo
echo "Results: $PASS passed, $FAIL failed."
[ "$FAIL" -eq 0 ]
