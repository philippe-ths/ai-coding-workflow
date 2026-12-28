function at(offset) { return substr(text, pos + offset, 1) }

function space(c) { return c == " " || c == "\t" }

function skip_blank() {
  while (pos <= len && (space(at(0)) || (at(0) == "\\" && at(1) == "\n"))) pos += (at(0) == "\\") ? 2 : 1
}

function read_here_documents(    k, end, line, body, probe) {
  for (k = here_done + 1; k <= here_count; k++) {
    body = ""
    while (1) {
      if (pos > len) { broken = 1; break }
      end = index(substr(text, pos), "\n")
      line = end ? substr(text, pos, end - 1) : substr(text, pos)
      pos = end ? pos + end : len + 1
      if (here_strip[k]) sub(/^\t+/, "", line)
      if (line == here_end[k]) break
      body = body line "\n"
    }
    here_body[k] = body
  }
  here_done = here_count
}

function here_text(k,    body, probe) {
  body = here_body[k]
  if (here_literal[k]) return body
  probe = body
  gsub(/\\[\\$`]/, "", probe)
  gsub(/\\\$/, "$", body)
  gsub(/\\`/, "`", body)
  return (probe ~ /`|\$[A-Za-z0-9_({@*#?!$-]/) ? body RUNTIME : body
}

function read_single_quoted(    end, value) {
  end = index(substr(text, pos), "'")
  if (!end) { broken = 1; pos = len + 1; return "" }
  value = substr(text, pos, end - 1)
  pos += end
  return value
}

function read_ansi_quoted(    value, c) {
  value = ""
  while (pos <= len) {
    c = at(0)
    if (c == "'") { pos++; return value }
    if (c == "\\") {
      c = at(1)
      value = value ((c == "n") ? "\n" : (c == "t") ? "\t" : (c == "\\" || c == "'" || c == "\"") ? c : "\\" c)
      pos += 2
      continue
    }
    value = value c
    pos++
  }
  broken = 1
  return value
}

function read_double_quoted(    value, c) {
  value = ""
  while (pos <= len) {
    c = at(0)
    if (c == "\"") { pos++; return value }
    if (c == "\\") {
      c = at(1)
      if (c == "\n") value = value ""
      else if (c == "$" || c == "`" || c == "\"" || c == "\\") value = value c
      else value = value "\\" c
      pos += 2
    } else if (c == "$") value = value read_dollar(1)
    else if (c == "`") value = value read_backticks()
    else { value = value c; pos++ }
  }
  broken = 1
  return value
}

function read_backticks(    inner, c, saved_text, saved_pos, saved_len) {
  pos++
  inner = ""
  while (pos <= len && at(0) != "`") {
    c = at(0)
    if (c == "\\") { c = at(1); inner = inner ((c == "`" || c == "\\" || c == "$") ? c : "\\" c); pos += 2 }
    else { inner = inner c; pos++ }
  }
  if (pos > len) { broken = 1; return "" }
  pos++
  saved_text = text; saved_pos = pos; saved_len = len
  text = inner; pos = 1; len = length(inner)
  nested++
  read_commands("")
  nested--
  text = saved_text; pos = saved_pos; len = saved_len
  return RUNTIME
}

function copies_input(id) {
  return stdin_here[id] && word[id, 1] == "cat" && (words[id] == 1 || (words[id] == 2 && word[id, 2] == "-"))
}

function only_command(first,    k) {
  for (k = first + 1; k <= command_count; k++) if (words[k] || written[k]) return 0
  return command_count >= first
}

function read_dollar(in_double,    start, name, first, body, depth) {
  start = pos
  if (at(1) == "(" && at(2) == "(") {
    depth = 0
    pos++
    while (pos <= len) {
      if (at(0) == "(") depth++
      if (at(0) == ")" && --depth == 0) { pos++; return RUNTIME substr(text, start, pos - start) }
      pos++
    }
    broken = 1
    return ""
  }
  if (at(1) == "(") {
    pos += 2
    first = command_count + 1
    nested++
    read_commands(")")
    nested--
    if (only_command(first) && copies_input(first) && !written[first]) {
      body = here_text(stdin_here[first])
      sub(/\n+$/, "", body)
      hidden[first] = 1
      return body
    }
    return RUNTIME
  }
  if (at(1) == "{") {
    name = substr(text, pos + 2)
    if (match(name, /^[A-Za-z_][A-Za-z0-9_]*[}]/)) {
      pos += 2 + RLENGTH
      return VAR substr(name, 1, RLENGTH - 1) VAR
    }
    depth = 0
    pos++
    while (pos <= len) {
      if (at(0) == "\\") { pos += 2; continue }
      if (at(0) == "{") depth++
      if (at(0) == "}" && --depth == 0) { pos++; return RUNTIME substr(text, start, pos - start) }
      pos++
    }
    broken = 1
    return ""
  }
  if (!in_double && at(1) == "'") { pos += 2; return read_ansi_quoted() }
  if (!in_double && at(1) == "\"") { pos += 2; return read_double_quoted() }
  name = substr(text, pos + 1)
  if (match(name, /^[A-Za-z_][A-Za-z0-9_]*/)) {
    pos += 1 + RLENGTH
    return VAR substr(name, 1, RLENGTH) VAR
  }
  if (at(1) ~ /[0-9@*#?!$-]/) { pos += 2; return RUNTIME "$" at(-1) }
  pos++
  return "$"
}

function read_word(    value, c) {
  value = ""
  while (pos <= len) {
    c = at(0)
    if (space(c) || c == "\n" || index(";&|()<>", c)) break
    if (c == "\\") {
      if (at(1) != "\n") value = value at(1)
      pos += 2
    }
    else if (c == "'") { pos++; value = value read_single_quoted() }
    else if (c == "\"") { pos++; value = value read_double_quoted() }
    else if (c == "$") value = value read_dollar(0)
    else if (c == "`") value = value read_backticks()
    else { value = value c; pos++ }
  }
  return value
}

function next_command(id, separator, depth) {
  if (id && !words[id] && !written[id] && !stdin_here[id]) {
    if (follows[id] !~ /[&|]$/ || separator != "\n") follows[id] = separator
  } else {
    if (separator == "&" || separator == "|") detached[id] = 1
    id = start_command()
    follows[id] = separator
  }
  outermost[id] = (depth == 0 && !nested)
  return id
}

function start_command() {
  command_count++
  words[command_count] = 0
  stdin_here[command_count] = 0
  written[command_count] = 0
  return command_count
}

function read_redirect(id,    op, target, start) {
  op = substr(text, pos)
  match(op, /^(&>>|&>|<<<|<<-|<<|<&|<>|<|>>|>&|>\||>)/)
  op = substr(op, 1, RLENGTH)
  pos += RLENGTH
  skip_blank()
  if (op == "<<" || op == "<<-") {
    start = pos
    target = read_word()
    here_count++
    here_literal[here_count] = (substr(text, start, pos - start) ~ /["'\\]/)
    here_end[here_count] = target
    here_strip[here_count] = (op == "<<-")
    stdin_here[id] = here_count
    return
  }
  target = read_word()
  if (op ~ /^</) { stdin_here[id] = 0; return }
  if (op == ">&" && target ~ /^([0-9]+-?|-)$/) return
  written[id]++
  write_path[id, written[id]] = target
  write_adds[id, written[id]] = (op ~ />>$/)
}

function read_commands(closer,    id, c, depth, value, rest) {
  depth = 0
  id = next_command(0, "", depth)
  while (1) {
    skip_blank()
    if (pos > len) { if (closer != "") broken = 1; return }
    c = at(0)
    if (c == "\n") { pos++; read_here_documents(); id = next_command(id, "\n", depth); continue }
    if (c == "#") {
      while (pos <= len && at(0) != "\n") pos++
      continue
    }
    if (c == ")" && closer == ")" && depth == 0) { pos++; return }
    if (c == "(") { depth++; pos++; id = next_command(id, "(", depth); continue }
    if (c == ")") { depth--; pos++; id = next_command(id, ")", depth); continue }
    rest = substr(text, pos, 24)
    if ((c == "<" || c == ">") && at(1) == "(") {
      pos += 2
      value = RUNTIME "<()"
      nested++
      read_commands(")")
      nested--
      word[id, ++words[id]] = value
      continue
    }
    if (match(rest, /^[0-9]+[<>]/)) { pos += RLENGTH - 1; read_redirect(id); continue }
    if (c == "<" || c == ">" || substr(rest, 1, 2) == "&>") { read_redirect(id); continue }
    if (c == ";" || c == "&" || c == "|") {
      if (at(1) == c && c != ";") { c = c c; pos++ }
      pos++
      id = next_command(id, c, depth)
      continue
    }
    value = read_word()
    word[id, ++words[id]] = value
  }
}

function resolve(value,    out, start, end, name) {
  out = ""
  while (start = index(value, VAR)) {
    out = out substr(value, 1, start - 1)
    value = substr(value, start + 1)
    end = index(value, VAR)
    name = substr(value, 1, end - 1)
    value = substr(value, end + 1)
    if (name in literal) out = out literal[name]
    else if (name == "HOME" && !(name in assigned)) out = out ENVIRON["HOME"]
    else if (assigned[name] > 1) out = out RUNTIME "$" name "@" ++ambiguous
    else out = out RUNTIME "$" name
  }
  return out value
}

function flat(value) {
  gsub(/[\035\036\037]/, "", value)
  gsub(/\n/, "\036", value)
  return value
}

function assignment(value) { return value ~ /^[A-Za-z_][A-Za-z0-9_]*\+?=/ }

function name_of(value) { sub(/\+?=.*/, "", value); return value }

function declares(value) { return value ~ /^(export|local|declare|typeset|readonly)$/ }

function count_assignments(    id, k) {
  for (id = 1; id <= command_count; id++) {
    if (word[id, 1] == "for" || word[id, 1] == "select") assigned[word[id, 2]] += 2
    for (k = 1; k <= words[id]; k++) {
      if (word[id, k] == "read" || word[id, k] == "mapfile" || word[id, k] == "unset") {
        while (++k <= words[id]) assigned[word[id, k]] += 2
        break
      }
      if (assignment(word[id, k])) assigned[name_of(word[id, k])]++
    }
  }
}

function changes_variables_unseen(    id, k, first) {
  for (id = 1; id <= command_count; id++) {
    for (k = 1; k < words[id] && assignment(word[id, k]); k++) continue
    first = word[id, k]
    if (first ~ /^(eval|source|\.|trap)$/ || (first == "printf" && word[id, k + 1] ~ /^-v/)) return 1
  }
  return 0
}

function opens_compound(id) {
  return word[id, 1] ~ /^(if|while|until|for|select|case|function|[{!]|time|coproc)$/
}

function runs_for_certain(id) {
  return outermost[id] && !compound && !detached[id] && follows[id] !~ /[&|)]$/
}

function take_assignments(id,    k, only, value, name) {
  if (unseen || compound || !outermost[id] || detached[id] || follows[id] ~ /[|]$/) return
  only = 1
  for (k = 1; k <= words[id]; k++) if (!assignment(word[id, k]) && !(k == 1 && declares(word[id, k]))) only = 0
  if (!only) return
  for (k = 1; k <= words[id]; k++) {
    if (!assignment(word[id, k])) continue
    name = name_of(word[id, k])
    value = word[id, k]
    sub(/^[^=]*=/, "", value)
    value = resolve(value)
    if (assigned[name] == 1 && word[id, k] !~ /^[A-Za-z0-9_]*\+=/ && index(value, RUNTIME) == 0) literal[name] = value
  }
}

function print_command(id,    k, line, sure) {
  sure = runs_for_certain(id) ? "certain" : "maybe"
  for (k = 1; k <= written[id]; k++)
    print "W" SEP sure SEP flat(resolve(write_path[id, k])) SEP (write_adds[id, k] ? ">>" : ">") SEP flat((k == written[id] && copies_input(id)) ? "=" here_text(stdin_here[id]) : "?")
  if (!words[id] || hidden[id]) return
  line = "C" SEP sure SEP flat((stdin_here[id] && !(written[id] && copies_input(id))) ? "=" here_text(stdin_here[id]) : "?")
  for (k = 1; k <= words[id]; k++) line = line SEP flat(resolve(word[id, k]))
  print line
}

BEGIN { SEP = "\037"; VAR = "\035"; RUNTIME = "\034"; ORS = "\n" }

{ text = text (NR > 1 ? "\n" : "") $0 }

END {
  gsub(/[\034\035\036\037]/, "", text)
  len = length(text)
  pos = 1
  read_commands("")
  read_here_documents()
  if (broken) { print "BROKEN"; exit }
  count_assignments()
  unseen = changes_variables_unseen()
  for (id = 1; id <= command_count; id++) {
    if (opens_compound(id)) compound = 1
    take_assignments(id)
    print_command(id)
  }
}
