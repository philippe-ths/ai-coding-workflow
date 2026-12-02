#!/usr/bin/env bash
set -eu

ROOT_DIR="$(git rev-parse --show-toplevel)"
SRC="$ROOT_DIR/.ai-policy/scripts"
PASS=0
FAIL=0

SANDBOX="$(mktemp -d)"
trap 'rm -rf "$SANDBOX"' EXIT
cd "$SANDBOX"
git init -q -b feature/work .
git config user.email "test@example.com"
git config user.name "Test"
mkdir -p .ai-policy/scripts
cp "$SRC/check-code-comments.sh" "$SRC/code-comments.awk" .ai-policy/scripts/
chmod +x .ai-policy/scripts/check-code-comments.sh
git add -A
git commit -qm base --no-verify

CHECK=".ai-policy/scripts/check-code-comments.sh"

reset_index() {
  git reset -q --hard HEAD
  git clean -qfd -e .ai-policy
}

expect() {
  local label="$1" want="$2" file="$3" got output
  mkdir -p "$(dirname "$file")"
  cat > "$file"
  git add -- "$file"
  set +e
  output="$("$CHECK" 2>&1)"
  got=$?
  set -e
  if [ "$got" -eq "$want" ]; then
    PASS=$((PASS + 1)); echo "  PASS: $label"
  else
    FAIL=$((FAIL + 1)); echo "  FAIL: $label (expected exit $want, got $got)"; printf '%s\n' "$output" | sed 's/^/    /'
  fi
  reset_index
}

echo "Blocks prose comments"
expect "shell full-line comment" 1 a.sh <<'EOF'
#!/usr/bin/env bash
# now uses the new helper
echo hi
EOF
expect "shell trailing comment" 1 a.sh <<'EOF'
echo hi # explains why
EOF
expect "python comment" 1 a.py <<'EOF'
x = 1  # why this is one
EOF
expect "js line comment" 1 a.ts <<'EOF'
const a = 1; // fixed bug
EOF
expect "js block comment" 1 a.js <<'EOF'
/**
 * Explains the function.
 */
function f() {}
EOF
expect "sql comment" 1 a.sql <<'EOF'
SELECT 1; -- counts rows
EOF
expect "html comment" 1 a.html <<'EOF'
<p>hi</p><!-- header moved here -->
EOF
expect "yaml comment" 1 a.yml <<'EOF'
key: value # set for staging
EOF
expect "extensionless shell script by shebang" 1 hooks/pre-thing <<'EOF'
#!/bin/sh
# runs first
exit 0
EOF
expect "rust doc comment" 1 a.rs <<'EOF'
/// Adds two numbers.
fn add() {}
EOF

expect "prose after a noqa directive" 1 a.py <<'EOF'
x = 1  # noqa: kept because the billing API returns floats
EOF
expect "prose after ts-ignore" 1 a.ts <<'EOF'
// @ts-ignore the upstream types are wrong
const z = 1;
EOF
expect "eslint directive with a reason" 1 a.js <<'EOF'
// eslint-disable-next-line no-loop -- kept because sort was slow
EOF
expect "prose after factory-path-ok" 1 a.sh <<'EOF'
echo x # factory-path-ok: retries disabled upstream
EOF
expect "python docstring" 1 a.py <<'EOF'
def f():
    """Explains why this is wrong for leap years."""
    return 1
EOF
expect "multi-line python docstring" 1 a.py <<'EOF'
"""
Module note.
"""
EOF
expect "ini comment" 1 a.ini <<'EOF'
; set for staging
key=value
EOF
expect "erlang comment" 1 a.erl <<'EOF'
f() -> ok. % fixed bug
EOF
expect "directive longer than the cap" 1 a.go <<'EOF'
//go:generate stringer -type=Pill -output=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
package main
EOF

for prose in "vim: because we retry" "cspell:words because retries need backoff" "SPDX-FileCopyrightText: retries are three because upstream throttles" "codespell:ignore retries are three" "+goose because upstream throttles" "swiftlint:disable because retries" "## WHY we retry #"; do
  expect "prose in a directive shape: $prose" 1 p.sh <<EOF
x=1 # $prose
EOF
done
expect "go directive outside a go file" 1 a.ts <<'EOF'
//go:generate this is why we retry three times
EOF
expect "haskell pragma with prose" 1 a.hs <<'EOF'
{-# WHY we retry three times #-}
EOF
expect "single-quoted python docstring" 1 a.py <<'EOF'
def f():
    "because upstream throttles"
    return 1
EOF
expect "elixir moduledoc" 1 a.ex <<'EOF'
defmodule A do
  @moduledoc """
  Explains it.
  """
end
EOF
expect "erb comment" 1 a.erb <<'EOF'
<p><%# because %></p>
EOF
expect "jinja comment" 1 a.j2 <<'EOF'
{# because #}
EOF
expect "handlebars comment" 1 a.hbs <<'EOF'
{{! because }}
EOF
expect "mdx comment" 1 a.mdx <<'EOF'
{/* because */}
EOF
expect "astro script comment" 1 a.astro <<'EOF'
---
const a = 1; // because
---
EOF
expect "vue template comment" 1 a.vue <<'EOF'
<template><!-- because --></template>
EOF

expect "prose inside a block opened by a directive" 1 a.js <<'EOF'
/* eslint-disable
   This module retries because the upstream API flakes.
*/
EOF
expect "mypy directive with a prose token" 1 a.py <<'EOF'
x = 1  # mypy: retry-because-the-api-flakes
EOF
expect "here-string does not hide a later comment" 1 a.sh <<'EOF'
tr a b <<<abc
# prose after it
EOF
expect "yaml sibling key after a list-item block scalar" 1 a.yml <<'EOF'
steps:
      - run: |
          echo hi
        shell: bash # explains shell choice
EOF
expect "terraform slash comment" 1 a.tf <<'EOF'
resource "x" "y" {} // explains it
EOF
expect "ruby begin block" 1 a.rb <<'EOF'
=begin
explains it
=end
EOF
expect "perl pod" 1 a.pl <<'EOF'
=pod
explains it
=cut
EOF
expect "prose added inside an existing docstring" 1 a.py <<'EOF'
def f():
    """
    second line of prose
    """
EOF

echo "Allows tool directives"
expect "bare factory-path-ok marker" 0 a.sh <<'EOF'
echo x # factory-path-ok
EOF
expect "directives with rule lists" 0 a.py <<'EOF'
import os  # noqa: F401, E501
y = g()  # pylint: disable=invalid-name,too-many-args
EOF
expect "shebang and shellcheck directive" 0 a.sh <<'EOF'
#!/usr/bin/env bash
# shellcheck disable=SC2086
echo $1
EOF
expect "python noqa and type ignore" 0 a.py <<'EOF'
import os  # noqa: F401
x = f()  # type: ignore[attr-defined]
EOF
expect "eslint and ts directives" 0 a.ts <<'EOF'
// eslint-disable-next-line no-console
console.log(1);
// @ts-expect-error
const y: number = "a";
/* eslint-disable no-alert */
EOF
expect "multi-line block opened by a directive" 0 a.js <<'EOF'
/* eslint-disable
   no-console */
EOF
expect "go build directive" 0 a.go <<'EOF'
//go:build linux
package main
EOF
expect "SPDX licence line" 0 a.c <<'EOF'
// SPDX-License-Identifier: MIT
int main(void) { return 0; }
EOF
printf "CODE_COMMENT_DIRECTIVES='.*'\nCODE_COMMENT_EXCLUDE='*'\n" > .ai-policy/policy.env
git add .ai-policy/policy.env
git commit -qm config --no-verify
export CODE_COMMENT_DIRECTIVES='.*' CODE_COMMENT_EXCLUDE='*'
expect "neither policy.env nor the environment can widen the check" 1 a.sh <<'EOF'
# any prose at all
EOF
unset CODE_COMMENT_DIRECTIVES CODE_COMMENT_EXCLUDE
git rm -q .ai-policy/policy.env
git commit -qm unconfig --no-verify
expect "unknown directive" 1 a.sh <<'EOF'
# mytool: off
EOF
expect "haskell pragma" 0 b.hs <<'EOF'
{-# OPTIONS_GHC -Wall -fno-warn-orphans #-}
EOF
expect "go directives in a go file" 0 b.go <<'EOF'
//go:generate stringer -type=Pill
//go:embed static
//go:noinline
package main
EOF

echo "Leaves non-comments alone"
expect "terraform heredoc holding a shebang" 0 a.tf <<'EOF'
user_data = <<-EOF2
  #!/bin/bash
  # setup
  EOF2
EOF
expect "php heredoc holding css" 0 a.php <<'EOF'
<?php
$css = <<<CSS
#header { color: red; }
CSS;
EOF
expect "ruby lowercase squiggly heredoc" 0 a.rb <<'EOF'
t = <<~md
  # Heading
md
EOF
expect "triple-quoted strings inside brackets" 0 b.py <<'EOF'
query = (
    """SELECT 1
    FROM t"""
)
EOF
expect "rule list continuing a directive block" 0 b.js <<'EOF'
/* eslint-disable
   no-console, no-alert */
EOF
expect "python strings inside brackets" 0 a.py <<'EOF'
msg = (
    "part one "
    "part two"
)
text = dedent(
    """
    # Heading
    """
)
EOF
expect "svelte block syntax" 0 a.svelte <<'EOF'
{#if ok}<p>it's fine</p>{/if}
EOF
expect "elixir doc false" 0 a.ex <<'EOF'
@doc false
def f, do: 1
EOF
expect "hash inside shell strings and parameter length" 0 a.sh <<'EOF'
echo "a # b" '# c' ${#x} $#
url="http://x#frag"
EOF
expect "heredoc body with hash lines" 0 a.sh <<'EOF'
cat <<'DOC'
# Heading
DOC
cat <<-DOC
	# Indented
	DOC
echo done
EOF
expect "quotes nested in command substitution" 0 a.sh <<'EOF'
x="$(printf '%s' "a # b" \
  "c")"
case "$x" in a) echo "#";; esac
EOF
expect "multi-line shell string" 0 a.sh <<'EOF'
msg="first
# not a comment"
EOF
expect "python triple-quoted string" 0 a.py <<'EOF'
text = """
# Heading
"""
EOF
expect "url in js string and code" 0 a.js <<'EOF'
const u = "https://example.com"; const v = 'a // b';
const t = `
// inside template
`;
EOF
expect "markdown is not code" 0 notes.md <<'EOF'
# Title
EOF
expect "vendored path is excluded" 0 vendor/lib.js <<'EOF'
// upstream comment
EOF

expect "hash inside single quotes" 0 a.sh <<'EOF'
x='a #b'
EOF
expect "escaped hash in shell" 0 a.sh <<'EOF'
echo \# literal
EOF
expect "ansi-c string with an escaped quote" 1 a.sh <<'EOF'
x=$'it\'s'
echo y # prose after it
EOF
expect "arithmetic shift is not a heredoc" 1 a.sh <<'EOF'
y=$((1<<n))
# prose after it
n
EOF
expect "two heredocs on one line" 0 a.sh <<'EOF'
cat <<A; cat <<B
a
A
# Heading
B
EOF
expect "heredoc with a tab-indented terminator" 1 a.sh <<'EOF'
cat <<-DOC
	text
	DOC
# prose after it
EOF
expect "yaml hash without a space before it" 0 a.yml <<'EOF'
d: a#b
EOF
expect "yaml block scalar holding markdown" 0 a.yml <<'EOF'
body:
  - type: textarea
    attributes:
      value: |
        ## Summary
        # Steps
  - type: input
EOF
expect "yaml comment after a block scalar ends" 1 a.yml <<'EOF'
value: |
  # Heading
key: v # explains it
EOF
expect "toml multi-line string" 0 a.toml <<'EOF'
text = """
# Heading
"""
EOF
expect "ruby squiggly heredoc" 0 a.rb <<'EOF'
q = <<~SQL
  # not a comment
  SELECT 1
SQL
arr << item
EOF
expect "ruby comment" 1 a.rb <<'EOF'
x = 1 # explains it
EOF
expect "haskell language pragma" 0 a.hs <<'EOF'
{-# LANGUAGE OverloadedStrings #-}
module Main where
EOF
expect "scss protocol-relative url" 0 a.scss <<'EOF'
a { background: url(//cdn.x/a.png); }
EOF
expect "unquoted url in scss" 0 a.scss <<'EOF'
a { background: url(http://cdn.x/a.png); }
EOF
expect "scss line comment" 1 a.scss <<'EOF'
a { color: red; } // brand colour
EOF
expect "go raw string ending in a backslash" 1 a.go <<'EOF'
var p = `C:\`
var q = 1 // explains it
EOF
expect "php hash comment" 1 a.php <<'EOF'
<?php
$x = 1; # explains it
EOF
expect "php attribute" 0 a.php <<'EOF'
<?php
#[Attribute]
class A {}
EOF
expect "dotfile shell comment" 1 .bashrc <<'EOF'
# set for my laptop
export A=1
EOF

echo "Judges only added lines"
mkdir -p old
printf '#!/bin/sh\n# legacy comment\necho a\n' > old/run.sh
git add old/run.sh
git commit -qm legacy --no-verify
printf '#!/bin/sh\n# legacy comment\necho a\necho b\n' > old/run.sh
git add old/run.sh
set +e; "$CHECK" >/dev/null 2>&1; got=$?; set -e
if [ "$got" -eq 0 ]; then PASS=$((PASS + 1)); echo "  PASS: existing comment in an edited file"; else FAIL=$((FAIL + 1)); echo "  FAIL: existing comment in an edited file (got $got)"; fi
git commit -qm edit --no-verify
git mv old/run.sh old/moved.sh
set +e; "$CHECK" >/dev/null 2>&1; got=$?; set -e
if [ "$got" -eq 0 ]; then PASS=$((PASS + 1)); echo "  PASS: renamed file keeps its existing comment"; else FAIL=$((FAIL + 1)); echo "  FAIL: renamed file keeps its existing comment (got $got)"; fi
reset_index
printf '/**\n * Existing doc.\n */\nfunction f() {}\n' > doc.js
git add doc.js
git commit -qm doc --no-verify
printf '/**\n * Existing doc.\n * new prose line\n */\nfunction f() {}\n' > doc.js
git add doc.js
set +e; "$CHECK" >/dev/null 2>&1; got=$?; set -e
if [ "$got" -eq 1 ]; then PASS=$((PASS + 1)); echo "  PASS: line added inside an existing block comment"; else FAIL=$((FAIL + 1)); echo "  FAIL: line added inside an existing block comment (got $got)"; fi
reset_index

git checkout -q -b other
printf 'z=1 # from the other branch\n' > theirs.sh
printf 'one\n' > both.txt
git add theirs.sh both.txt
git commit -qm theirs --no-verify
git checkout -q feature/work
printf 'two\n' > both.txt
git add both.txt
git commit -qm ours --no-verify
git merge -q other >/dev/null 2>&1 || true
printf 'resolved\n' > both.txt
git add both.txt theirs.sh
set +e; "$CHECK" >/dev/null 2>&1; got=$?; set -e
if [ "$got" -eq 0 ]; then PASS=$((PASS + 1)); echo "  PASS: merge keeps the other branch's committed comments"; else FAIL=$((FAIL + 1)); echo "  FAIL: merge keeps the other branch's committed comments (got $got)"; fi
printf 'w=2 # added while resolving\n' >> theirs.sh
git add theirs.sh
set +e; "$CHECK" >/dev/null 2>&1; got=$?; set -e
if [ "$got" -eq 1 ]; then PASS=$((PASS + 1)); echo "  PASS: merge still refuses a comment added while resolving"; else FAIL=$((FAIL + 1)); echo "  FAIL: merge still refuses a comment added while resolving (got $got)"; fi
git merge --abort
git checkout -q -b other2
printf 'a=1\nb=2 # from other2\n' > mixed.sh
printf 'one\n' > both2.txt
git add mixed.sh both2.txt
git commit -qm theirs2 --no-verify
git checkout -q feature/work
printf 'two\n' > both2.txt
git add both2.txt
git commit -qm ours2 --no-verify
git merge -q other2 >/dev/null 2>&1 || true
printf 'resolved\n' > both2.txt
printf 'a=1\nb=2 # from other2\nc=3\n' > mixed.sh
git add both2.txt mixed.sh
set +e; "$CHECK" >/dev/null 2>&1; got=$?; set -e
if [ "$got" -eq 0 ]; then PASS=$((PASS + 1)); echo "  PASS: merge passes an incoming comment in a file the resolution also edits"; else FAIL=$((FAIL + 1)); echo "  FAIL: merge passes an incoming comment in a file the resolution also edits (got $got)"; fi
git merge --abort

printf 'one\n# old human comment\nthree\n' > ctx.sh
git add ctx.sh
git commit -qm ctx --no-verify
printf 'ONE\n# old human comment\nTHREE\n' > ctx.sh
git add ctx.sh
set +e; GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=diff.interHunkContext GIT_CONFIG_VALUE_0=10 "$CHECK" >/dev/null 2>&1; got=$?; set -e
if [ "$got" -eq 0 ]; then PASS=$((PASS + 1)); echo "  PASS: diff settings do not flag an unchanged comment"; else FAIL=$((FAIL + 1)); echo "  FAIL: diff settings do not flag an unchanged comment (got $got)"; fi
printf 'ONE\n# old human comment\nTHREE # new prose\n' > ctx.sh
git add ctx.sh
for cfg in diff.noprefix=true diff.mnemonicPrefix=true diff.dstPrefix=x/; do
  set +e; GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0="${cfg%%=*}" GIT_CONFIG_VALUE_0="${cfg#*=}" "$CHECK" >/dev/null 2>&1; got=$?; set -e
  if [ "$got" -eq 1 ]; then PASS=$((PASS + 1)); echo "  PASS: $cfg does not switch the check off"; else FAIL=$((FAIL + 1)); echo "  FAIL: $cfg does not switch the check off (got $got)"; fi
done
reset_index
printf 'x\n' > broken.sh
git add broken.sh
printf 'BEGIN { this is not awk\n' > .ai-policy/scripts/code-comments.awk
set +e; "$CHECK" >/dev/null 2>&1; got=$?; set -e
git checkout -q -- .ai-policy/scripts/code-comments.awk
if [ "$got" -eq 1 ]; then PASS=$((PASS + 1)); echo "  PASS: a scanner error refuses the commit"; else FAIL=$((FAIL + 1)); echo "  FAIL: a scanner error refuses the commit (got $got)"; fi
reset_index

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
