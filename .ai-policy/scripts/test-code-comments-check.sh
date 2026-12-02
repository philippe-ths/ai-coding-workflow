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
printf "CODE_COMMENT_DIRECTIVES='mytool: off'\n" > .ai-policy/policy.env
git add .ai-policy/policy.env
git commit -qm config --no-verify
expect "directive added through CODE_COMMENT_DIRECTIVES" 0 a.sh <<'EOF'
# mytool: off
EOF
expect "configured directive must match the whole comment" 1 a.sh <<'EOF'
# mytool: off because the build is slow
EOF
git rm -q .ai-policy/policy.env
git commit -qm unconfig --no-verify
export CODE_COMMENT_DIRECTIVES='.*'
expect "environment cannot widen the directives" 1 a.sh <<'EOF'
# any prose at all
EOF
unset CODE_COMMENT_DIRECTIVES
expect "unknown directive without configuration" 1 a.sh <<'EOF'
# mytool: off
EOF

echo "Leaves non-comments alone"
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

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
