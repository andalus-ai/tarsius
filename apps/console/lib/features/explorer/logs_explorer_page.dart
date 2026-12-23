import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:tarsius_ui/tarsius_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'explore_seed.dart';
import 'add_to_dashboard.dart';
import 'explorer_widgets.dart';
import 'query_history.dart';

class LogsExplorerPage extends ConsumerStatefulWidget {
  const LogsExplorerPage({super.key});

  @override
  ConsumerState<LogsExplorerPage> createState() => _LogsExplorerPageState();
}

class _LogsExplorerPageState extends ConsumerState<LogsExplorerPage> {
  final _controller = TextEditingController(
    text: '{application="{{application}}"}',
  );
  Duration _window = const Duration(hours: 1);
  final _filter = TextEditingController();
  LogLevel _level = LogLevel.trace;
  late QuerySpec _spec = _build();

  QuerySpec _build() => QuerySpec(
    kind: SignalKind.logs,
    expression: _controller.text.trim(),
    window: _window,
    limit: 200,
  );

  void _run() {
    ref
        .read(queryHistoryProvider(SignalKind.logs).notifier)
        .add(_controller.text);
    setState(() => _spec = _build());
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      consumeExploreSeed(ref, SignalKind.logs, (spec) {
        if (!mounted) return;
        setState(() {
          _controller.text = spec.expression;
          _window = spec.window;
          _spec = _build();
        });
      });
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _filter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      ExplorerBar(
        controller: _controller,
        hint: 'LogQL selector',
        window: _window,
        onWindow: (w) {
          _window = w;
          _run();
        },
        onRun: _run,
        history: ref.watch(queryHistoryProvider(SignalKind.logs)),
        onPickHistory: (q) {
          _controller.text = q;
          _run();
        },
        onAddToDashboard: canAddToDashboard(ref) && _spec.expression.isNotEmpty
            ? () => addExplorerQueryToDashboard(
                context,
                ref,
                type: PanelType.logStream,
                spec: _spec,
                title: suggestedPanelTitle(_spec.expression, 'Logs'),
              )
            : null,
        extra: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButton<LogLevel>(
              value: _level,
              items: [
                for (final l in LogLevel.values)
                  DropdownMenuItem(value: l, child: Text('≥ ${l.name}')),
              ],
              onChanged: (l) => setState(() => _level = l ?? LogLevel.trace),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 220,
              child: TextField(
                controller: _filter,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Filter text',
                  isDense: true,
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.search, size: 18),
                  suffixIcon: _filter.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear filter',
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () => setState(_filter.clear),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: TarsiusCard(
            child: LogListView(
              spec: _spec,
              minLevel: _level,
              filter: _filter.text,
            ),
          ),
        ),
      ),
    ],
  );
}
