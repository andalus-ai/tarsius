import 'dart:async';
import 'dart:math' as math;

import 'package:tarsius_core/tarsius_core.dart';

import 'in_memory_event_store.dart';

const _environments = ['production', 'staging'];
const _workflows = ['invoice-sync', 'project-intake', 'report-export'];
const _projects = ['alpha', 'beta', 'gamma'];

/// Events a Gamelan + Syirkah deployment might emit around instant [t].
List<OperationalEvent> demoEventsAt(DateTime t, math.Random rng) {
  final out = <OperationalEvent>[];
  var n = 0;
  String id() => '${t.microsecondsSinceEpoch}-${n++}';
  for (final env in _environments) {
    final failRate = env == 'production' ? .06 : .15;
    final wf = _workflows[rng.nextInt(_workflows.length)];
    out.add(
      OperationalEvent(
        id: id(),
        type: 'workflow.execution.completed',
        applicationId: 'gamelan',
        environmentId: env,
        occurredAt: t,
        subjectType: 'workflow',
        subjectId: wf,
        attributes: {
          'status': rng.nextDouble() < failRate ? 'failed' : 'success',
          'workflow': wf,
          'durationMs': 200 + rng.nextInt(1800),
        },
      ),
    );
    if (rng.nextDouble() < .6) {
      final p = _projects[rng.nextInt(_projects.length)];
      out.add(
        OperationalEvent(
          id: id(),
          type: 'project.task.completed',
          applicationId: 'syirkah',
          environmentId: env,
          occurredAt: t,
          subjectType: 'project',
          subjectId: p,
          attributes: {'project': p},
        ),
      );
    }
    if (rng.nextDouble() < .25) {
      final p = _projects[rng.nextInt(_projects.length)];
      final minutes = 5 + rng.nextInt(90);
      out.add(
        OperationalEvent(
          id: id(),
          type: 'project.approval.completed',
          applicationId: 'syirkah',
          environmentId: env,
          occurredAt: t,
          subjectType: 'project',
          subjectId: p,
          attributes: {
            'project': p,
            'durationMin': minutes,
            'slaBreached': minutes > 75,
          },
        ),
      );
    }
  }
  return out;
}

/// Fills [store] with [history] of deterministic demo events ending at [now].
void seedDemoEvents(
  InMemoryEventStore store, {
  DateTime? now,
  Duration history = const Duration(hours: 3),
}) {
  final end = now ?? DateTime.now();
  final rng = math.Random(42);
  for (
    var t = end.subtract(history);
    t.isBefore(end);
    t = t.add(const Duration(seconds: 2))
  ) {
    store.addAll(demoEventsAt(t, rng));
  }
}

/// Emits live demo events so dashboards keep moving.
class DemoEventFeed {
  DemoEventFeed(this.store, {this.interval = const Duration(seconds: 2)});

  final EventStore store;
  final Duration interval;
  final _rng = math.Random(7);
  Timer? _timer;

  void start() {
    _timer ??= Timer.periodic(
      interval,
      (_) => unawaited(store.appendAll(demoEventsAt(DateTime.now(), _rng))),
    );
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }
}
