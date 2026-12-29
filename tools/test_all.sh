#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
(cd packages/tarsius_providers && dart test)
(cd packages/tarsius_core && dart test)
(cd packages/tarsius_gateway && dart test)
(cd packages/tarsius_gateway_oauth && dart test)
(cd packages/tarsius_gateway_oidc && dart test)
(cd packages/tarsius_gateway_directory && dart test)
(cd packages/tarsius_gateway_registry && dart test)
(cd packages/tarsius_gateway_outbox && dart test)
(cd packages/tarsius_gateway_postgres && dart test --concurrency=1)
(cd packages/tarsius_gateway_shelf && dart test)
(cd packages/tarsius_http_client && dart test)
(cd packages/tarsius_alerting && dart test)
# Console tests also cover tarsius_persistence (it needs the root tenun overrides).
(cd apps/console && flutter test)
