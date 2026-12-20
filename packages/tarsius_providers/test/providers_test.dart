import 'dart:convert';

import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_providers/tarsius_providers.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

void main() {
  final range = TimeRange.last(const Duration(hours: 1));

  test('Prometheus matrix response is parsed into series', () async {
    final client = MockClient((req) async {
      expect(req.url.path, '/api/v1/query_range');
      return http.Response(
        jsonEncode({
          'status': 'success',
          'data': {
            'resultType': 'matrix',
            'result': [
              {
                'metric': {'instance': 'a'},
                'values': [
                  [1700000000, '1.5'],
                  [1700000015, 'NaN'],
                  [1700000030, '2.5'],
                ],
              },
            ],
          },
        }),
        200,
      );
    });
    final p = PrometheusProvider(
      const ProviderConfig(
        id: 'p',
        name: 'p',
        type: ProviderType.prometheus,
        baseUrl: 'http://x:9090',
      ),
      client: client,
    );
    final r = await p.queryMetrics(
      MetricsQuery(
        expression: 'up',
        range: range,
        step: const Duration(seconds: 15),
      ),
    );
    expect(r.series.single.name, 'instance=a');
    expect(r.series.single.points.length, 2);
  });

  test('Loki streams are flattened and sorted newest first', () async {
    final client = MockClient(
      (req) async => http.Response(
        jsonEncode({
          'status': 'success',
          'data': {
            'result': [
              {
                'stream': {'level': 'error'},
                'values': [
                  ['1700000000000000000', 'boom'],
                  ['1700000005000000000', 'later'],
                ],
              },
            ],
          },
        }),
        200,
      ),
    );
    final p = LokiProvider(
      const ProviderConfig(
        id: 'l',
        name: 'l',
        type: ProviderType.loki,
        baseUrl: 'http://x:3100',
      ),
      client: client,
    );
    final r = await p.queryLogs(LogsQuery(expression: '{a="b"}', range: range));
    expect(r.entries.first.line, 'later');
    expect(r.entries.first.level, LogLevel.error);
  });

  test('registry resolves capability aliases', () {
    final reg = ProviderRegistry([
      SimulatedProvider(
        const ProviderConfig(
          id: 'sim',
          name: 's',
          type: ProviderType.simulated,
          baseUrl: '',
        ),
      ),
    ]);
    expect(reg.require<MetricsProvider>('@metrics'), isA<MetricsProvider>());
    expect(
      () => reg.require<MetricsProvider>('missing'),
      throwsA(isA<ProviderException>()),
    );
  });
}
