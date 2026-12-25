# CI helpers

Wrappers that make failing analyzer and test steps **diagnosable without opening the raw job log**.

| Script | Use | Behaviour |
|---|---|---|
| `analyze.sh dart\|flutter` | `bash "$GITHUB_WORKSPACE/tools/ci/analyze.sh" flutter` | Runs `<tool> analyze` unchanged (same output, same exit code) and also emits each finding as a GitHub annotation (errors first, at most 10 per level, plus a count summary). |
| `test.sh dart\|flutter` | `bash "$GITHUB_WORKSPACE/tools/ci/test.sh" dart` | Runs `<tool> test` unchanged and writes a JSON report; on failure emits one `::error` annotation per failing test (name, file, line, message, stack head). |

Annotations appear on the PR's *Files changed* tab and the run summary, and are available through the Checks API
(`GET /repos/{owner}/{repo}/check-runs/{id}/annotations`) — which is how an automated reviewer can read them when the
log archive is not reachable.

Notes
- POSIX `awk` only (runners ship `mawk` or `gawk`); `jq` is used for test reports and is preinstalled on `ubuntu-latest`.
- If `jq` is missing, tests still run and fail exactly as before; only the annotations are skipped.
- Local check: `cd packages/tarsius_core && GITHUB_WORKSPACE="$(git rev-parse --show-toplevel)" bash ../../tools/ci/analyze.sh dart`.
