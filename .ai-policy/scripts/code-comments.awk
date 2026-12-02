function trim(s) {
  sub(/^[ \t]+/, "", s)
  sub(/[ \t]+$/, "", s)
  return s
}

function is_directive(text) {
  text = trim(text)
  if (length(text) > MAX_DIRECTIVE) return 0
  if (text ~ /^go:/ && ext != "go") return 0
  if (text ~ DIRECTIVE) return 1
  return 0
}

function flag() {
  if ((NR in added) && !flagged) {
    printf "%d\t%s\n", NR, $0
    flagged = 1
  }
}

function persists(q) {
  if (length(q) == 3) return 1
  if (q == "`") return 1
  if (family == "semi") return 1
  return 0
}

function hash_like() {
  return family == "hash" || family == "yaml" || family == "toml" || family == "ruby" || family == "elixir" || family == "hcl"
}

function template() {
  return family == "jinja" || family == "erb" || family == "hbs" || family == "component" || family == "mdx"
}

function slash_like() {
  return family == "js" || family == "slash" || family == "php" || family == "scss"
}

function opens_quote(c) {
  if (family == "markup" || family == "ini" || family == "percent" || template()) return 0
  if (family == "semi") return c == "\""
  if (c == "\"" || c == "'") return 1
  if (c == "`") return family == "js" || family == "slash"
  return 0
}

function line_marker(line, i, c, prev) {
  if (family == "python") return c == "#"
  if (hash_like() && c == "#" && (i == 1 || prev == " " || prev == "\t")) return 1
  if (family == "hcl" && substr(line, i, 2) == "//" && (i == 1 || prev == " " || prev == "\t")) return 1
  if (hash_like()) return 0
  if (family == "php" && c == "#" && substr(line, i + 1, 1) != "[") return 1
  if (family == "scss" && prev == "(") return 0
  if (family == "component") return substr(line, i, 2) == "//" && (i == 1 || prev == " " || prev == "\t")
  if (slash_like()) return substr(line, i, 2) == "//" && prev != ":" && prev != "\\"
  if (family == "dash") return substr(line, i, 2) == "--" && substr(line, i, 4) != "--[["
  if (family == "semi") return c == ";"
  if (family == "ini") return (c == "#" || c == ";") && substr(line, 1, i - 1) ~ /^[ \t]*$/
  if (family == "percent") return c == "%" && prev != "\\"
  return 0
}

function block_opener(line, i, prev) {
  if ((slash_like() || family == "css" || family == "dash" || family == "hcl") && substr(line, i, 2) == "/*" && prev != "\\") {
    OPEN_LEN = 2; return "*/"
  }
  if (family == "dash" && substr(line, i, 4) == "--[[") { OPEN_LEN = 4; return "]]" }
  if (family == "dash" && substr(line, i, 2) == "{-") { OPEN_LEN = 2; return "-}" }
  if ((family == "markup" || template()) && substr(line, i, 4) == "<!--") { OPEN_LEN = 4; return "-->" }
  if (family == "component" && substr(line, i, 2) == "/*") { OPEN_LEN = 2; return "*/" }
  if (family == "jinja" && substr(line, i, 2) == "{#") { OPEN_LEN = 2; return "#}" }
  if (family == "erb" && substr(line, i, 3) == "<%#") { OPEN_LEN = 3; return "%>" }
  if (family == "hbs" && substr(line, i, 5) == "{{!--") { OPEN_LEN = 5; return "--}}" }
  if (family == "hbs" && substr(line, i, 3) == "{{!") { OPEN_LEN = 3; return "}}" }
  if (family == "mdx" && substr(line, i, 3) == "{/*") { OPEN_LEN = 3; return "*/}" }
  return ""
}

function heredoc_word(rest,    mode) {
  mode = "none"
  if (family == "ruby" || family == "hcl" || family == "php") {
    if (substr(rest, 1, 1) == "~" || substr(rest, 1, 1) == "-") { mode = "ws"; rest = substr(rest, 2) }
    if (family != "ruby") { mode = "ws"; sub(/^[ \t]+/, "", rest) }
    sub(/^["'`]/, "", rest)
    if (mode == "ws" && match(rest, /^[A-Za-z_][A-Za-z0-9_]*/)) return substr(rest, 1, RLENGTH) ":" mode
    if (match(rest, /^[A-Z_][A-Z0-9_]*/)) return substr(rest, 1, RLENGTH) ":" mode
    return ""
  }
  if (substr(rest, 1, 1) == "-") { mode = "tab"; rest = substr(rest, 2) }
  sub(/^[ \t]+/, "", rest)
  sub(/^["'\\]/, "", rest)
  if (match(rest, /^[A-Za-z_][A-Za-z0-9_]*/)) return substr(rest, 1, RLENGTH) ":" mode
  return ""
}

function next_heredoc(    sp) {
  heredoc = ""
  if (queue == "") return
  sp = index(queue, " ")
  if (sp == 0) { heredoc = queue; queue = "" } else { heredoc = substr(queue, 1, sp - 1); queue = substr(queue, sp + 1) }
  heredoc_mode = substr(heredoc, index(heredoc, ":") + 1)
  heredoc = substr(heredoc, 1, index(heredoc, ":") - 1)
}

function indent_of(text) {
  match(text, /^ */)
  return RLENGTH
}

BEGIN {
  T = "[A-Za-z0-9_@/.=:*+#\"'-]+"
  L = T "([ \t]*,[ \t]*" T ")*"
  S = "[ \t]+"
  DIRECTIVE = "^(" \
    "shellcheck(" S "(disable|enable|source|shell|external-sources)=" L ")+" \
    "|noqa(:[ \t]*" L ")?" \
    "|type:[ \t]*ignore(\\[" L "\\])?" \
    "|(pyright|mypy):[ \t]*(ignore|strict|basic|standard|ignore-errors)(\\[" L "\\])?" \
    "|mypy:[ \t]*(disable|enable)-error-code=" L \
    "|pylint:[ \t]*(disable|enable)=" L \
    "|ruff:[ \t]*noqa(:[ \t]*" L ")?" \
    "|fmt:[ \t]*(off|on|skip)" \
    "|isort:[ \t]*(skip|skip_file|off|on)" \
    "|pragma:[ \t]*no" S "(cover|branch)" \
    "|nosec(" S L ")?" \
    "|-\\*-[ \t]*(en)?coding[:=][ \t]*" T "[ \t]*-\\*-" \
    "|(en)?coding[:=][ \t]*" T \
    "|frozen_string_literal:[ \t]*(true|false)" \
    "|rubocop:[ \t]*(disable|enable|todo)" S L \
    "|eslint-(disable|enable)(-next-line|-line)?(" S L ")?" \
    "|@ts-(expect-error|ignore|nocheck|check)" \
    "|prettier-ignore" \
    "|(istanbul|c8|v8)" S "ignore(" S "(next|if|else|file|start|stop))?" \
    "|deno-lint-ignore(-file)?(" S L ")?" \
    "|deno-fmt-ignore(-file)?" \
    "|@jsx(Runtime|ImportSource|Frag)?" S T \
    "|@flow(" S "strict(-local)?)?" \
    "|/[ \t]*<reference" S "(path|types|lib)=\"[^\"]*\"[ \t]*/>" \
    "|go:(build" S "[A-Za-z0-9_!&|() .]+|generate" S ".+|embed(" S T ")+|linkname" S T "(" S T ")?|noinline|nosplit|noescape|norace|uintptrescapes)" \
    "|nolint(:" L ")?" \
    "|NOLINT(NEXTLINE|BEGIN|END)?(\\(" L "\\))?" \
    "|NOSONAR" \
    "|clang-format" S "(off|on)" \
    "|cppcheck-suppress" S T \
    "|IWYU" S "pragma:[ \t]*" T "(" S T ")?" \
    "|swiftlint:(disable|enable)(:next|:this|:previous)?" S T \
    "|noinspection" S L \
    "|@phpstan-ignore(-next-line|-line)?(" S L ")?" \
    "|@psalm-suppress" S T \
    "|phpcs:(ignore|disable|enable|ignoreFile)(" S L ")?" \
    "|stylelint-(disable|enable)(-next-line|-line)?(" S L ")?" \
    "|tflint-ignore:[ \t]*" L \
    "|checkov:skip=" T \
    "|(trivy|tfsec):ignore:" T \
    "|hadolint" S "(ignore|shell)=" L \
    "|yamllint" S "(disable|enable)(-line)?(" S "rule:" T ")*" \
    "|(syntax|escape)=" T \
    "|cspell:(disable|enable)(-next-line|-line)?" \
    "|codespell:ignore" \
    "|\\+goose" S "(Up|Down|StatementBegin|StatementEnd|NO TRANSACTION|ENVSUB ON|ENVSUB OFF)" \
    "|\\+migrate" S "(Up|Down|StatementBegin|StatementEnd)(" S "notransaction)?" \
    "|SPDX-License-Identifier:[ \t]*[A-Za-z0-9.+()-]+(" S "(AND|OR|WITH)" S "[A-Za-z0-9.+()-]+)*" \
    "|factory-path-ok" \
    "|#[ \t]*(LANGUAGE" S L "|OPTIONS_GHC(" S "-" T ")+|(INLINE|NOINLINE|INLINABLE)" S T ")[ \t]*#" \
    ")$"
  count = split(lines, list, " ")
  for (k = 1; k <= count; k++) if (list[k] != "") added[list[k] + 0] = 1
  MAX_DIRECTIVE = 100
  quote = ""; block = ""; heredoc = ""; queue = ""; stack = ""; docstring = 0; scalar_indent = -1; depth = 0; pod = ""
}

{
  line = $0
  flagged = 0
  if (NR == 1 && line ~ /^#!/) next
  if (pod != "") {
    flag()
    if (line ~ ("^" pod)) pod = ""
    next
  }
  if (family == "ruby" && ext == "rb" && line ~ /^=begin/) { pod = "=end"; flag(); next }
  if (family == "ruby" && ext != "rb" && line ~ /^=[a-z]/) { pod = "=cut"; flag(); next }
  if (heredoc != "") {
    t = line
    if (heredoc_mode == "tab") sub(/^\t+/, "", t)
    if (heredoc_mode == "ws") sub(/^[ \t]+/, "", t)
    if (t == heredoc) next_heredoc()
    next
  }
  if (scalar_indent >= 0) {
    if (line ~ /^[ \t]*$/ || indent_of(line) > scalar_indent) next
    scalar_indent = -1
  }
  if (quote != "" && !persists(quote)) quote = ""
  if (docstring) flag()
  if (family == "python" && quote == "" && depth == 0 && line ~ /^[ \t]*[rRbBuUfF]?[rRbB]?("([^"\\]|\\.)*"|'([^'\\]|\\.)*')[ \t]*;?[ \t]*$/) flag()
  if (family == "elixir" && quote == "" && line ~ /^[ \t]*@(moduledoc|doc|typedoc)[ \t]/ && line !~ /^[ \t]*@[a-z]+[ \t]+false[ \t]*$/) { flag(); doc_attr = 1 } else doc_attr = 0
  start_depth = depth
  pending = ""
  n = length(line)
  i = 1
  while (i <= n) {
    if (block != "") {
      j = index(substr(line, i), block)
      if (!block_ok) flag()
      else {
        seg = (j == 0) ? substr(line, i) : substr(line, i, j - 1)
        seg = trim(seg)
        sub(/^[*]+[ \t]*/, "", seg)
        if (seg != "" && seg !~ ("^" L "$")) flag()
      }
      if (j == 0) { i = n + 1; break }
      i = i + j - 1 + length(block)
      block = ""
      continue
    }
    c = substr(line, i, 1)
    prev = (i > 1) ? substr(line, i - 1, 1) : ""
    if (family == "shell") {
      top = substr(stack, length(stack), 1)
      if (top == "'") {
        if (c == "'") stack = substr(stack, 1, length(stack) - 1)
        i++; continue
      }
      if (top == "E") {
        if (c == "\\") { i += 2; continue }
        if (c == "'") stack = substr(stack, 1, length(stack) - 1)
        i++; continue
      }
      if (top == "A") {
        if (substr(line, i, 2) == "))") { stack = substr(stack, 1, length(stack) - 1); i += 2; continue }
        i++; continue
      }
      if (c == "\\") { i += 2; continue }
      if (top == "\"" || top == "`") {
        if (c == top) stack = substr(stack, 1, length(stack) - 1)
        else if (top == "\"" && substr(line, i, 2) == "$(") { stack = stack "("; i++ }
        else if (top == "\"" && c == "`") stack = stack "`"
        i++; continue
      }
      if (c == "#" && (i == 1 || index(" \t;&|()", prev) > 0)) {
        if (!is_directive(substr(line, i + 1))) flag()
        break
      }
      if (substr(line, i, 2) == "$'") { stack = stack "E"; i += 2; continue }
      if (substr(line, i, 2) == "((") { stack = stack "A"; i += 2; continue }
      if (c == "\"" || c == "'" || c == "`" || c == "(") { stack = stack c; i++; continue }
      if (c == ")" && top == "(") { stack = substr(stack, 1, length(stack) - 1); i++; continue }
      if (substr(line, i, 3) == "<<<") { i += 3; continue }
      if (substr(line, i, 2) == "<<") {
        w = heredoc_word(substr(line, i + 2))
        if (w != "") pending = (pending == "") ? w : pending " " w
        i += 2
        continue
      }
      i++
      continue
    }
    if (quote != "") {
      if (length(quote) == 3) {
        if (substr(line, i, 3) == quote) { quote = ""; docstring = 0; i += 3; continue }
      } else if (c == "\\" && !(family == "slash" && quote == "`")) {
        i += 2; continue
      } else if (c == quote) {
        quote = ""
      }
      i++
      continue
    }
    closer = block_opener(line, i, prev)
    if (closer != "") {
      rest = substr(line, i + OPEN_LEN)
      j = index(rest, closer)
      if (j > 0) {
        if (!is_directive(substr(rest, 1, j - 1))) flag()
        i = i + OPEN_LEN + j - 1 + length(closer)
        continue
      }
      block = closer
      block_ok = is_directive(rest)
      if (!block_ok) flag()
      break
    }
    if (family == "php" && substr(line, i, 3) == "<<<") {
      w = heredoc_word(substr(line, i + 3))
      if (w != "") { pending = (pending == "") ? w : pending " " w; i += 3; continue }
    }
    if ((family == "ruby" || family == "hcl") && substr(line, i, 2) == "<<") {
      w = heredoc_word(substr(line, i + 2))
      if (w != "") { pending = (pending == "") ? w : pending " " w; i += 2; continue }
    }
    if (line_marker(line, i, c, prev)) {
      two = substr(line, i, 2)
      skip = (two == "//" || two == "--") ? 2 : 1
      if (!is_directive(substr(line, i + skip))) flag()
      break
    }
    if ((family == "python" || family == "slash" || family == "toml" || family == "elixir") && (substr(line, i, 3) == "\"\"\"" || substr(line, i, 3) == "'''")) {
      quote = substr(line, i, 3)
      if (family == "python" && start_depth == 0 && substr(line, 1, i - 1) ~ /^[ \t]*[rRbBuUfF]?[rRbB]?$/) { docstring = 1; flag() }
      if (doc_attr) docstring = 1
      i += 3; continue
    }
    if (opens_quote(c)) quote = c
    else if (family == "python" && index("([{", c) > 0) depth++
    else if (family == "python" && index(")]}", c) > 0 && depth > 0) depth--
    i++
  }
  if (pending != "") { queue = pending; next_heredoc() }
  if (family == "yaml" && line ~ /(:|^[ \t]*-)[ \t]+[|>][-+0-9]*[ \t]*(#.*)?$/) { match(line, /^[ \t]*(-[ \t]+)*/); scalar_indent = RLENGTH }
}
