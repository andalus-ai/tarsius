import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:tarsius_ui/tarsius_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'explore_seed.dart';
import 'explorer_widgets.dart';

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
  LogLevel _level = LogLevel.trace;
  late QuerySpec _spec = _build();

  QuerySpec _build() => QuerySpec(
    kind: SignalKind.logs,
    expression: _controller.text.trim(),
    window: _window,
    limit: 200,
  );

  void _run() => setState(() => _spec = _build());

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
        extra: DropdownButton<LogLevel>(
          value: _level,
          items: [
            for (final l in LogLevel.values)
              DropdownMenuItem(value: l, child: Text('≥ ${l.name}')),
          ],
          onChanged: (l) => setState(() => _level = l ?? LogLevel.trace),
        ),
      ),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: TarsiusCard(
            child: LogListView(spec: _spec, minLevel: _level),
          ),
        ),
      ),
    ],
  );
}
