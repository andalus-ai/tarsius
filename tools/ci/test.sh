#!/usr/bin/env bash
# Usage (from a package directory): tools/ci/test.sh dart|flutter [test args]
#
# Runs the tests exactly as before (same console output, same exit code) while
# also writing a JSON report, and on failure publishes each failing test as a
# GitHub annotation (readable through the Checks API).
set -uo pipefail
tool="${1:?usage: test.sh dart|flutter [args]}"
shift
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
report="$(mktemp)"
"$tool" test --file-reporter="json:$report" "$@"
status=$?
if [ "$status" -ne 0 ] && [ -s "$report" ] && command -v jq >/dev/null 2>&1; then
  jq -rs -f "$here/annotate_tests.jq" "$report" | head -n 10
fi
exit "$status"
