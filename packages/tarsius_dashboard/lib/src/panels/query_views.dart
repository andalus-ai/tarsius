import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_ui/tarsius_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/query_state.dart';

/// Maps an [AsyncValue] onto the shared loading / error / empty / data states.
class AsyncBody<T> extends StatelessWidget {
  const AsyncBody({
    super.key,
    required this.value,
    required this.builder,
    this.isEmpty,
    this.onRetry,
  });

  final AsyncValue<T> value;
  final Widget Function(T data) builder;
  final bool Function(T data)? isEmpty;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => value.when(
    skipLoadingOnReload: true,
    data: (d) => (isEmpty?.call(d) ?? false) ? const EmptyView() : builder(d),
    loading: () => const LoadingView(),
    error: (e, _) => ErrorView(message: '$e', onRetry: onRetry),
  );
}

class MetricsChartView extends ConsumerWidget {
  const MetricsChartView({
    super.key,
    required this.spec,
    this.unit = '',
    this.minY,
    this.maxY,
  });

  final QuerySpec spec;
  final String unit;
  final double? minY;
  final double? maxY;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncBody<MetricsResult>(
    value: ref.watch(metricsResultProvider(spec)),
    isEmpty: (r) => r.isEmpty,
    onRetry: () => ref.invalidate(metricsResultProvider(spec)),
    builder: (r) =>
        TimeSeriesChart(series: r.series, unit: unit, minY: minY, maxY: maxY),
  );
}

Color logLevelColor(BuildContext context, LogLevel level) => switch (level) {
  LogLevel.error => toneColor(context, StatusTone.error),
  LogLevel.warn => toneColor(context, StatusTone.warn),
  LogLevel.info => toneColor(context, StatusTone.ok),
  _ => toneColor(context, StatusTone.neutral),
};

class LogListView extends ConsumerWidget {
  const LogListView({
    super.key,
    required this.spec,
    this.minLevel = LogLevel.trace,
    this.filter = '',
  });

  final QuerySpec spec;
  final LogLevel minLevel;

  /// Case-insensitive text filter over the line and its label values.
  final String filter;

  List<LogEntry> _visible(LogsResult r) {
    final needle = filter.trim().toLowerCase();
    return [
      for (final e in r.entries)
        if (e.level.index >= minLevel.index &&
            (needle.isEmpty ||
                e.line.toLowerCase().contains(needle) ||
                e.labels.values.any((v) => v.toLowerCase().contains(needle))))
          e,
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncBody<LogsResult>(
    value: ref.watch(logsResultProvider(spec)),
    onRetry: () => ref.invalidate(logsResultProvider(spec)),
    isEmpty: (r) => _visible(r).isEmpty,
    builder: (r) {
      final rows = _visible(r);
      return ListView.separated(
        itemCount: rows.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, i) {
          final e = rows[i];
          final color = logLevelColor(context, e.level);
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  formatClock(e.time),
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 44,
                  child: Text(
                    e.level.name.toUpperCase(),
                    style: TextStyle(
                      fontSize: 11,
                      color: color,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    e.line,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}

class EventListView extends ConsumerWidget {
  const EventListView({super.key, required this.spec});

  final QuerySpec spec;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      AsyncBody<List<OperationalEvent>>(
        value: ref.watch(recentEventsProvider(spec)),
        onRetry: () => ref.invalidate(recentEventsProvider(spec)),
        isEmpty: (r) => r.isEmpty,
        builder: (events) => ListView.separated(
          itemCount: events.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, i) {
            final e = events[i];
            final attrs = e.attributes.entries
                .map((a) => '${a.key}=${a.value}')
                .join('  ');
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        formatClock(e.occurredAt),
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          e.type,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                      if (e.subjectId != null)
                        Text(
                          e.subjectId!,
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                    ],
                  ),
                  if (attrs.isNotEmpty)
                    Text(
                      attrs,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                ],
              ),
            );
          },
        ),
      );
}

class TraceListView extends ConsumerWidget {
  const TraceListView({super.key, required this.spec});

  final QuerySpec spec;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncBody<TracesResult>(
    value: ref.watch(tracesResultProvider(spec)),
    onRetry: () => ref.invalidate(tracesResultProvider(spec)),
    isEmpty: (r) => r.traces.isEmpty,
    builder: (r) {
      final maxMs = r.traces
          .map((t) => t.duration.inMilliseconds)
          .fold<int>(1, (a, b) => b > a ? b : a);
      return ListView.separated(
        itemCount: r.traces.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, i) {
          final t = r.traces[i];
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Expanded(
                  flex: 5,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${t.rootService} · ${t.rootName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      Text(
                        '${formatClock(t.start)}  ${t.traceId.substring(0, t.traceId.length < 12 ? t.traceId.length : 12)}',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: LinearProgressIndicator(
                    value: t.duration.inMilliseconds / maxMs,
                    minHeight: 6,
                  ),
                ),
                SizedBox(
                  width: 76,
                  child: Text(
                    formatDuration(t.duration),
                    textAlign: TextAlign.right,
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}
