function refuse() { unknown = 1; return "" }

function next_line() {
  if (here_waiting || line_number >= line_total) { refuse(); position = length(line) + 1; return 0 }
  line = lines[++line_number]
  position = 1
  return 1
}

function rest() { return substr(line, position) }

function ahead() { return substr(line, position, WINDOW) }

function run_of(pattern,    length_so_far) {
  length_so_far = 0
  while (match(substr(line, position + length_so_far, WINDOW), pattern)) {
    length_so_far += RLENGTH
    if (RLENGTH < WINDOW) break
  }
  return length_so_far
}

function take(pattern,    size, value) {
  size = run_of(pattern)
  value = substr(line, position, size)
  position += size
  return value
}

function here_document(marker, strip, literal,    body, found, probe) {
  body = ""
  while (line_number < line_total) {
    found = lines[++line_number]
    if (strip) sub(/^\t+/, "", found)
    if (found == marker) {
      if (literal) return body
      probe = body
      gsub(/\\[$`]/, "", probe)
      if (probe ~ /[$`\\]/) return refuse()
      gsub(/\\[$]/, "$", body)
      gsub(/\\`/, "`", body)
      return body
    }
    body = body found "\n"
  }
  return refuse()
}

function marker_of(text) {
  gsub(/^['"]|['"]$/, "", text)
  return text
}

function runs_in_zsh() {
  return (ENVIRON["CLAUDE_CODE_SHELL"] != "" ? ENVIRON["CLAUDE_CODE_SHELL"] : ENVIRON["SHELL"]) ~ /\/zsh$/
}

function ends_early_in_old_bash(body) {
  if (body !~ /[`"$]/) return 0
  if (body ~ /\\[()]/) return 1
  while (gsub(/[(][^()'"`\\\n]*[)]/, "", body)) continue
  return body ~ /[)]/
}

function dollar(quoted,    text, marker, body) {
  text = ahead()
  if (quoted && length(line) - position < WINDOW && match(text, /^[$][(]cat <<('[A-Za-z_]+'|"[A-Za-z_]+"|[A-Za-z_]+)[ \t]*$/)) {
    if (here_waiting) return refuse()
    marker = substr(text, 9)
    sub(/[ \t]+$/, "", marker)
    body = here_document(marker_of(marker), 0, marker ~ /^['"]/)
    sub(/\n+$/, "", body)
    if (!runs_in_zsh() && ends_early_in_old_bash(body)) return refuse()
    if (unknown || !next_line()) return ""
    if (!match(line, /^[ \t]*[)]/)) return refuse()
    position = RLENGTH + 1
    return body
  }
  if (match(text, /^[$]([?]|[A-Za-z_][A-Za-z0-9_]*|[{][A-Za-z_][A-Za-z0-9_]*[}])/)) {
    position += RLENGTH
    return ONLY_WHEN_RUN
  }
  if (quoted && text ~ /^[$]([ \t".,)]|$)/) { position++; return "$" }
  return refuse()
}

function single_quoted(    value, end) {
  value = ""
  position++
  while (!(end = index(rest(), "'"))) {
    value = value rest() "\n"
    if (!next_line()) return ""
  }
  value = value substr(line, position, end - 1)
  position += end
  return value
}

function double_quoted(    value, c) {
  value = ""
  position++
  while (!unknown) {
    value = value take("^[^\"\\\\$`]+")
    c = substr(line, position, 1)
    if (c == "\"") { position++; return value }
    if (c == "") { value = value "\n"; next_line() }
    else if (c == "$") value = value dollar(1)
    else if (c == "\\") {
      c = substr(line, position + 1, 1)
      if (c == "") next_line()
      else { value = value ((c ~ /[$`"\\]/) ? c : "\\" c); position += 2 }
    }
    else return refuse()
  }
  return ""
}

function read_word(    value, c) {
  value = ""
  bare = 1
  if (ahead() ~ /^=/) return refuse()
  if (ahead() ~ /^~\//) {
    if (ENVIRON["HOME"] !~ /^\//) return refuse()
    value = ENVIRON["HOME"]
    position++
  }
  while (!unknown) {
    value = value take("^[A-Za-z0-9_.,:@%+=/-]+")
    c = substr(line, position, 1)
    if (c == "" || c ~ /[ \t;&|<>]/) return value
    if (c == "'") { bare = 0; value = value single_quoted() }
    else if (c == "\"") { bare = 0; value = value double_quoted() }
    else if (c == "$") { bare = 0; value = value dollar(0) }
    else if (c == "\\" && position == length(line)) next_line()
    else if (c == "\\" && substr(line, position + 1, 1) ~ /['"]/) {
      bare = 0
      value = value substr(line, position + 1, 1)
      position += 2
    }
    else if ((c == "#" || c == "~") && value ~ /[A-Za-z0-9]$/) { value = value c; position++ }
    else return refuse()
  }
  return ""
}

function redirect(descriptor,    text) {
  text = ahead()
  if (match(text, /^<<-?/)) {
    text = rest()
    match(text, /^<<-?/)
    if (descriptor != "" || here_waiting || input[count]) return refuse()
    here_strip = (RLENGTH == 3)
    sub(/^<<-?[ \t]*/, "", text)
    if (!match(text, /^('[A-Za-z_]+'|"[A-Za-z_]+"|[A-Za-z_]+)/)) return refuse()
    here_marker = marker_of(substr(text, 1, RLENGTH))
    here_literal = (text ~ /^['"]/)
    if (length(text) > RLENGTH && substr(text, RLENGTH + 1, 1) !~ /[ \t;&|<>]/) return refuse()
    position = length(line) - length(text) + RLENGTH + 1
    here_waiting = count
    input[count] = 1
    return
  }
  if (match(text, /^(>&[12]|&>[ \t]*\/dev\/null|>>?[ \t]*\/dev\/null)/) && substr(line, position + RLENGTH, 1) ~ /^[ \t;|&]?$/) {
    position += RLENGTH
    if (descriptor != "2") moved_output[count] = 1
    return
  }
  if (descriptor != "" || text !~ /^>[ \t]*[^>&| \t]/ || output[count] != "") return refuse()
  position++
  take("^[ \t]+")
  output[count] = read_word()
  if (output[count] == "" || index(output[count], ONLY_WHEN_RUN)) refuse()
}

function open_command(joined) {
  count++
  words[count] = 0
  before[count] = joined
}

function close_command(joined) {
  if (words[count]) { open_command(joined); return }
  if (output[count] != "" || input[count] || moved_output[count] || joined != "\n") refuse()
}

function split_commands(    c, value) {
  open_command("\n")
  while (!unknown) {
    take("^[ \t]+")
    c = substr(line, position, 1)
    if (c == "" || c == "#") {
      if (here_waiting) { here[here_waiting] = here_document(here_marker, here_strip, here_literal); here_waiting = 0 }
      close_command("\n")
      if (line_number >= line_total) return
      next_line()
    }
    else if (c == "\\" && position == length(line)) next_line()
    else if (c == ";") { position++; close_command(";") }
    else if (ahead() ~ /^(&&|[|][|])/) { position += 2; close_command(c c) }
    else if (ahead() ~ /^[|]([^&]|$)/) { position++; close_command("|") }
    else if (c == ">" || c == "<" || ahead() ~ /^&>/) redirect("")
    else if (c == "&" || c == "|") refuse()
    else {
      value = read_word()
      if (unknown) return
      if (bare && value ~ /^[0-9]+$/ && substr(line, position, 1) ~ /[<>]/) {
        if (length(value) > 1) refuse()
        redirect(value)
      }
      else word[count, ++words[count]] = value
    }
  }
}

function known(name, bare_options, valued_options, short_options, positional, most) {
  is_known[name] = 1
  bare_of[name] = " " bare_options " "
  valued_of[name] = " " valued_options " "
  short_of[name] = short_options
  positional_of[name] = positional
  most_of[name] = most
}

function list_known_commands(    any, name, body, find) {
  any = "^"
  name = "^[A-Za-z0-9_#][A-Za-z0-9_./:#-]*$"
  known("echo", "", "", "", any, 0)
  known("true", "", "", "", any, 0)
  known("pwd", "", "", "", any, 0)
  known("date", "-u", "", "", "^[+]", 1)
  known("sleep", "", "", "", "^[0-9.]+$", 1)
  known("cd", "", "", "", "^[^-]", 1)
  known("cat", "", "", "", "^[^-]", 99)
  known("ls", "", "", "^-[1aAlhtrd]+$", any, 99)
  known("mkdir", "-p", "", "", any, 99)
  known("rm", "-f", "", "", any, 99)
  known("head", "", "-n -c", "^-[0-9]+$", any, 99)
  known("tail", "", "-n -c", "^-[0-9]+$", any, 99)
  known("wc", "", "", "^-[lwc]+$", any, 99)
  known("grep", "", "-e -A -B -C -m", "^-[EFHivnqcoxwlh]+$", any, 99)

  known("git add", "--all --update --", "", "^-[Auv]+$", any, 999)
  known("git commit", "--quiet --all --amend --no-edit --allow-empty --verbose", "-m --message -F --file -qm -am -qam", "^-[qav]+$", any, 999)
  known("git push", "--set-upstream --force --force-with-lease --quiet --verbose --tags --follow-tags --delete --dry-run --porcelain --progress --no-progress", "", "^-[qufvdn]+$", "^([+]?[A-Za-z0-9_][A-Za-z0-9_./-]*(:[A-Za-z0-9_][A-Za-z0-9_./-]*)?|:[A-Za-z0-9_][A-Za-z0-9_./-]*)$", 99)
  known("git fetch", "--quiet --prune --all --tags", "", "^-[qp]+$", "^[A-Za-z0-9_][A-Za-z0-9_./-]*$", 9)
  known("git status", "--short --branch --porcelain", "", "^-[sbu]+$", any, 99)
  known("git log", "--oneline --stat --graph --decorate --no-decorate --all --name-only --name-status --", "-n --format --pretty --max-count --since --author", "^-([0-9]+|p)$", any, 99)
  known("git show", "--oneline --stat --no-patch --name-only --name-status --", "--format --pretty", "^-[sp]$", any, 99)
  known("git diff", "--stat --shortstat --name-only --name-status --cached --staged --check --quiet --", "", "", any, 99)
  known("git rev-parse", "--abbrev-ref --short --verify --show-toplevel --quiet", "", "^-q$", any, 9)
  known("git rev-list", "--count --left-right", "", "", any, 9)
  known("git branch", "--show-current", "", "^-(vv|a|r)$", any, 0)
  known("git switch", "--quiet", "-c --create", "^-q$", name, 1)
  known("git remote", "", "", "^-v$", any, 0)
  known("git ls-remote", "--heads --tags", "", "", name, 9)

  body = "--title -t --body -b --body-file -F --milestone -m --repo -R"
  find = "--json --jq -q --repo -R --state -s --limit -L --search -S --label -l --author -A"
  known("gh pr create", "--draft -d", body " --base -B --head -H --label -l --assignee -a --reviewer -r --project -p", "", any, 0)
  known("gh pr edit", "", body " --base -B --add-label --remove-label --add-assignee --remove-assignee --add-reviewer --remove-reviewer --add-project --remove-project", "", name, 1)
  known("gh pr view", "--comments", "--json --jq -q --repo -R", "", name, 1)
  known("gh pr list", "", find " --head -H --base -B", "", any, 0)
  known("gh pr checks", "--watch --required --fail-fast", "--json --jq -q --repo -R --interval -i", "", name, 1)
  known("gh pr diff", "--name-only", "--repo -R", "", name, 1)
  known("gh pr ready", "--undo", "--repo -R", "", name, 1)
  known("gh pr comment", "", "--body -b --body-file -F --repo -R", "", name, 1)
  known("gh pr status", "", "--json --jq -q --repo -R", "", any, 0)
  known("gh issue view", "--comments", "--json --jq -q --repo -R", "", name, 1)
  known("gh issue list", "", find, "", any, 0)
  known("gh issue create", "", body " --label -l --assignee -a", "", any, 0)
  known("gh issue comment", "", "--body -b --body-file -F --repo -R", "", name, 1)
  known("gh issue edit", "", body " --add-label --remove-label", "", name, 1)
  known("gh run list", "", "--json --jq -q --repo -R --limit -L --branch -b --workflow -w", "", any, 0)
  known("gh run view", "--log --log-failed", "--json --jq -q --repo -R", "", name, 1)
}

function has(list, item) { return item !~ / / && index(list, " " item " ") }

function changes_pull_request(id) { return name_of[id] == "gh pr create" || name_of[id] == "gh pr edit" }

function take_option(id, option, value) {
  if (!changes_pull_request(id) || option !~ /^(--body|-b|--body-file|-F)$/) return
  if (body_kind[id] != "") { refuse(); return }
  body_kind[id] = (option ~ /^(--body|-b)$/) ? "text" : (value == "-") ? "input" : "file"
  body_value[id] = value
}

function recognise(id,    k, name, value, option, positionals, only_positional) {
  name = word[id, 1]
  k = 2
  if (name == "git") name = name " " word[id, k++]
  else if (name == "gh") { name = name " " word[id, k++]; name = name " " word[id, k++] }
  if (k > words[id] + 1 || !(name in is_known)) { refuse(); return }
  name_of[id] = name
  if (name == "echo") return
  for (; k <= words[id] && !unknown; k++) {
    value = word[id, k]
    option = value
    sub(/=.*/, "", option)
    if (index(value, ONLY_WHEN_RUN)) refuse()
    else if (only_positional || value !~ /^-./) {
      if (++positionals > most_of[name] || value !~ positional_of[name] || tolower(value) ~ /(^|\/)[.]git(\/|$)/) refuse()
    }
    else if (has(bare_of[name], value)) only_positional = (value == "--")
    else if (has(valued_of[name], value)) {
      if (++k > words[id] || index(word[id, k], ONLY_WHEN_RUN)) refuse()
      else take_option(id, value, word[id, k])
    }
    else if (value ~ /^--[a-z-]+=/ && has(valued_of[name], option)) take_option(id, option, substr(value, length(option) + 2))
    else if (short_of[name] == "" || value !~ short_of[name]) refuse()
  }
}

function check_push(id,    k, value, seen_remote) {
  for (k = 3; k <= words[id]; k++) {
    value = word[id, k]
    if (value ~ /^-/) continue
    if (!seen_remote) {
      seen_remote = 1
      if (value !~ /^[A-Za-z0-9_][A-Za-z0-9_-]*$/) refuse()
      continue
    }
    if (value == "tag") refuse()
    sub(/^[+]/, "", value)
    sub(/^.*:/, "", value)
    if (value ~ /^(refs|heads|tags|remotes)\// && value !~ /^refs\/(heads|tags)\/[^\/]/) refuse()
  }
}

function check_surroundings(id,    k) {
  if (input[id] && (before[id] == "|" || name_of[id] !~ /^(cat|git commit|gh (pr|issue) (create|edit|comment))$/)) refuse()
  if (output[id] != "") {
    if (writer || name_of[id] != "cat" || words[id] != 1 || !input[id] || moved_output[id]) refuse()
    if (before[id + 1] == "|" || output[id] ~ /^\/(dev|proc)\// || output[id] !~ /[^\/][.](md|txt)$/) refuse()
    writer = id
  }
  if (name_of[id] == "cd") {
    if (words[id] != 2 || name_of[1] == "git push") refuse()
    changes_folder = 1
  }
  if (name_of[id] == "git switch") for (k = id + 1; k <= count; k++) if (name_of[k] ~ /^git (push|commit)$/ || changes_pull_request(k)) refuse()
  if (name_of[id] == "git push") check_push(id)
}

function check_body_source(id) {
  if (name_of[id] == "gh pr create" && body_kind[id] == "") refuse()
  if (body_kind[id] == "input") {
    if (!input[id]) refuse()
    body_kind[id] = "text"
    body_value[id] = here[id]
  }
  if (body_kind[id] != "file") return
  if (changes_folder && body_value[id] !~ /^\//) refuse()
  if (!writer) return
  if (writer > id || output[writer] != body_value[id]) refuse()
  body_kind[id] = "written"
}

function packed(value) { gsub(/\n/, LINE_BREAK, value); return value }

function print_command(id,    k, record) {
  if (name_of[id] == "git push") {
    record = "push" SEPARATOR "git push"
    for (k = 3; k <= words[id]; k++) record = record " " word[id, k]
    print record
  }
  if (name_of[id] == "git commit") print "commit" SEPARATOR "git commit"
  if (body_kind[id] == "written") print body_kind[id] SEPARATOR packed(body_value[id]) SEPARATOR packed(here[writer])
  else if (body_kind[id] != "") print body_kind[id] SEPARATOR packed(body_value[id])
}

BEGIN { SEPARATOR = "\037"; LINE_BREAK = "\036"; ONLY_WHEN_RUN = "\034"; WINDOW = 200 }

/[\001-\010\013-\037\177]/ { unknown = 1 }

{ lines[NR] = $0 }

END {
  line_total = NR
  if (!NR || unknown) exit
  line = lines[line_number = 1]
  position = 1
  split_commands()
  if (unknown) exit
  if (!words[count]) {
    if (before[count] ~ /[&|]/) exit
    count--
  }
  list_known_commands()
  for (id = 1; id <= count && !unknown; id++) recognise(id)
  for (id = 1; id <= count && !unknown; id++) check_surroundings(id)
  for (id = 1; id <= count && !unknown; id++) if (changes_pull_request(id)) check_body_source(id)
  if (unknown) exit
  print "known"
  for (id = 1; id <= count; id++) print_command(id)
}
