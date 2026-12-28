import 'package:shelf/shelf.dart';

/// A host-provided signal that the HTTP client disconnected while a query
/// was executing. Shelf does not expose a portable post-body disconnect
/// event itself; server integrations must supply a trustworthy signal.
class TarsiusGatewayDisconnectSignal {
  const TarsiusGatewayDisconnectSignal(this.disconnected);

  /// Reserved server-side Shelf request-context key.
  static const contextKey = 'andalus.tarsius.gateway.disconnectCancellation';

  /// Completes when the host observes the client disconnect.
  /// A Future is used so an already-observed disconnect is not lost when the
  /// gateway subscribes after the request body has been parsed.
  final Future<void> disconnected;

  /// Converts the replayable completion into the gateway's cancellation SPI.
  Stream<void> get cancellation => Stream<void>.fromFuture(disconnected);

  /// Reads the signal installed by trusted middleware, if any.
  static TarsiusGatewayDisconnectSignal? fromRequest(Request request) {
    final value = request.context[contextKey];
    return value is TarsiusGatewayDisconnectSignal ? value : null;
  }
}

/// Installs a host-observed disconnect signal into Shelf request context.
///
/// [signalForRequest] must return a future completed by the actual server
/// connection lifecycle (or another trusted transport signal), not a timer
/// or a client-controlled request field. The host owns its completion source.
Middleware tarsiusGatewayDisconnectMiddleware(
  TarsiusGatewayDisconnectSignal? Function(Request request) signalForRequest,
) =>
    (Handler innerHandler) => (Request request) {
      final signal = signalForRequest(request);
      if (signal == null) return innerHandler(request);
      return innerHandler(
        request.change(
          context: {
            ...request.context,
            TarsiusGatewayDisconnectSignal.contextKey: signal,
          },
        ),
      );
    };
