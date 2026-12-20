# Tarsius HTTP query client

Pure-Dart HTTP transport adapter for the `MonitoringQueryClient` SPI.

The adapter calls the versioned gateway contract:

- `POST /api/v1/telemetry/metrics:query`
- `POST /api/v1/telemetry/logs:query`
- `POST /api/v1/telemetry/traces:query`

Each request is JSON with `scope`, `query`, and optional `providerId`; it uses a bearer token supplied per request by the host. The host owns token refresh and secure storage. A missing provider ID is omitted so the server can select the scope's configured primary provider.

Successful response envelopes use `series`, `entries`, or `traces`, plus optional `elapsedMs`. See the adapter's mapping for the exact field names and types.

This package is a client-side transport implementation, not the server gateway. The server must authenticate the caller and authorize the scope/provider independently; client-provided scope fields are never proof of access.

Timeouts, bounded response size, and safe structured errors are built in. The `package:http` client API does not expose portable in-flight cancellation, so cancellation is not claimed. Non-2xx response bodies are deliberately not surfaced to avoid leaking upstream details or credentials.
