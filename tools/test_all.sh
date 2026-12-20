#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
(cd packages/tarsius_providers && dart test)
(cd packages/tarsius_core && dart test)
(cd packages/tarsius_alerting && dart test)
# Console tests also cover tarsius_persistence (it needs the root tenun overrides).
(cd apps/console && flutter test)
