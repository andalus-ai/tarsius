import 'package:shelf/shelf.dart';
import 'package:tarsius_gateway/tarsius_gateway.dart';

/// A host-provided signal that the HTTP client disconnected while a query
/// was executing. Shelf does not expose a portable post-body disconnect
/// event itself; server integrations must supply a trustworthy signal.
class TarsiusGatewayDisconnectSignal {
  const TarsiusGatewayDisconnectSignal(this.cancellation);

  /// Reserved server-side Shelf request-context key.
  static const contextKey = 'andalus.tarsius.gateway.disconnectCancellation';

  /// Emits when the host observes the client disconnect.
  final Stream<void> cancellation;

  /// Reads the signal installed by trusted middleware, if any.
  static TarsiusGatewayDisconnectSignal? fromRequest(Request request) {
    final value = request.context[contextKey];
    return value is TarsiusGatewayDisconnectSignal ? value : null;
  }
}

/// Installs a host-observed disconnect signal into Shelf request context.
///
/// [signalForRequest] must return a stream backed by the actual server
/// connection lifecycle (or another trusted transport signal), not a timer
/// or a client-controlled request field. The host owns and closes the stream.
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
