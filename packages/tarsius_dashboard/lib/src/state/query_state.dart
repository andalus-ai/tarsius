import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_providers/tarsius_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'access_state.dart';
import 'event_state.dart';
import 'provider_state.dart';
import 'refresh_state.dart';
import 'scope_state.dart';

final metricsResultProvider = FutureProvider.autoDispose
    .family<MetricsResult, QuerySpec>((ref, spec) async {
      ref.watch(refreshTickProvider);
      final scope = ref.watch(scopeProvider);
      ref
          .watch(accessCheckerProvider)
          .require(Permission.metricsQuery, scope: scope);
      final provider = ref
          .watch(providerRegistryProvider)
          .require<MetricsProvider>(spec.target);
      return provider.queryMetrics(
        MetricsQuery(
          expression: renderQuery(spec.expression, scope),
          range: TimeRange.last(spec.window),
          step: spec.step,
        ),
      );
    });

final logsResultProvider = FutureProvider.autoDispose
    .family<LogsResult, QuerySpec>((ref, spec) async {
      ref.watch(refreshTickProvider);
      final scope = ref.watch(scopeProvider);
      ref
          .watch(accessCheckerProvider)
          .require(Permission.logsQuery, scope: scope);
      final provider = ref
          .watch(providerRegistryProvider)
          .require<LogsProvider>(spec.target);
      return provider.queryLogs(
        LogsQuery(
          expression: renderQuery(spec.expression, scope),
          range: TimeRange.last(spec.window),
          limit: spec.limit,
        ),
      );
    });

/// For traces, [QuerySpec.expression] is the service name filter.
final tracesResultProvider = FutureProvider.autoDispose
    .family<TracesResult, QuerySpec>((ref, spec) async {
      ref.watch(refreshTickProvider);
      final scope = ref.watch(scopeProvider);
      ref
          .watch(accessCheckerProvider)
          .require(Permission.tracesQuery, scope: scope);
      final provider = ref
          .watch(providerRegistryProvider)
          .require<TracesProvider>(spec.target);
      return provider.queryTraces(
        TracesQuery(
          service: renderQuery(spec.expression, scope),
          range: TimeRange.last(spec.window),
          limit: spec.limit,
        ),
      );
    });

/// Newest-first operational events; [QuerySpec.expression] is a type pattern
/// such as `workflow.*` (empty = all types). Scoped to the current application
/// and environment.
final recentEventsProvider = FutureProvider.autoDispose
    .family<List<OperationalEvent>, QuerySpec>((ref, spec) async {
      ref.watch(refreshTickProvider);
      final scope = ref.watch(scopeProvider);
      ref
          .watch(accessCheckerProvider)
          .require(Permission.eventsRead, scope: scope);
      return ref
          .watch(eventStoreProvider)
          .query(
            EventFilter(
              typePattern: spec.expression.trim(),
              applicationId: scope.applicationId,
              environmentId: scope.environmentId,
              from: DateTime.now().subtract(spec.window),
              limit: spec.limit,
            ),
          );
    });
