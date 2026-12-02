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
expect "yaml comment" 1 a.yml <<'EOF'
key: value # set for staging
EOF
expect "extensionless shell script by shebang" 1 hooks/pre-thing <<'EOF'
#!/bin/sh
# runs first
exit 0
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
expect "single-quoted python docstring" 1 a.py <<'EOF'
def f():
    "because upstream throttles"
    return 1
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

expect "out-of-scope languages are left to the rule" 0 a.sql <<'EOF'
SELECT 1; -- counts rows
EOF
expect "ruby is out of scope" 0 a.rb <<'EOF'
x = 1 # explains it
EOF
expect "js block comment with prose" 1 c.ts <<'EOF'
/* explains the next line */
const a = 1;
EOF
expect "prose opener followed by token lines" 1 c.js <<'EOF'
/* legacy
   see-JIRA-123 */
EOF
expect "directive block over the length cap" 1 c.js <<'EOF'
/* eslint-disable
 * no-console,
 * aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
 */
EOF
expect "shebang carrying prose" 1 s.sh <<'EOF'
#!/usr/bin/env bash # runs on ci only
echo hi
EOF
expect "go doc comment" 1 g.go <<'EOF'
// Add returns the sum.
func Add() {}
EOF
expect "yaml comment inside a list-item block scalar's sibling" 1 g.yml <<'EOF'
script:
  - |
    curl http://a/
  - echo b # explains b
EOF

expect "prose docstring on the def line" 1 h.py <<'EOF'
def f(): """Explains f."""
EOF
expect "raw f-string statement" 1 h2.py <<'EOF'
rf"""Explains it."""
EOF
expect "extensionless sh script" 1 tool <<'EOF'
#!/usr/bin/env sh
# explains the tool
EOF
expect "import path that starts with @generated" 1 h.ts <<'EOF'
import { User } from "@generated/prisma";
const x = 1; // explains x
EOF
expect "non-ascii path" 1 'ünï.py' <<'EOF'
x = 1  # explains x
EOF

expect "yaml apostrophe in a plain value hides no later comment" 1 ap.yml <<'EOF'
summary: back in the '90s
a: 1 # prose here
EOF
expect "line-one bang with prose in python" 1 bang.py <<'EOF'
#! this module is temporary until the migration lands
x = 1
EOF
expect "line-one bang in yaml" 1 bang.yml <<'EOF'
#! staging only
a: 1
EOF
expect "reference directive carrying prose" 1 ref.ts <<'EOF'
/// <reference path="we keep this because the old build breaks" />
EOF
expect "flow directive with words after it" 1 fl.js <<'EOF'
// @flow because legacy
EOF
expect "nosonar with words after it" 1 ns.ts <<'EOF'
const a = 1; // NOSONAR because the scanner is wrong
EOF
expect "go export with words after it" 1 ex.go <<'EOF'
//export Add because cgo needs it
package main
EOF
expect "go debug with words after it" 1 dbg.go <<'EOF'
//go:debug panicnil=1 needed for old callers
package main
EOF
expect "async def one-line docstring" 1 ad.py <<'EOF'
async def f(): """Explains f."""
EOF
expect "class one-line docstring" 1 cd.py <<'EOF'
class A: """Explains A."""
EOF

expect "shebang path in yaml" 1 sb.yml <<'EOF'
#!/bin/x
a: 1
EOF
expect "bang slash with prose" 1 sb.py <<'EOF'
#!/ we keep this until the migration
x = 1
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
expect "multi-line block opened by a directive" 0 a.js <<'EOF'
/* eslint-disable
   no-console */
EOF
expect "go build directive" 0 a.go <<'EOF'
//go:build linux
package main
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
expect "go directives in a go file" 0 b.go <<'EOF'
//go:generate stringer -type=Pill
//go:embed static
//go:noinline
package main
EOF

expect "eslint and ts directives" 0 a.ts <<'EOF'
// eslint-disable-next-line no-console
console.log(1);
// @ts-expect-error
const y: number = "a";
/* eslint-disable no-alert */
EOF
expect "SPDX licence line" 0 a.go <<'EOF'
// SPDX-License-Identifier: MIT
package main
EOF
expect "stacked python directives" 0 d.py <<'EOF'
import foo  # type: ignore[import]  # noqa: F401
x = 1  # noqa: E501  # pragma: no cover
EOF
expect "bundler annotations" 0 d.js <<'EOF'
const m = import(/* webpackChunkName: "chunk" */ "./m");
const v = /*#__PURE__*/ make();
EOF
expect "yaml schema line" 0 d.yml <<'EOF'
# yaml-language-server: $schema=https://json.schemastore.org/github-workflow.json
on: push
EOF
expect "directive block with a trailing comma" 0 d2.js <<'EOF'
/* eslint-disable
  no-console,
  no-alert
*/
EOF

expect "pylint disable-next and pyre" 0 i.py <<'EOF'
# pylint: disable-next=invalid-name
X = 1  # pyre-ignore[16]
EOF
expect "go cgo export and wasm directives" 0 i.go <<'EOF'
//export Add
//go:wasmexport add
//go:debug panicnil=1
package main
EOF
expect "pinned action version" 0 i.yml <<'EOF'
steps:
  - uses: actions/checkout@0ad4b8fadaa221de15dcec353f45205ec38ea70b # v4.1.4
EOF
expect "deno, flow and jest directives" 0 i.ts <<'EOF'
// deno-lint-ignore no-explicit-any
// @flow strict
/** @jest-environment jsdom */
const a = 1;
EOF

expect "go wasm directives" 0 wa.go <<'EOF'
//go:wasmexport add
//go:wasmimport env log
package main
EOF
expect "python encoding cookie and deno fmt" 0 enc.py <<'EOF'
# -*- encoding: utf-8 -*-
x = 1
EOF
expect "deno fmt ignore and noinspection" 0 dn.ts <<'EOF'
// deno-fmt-ignore
// noinspection JSUnusedGlobalSymbols
const a = 1;
EOF
expect "yaml version comment with a v" 0 vv.yml <<'EOF'
image: node:20 # v20.11.1
EOF

echo "Leaves non-comments alone"
expect "spaced shebang" 0 sp.sh <<'EOF'
#! /bin/sh
echo hi
EOF
expect "yaml quoted key at column one" 0 qk.yml <<'EOF'
"k # x": v
EOF
expect "yaml quotes after each value opener" 0 qo.yml <<'EOF'
- "x # y"
- ["b # c"]
- {"k # x": 1}
- [a, "d # e"]
? "f # g"
: 1
EOF
expect "yaml quoted value after a tag or anchor" 0 qt.yml <<'EOF'
a: !!str "x # y"
b: &anc "x # y"
c: !Sub "Stack #${N}"
d: &x !!str 'p # q'
- !!str "x # y"
EOF
expect "yaml unclosed quote mid-value" 0 uq.yml <<'EOF'
title: The "best
url: "a # b"
EOF
expect "triple-quoted default argument" 0 da.py <<'EOF'
def f(d={"a": """x"""}):
    return d
EOF
expect "u-prefixed string inside an expression" 0 up.py <<'EOF'
x = u"a # b"
EOF
expect "migration folder without a generated header" 0 db/migrations/0002_auto.py <<'EOF'
# hand-edited migration note
x = 1
EOF
expect "grpc python header" 0 svc_pb2_grpc.py <<'EOF'
# Generated by the gRPC Python protocol compiler plugin. DO NOT EDIT!
"""Client and server classes corresponding to protobuf-defined services."""
EOF
expect "go generated marker after a licence block" 0 client.go <<'EOF'
/*
Copyright The Kubernetes Authors.

Licensed under the Apache License, Version 2.0.
*/

// Code generated by client-gen. DO NOT EDIT.

package versioned
EOF
expect "url in jsx text" 0 j.tsx <<'EOF'
const el = <a>http://example.com</a>;
EOF
expect "regex stripping slashes" 0 j.js <<'EOF'
const p = s.replace(/\/*$/, "");
const q = 1;
EOF
expect "yaml doubled single quote" 0 j.yml <<'EOF'
args: 'it''s # fine'
EOF
expect "yaml multi-line double-quoted scalar" 0 j2.yml <<'EOF'
msg: "first line
  continues # here"
EOF
expect "generated go file" 0 gen.pb.go <<'EOF'
// Code generated by protoc-gen-go. DO NOT EDIT.
// source: a.proto
package a
EOF
expect "file marked @generated" 0 gen.ts <<'EOF'
// @generated by a tool
// explains things
export const a = 1;
EOF
expect "django migration" 0 app/migrations/0001_initial.py <<'EOF'
# Generated by Django 5.0 on 2026-01-01 10:00
from django.db import migrations
EOF
expect "a generated marker below line five does not count" 1 late.ts <<'EOF'
const a = 1;
const b = 2;
const c = 3;
const d = 4;
const e = 5;
// @generated
EOF
expect "yaml bare list-item block scalar" 0 ci.yml <<'EOF'
script:
  - |
    curl http://a/ #top
    # a shell comment inside the script
EOF
expect "python backslash-continued string" 0 e.py <<'EOF'
x = "a" \
    "b"
EOF
expect "code after a docstring closes" 0 f.py <<'EOF'
x = 1
y = 2
EOF
expect "js glob string" 0 g.ts <<'EOF'
const m = import.meta.glob('./components/*.vue');
const n = "src/**/*.svelte";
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

printf 'def f():\n    """Doc."""\n    return 1\n' > doc.py
git add doc.py
git commit -qm doc-py --no-verify
printf 'def f():\n    """Doc."""\n    return 1\n\n\ndef g():\n    return 2\n' > doc.py
git add doc.py
set +e; "$CHECK" >/dev/null 2>&1; got=$?; set -e
if [ "$got" -eq 0 ]; then PASS=$((PASS + 1)); echo "  PASS: code added after an existing docstring"; else FAIL=$((FAIL + 1)); echo "  FAIL: code added after an existing docstring (got $got)"; fi
reset_index

printf 'x = 1\n' > ren.py
git add ren.py
git commit -qm ren --no-verify
git mv ren.py moved_ren.py
printf 'x = 1\ny = 2  # explains y\n' > moved_ren.py
git add moved_ren.py
set +e; "$CHECK" >/dev/null 2>&1; got=$?; set -e
if [ "$got" -eq 1 ]; then PASS=$((PASS + 1)); echo "  PASS: a rename carrying an added comment"; else FAIL=$((FAIL + 1)); echo "  FAIL: a rename carrying an added comment (got $got)"; fi
reset_index

printf '# legacy note\nx = 1\n' > keep.py
git add keep.py
git commit -qm keep --no-verify
git mv keep.py kept.py
set +e; GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=diff.renames GIT_CONFIG_VALUE_0=false "$CHECK" >/dev/null 2>&1; got=$?; set -e
if [ "$got" -eq 0 ]; then PASS=$((PASS + 1)); echo "  PASS: rename detection holds with diff.renames off"; else FAIL=$((FAIL + 1)); echo "  FAIL: rename detection holds with diff.renames off (got $got)"; fi
reset_index

printf 'x = 1  # explains x\n' > attr.py
git add attr.py
for attr in '*.py -diff' '*.py binary' '*.py diff=conv'; do
  printf '%s\n' "$attr" > .git/info/attributes
  set +e; GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=diff.conv.textconv GIT_CONFIG_VALUE_0=true "$CHECK" >/dev/null 2>&1; got=$?; set -e
  if [ "$got" -eq 1 ]; then PASS=$((PASS + 1)); echo "  PASS: attribute $attr does not switch the check off"; else FAIL=$((FAIL + 1)); echo "  FAIL: attribute $attr does not switch the check off (got $got)"; fi
done
rm -f .git/info/attributes
reset_index


printf 'x = 1  # explains x\n' > '1:x.py'
git add '1:x.py'
set +e; "$CHECK" >/dev/null 2>&1; got=$?; set -e
if [ "$got" -eq 1 ]; then PASS=$((PASS + 1)); echo "  PASS: a path that looks like a stage number"; else FAIL=$((FAIL + 1)); echo "  FAIL: a path that looks like a stage number (got $got)"; fi
reset_index

printf 'def f():\n    """\n    Doc.\n    """\n    return 1\n' > ds.py
git add ds.py
git commit -qm ds --no-verify
printf 'def f():\n    """\n    Doc.\n    explains more\n    """\n    return 1\n' > ds.py
git add ds.py
set +e; "$CHECK" >/dev/null 2>&1; got=$?; set -e
if [ "$got" -eq 1 ]; then PASS=$((PASS + 1)); echo "  PASS: prose added inside an existing docstring"; else FAIL=$((FAIL + 1)); echo "  FAIL: prose added inside an existing docstring (got $got)"; fi
reset_index

printf 'x = 1  # explains x\n' > ext.py
git add ext.py
set +e; GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=diff.external GIT_CONFIG_VALUE_0=true "$CHECK" >/dev/null 2>&1; got=$?; set -e
if [ "$got" -eq 1 ]; then PASS=$((PASS + 1)); echo "  PASS: diff.external does not switch the check off"; else FAIL=$((FAIL + 1)); echo "  FAIL: diff.external does not switch the check off (got $got)"; fi
reset_index

{ echo '// Code generated by protoc-gen-go. DO NOT EDIT.'; echo 'package big'; i=0; while [ $i -lt 6000 ]; do echo "var v$i = \"$i\" // field $i"; i=$((i + 1)); done; } > big.pb.go
git add big.pb.go
set +e; "$CHECK" >/dev/null 2>&1; got=$?; set -e
if [ "$got" -eq 0 ]; then PASS=$((PASS + 1)); echo "  PASS: a large generated file is skipped"; else FAIL=$((FAIL + 1)); echo "  FAIL: a large generated file is skipped (got $got)"; fi
reset_index

printf 'x = 1  # noqa\r\n# type: ignore\r\n' > crlf.py
git add crlf.py
set +e; "$CHECK" >/dev/null 2>&1; got=$?; set -e
if [ "$got" -eq 0 ]; then PASS=$((PASS + 1)); echo "  PASS: CRLF directives"; else FAIL=$((FAIL + 1)); echo "  FAIL: CRLF directives (got $got)"; fi
reset_index

printf '// Code generated by protoc-gen-go. DO NOT EDIT.\r\npackage a\r\nvar v = 1 // field\r\n' > crlf.pb.go
git add crlf.pb.go
set +e; "$CHECK" >/dev/null 2>&1; got=$?; set -e
if [ "$got" -eq 0 ]; then PASS=$((PASS + 1)); echo "  PASS: CRLF generated file"; else FAIL=$((FAIL + 1)); echo "  FAIL: CRLF generated file (got $got)"; fi
reset_index

{ i=0; while [ $i -lt 41 ]; do echo "var v$i = $i"; i=$((i + 1)); done; echo '// Code generated by x. DO NOT EDIT.'; echo 'var w = 1 // explains w'; } > late.go
git add late.go
set +e; "$CHECK" >/dev/null 2>&1; got=$?; set -e
if [ "$got" -eq 1 ]; then PASS=$((PASS + 1)); echo "  PASS: a Go generated marker past line 40 does not count"; else FAIL=$((FAIL + 1)); echo "  FAIL: a Go generated marker past line 40 does not count (got $got)"; fi
reset_index

printf 'x = 1  # first\n' > m1.py
printf 'const a = 1; // second\n' > m2.ts
i=0; while [ $i -lt 22 ]; do echo "v$i = $i  # note $i"; i=$((i + 1)); done > m3.py
git add m1.py m2.ts m3.py
set +e; out="$("$CHECK" 2>&1)"; got=$?; set -e
if [ "$got" -eq 1 ] && printf '%s\n' "$out" | grep -qF '  m1.py:1: x = 1  # first' && printf '%s\n' "$out" | grep -qF '  m2.ts:1: const a = 1; // second' && printf '%s\n' "$out" | grep -qF '...and 4 more.' && printf '%s\n' "$out" | grep -qF 'Commit refused: 24 comment line(s)'; then
  PASS=$((PASS + 1)); echo "  PASS: hits from several files are all counted and listed"
else
  FAIL=$((FAIL + 1)); echo "  FAIL: hits from several files are all counted and listed (got $got)"; printf '%s\n' "$out" | sed 's/^/    /'
fi
reset_index

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
