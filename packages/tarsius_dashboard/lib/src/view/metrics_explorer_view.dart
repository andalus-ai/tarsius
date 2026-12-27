import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_ui/tarsius_ui.dart';

import '../panels/query_views.dart';
import '../state/query_state.dart';

/// Explorer-grade view of a metrics query: the chart, a per-series table
/// (last / min / max / avg, sortable), per-series show/hide that keeps colours
/// stable, and a CSV copy of the raw data.
class MetricsExplorerView extends ConsumerStatefulWidget {
  const MetricsExplorerView({super.key, required this.spec, this.unit = ''});

  final QuerySpec spec;
  final String unit;

  @override
  ConsumerState<MetricsExplorerView> createState() =>
      _MetricsExplorerViewState();
}

class _MetricsExplorerViewState extends ConsumerState<MetricsExplorerView> {
  final Set<String> _hidden = {};

  @override
  void didUpdateWidget(MetricsExplorerView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A different query has different series; don't carry hidden names over.
    if (oldWidget.spec != widget.spec) _hidden.clear();
  }

  void _toggle(String name) => setState(() {
    if (!_hidden.remove(name)) _hidden.add(name);
  });

  Future<void> _copyCsv(List<Series> all) async {
    await Clipboard.setData(ClipboardData(text: seriesToCsv(all)));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Copied ${all.length} series as CSV'),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  @override
  Widget build(BuildContext context) => AsyncBody<MetricsResult>(
    value: ref.watch(metricsResultProvider(widget.spec)),
    isEmpty: (r) => r.isEmpty,
    onRetry: () => ref.invalidate(metricsResultProvider(widget.spec)),
    builder: _content,
  );

  Widget _content(MetricsResult r) {
    final visible = [
      for (var i = 0; i < r.series.length; i++)
        if (!_hidden.contains(r.series[i].name)) i,
    ];
    final hiddenCount = r.series.length - visible.length;
    return Column(
      children: [
        Expanded(
          flex: 3,
          child: visible.isEmpty
              ? const EmptyView(message: 'All series are hidden')
              : TimeSeriesChart(
                  series: [for (final i in visible) r.series[i]],
                  colorIndexes: visible,
                  unit: widget.unit,
                ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${r.series.length} series · ${formatDuration(r.elapsed)}',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ),
              if (hiddenCount > 0)
                TextButton(
                  onPressed: () => setState(_hidden.clear),
                  child: Text('Show all ($hiddenCount hidden)'),
                ),
              TextButton.icon(
                onPressed: () => _copyCsv(r.series),
                icon: const Icon(Icons.content_copy, size: 16),
                label: const Text('Copy CSV'),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          flex: 2,
          child: SeriesStatsTable(
            stats: seriesStatsFor(r.series),
            unit: widget.unit,
            hidden: _hidden,
            onToggle: _toggle,
          ),
        ),
      ],
    );
  }
}
