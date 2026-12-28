#!/usr/bin/env bash
set -eu

ROOT_DIR="$(git rev-parse --show-toplevel)"
BODY_HOOK="$ROOT_DIR/.ai-policy/hooks/check-pr-verification.sh"
PUSH_HOOK="$ROOT_DIR/.ai-policy/hooks/block-protected-branch-bash.sh"
READER="$ROOT_DIR/.ai-policy/hooks/known-commands.awk"

export SHELL=/bin/zsh
unset CLAUDE_CODE_SHELL
SEP="$(printf '\037')"
PASS=0
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

GIT="git -c user.email=t@example.com -c user.name=t"
REPO="$TMP/repo"
mkdir -p "$REPO"
( cd "$REPO" && git init -q -b main . && echo x > app.py && $GIT add -A && $GIT commit -qm base \
  && git tag v1.0.0 && git checkout -q -b work && echo y >> app.py && $GIT commit -qam change )

record() {
  if [ "$1" = "$2" ]; then
    PASS=$((PASS + 1)); echo "  PASS: $3"
  else
    FAIL=$((FAIL + 1)); echo "  FAIL: $3 (expected $1, got $2)"
  fi
}

expect() {
  local want="$1" hook="$2" label="$3" command="$4" rc=0 payload
  payload="$(jq -n --arg c "$command" --arg d "$REPO" '{tool_name:"Bash",cwd:$d,tool_input:{command:$c}}')"
  ( cd "$RUN_IN" && printf '%s' "$payload" | "$hook" >/dev/null 2>&1 ) || rc=$?
  record "exit $want" "exit $rc" "$label"
}

reading_of() {
  local first
  first="$(printf '%s\n' "$1" | LC_ALL=C awk -f "$READER" | head -1)"
  echo "${first:-silent}"
}
in_one_line() { printf '%s' "$1" | tr '\n' '~' | cut -c1-150; }
recognised() { record known "$(reading_of "$1")" "recognised: $(in_one_line "$1")"; }
left_alone() { record silent "$(reading_of "$1")" "left to the original check: $(in_one_line "$1")"; }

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
NEW="$TMP/new.md"
TAB="$(printf '\t')"
reset_files() {
  printf '%s\n' "$GOOD_BODY" > "$GOOD"
  printf '%s\n' "$BAD_BODY" > "$BAD"
}
reset_files
GOOD_IN_DOUBLE="$(printf '%s' "$GOOD_BODY" | sed 's/["`$]/\\&/g')"
APOSTROPHE="'\\''"
GOOD_IN_SINGLE="${GOOD_BODY/export button/export${APOSTROPHE}s button}"
write_good() { printf "cat > %s <<'EOF'\n%s\nEOF\n" "$1" "$GOOD_BODY"; }
write_bad() { printf "cat > %s <<'EOF'\n%s\nEOF\n" "$1" "$BAD_BODY"; }

judged_on_body() {
  body_allowed "$1, body fine" "$2"
  body_blocked "$1, body lacking" "$3"
}

echo "A recognised pull request command is judged on the body it carries:"

for after in "; git status" " && gh pr view 5 --json url -q .url" "; git switch -q main" "; gh pr ready 5; gh pr comment 5 --body hi" "; sleep 1; echo \"done \$?\"" "; git log main..work --oneline | head -3" "; echo 'gh pr edit 6 --body-file x'"; do
  judged_on_body "a body file, then$after" \
    "gh pr create --title x --body-file $GOOD$after" "gh pr create --title x --body-file $BAD$after"
done
judged_on_body "an edit, then an issue comment with its own body file" \
  "gh pr edit 5 --body-file $GOOD && gh issue comment 6 --body-file $BAD" \
  "gh pr edit 5 --body-file $BAD && gh issue comment 6 --body-file $GOOD"
judged_on_body "two pull requests in one command" \
  "gh pr edit 5 --body-file $GOOD && gh pr edit 6 --body-file $GOOD" \
  "gh pr edit 5 --body-file $GOOD && gh pr edit 6 --body-file $BAD"
judged_on_body "a label edit, then a body" \
  "gh pr edit 5 --add-label x; gh pr edit 6 --body-file $GOOD" "gh pr edit 5 --add-label x; gh pr edit 6 --body-file $BAD"
judged_on_body "a multi-line double-quoted body" \
  "gh pr create --title x --body \"$GOOD_IN_DOUBLE\" | tail -1" "gh pr create --title x --body \"$BAD_BODY\" | tail -1"
judged_on_body "a multi-line single-quoted body" \
  "gh pr create --body '$GOOD_IN_SINGLE' --title x" "gh pr create --body '$BAD_BODY' --title x"
judged_on_body "a body from a here-document in a substitution" \
  "gh pr create --title x --body \"\$(cat <<'EOF'
$GOOD_BODY
EOF
)\" 2>&1 | tail -1" \
  "gh pr create --title x --body \"\$(cat <<'EOF'
$BAD_BODY
EOF
)\" 2>&1 | tail -1"
judged_on_body "a body on the command's own standard input" \
  "gh pr create --title x --body-file - <<'EOF'
$GOOD_BODY
EOF" \
  "gh pr create --title x --body-file - <<'EOF'
$BAD_BODY
EOF"
for flag in "-F " "--body-file="; do
  judged_on_body "the flag $flag" \
    "gh pr create --title x $flag$GOOD; date" "gh pr create --title x $flag$BAD; date"
done
for flag in "-b " "--body="; do
  judged_on_body "the flag $flag with several lines" \
    "gh pr create --title x $flag'$GOOD_IN_SINGLE'" "gh pr create --title x $flag'$BAD_BODY'"
done
judged_on_body "a title that looks like a flag" \
  "gh pr create --title --body --body-file $GOOD; date" "gh pr create --title --body --body-file $BAD; date"
body_allowed "an edit without a body, beside an issue comment with one" \
  "gh pr edit 5 --add-label ready && gh issue comment 6 --body-file $BAD"

echo "A body file the same command writes is judged on what it writes:"

judged_on_body "a here-document, then the pull request" \
  "$(write_good "$NEW")
gh pr create --title x --body-file $NEW 2>&1 | tail -1" \
  "$(write_bad "$NEW")
gh pr create --title x --body-file $NEW 2>&1 | tail -1"
judged_on_body "a here-document over an older file" \
  "$(write_good "$GOOD")
gh pr create --title x --body-file $GOOD" \
  "$(write_bad "$GOOD")
gh pr create --title x --body-file $GOOD"
body_blocked "a here-document over a lacking file, which stays if the write fails" \
  "$(write_good "$BAD")
gh pr create --title x --body-file $BAD"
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
judged_on_body "a here-document, then a commit and a push" \
  "$(write_good "$NEW")
git add app.py && git commit -qm 'x (#1)' && git push -q 2>&1 | tail -1; gh pr create --title x --body-file $NEW" \
  "$(write_bad "$NEW")
git add app.py && git commit -qm 'x (#1)' && git push -q 2>&1 | tail -1; gh pr create --title x --body-file $NEW"
judged_on_body "a body that names the pull request command" \
  "$(write_good "$NEW" | sed 's/^Ran the suite/Under bash, gh pr create ran/')
gh pr create --title x --body-file $NEW" \
  "$(write_bad "$NEW" | sed 's/^Fixes/Under bash, gh pr create fixes/')
gh pr create --title x --body-file $NEW"
judged_on_body "a change of folder on a line of its own" \
  "cd $REPO
gh pr create --title x --body-file $GOOD; date" "cd $REPO
gh pr create --title x --body-file $BAD; date"
judged_on_body "a change of folder first" \
  "cd $REPO && $(write_good "$NEW")
gh pr create --title x --body-file $NEW" \
  "cd $REPO && $(write_bad "$NEW")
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

body_blocked "a here-document that may be skipped, over a lacking file" \
  "git diff --quiet || $(write_good "$BAD")
gh pr create --title x --body-file $BAD"
body_blocked "a here-document that may be skipped after a change of folder, over a lacking file" \
  "cd $REPO && $(write_good "$BAD")
gh pr create --title x --body-file $BAD"
body_blocked "a pull request opened only when its here-document failed" \
  "cat > $BAD <<'EOF' || gh pr create --title x --body-file $BAD
$GOOD_BODY
EOF"

ln -s "$TMP/nowhere" "$TMP/link.md"
body_blocked "a here-document through a link that leads nowhere" "$(write_good "$TMP/link.md")
gh pr create --title x --body-file $TMP/link.md"

echo "A command with anything unlisted gets the original decision:"

for change in "sed -i '' '/Request/d' $NEW" "cp $BAD $NEW" "mv $BAD $NEW" "./tidy.sh" "MODE=1 ./tidy.sh" "head -1 $BAD > $NEW" \
  "git mv -f $BAD $NEW" "git checkout -- ." "git reset --hard" "git stash" "echo hi | tee $NEW" "$(write_bad "$NEW")"; do
  body_blocked "a here-document body file, then $(in_one_line "$change")" \
    "$(write_good "$NEW")
$change
gh pr create --title x --body-file $NEW"
done
for wrapped in "echo 'gh pr edit 6 --body-file $BAD' | bash" "bash -c 'gh pr edit 6 --body-file $BAD'" "bash <<<'gh pr edit 6 --body-file $BAD'" \
  "python3 -c \"import os; os.system('gh pr edit 6 --body-file $BAD')\"" "timeout 60 gh pr edit 6 --body-file $BAD" \
  "x=\"\$(case a in a) gh pr edit 6 --body-file $BAD;; esac)\"" "gh pr new --title x --body-file $BAD" "gh -R o/r pr create --body-file $BAD" \
  "echo \`gh pr edit 6 --body-file $BAD\`" "echo \"\$(gh pr edit 6 --body-file $BAD)\"" "for n in 1 2; do gh pr edit \$n --body-file $BAD; done"; do
  body_blocked "a label edit, then $(in_one_line "$wrapped")" "gh pr edit 5 --add-label x; $wrapped"
done
body_blocked "--remove-milestone, which takes no value, before a lacking body" "gh pr edit 5 --remove-milestone --body 'Fixes it.'"
body_blocked "words split out of a variable" "ARGS='--title x --body Fixes'; gh pr create \$ARGS"
body_blocked "a variable the command never sets" "gh pr create --title x --body-file \$S/good.md"
body_blocked "no body at all" "gh pr create --fill; echo done"
body_blocked "a lacking body beside a shell comment naming a good one" "gh pr create --title x --body-file $BAD # --body-file $GOOD"
body_blocked "a good body text beside a lacking body file" "gh pr create --title x --body-file $BAD --body '$GOOD_IN_SINGLE'"
body_blocked "a file this check cannot read as a file" "gh pr create --title x --body-file /dev/null; date"

RUN_IN="$ROOT_DIR"
push_allowed() { expect 0 "$PUSH_HOOK" "$1" "$2"; }
push_blocked() { expect 2 "$PUSH_HOOK" "$1" "$2"; }

echo "A recognised push is judged on its own arguments:"

push_allowed "a push, then a pull request against main" \
  "git push -u origin work 2>&1 | tail -3 && gh pr create --base main --title x --body-file $GOOD"
push_allowed "a push on one line and a pull request against main on the next" \
  "git push -qu origin work
gh pr create --base main --title x --body-file $GOOD"
push_allowed "a push, then a pull request whose body names a push to main" \
  "git push origin work && gh pr create --base main --title 'stop git push origin main' --body '$GOOD_IN_SINGLE git push origin main'"
push_allowed "a push, then a comparison with main" "git push origin work; git log main..work"
push_allowed "a push, then text that names main" "git push origin work; echo main"
push_allowed "a deletion with its output redirected" "git push origin :old 2>&1 | tail -1"
for push in "git push origin HEAD:main" "git push origin main" "git push origin \"HEAD:main\"" "git push -f origin +HEAD:refs/heads/main" "git push origin work v1.0.0 HEAD:main" "git push origin --delete main" "git push origin main --tags" "git push origin HEAD:main v1.0.0" "git push origin \"HEAD:main\" \"--tags\""; do
  push_blocked "$push, piped" "$push 2>&1 | tail -3"
  push_blocked "a push of the branch, then $push" "git push origin work && $push"
done
push_blocked "a push to main with a tag flag on a later command" "git push origin HEAD:main; git log --all"

echo "A push beside anything unlisted gets the original decision:"

for wrapped in "command git push origin main" "env git push origin HEAD:main" "SKIP=1 git push origin main" "\$GIT push origin main" "\"\${GIT:-git}\" push origin main" \
  "\$(which git) push origin main" "git \$V origin main" "git -C . push origin main" "git -c a.b=c push origin main" "git -c alias.p=push p origin HEAD:main" \
  "time git push origin main" "timeout 9 git push origin main" \
  "eval git push origin main" "git push \$(git remote) work:main" "echo main | xargs git push origin"; do
  push_blocked "a push of the branch, then $wrapped" "git push origin work && $wrapped"
done
push_blocked "a push to main in a shell's here-document" "git push origin work
bash <<'EOF'
git push origin main
EOF"

( cd "$REPO" && git checkout -q main && git branch both && git tag both && git tag other )
push_blocked "the branch pushed while standing on main" "git push origin work 2>&1 | tail -1 && gh pr create --base dev --title x --body-file $GOOD"
for step in "git commit -m x" "git push" "git push origin main" "git push origin work v1.0.0" "git push --follow-tags"; do
  push_blocked "a tag pushed from main, then $step" "git push origin v1.0.0 && $step"
  push_blocked "a branch deleted from main, then $step" "git push origin :old && $step"
done
push_blocked "a bare push from main, piped" "git push 2>&1 | tail -1"
push_blocked "a tag, then a bare push from main" "git push origin v1.0.0 && git push"
for push in "git push origin both" "git push origin HEAD:refs/heads/other" "git push origin HEAD:other" "git push origin other work"; do
  push_blocked "standing on main, $push" "$push; date"
done
push_allowed "a tag named in full from main" "git push origin refs/tags/new HEAD:refs/tags/newer +other; date"
for push in "git push --tags --follow-tags" "git push --follow-tags origin v1.0.0" "git push origin :old v1.0.0"; do
  push_allowed "standing on main, $push, which writes no branch" "$push; date"
done
push_allowed "every tag pushed from main, piped" "git push origin --tags 2>&1 | tail -1"
push_allowed "a tag pushed from main, piped" "git push origin v1.0.0 2>&1 | tail -1"
push_allowed "a merged branch deleted from main, piped" "git push origin --delete work 2>&1 | tail -1"

if command -v sandbox-exec >/dev/null 2>&1; then
  READ_ONLY="$TMP/read-only-hook"
  PROFILE='(version 1)(allow default)(deny file-write* (subpath "/"))(allow file-write* (literal "/dev/null"))'
  printf "#!/bin/sh\nexec sandbox-exec -p '%s' /bin/bash '%s'\n" "$PROFILE" "$PUSH_HOOK" > "$READ_ONLY"
  chmod +x "$READ_ONLY"
  expect 2 "$READ_ONLY" "a push to main when no temporary file can be written" "git push origin HEAD:main"
fi

echo "The reader speaks only when it recognises every part:"

PR="gh pr create --title x --body-file $GOOD"
for command in "git push" "git push 2>&1 | grep -v '^remote:' | tail -2" "git push >/dev/null 2>&1; echo \"\${x} \$? \$y\"" "git push \\
  origin work" "# first
git push # then" "git push &&
git status" "cd x; git push" "git push; git switch -q main" "$PR --label a,b -d -B main -H work" "gh issue list --state all --json number --jq '.[] | select(.n>=2)'" "rm -f $NEW && ls -la ~/x && wc -l a HEAD~1"; do
  recognised "$command"
done

for size in 199 200 201 400 401; do
  WORD="$(printf "%${size}s" '' | tr ' ' a)"
  GAP="$(printf "%${size}s" '')"
  for command in "gh pr edit 5 --body \"$WORD\"" "gh pr edit 5 --body $WORD" "gh pr edit 5 --body$GAP$WORD" "gh pr edit 5 --body '$WORD'"; do
    record "text${SEP}$WORD" "$(printf '%s\n' "$command" | LC_ALL=C awk -f "$READER" | tail -1)" "$size characters read whole: ${command:0:25}"
  done
  left_alone "git push >$GAP/dev/null/x"
  left_alone "gh pr edit 5 --title$GAP--add-label --body x --body y"
done

for command in "git push &" "git push &&" "git push |" "; git push" "git push;; date" "git push | | tail" "git push |& tail" "(git push)" "{ git push; }" "! git push" \
  "git push 'x" "git push \"x" "git push \"\`x\`\"" "git push \`x\`" "git push \$(x)" "git push \"\$(x)\"" "git push \"\${x:-y}\"" "git push \$x" "git push \"\$x\"" "echo \$'x'" "echo \$((1))" "echo \$x[1]" \
  "=git push" "git p*" "git push {a,b}" "echo *" "echo [a]" "echo a\\ b" "~root/git push" "FOO=1" "FOO=1 git push" "export A=b" "git() { x; }" "function f" "alias git=x" \
  "/usr/bin/git push" "git" "gh" "gh pr" "gh pr new" "gh pr merge 5" "gh pr close 5" "gh api x" "gh alias set a b" "gh -R o/r pr view" "git -C x push" "git -c a=b push" "git push -o x" "git push --repo=x" "git push --all" "git push --mirror" "git push --no-verify" \
  "git push origin :" "git push origin '*:*'" "git push origin work:heads/main" "git push origin HEAD:refs/for/main" "git push https://x.y/z work" "git push ../other work" "git push sub/other work" "git push host:repo work" "git push origin @" "git push origin refs/heads/" \
  "git switch main && git push" "git switch main; gh pr edit 5 --body x" "git switch main; git commit -m x" "git push origin tag v1" "gh pr edit --title 10>/dev/null --body --body-file=x" "echo \"2\"> f" "git push \"2\">/dev/null | cat x > f" "git checkout main" "git checkout -b x" "git merge x" "git pull" "git rebase x" "git branch -m main" "git branch x" "git worktree add x" "git stash" "git reset --hard" "git remote add x y" "git config a b" "git fetch origin a:main" "git fetch origin +a" "git log --output=x" "git diff --output=x" "git tag x" "git commit -m" \
  "bash x" "sh -c x" "eval x" "source x" ". x" "exec git push" "env x" "command git push" "xargs git push" "time git push" "nohup git push" "trap x EXIT" "set -C" "if true" "then" "for x in y" "while true" "case x in" \
  "sed -i x y" "sed -n 1p x" "tee x" "cp a b" "mv a b" "printf x" "python3 x" "sort -o a b" "curl x" "jq . x" "tail -f x" "ls --x" "rm -f .git/HEAD" "mkdir .GIT/x" "date 0101" "rm -r x" "sleep x" "cd" "cd a b" "git push && cd x && git push" "cd - && git push" \
  "echo x > f" "echo x >> f" "git log > f" "cat x > f" "cat > f" "cat x" "git push 3>&1 2>f" "git push < f" "git push <(x)" "git push >&f" "git push &> f" "cat <<< x" "true x" "gh pr create --title x" "gh pr edit 5 --body-file -" "gh pr edit --body x --body y" "gh pr edit 5 6 --body x" "gh pr edit --title" "gh pr create --web --body x" "gh pr create --body x y" "gh pr edit 5 -Fx" "gh pr edit 5 --body \"\$x\"" "gh pr edit \$x --body y" "git push$(printf '\r')" "git push$(printf '\037')x" "gh pr edit 5 --body 'x$(printf '\037')y'" "echo 'x$(printf '\r')y'"; do
  case "$command" in
    "cat x") recognised "$command" ;;
    *) left_alone "$command" ;;
  esac
done

HERE="'EOF'
$GOOD_BODY
EOF"
for command in "cat > n.md <<$HERE
$(write_good m.md)
gh pr create --title x --body-file n.md" "cat > m.md <<$HERE
$(write_good n.md)
gh pr create --title x --body-file n.md" "cat <<'EO'F
x
EO" "git commit -F - <<'EOF' -m \"\$(cat <<'END'
x
END
)\"
y
EOF" "cat >> n.md <<$HERE" "cat x > n.md <<$HERE" "cat - > n.md <<$HERE" "cat 2> n.md <<$HERE" "cat 3<<$HERE" "cat > n.md > m.md <<$HERE" "cat > n.md >/dev/null <<$HERE" "cat > n.md >&2 <<$HERE" \
  "cat > /dev/null/x <<$HERE" "cat > /dev/fd/1 <<$HERE" "cat > \"\$x\" <<$HERE" "cat > .git/HEAD <<$HERE" "cat > .git/config <<$HERE" "cat > run.sh <<$HERE" "cat > .md <<$HERE" "cat > n*.md <<$HERE" "head > n.md <<$HERE" "bash <<$HERE" "git push <<$HERE" "cat <<-'EOF'
 EOF" "echo x | cat <<$HERE" "cat <<$HERE | cat > n.md" "cat <<'EOF' | tee n.md
x
EOF" "cat > n.md <<'EOF' | head
x
EOF" "cat <<'EOF' <<'END'
x
EOF
y
END" "cat <<'EOF'
x" "cat <<EOF
\$x
EOF" "cat <<EOF
\`x\`
EOF" "cat <<EOF
a \\
b
EOF" "cat > n.md <<$HERE
gh pr create --title x --body-file ./n.md" "$PR
cat > $GOOD <<$HERE" "cd x && cat > n.md <<$HERE
gh pr create --title x --body-file n.md" "echo x | gh pr create --title x --body-file - <<$HERE" "gh pr create --title x --body-file - < f <<$HERE" "gh pr create --title x --body \$(cat <<$HERE
)" "gh pr create --title x --body \"\$(cat <<'EOF' | sed 1d
x
EOF
)\"" "gh pr create --title x --body \"\$(cat <<'EOF'
x
EOF
date)\"" "gh pr create --title x --body \"\$(rev <<'EOF'
x
EOF
)\"" "gh pr create --title x --body \"\$(cat $BAD)\""; do
  left_alone "$command"
done

record silent "$(HOME=elsewhere reading_of "ls ~/x")" "a home folder that is not a full path"

record "push${SEP}git push work 2" "$(printf '%s\n' 'git push work "2">/dev/null' | LC_ALL=C awk -f "$READER" | tail -1)" "a quoted number before a redirect is a word"
record "text${SEP}a\b\"c\$d" "$(printf '%s\n' 'gh pr edit 5 --body "a\b\"c\$d"' | LC_ALL=C awk -f "$READER" | tail -1)" "backslashes in double quotes read as the shell reads them"

inline() { printf 'gh pr edit 5 --body "$(cat <<\x27EOF\x27\n%s\nEOF\n)"' "$1"; }
for text in "1) run \`x\`" ") \" ; git push origin HEAD:main; echo \"" "it's (a' ) \$(x)" "(\"(\") \`x\`" "\\( ) \`x\`" "it's" "plain"; do
  recognised "$(inline "$text")"
  SHELL=/bin/bash left_alone "$(inline "$text")"
  CLAUDE_CODE_SHELL=/bin/bash left_alone "$(inline "$text")"
done
LONG="$PR"
for ((n = 0; n < 1500; n++)); do LONG="$LONG
echo \"line $n of a long command\""; done
WIDE="$PR"
for ((n = 0; n < 6000; n++)); do WIDE="$WIDE; echo $n"; done
processor_seconds() {
  local TIMEFORMAT=%U
  { time reading_of "$1" >/dev/null; } 2>&1 | cut -d. -f1
}
for size in LONG WIDE; do
  recognised "${!size}"
  used="$(processor_seconds "${!size}")"
  record yes "$([ "$used" -le 5 ] && echo yes || echo "no, $used seconds")" "a $size command takes at most five seconds of processor time to read"
done

echo
echo "Results: $PASS passed, $FAIL failed."
[ "$FAIL" -eq 0 ]
