import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:tarsius_ui/tarsius_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'explore_seed.dart';
import 'add_to_dashboard.dart';
import 'explorer_widgets.dart';
import 'query_history.dart';

class TracesExplorerPage extends ConsumerStatefulWidget {
  const TracesExplorerPage({super.key});

  @override
  ConsumerState<TracesExplorerPage> createState() => _TracesExplorerPageState();
}

class _TracesExplorerPageState extends ConsumerState<TracesExplorerPage> {
  final _controller = TextEditingController();
  Duration _window = const Duration(hours: 1);
  late QuerySpec _spec = _build();

  QuerySpec _build() => QuerySpec(
    kind: SignalKind.traces,
    expression: _controller.text.trim(),
    window: _window,
    limit: 50,
  );

  void _run() {
    ref
        .read(queryHistoryProvider(SignalKind.traces).notifier)
        .add(_controller.text);
    setState(() => _spec = _build());
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      consumeExploreSeed(ref, SignalKind.traces, (spec) {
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      ExplorerBar(
        controller: _controller,
        hint: 'Service name (empty = all services)',
        window: _window,
        onWindow: (w) {
          _window = w;
          _run();
        },
        onRun: _run,
        history: ref.watch(queryHistoryProvider(SignalKind.traces)),
        onPickHistory: (q) {
          _controller.text = q;
          _run();
        },
        onAddToDashboard: canAddToDashboard(ref)
            ? () => addExplorerQueryToDashboard(
                context,
                ref,
                type: PanelType.traceList,
                spec: _spec,
                title: _spec.expression.isEmpty
                    ? 'Recent traces'
                    : 'Traces: ${_spec.expression}',
              )
            : null,
      ),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: TarsiusCard(child: TraceListView(spec: _spec)),
        ),
      ),
    ],
  );
}
