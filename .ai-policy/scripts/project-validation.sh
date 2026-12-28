#!/usr/bin/env bash
# Portable policy-layer validation.
# Runs in any repo that has installed this policy layer.
# Validates only the policy layer itself: shell-script syntax plus enforcement tests
# that match the agent entry points actually installed in this repo.
# If ./scripts/repo-validation.sh exists and is executable, runs it afterwards for repo-specific checks.
# If it is absent, warns loudly that only the policy layer ran so a "passed" result is
# not mistaken for the host project's own tests/lint/type-checks having run.
set -eu

# One bash -n per file: given several files, bash checks only the first and treats
# the rest as its arguments.
SYNTAX_ERRORS=0
PARSERS="bash"
[ -x /bin/bash ] && PARSERS="bash /bin/bash"
for script in ./.ai-policy/scripts/*.sh ./.ai-policy/hooks/*.sh ./.githooks/*; do
  [ -f "$script" ] || continue
  for parser in $PARSERS; do
    if ! "$parser" -n "$script"; then
      echo "Syntax error in $script under $parser" >&2
      SYNTAX_ERRORS=$((SYNTAX_ERRORS + 1))
    fi
  done
done
if [ "$SYNTAX_ERRORS" -gt 0 ]; then
  exit 1
fi

SUITES_RUN_UNDER_BOTH_BASHES="test-unsmithed-prose-hook test-validation-state"
BIN_BASH_IS_ANOTHER_BASH=false
if [ -x /bin/bash ] && ! [ /bin/bash -ef "$(command -v bash)" ]; then
  BIN_BASH_IS_ANOTHER_BASH=true
fi

for t in ./.ai-policy/scripts/test-*.sh; do
  [ -x "$t" ] || continue
  base="$(basename "$t" .sh)"
  case "$base" in
    test-claude-code-enforcement)
      [ -d ./.claude ] || { echo "Skipping $base (no ./.claude/ — Claude Code not installed)"; continue; }
      ;;
    test-codex-enforcement)
      [ -d ./.codex ] || { echo "Skipping $base (no ./.codex/ — Codex not installed)"; continue; }
      ;;
    test-vscode-copilot-enforcement)
      [ -d ./.github/hooks ] || { echo "Skipping $base (no ./.github/hooks/ — VS Code Copilot not installed)"; continue; }
      ;;
  esac
  "$t"
  case " $SUITES_RUN_UNDER_BOTH_BASHES " in
    *" $base "*)
      if [ "$BIN_BASH_IS_ANOTHER_BASH" = true ]; then
        echo "Repeating $base with /bin/bash as bash"
        PATH="/bin:$PATH" "$t"
      fi
      ;;
  esac
done

# Reports the size of the checks themselves. Reports only; never gates.
./.ai-policy/scripts/report-suite-size.sh

# The target's own extension point: this layer ships without it, runs it when
# present, and warns when absent.
if [ -x ./scripts/repo-validation.sh ]; then
  echo "Running repo-specific checks from ./scripts/repo-validation.sh ..."
  ./scripts/repo-validation.sh
else
  echo "WARNING: no ./scripts/repo-validation.sh found."
  echo "         Validation ran ONLY this workflow's policy-layer self-checks."
  echo "         Your project's own tests, linters, and type checks were NOT run,"
  echo "         so a \"passed\" result here does not mean your code is validated."
  echo "         Wire your checks in by creating an executable ./scripts/repo-validation.sh."
fi
