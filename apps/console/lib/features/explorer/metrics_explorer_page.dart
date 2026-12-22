import 'package:tarsius_core/tarsius_core.dart';
import 'package:tarsius_dashboard/tarsius_dashboard.dart';
import 'package:tarsius_ui/tarsius_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'explore_seed.dart';
import 'explorer_widgets.dart';

class MetricsExplorerPage extends ConsumerStatefulWidget {
  const MetricsExplorerPage({super.key});

  @override
  ConsumerState<MetricsExplorerPage> createState() =>
      _MetricsExplorerPageState();
}

class _MetricsExplorerPageState extends ConsumerState<MetricsExplorerPage> {
  final _controller = TextEditingController(
    text:
        'sum by (instance) (rate(http_server_request_duration_seconds_count{application="{{application}}"}[5m]))',
  );
  Duration _window = const Duration(hours: 1);
  late QuerySpec _spec = _build();

  QuerySpec _build() {
    final stepSeconds = (_window.inSeconds ~/ 120).clamp(15, 3600);
    return QuerySpec(
      kind: SignalKind.metrics,
      expression: _controller.text.trim(),
      window: _window,
      step: Duration(seconds: stepSeconds),
    );
  }

  void _run() => setState(() => _spec = _build());

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      consumeExploreSeed(ref, SignalKind.metrics, (spec) {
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
        hint: 'PromQL expression ({{application}}, {{environment}} supported)',
        window: _window,
        onWindow: (w) {
          _window = w;
          _run();
        },
        onRun: _run,
      ),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: _spec.expression.isEmpty
              ? const EmptyView(message: 'Enter a query and press Run')
              : TarsiusCard(child: MetricsChartView(spec: _spec)),
        ),
      ),
    ],
  );
}
