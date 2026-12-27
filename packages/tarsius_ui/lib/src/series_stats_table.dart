import 'package:flutter/material.dart';
import 'package:tarsius_core/tarsius_core.dart';

import 'formatters.dart';
import 'palette.dart';

enum _SortColumn { name, last, min, max, avg }

/// Per-series summary (last / min / max / average) with a colour key that
/// matches the chart. Tapping a row calls [onToggle] so the host can hide or
/// show that series. [stats] must be in the chart's original order, because a
/// row's colour is its position in that list.
class SeriesStatsTable extends StatefulWidget {
  const SeriesStatsTable({
    super.key,
    required this.stats,
    this.unit = '',
    this.hidden = const {},
    this.onToggle,
    this.maxRows = 200,
  });

  final List<SeriesStats> stats;
  final String unit;
  final Set<String> hidden;
  final ValueChanged<String>? onToggle;

  /// Rows beyond this (in the current sort order) are summarised in a footer.
  final int maxRows;

  @override
  State<SeriesStatsTable> createState() => _SeriesStatsTableState();
}

class _SeriesStatsTableState extends State<SeriesStatsTable> {
  _SortColumn _column = _SortColumn.name;
  bool _ascending = true;

  double? _value(SeriesStats s) => switch (_column) {
    _SortColumn.last => s.last,
    _SortColumn.min => s.min,
    _SortColumn.max => s.max,
    _SortColumn.avg => s.avg,
    _SortColumn.name => null,
  };

  /// Indexes into [SeriesStatsTable.stats], sorted; missing values sort lowest.
  List<int> _order() {
    final indexes = List<int>.generate(widget.stats.length, (i) => i);
    indexes.sort((a, b) {
      final x = widget.stats[a];
      final y = widget.stats[b];
      final c = _column == _SortColumn.name
          ? x.name.compareTo(y.name)
          : (_value(x) ?? double.negativeInfinity).compareTo(
              _value(y) ?? double.negativeInfinity,
            );
      return _ascending ? c : -c;
    });
    return indexes;
  }

  String _format(double? v) => v == null ? '–' : formatValue(v, widget.unit);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final order = _order();
    final shown = order.take(widget.maxRows).toList();

    void sort(int column, bool ascending) => setState(() {
      _column = _SortColumn.values[column];
      _ascending = ascending;
    });

    DataColumn numeric(String label) =>
        DataColumn(label: Text(label), numeric: true, onSort: sort);

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              sortColumnIndex: _column.index,
              sortAscending: _ascending,
              showCheckboxColumn: false,
              columnSpacing: 20,
              headingRowHeight: 36,
              dataRowMinHeight: 32,
              dataRowMaxHeight: 36,
              columns: [
                DataColumn(label: const Text('Series'), onSort: sort),
                numeric('Last'),
                numeric('Min'),
                numeric('Max'),
                numeric('Avg'),
              ],
              rows: [
                for (final i in shown)
                  _row(context, i, widget.stats[i], scheme),
              ],
            ),
          ),
          if (widget.stats.length > widget.maxRows)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                'Showing ${widget.maxRows} of ${widget.stats.length} series',
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
        ],
      ),
    );
  }

  DataRow _row(
    BuildContext context,
    int index,
    SeriesStats s,
    ColorScheme scheme,
  ) {
    final hidden = widget.hidden.contains(s.name);
    final style = hidden
        ? TextStyle(
            color: scheme.onSurface.withValues(alpha: .4),
            decoration: TextDecoration.lineThrough,
          )
        : null;
    final dot = seriesColor(index);
    return DataRow(
      onSelectChanged: widget.onToggle == null
          ? null
          : (_) => widget.onToggle!(s.name),
      cells: [
        DataCell(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: hidden ? dot.withValues(alpha: .25) : dot,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Tooltip(
                  message: s.name,
                  child: Text(
                    s.name,
                    overflow: TextOverflow.ellipsis,
                    style: style,
                  ),
                ),
              ),
            ],
          ),
        ),
        DataCell(Text(_format(s.last), style: style)),
        DataCell(Text(_format(s.min), style: style)),
        DataCell(Text(_format(s.max), style: style)),
        DataCell(Text(_format(s.avg), style: style)),
      ],
    );
  }
}
