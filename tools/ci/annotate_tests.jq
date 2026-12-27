# Input: the events of `dart test` / `flutter test --file-reporter json:<file>`, slurped (jq -s).
# Output: one GitHub "::error" annotation per failed test (or per suite that failed to load).
def esc: gsub("%"; "%25") | gsub("\r"; "%0D") | gsub("\n"; "%0A");
def prop: esc | gsub(":"; "%3A") | gsub(","; "%2C");
def repo_relative: (. // "") | sub("^file://"; "") | sub("^.*/work/[^/]+/[^/]+/"; "");

([.[] | select(.type == "testStart") | .test] | map({key: (.id | tostring), value: .}) | from_entries) as $tests
| .[] | select(.type == "error") as $e
| ($tests[($e.testID | tostring)] // {}) as $t
| (($t.name // "test") | tostring) as $name
| (($t.url // "") | repo_relative) as $file
| (($e.error // "") + (if $e.stackTrace then "\n\n" + ($e.stackTrace | split("\n") | .[0:8] | join("\n")) else "" end)) as $body
| "::error "
  + (if $file != "" then "file=\($file | prop),line=\($t.line // 1)," else "" end)
  + "title=\("Test failed: " + $name | prop)::\($body | .[0:1500] | esc)"
