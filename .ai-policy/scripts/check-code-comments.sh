#!/usr/bin/env bash
set -eu

ROOT_DIR="$(git rev-parse --show-toplevel)"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SCANNER="$SCRIPT_DIR/code-comments.awk"
cd "$ROOT_DIR"

EXCLUDE="vendor/* */vendor/* node_modules/* */node_modules/* third_party/* */third_party/* *.min.js *.min.css"

family_by_name() {
  local base="${1##*/}"
  case "$base" in
    Makefile|GNUmakefile|*.mk|Dockerfile|Dockerfile.*|*.dockerfile|Rakefile|Gemfile|Brewfile|Vagrantfile|Podfile) echo hash; return ;;
    *.*) ;;
    *) echo ""; return ;;
  esac
  case "${base##*.}" in
    sh|bash|zsh|ksh|bats|bashrc|bash_profile|bash_aliases|zshrc|zprofile|zshenv|profile|envrc) echo shell ;;
    py|pyi|pyw) echo python ;;
    yaml|yml) echo yaml ;;
    toml) echo toml ;;
    rb|pl|pm) echo ruby ;;
    ex|exs) echo elixir ;;
    j2|jinja|jinja2|njk|twig) echo jinja ;;
    erb|ejs) echo erb ;;
    hbs|handlebars|mustache) echo hbs ;;
    vue|svelte|astro) echo component ;;
    mdx) echo mdx ;;
    php) echo php ;;
    scss|less) echo scss ;;
    tf|tfvars|hcl) echo hcl ;;
    r|R|nix|jl|cmake|ps1|psm1|cr|nim|coffee|gd|awk|tcl|fish) echo hash ;;
    js|jsx|mjs|cjs|ts|tsx|mts|cts) echo js ;;
    go|rs|c|h|cc|cpp|cxx|hpp|hh|hxx|m|mm|cs|java|kt|kts|swift|scala|sc|dart|groovy|gradle|proto|zig|sol|fs|fsx|jsonc|json5) echo slash ;;
    css) echo css ;;
    sql|lua|hs|elm|ada|adb|ads|purs|vhd|vhdl) echo dash ;;
    html|htm|xml|xhtml|svg|xsl|xslt) echo markup ;;
    clj|cljs|cljc|edn|el|lisp|lsp|scm|rkt) echo semi ;;
    ini|cfg|properties|editorconfig|gitconfig) echo ini ;;
    erl|hrl|tex|sty|cls|bib) echo percent ;;
    *) echo "" ;;
  esac
}

family_by_shebang() {
  local first
  first="$(git show ":$1" 2>/dev/null | head -n 1)" || true
  case "$first" in
    '#!'*python*) echo python ;;
    '#!'*node*|'#!'*deno*|'#!'*bun*) echo js ;;
    '#!'*ruby*|'#!'*perl*) echo hash ;;
    '#!'*sh*) echo shell ;;
    *) echo "" ;;
  esac
}

excluded() {
  local glob
  set -f
  for glob in $EXCLUDE; do
    # shellcheck disable=SC2053
    if [[ "$1" == $glob ]]; then set +f; return 0; fi
  done
  set +f
  return 1
}

added_lines() {
  git -c core.quotePath=false -c diff.noprefix=false -c diff.mnemonicPrefix=false \
    diff --cached -M -U0 --inter-hunk-context=0 --src-prefix=a/ --dst-prefix=b/ \
    --no-color --no-ext-diff --diff-filter=ACMRT "$@" | awk '
  /^\+\+\+ / {
    if (path != "") print path "\t" lines
    path = substr($0, 5); sub(/\t$/, "", path); lines = ""
    if (substr(path, 1, 2) == "b/") path = substr(path, 3); else path = ""
    next
  }
  /^@@ / && path != "" {
    if (!match($0, /\+[0-9]+(,[0-9]+)?/)) next
    spec = substr($0, RSTART + 1, RLENGTH - 1)
    start = spec + 0; cnt = 1
    if (index(spec, ",")) cnt = substr(spec, index(spec, ",") + 1) + 0
    for (k = 0; k < cnt; k++) lines = lines " " (start + k)
  }
  END { if (path != "") print path "\t" lines }
'
}

ADDED="$(added_lines)"
if MERGED="$(git rev-parse -q --verify MERGE_HEAD)"; then
  ADDED="$( { printf '%s\n' "$ADDED" | sed 's/^/H\t/'; added_lines "$MERGED" | sed 's/^/M\t/'; } | awk -F '\t' '
    $1 == "H" { head[$2] = $3; next }
    $1 == "M" && ($2 in head) {
      n = split($3, m, " "); delete keep
      for (k = 1; k <= n; k++) keep[m[k]] = 1
      n = split(head[$2], h, " "); out = ""
      for (k = 1; k <= n; k++) if (h[k] in keep) out = out " " h[k]
      if (out != "") print $2 "\t" out
    }')"
fi

[ -n "$ADDED" ] || exit 0

FOUND=""
while IFS="$(printf '\t')" read -r path lines; do
  [ -n "$path" ] && [ -n "$lines" ] || continue
  case "$path" in \"*) continue ;; esac
  excluded "$path" && continue
  family="$(family_by_name "$path")"
  [ -n "$family" ] || family="$(family_by_shebang "$path")"
  [ -n "$family" ] || continue
  if ! hits="$(git show ":$path" | awk -v family="$family" -v ext="${path##*.}" -v lines="$lines" -f "$SCANNER")"; then
    echo "Commit refused: the comment check could not scan $path."
    exit 1
  fi
  [ -n "$hits" ] || continue
  while IFS="$(printf '\t')" read -r number text; do
    FOUND="$FOUND  $path:$number: $text
"
  done <<EOF
$hits
EOF
done <<EOF
$ADDED
EOF

[ -n "$FOUND" ] || exit 0

COUNT="$(printf '%s' "$FOUND" | grep -c '')"
echo "Commit refused: $COUNT comment line(s) in staged code that are not tool directives."
printf '%s' "$FOUND" | head -n 20
[ "$COUNT" -le 20 ] || echo "  ...and $((COUNT - 20)) more."
cat <<'MSG'
Only tool directives may be comments: a shebang, a linter or type-checker
suppression, an SPDX licence line, each in its bare form with no words after it.
Docstrings count as comments, and so does an old comment on a line you edited.
A comment beside the code reads as current fact to the next session even after
the code has moved on. Remove each one: say what the code means through its names
and structure, and put the reason for a change in the commit message, pull
request or issue, which are dated.
MSG
exit 1
