# Turns `dart analyze` / `flutter analyze` findings into GitHub annotations.
#
#   dart analyze:     "  error - lib/a.dart:12:5 - Message - code"
#   flutter analyze:  "   info • Message • lib/a.dart:12:5 • code"
#
# Annotations are readable through the Checks API, which raw job logs are not.
# POSIX awk only (runners ship mawk or gawk). Pass -v prefix="packages/x/" so
# paths become repository-relative.

function esc(s) { gsub(/%/, "%25", s); gsub(/\r/, "%0D", s); gsub(/\n/, "%0A", s); return s }
function prop(s) { s = esc(s); gsub(/:/, "%3A", s); gsub(/,/, "%2C", s); return s }

# Split "a<sep>b<sep>c<sep>d" at the first and last separator only, because the
# message in the middle may itself contain the separator.
function parse(line, sep,   first, rest, i, last, pos) {
  level = ""; loc = ""; msg = ""; code = ""
  sub(/^[ \t]+/, "", line)
  first = index(line, sep)
  if (first == 0) return 0
  level = substr(line, 1, first - 1)
  if (level != "error" && level != "warning" && level != "info") return 0
  rest = substr(line, first + length(sep))
  if (sep == " - ") {            # dart: level - location - message - code
    i = index(rest, sep); if (i == 0) return 0
    loc = substr(rest, 1, i - 1); rest = substr(rest, i + length(sep))
    last = 0; pos = 0
    while ((i = index(substr(rest, pos + 1), sep)) > 0) { pos += i; last = pos; pos += length(sep) - 1 }
    if (last == 0) { msg = rest; code = "" } else { msg = substr(rest, 1, last - 1); code = substr(rest, last + length(sep)) }
  } else {                       # flutter: level • message • location • code
    last = 0; pos = 0
    while ((i = index(substr(rest, pos + 1), sep)) > 0) { pos += i; last = pos; pos += length(sep) - 1 }
    if (last == 0) return 0
    code = substr(rest, last + length(sep)); rest = substr(rest, 1, last - 1)
    last = 0; pos = 0
    while ((i = index(substr(rest, pos + 1), sep)) > 0) { pos += i; last = pos; pos += length(sep) - 1 }
    if (last == 0) return 0
    loc = substr(rest, last + length(sep)); msg = substr(rest, 1, last - 1)
  }
  gsub(/[ \t\r]+$/, "", code)
  return 1
}

{
  if (index($0, " • ") > 0) ok = parse($0, " • ")
  else if (index($0, " - ") > 0) ok = parse($0, " - ")
  else ok = 0
  if (!ok) next
  count[level]++
  file = loc; ln = 1; col = 1
  n = split(loc, parts, ":")
  if (n >= 3) { col = parts[n]; ln = parts[n - 1]; file = parts[1]; for (k = 2; k <= n - 2; k++) file = file ":" parts[k] }
  gsub(/^\.\//, "", file)
  line = "file=" prop(prefix file) ",line=" ln ",col=" col (code != "" ? ",title=" prop(code) : "") "::" esc(msg)
  kind = (level == "error") ? "error" : (level == "warning") ? "warning" : "notice"
  if (shown[kind] < 10) { shown[kind]++; out[kind, shown[kind]] = "::" kind " " line }
}

END {
  total = count["error"] + count["warning"] + count["info"]
  if (total == 0) exit
  split("error warning notice", order, " ")
  for (o = 1; o <= 3; o++) for (k = 1; k <= shown[order[o]]; k++) print out[order[o], k]
  printf "::notice title=Analyzer summary::%d error(s), %d warning(s), %d info(s). GitHub shows at most 10 annotations per level.\n", count["error"] + 0, count["warning"] + 0, count["info"] + 0
}
