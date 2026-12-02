function trim(s) {
  sub(/^[ \t]+/, "", s)
  sub(/[ \t]+$/, "", s)
  return s
}

function is_directive(text,    parts, n, k) {
  text = trim(text)
  if (text == "" || length(text) > MAX_DIRECTIVE) return 0
  if (family == "js" || family == "go") return text ~ DIRECTIVE
  n = split(text, parts, /[ \t]+#[ \t]*/)
  for (k = 1; k <= n; k++) if (trim(parts[k]) !~ DIRECTIVE) return 0
  return 1
}

function flag() {
  if ((NR in added) && !flagged) {
    printf "%d\t%s\n", NR, $0
    flagged = 1
  }
}

function pop() {
  stack = substr(stack, 1, length(stack) - 1)
}

function heredoc_word(rest,    mode) {
  mode = "none"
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

function open_block(rest,    j, body) {
  j = index(rest, "*/")
  body = (j > 0) ? substr(rest, 1, j - 1) : rest
  sub(/^[*]+/, "", body)
  if (j > 0) {
    if (!is_directive(body)) flag()
    return j + 1
  }
  block = 1
  block_ok = is_directive(body)
  block_len = length(trim(rest))
  if (!block_ok) flag()
  return 0
}

function block_line(seg) {
  seg = trim(seg)
  sub(/^[*]+[ \t]*/, "", seg)
  block_len += length(seg)
  if (!block_ok || block_len > MAX_DIRECTIVE) { flag(); return }
  if (seg != "" && seg !~ ("^" L ",?$")) flag()
}

function scan_shell(    top) {
  while (i <= n) {
    c = substr(line, i, 1)
    prev = (i > 1) ? substr(line, i - 1, 1) : ""
    top = substr(stack, length(stack), 1)
    if (top == "'") { if (c == "'") pop(); i++; continue }
    if (top == "E") {
      if (c == "\\") { i += 2; continue }
      if (c == "'") pop()
      i++; continue
    }
    if (top == "A") {
      if (substr(line, i, 2) == "))") { pop(); i += 2; continue }
      i++; continue
    }
    if (c == "\\") { i += 2; continue }
    if (top == "\"" || top == "`") {
      if (c == top) pop()
      else if (top == "\"" && substr(line, i, 2) == "$(") { stack = stack "("; i++ }
      else if (top == "\"" && c == "`") stack = stack "`"
      i++; continue
    }
    if (c == "#" && (i == 1 || index(" \t;&|()", prev) > 0)) {
      if (!is_directive(substr(line, i + 1))) flag()
      return
    }
    if (substr(line, i, 2) == "$'") { stack = stack "E"; i += 2; continue }
    if (substr(line, i, 2) == "((") { stack = stack "A"; i += 2; continue }
    if (c == "\"" || c == "'" || c == "`" || c == "(") { stack = stack c; i++; continue }
    if (c == ")" && top == "(") { pop(); i++; continue }
    if (substr(line, i, 2) == "<<") {
      w = heredoc_word(substr(line, i + 2))
      if (w != "") pending = (pending == "") ? w : pending " " w
      i += 2; continue
    }
    i++
  }
}

function scan_python(    tq) {
  while (i <= n) {
    c = substr(line, i, 1)
    if (quote != "") {
      if (length(quote) == 3) {
        if (substr(line, i, 3) == quote) { quote = ""; docstring = 0; i += 3; continue }
        if (c == "\\") { i += 2; continue }
      } else if (c == "\\") { i += 2; continue }
      else if (c == quote) quote = ""
      i++; continue
    }
    if (c == "#") {
      if (!is_directive(substr(line, i + 1))) flag()
      return
    }
    tq = substr(line, i, 3)
    if (tq == "\"\"\"" || tq == "'''") {
      quote = tq
      if (start_depth == 0 && depth == 0 && !continued && (substr(line, 1, i - 1) ~ /^[ \t]*[rRbBuUfF]?[rRbBuUfF]?$/ || substr(line, 1, i - 1) ~ /^[ \t]*(async[ \t]+)?(def|class)[ \t].*:[ \t]*[rRbBuUfF]?[rRbBuUfF]?$/)) { docstring = 1; flag() }
      i += 3; continue
    }
    if (c == "\"" || c == "'") quote = c
    else if (index("([{", c) > 0) depth++
    else if (index(")]}", c) > 0 && depth > 0) depth--
    i++
  }
}

function scan_c_like(    skip) {
  while (i <= n) {
    if (block) {
      j = index(substr(line, i), "*/")
      block_line(j == 0 ? substr(line, i) : substr(line, i, j - 1))
      if (j == 0) return
      i = i + j + 1
      block = 0
      continue
    }
    c = substr(line, i, 1)
    prev = (i > 1) ? substr(line, i - 1, 1) : ""
    if (quote != "") {
      if (c == "\\" && !(family == "go" && quote == "`")) { i += 2; continue }
      if (c == quote) quote = ""
      i++; continue
    }
    if (substr(line, i, 2) == "/*" && prev != "\\") {
      skip = open_block(substr(line, i + 2))
      if (skip == 0) return
      i = i + 2 + skip
      continue
    }
    if (substr(line, i, 2) == "//" && prev != ":" && prev != "\\") {
      if (!is_directive(substr(line, i + 2))) flag()
      return
    }
    if (c == "\"" || c == "'" || c == "`") quote = c
    i++
  }
}

function opens_value(    k, ch, start) {
  k = i - 1
  while (k >= 1) {
    ch = substr(line, k, 1)
    if (ch == " " || ch == "\t") { k--; continue }
    start = k
    while (start > 1 && index(" \t", substr(line, start - 1, 1)) == 0) start--
    if (index("!&", substr(line, start, 1)) > 0) { k = start - 1; continue }
    return index(":-[{,?", ch) > 0
  }
  return 1
}

function scan_yaml() {
  while (i <= n) {
    c = substr(line, i, 1)
    prev = (i > 1) ? substr(line, i - 1, 1) : ""
    if (quote != "") {
      if (quote == "\"" && c == "\\") { i += 2; continue }
      if (quote == "'" && substr(line, i, 2) == "''") { i += 2; continue }
      if (c == quote) quote = ""
      i++; continue
    }
    if (c == "#" && (i == 1 || prev == " " || prev == "\t")) {
      if (!is_directive(substr(line, i + 1))) flag()
      return
    }
    if ((c == "\"" || c == "'") && opens_value()) quote = c
    i++
  }
}

BEGIN {
  MAX_DIRECTIVE = 100
  T = "[A-Za-z0-9_@/.=:*+#-]+"
  L = T "([ \t]*,[ \t]*" T ")*"
  S = "[ \t]+"
  if (family == "python") DIRECTIVE = "^(" \
    "noqa(:[ \t]*" L ")?" \
    "|type:[ \t]*ignore(\\[" L "\\])?" \
    "|pyright:[ \t]*(ignore|strict|basic|standard)(\\[" L "\\])?" \
    "|mypy:[ \t]*(ignore-errors|strict|(disable|enable)-error-code=" L ")" \
    "|pylint:[ \t]*(disable|enable|disable-next)=" L \
    "|pyre-(ignore|fixme)(\\[" L "\\])?" \
    "|ruff:[ \t]*noqa(:[ \t]*" L ")?" \
    "|fmt:[ \t]*(off|on|skip)" \
    "|isort:[ \t]*(skip|skip_file|off|on)" \
    "|pragma:[ \t]*no" S "(cover|branch)" \
    "|nosec(" S L ")?" \
    "|-\\*-[ \t]*(en)?coding[:=][ \t]*[A-Za-z0-9_-]+[ \t]*-\\*-" \
    "|coding[:=][ \t]*[A-Za-z0-9_-]+"
  if (family == "shell") DIRECTIVE = "^(" \
    "shellcheck(" S "(disable|enable|source|shell|external-sources)=" L ")+"
  if (family == "yaml") DIRECTIVE = "^(" \
    "yamllint" S "(disable|enable)(-line)?(" S "rule:" T ")*" \
    "|yaml-language-server:[ \t]*\\$schema=[^ \t]+" \
    "|v?[0-9]+(\\.[0-9]+)*"
  if (family == "js") DIRECTIVE = "^(" \
    "eslint-(disable|enable)(-next-line|-line)?(" S L ")?" \
    "|@ts-(expect-error|ignore|nocheck|check)" \
    "|prettier-ignore" \
    "|(istanbul|c8|v8)" S "ignore(" S "(next|if|else|file|start|stop))?" \
    "|/[ \t]*<reference" S "(path|types|lib)=\"[^\" \t]*\"[ \t]*/>" \
    "|@jsx(Runtime|ImportSource|Frag)?" S T \
    "|[@#]__(PURE|NO_SIDE_EFFECTS)__" \
    "|webpack(ChunkName|Prefetch|Preload|Mode|Ignore|Exports|Include|Exclude)" ":[ \t]*(" T "|\"[A-Za-z0-9_./\\[\\]-]*\")" \
    "|@vite-ignore" \
    "|deno-lint-ignore(-file)?(" S L ")?" \
    "|deno-fmt-ignore(-file)?" \
    "|@flow(" S "strict(-local)?)?" \
    "|@jest-environment" S T \
    "|noinspection" S L \
    "|NOSONAR"
  if (family == "go") DIRECTIVE = "^(" \
    "go:(build" S "[A-Za-z0-9_!&|() .]+|generate" S ".+|embed(" S T ")+|linkname" S T "(" S T ")?|(wasmexport|wasmimport|debug)" S T "(" S T ")?|noinline|nosplit|noescape|norace|uintptrescapes)" \
    "|export" S "[A-Za-z_][A-Za-z0-9_]*" \
    "|nolint(:" L ")?"
  DIRECTIVE = DIRECTIVE \
    "|SPDX-License-Identifier:[ \t]*[A-Za-z0-9.+()-]+(" S "(AND|OR|WITH)" S "[A-Za-z0-9.+()-]+)*" \
    "|factory-path-ok" \
    ")$"
  count = split(lines, list, " ")
  for (k = 1; k <= count; k++) if (list[k] != "") added[list[k] + 0] = 1
  quote = ""; block = 0; heredoc = ""; queue = ""; stack = ""
  docstring = 0; depth = 0; continued = 0; scalar_indent = -1
}

{
  line = $0
  sub(/\r$/, "", line)
  flagged = 0
  if (NR == 1 && family != "yaml" && line ~ /^#![ \t]*\/[^ \t#\/][^#]*$/) next
  if (heredoc != "") {
    t = line
    if (heredoc_mode == "tab") sub(/^\t+/, "", t)
    if (t == heredoc) next_heredoc()
    next
  }
  if (scalar_indent >= 0) {
    match(line, /^ */)
    if (line ~ /^[ \t]*$/ || RLENGTH > scalar_indent) next
    scalar_indent = -1
  }
  if (family != "shell" && family != "python" && family != "yaml" && quote != "`") quote = ""
  if (family == "python" && length(quote) != 3) quote = ""
  if (docstring) flag()
  if (family == "python" && quote == "" && depth == 0 && !continued && line ~ /^[ \t]*[rRbBuUfF]?[rRbBuUfF]?("([^"\\]|\\.)*"|'([^'\\]|\\.)*')[ \t]*;?[ \t]*$/) flag()
  start_depth = depth
  pending = ""
  n = length(line)
  i = 1
  if (family == "shell") scan_shell()
  else if (family == "python") scan_python()
  else if (family == "yaml") scan_yaml()
  else scan_c_like()
  if (pending != "") { queue = pending; next_heredoc() }
  continued = (family == "python" && line ~ /\\$/)
  if (family == "yaml" && line ~ /(:|^[ \t]*-)[ \t]+[|>][-+0-9]*[ \t]*(#.*)?$/) {
    if (line ~ /^[ \t]*-[ \t]+[|>]/) { match(line, /^[ \t]*/); scalar_indent = RLENGTH }
    else { match(line, /^[ \t]*(-[ \t]+)*/); scalar_indent = RLENGTH }
  }
}
