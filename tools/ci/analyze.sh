#!/usr/bin/env bash
# Usage (from a package directory): tools/ci/analyze.sh dart|flutter [analyzer args]
#
# Runs the analyzer exactly as before - same output, same exit code - and also
# publishes its findings as GitHub annotations, which can be read through the
# Checks API when the raw job log cannot.
set -uo pipefail
tool="${1:?usage: analyze.sh dart|flutter [args]}"
shift
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
log="$(mktemp)"
"$tool" analyze "$@" 2>&1 | tee "$log"
status="${PIPESTATUS[0]}"

workspace="${GITHUB_WORKSPACE:-}"
prefix=""
if [ -n "$workspace" ] && [ "$PWD" != "$workspace" ]; then prefix="${PWD#"$workspace"/}/"; fi
awk -v prefix="$prefix" -f "$here/annotate_analyze.awk" "$log"
exit "$status"
