# tarsius_gateway_shelf

Optional Shelf HTTP binding for the framework-neutral `tarsius_gateway`
application service.

## Mount

```dart
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:tarsius_gateway_shelf/tarsius_gateway_shelf.dart';

// Compose these adapters from trusted deployment services.
final gateway = MonitoringQueryGateway(
  authenticator: authenticator,
  providers: scopedProviderResolver,
  audit: durableAuditSink,
);

final handler = const Pipeline()
    .addMiddleware(logRequests())
    .addHandler(TarsiusGatewayHandler(gateway).call);

final server = await shelf_io.serve(handler, '127.0.0.1', 8080);
server.autoCompress = true;
```

The example is intentionally composition-oriented: `authenticator`,
`scopedProviderResolver`, and `durableAuditSink` must be real deployment
adapters. Do not use permissive or in-memory implementations for production.

## Routes

- `POST /api/v1/telemetry/metrics:query`
- `POST /api/v1/telemetry/logs:query`
- `POST /api/v1/telemetry/traces:query`

All routes require `Authorization: Bearer <token>` and
`Content-Type: application/json`. The JSON envelope matches
`tarsius_http_client`: `scope`, `query`, and optional `providerId`.

## Safety

- Request bodies are streamed and capped (64 KiB by default).
- The handler never accepts caller-supplied principals, roles or permissions.
- Query fields are type/length bounded before reaching the gateway service.
- Responses are normalized to the exact HTTP client envelope.
- Errors contain stable public codes only; upstream exception text is never
  returned.
- Responses disable caching and enable MIME sniffing protection.
- CORS, TLS termination, trusted proxy configuration and request logging
  redaction are deployment responsibilities. Never log Authorization headers
  or request bodies containing sensitive query data.

This package is an HTTP binding, not an identity provider, secret vault,
resource registry, durable audit implementation, or distributed limiter.
Those remain required before production multi-tenant deployment.

## Client-disconnect cancellation

Shelf does not provide a portable event that tells an application handler
that the peer disconnected after the request body has been consumed. The
handler therefore does **not** infer disconnects from request-body stream
completion, response writes, or arbitrary timeouts.

A hosting integration that can observe the underlying connection lifecycle
may supply a replayable `Future<void>` through
`TarsiusGatewayDisconnectSignal` and
`tarsiusGatewayDisconnectMiddleware`:

```dart
final handler = const Pipeline()
    .addMiddleware(
      tarsiusGatewayDisconnectMiddleware((request) {
        // Return a signal backed by the host's actual connection lifecycle.
        // Return null when this hosting stack cannot observe disconnects.
        return disconnectSignals.signalFor(request);
      }),
    )
    .addHandler(TarsiusGatewayHandler(gateway).call);
```

`disconnectSignals` above is deliberately host-owned: implement it only
when the server/runtime exposes a trustworthy per-request disconnect event.
The future must complete when the peer disconnects and must not be derived
from client-controlled headers, request JSON, or a guessed timer. The
middleware places the signal in server-side Shelf request context; the
handler passes it to the gateway for metrics, logs, and traces queries.
Because the signal is a Future, a disconnect observed before the query starts
is replayed rather than lost.

If the host cannot observe a disconnect, return `null`. Request deadlines
and explicit cancellation supplied through other trusted paths still apply.
Cancellation is cooperative: the gateway stops waiting and signals opted-in
providers, but legacy providers or remote backend computation may continue.
