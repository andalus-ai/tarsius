#!/usr/bin/env bash
# One-time setup. Dependencies are resolved from the console app only, because
# it carries the tenun git overrides that the library packages cannot declare.
set -euo pipefail
cd "$(dirname "$0")/.."

(cd packages/tarsius_core && dart pub get)
(cd packages/tarsius_providers && dart pub get)
(cd packages/tarsius_alerting && dart pub get)
(cd packages/tarsius_gateway_directory && dart pub get)
(cd packages/tarsius_gateway_registry && dart pub get)
(cd packages/tarsius_gateway_outbox && dart pub get)
(cd packages/tarsius_gateway_postgres && dart pub get)

cd apps/console
[ -f web/index.html ] || flutter create --project-name tarsius_console --platforms=web,linux,macos,windows,android,ios .
flutter pub get
echo "Ready. Run:  cd apps/console && flutter run -d chrome"
