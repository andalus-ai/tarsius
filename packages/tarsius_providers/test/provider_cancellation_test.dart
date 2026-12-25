import 'dart:async';
import 'dart:io';

import 'package:http/io_client.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_providers/tarsius_providers.dart';
import 'package:test/test.dart';

void main() {
  test('Prometheus cancellation aborts only its upstream HTTP request', () async {
    final requestSeen = Completer<void>();
    final connectionClosed = Completer<void>();
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final serverSubscription = server.listen((request) {
      if (!requestSeen.isCompleted) requestSeen.complete();
      request.response.done.then<void>(
        (_) {},
        onError: (Object _) {
          if (!connectionClosed.isCompleted) connectionClosed.complete();
        },
      );
    });

    final cancellation = StreamController<void>();
    var cancelled = false;
    final client = IOClient();
    final provider = PrometheusProvider(
      ProviderConfig(
        id: 'prom',
        name: 'Prometheus test',
        type: ProviderType.prometheus,
        baseUrl: 'http://${server.address.address}:${server.port}',
      ),
      client: client,
    );

    try {
      final pending = provider.queryMetricsWithContext(
        MetricsQuery(
          expression: 'up',
          range: TimeRange.last(const Duration(minutes: 1)),
          step: const Duration(seconds: 15),
        ),
        ProviderExecutionContext(
          deadline: DateTime.now().toUtc().add(const Duration(seconds: 5)),
          cancellation: cancellation.stream,
          isCancelled: () => cancelled,
        ),
      );

      await requestSeen.future.timeout(const Duration(seconds: 2));
      cancelled = true;
      cancellation.add(null);

      await expectLater(
        pending,
        throwsA(isA<ProviderRequestCancelledException>()),
      );
      await connectionClosed.future.timeout(const Duration(seconds: 2));
    } finally {
      await cancellation.close();
      provider.close();
      client.close();
      await serverSubscription.cancel();
      await server.close(force: true);
    }
  });
}
