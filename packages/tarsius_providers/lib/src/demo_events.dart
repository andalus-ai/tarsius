import 'dart:async';
import 'dart:math' as math;

import 'package:tarsius_core/tarsius_core.dart';

import 'in_memory_event_store.dart';

/// Selects the operational shape represented by generated demo telemetry.
enum DemoScenario {
  /// Mostly healthy activity with a small, realistic failure rate.
  balanced,

  /// Elevated workflow failures and slower approval completion.
  degraded,

  /// A sustained incident suitable for exercising alert and investigation UI.
  incident,
}

/// Immutable configuration shared by demo history generation and its live feed.
///
/// The defaults preserve the previous Tarsius demo's applications, environments,
/// history window, event cadence and deterministic seed.
class DemoSeedConfig {
  const DemoSeedConfig({
    this.history = const Duration(hours: 3),
    this.step = const Duration(seconds: 2),
    this.randomSeed = 42,
    this.scenario = DemoScenario.balanced,
    this.environments = const ['production', 'staging'],
    this.workflows = const [
      'invoice-sync',
      'project-intake',
      'report-export',
    ],
    this.projects = const ['alpha', 'beta', 'gamma'],
  });

  final Duration history;
  final Duration step;
  final int randomSeed;
  final DemoScenario scenario;
  final List<String> environments;
  final List<String> workflows;
  final List<String> projects;

  void validate() {
    if (history.isNegative || history == Duration.zero) {
      throw ArgumentError.value(history, 'history', 'Must be positive.');
    }
    if (step.isNegative || step == Duration.zero) {
      throw ArgumentError.value(step, 'step', 'Must be positive.');
    }
    if (environments.isEmpty ||
        environments.any((value) => value.trim().isEmpty)) {
      throw ArgumentError.value(environments, 'environments',
          'At least one non-empty environment is required.');
    }
    if (workflows.isEmpty ||
        workflows.any((value) => value.trim().isEmpty)) {
      throw ArgumentError.value(workflows, 'workflows',
          'At least one non-empty workflow is required.');
    }
    if (projects.isEmpty ||
        projects.any((value) => value.trim().isEmpty)) {
      throw ArgumentError.value(projects, 'projects',
          'At least one non-empty project is required.');
    }
  }

  DemoSeedConfig copyWith({
    Duration? history,
    Duration? step,
    int? randomSeed,
    DemoScenario? scenario,
    List<String>? environments,
    List<String>? workflows,
    List<String>? projects,
  }) =>
      DemoSeedConfig(
        history: history ?? this.history,
        step: step ?? this.step,
        randomSeed: randomSeed ?? this.randomSeed,
        scenario: scenario ?? this.scenario,
        environments: environments ?? this.environments,
        workflows: workflows ?? this.workflows,
        projects: projects ?? this.projects,
      );
}

double _failureRate(DemoScenario scenario, String environment) {
  final production = environment == 'production';
  return switch (scenario) {
    DemoScenario.balanced => production ? .06 : .15,
    DemoScenario.degraded => production ? .28 : .35,
    DemoScenario.incident => production ? .72 : .48,
  };
}

int _durationBase(DemoScenario scenario) => switch (scenario) {
      DemoScenario.balanced => 200,
      DemoScenario.degraded => 900,
      DemoScenario.incident => 1800,
    };

/// Creates one deterministic batch of operational events at [time].
///
/// Pass the same [config] and [rng] sequence to reproduce a fixture exactly.
List<OperationalEvent> demoEventsAt(
  DateTime time,
  math.Random rng, {
  DemoSeedConfig config = const DemoSeedConfig(),
}) {
  config.validate();
  final out = <OperationalEvent>[];
  var n = 0;
  String id() => '${time.microsecondsSinceEpoch}-${n++}';

  for (final environment in config.environments) {
    final workflow = config.workflows[rng.nextInt(config.workflows.length)];
    final failed = rng.nextDouble() < _failureRate(config.scenario, environment);
    out.add(
      OperationalEvent(
        id: id(),
        type: 'workflow.execution.completed',
        applicationId: 'gamelan',
        environmentId: environment,
        occurredAt: time,
        subjectType: 'workflow',
        subjectId: workflow,
        attributes: {
          'status': failed ? 'failed' : 'success',
          'workflow': workflow,
          'durationMs': _durationBase(config.scenario) + rng.nextInt(1800),
          'demoScenario': config.scenario.name,
        },
      ),
    );

    if (rng.nextDouble() < .6) {
      final project = config.projects[rng.nextInt(config.projects.length)];
      out.add(
        OperationalEvent(
          id: id(),
          type: 'project.task.completed',
          applicationId: 'syirkah',
          environmentId: environment,
          occurredAt: time,
          subjectType: 'project',
          subjectId: project,
          attributes: {'project': project, 'demoScenario': config.scenario.name},
        ),
      );
    }

    final approvalChance = config.scenario == DemoScenario.incident ? .55 : .25;
    if (rng.nextDouble() < approvalChance) {
      final project = config.projects[rng.nextInt(config.projects.length)];
      final minutes = switch (config.scenario) {
        DemoScenario.balanced => 5 + rng.nextInt(90),
        DemoScenario.degraded => 35 + rng.nextInt(100),
        DemoScenario.incident => 75 + rng.nextInt(180),
      };
      out.add(
        OperationalEvent(
          id: id(),
          type: 'project.approval.completed',
          applicationId: 'syirkah',
          environmentId: environment,
          occurredAt: time,
          subjectType: 'project',
          subjectId: project,
          attributes: {
            'project': project,
            'durationMin': minutes,
            'slaBreached': minutes > 75,
            'demoScenario': config.scenario.name,
          },
        ),
      );
    }
  }
  return out;
}

/// Fills [store] with deterministic demo history ending at [now].
///
/// This is intentionally an explicit demo fixture API. Production adapters
/// should never call it or use [InMemoryEventStore] as their event source.
void seedDemoFixtures(
  InMemoryEventStore store, {
  DateTime? now,
  DemoSeedConfig config = const DemoSeedConfig(),
}) {
  config.validate();
  final end = now ?? DateTime.now();
  final rng = math.Random(config.randomSeed);
  for (
    var time = end.subtract(config.history);
    time.isBefore(end);
    time = time.add(config.step)
  ) {
    store.addAll(demoEventsAt(time, rng, config: config));
  }
}

/// Backwards-compatible entry point for the original console seed call.
void seedDemoEvents(
  InMemoryEventStore store, {
  DateTime? now,
  Duration history = const Duration(hours: 3),
}) {
  seedDemoFixtures(
    store,
    now: now,
    config: const DemoSeedConfig().copyWith(history: history),
  );
}

/// Emits live demo events so dashboards keep moving.
class DemoEventFeed {
  DemoEventFeed(
    this.store, {
    this.interval = const Duration(seconds: 2),
    this.config = const DemoSeedConfig(),
  }) : _rng = math.Random(config.randomSeed ^ 0x5f3759df) {
    config.validate();
    if (interval <= Duration.zero) {
      throw ArgumentError.value(interval, 'interval', 'Must be positive.');
    }
  }

  final EventStore store;
  final Duration interval;
  final DemoSeedConfig config;
  final math.Random _rng;
  Timer? _timer;

  bool get isRunning => _timer?.isActive ?? false;

  void start() {
    _timer ??= Timer.periodic(
      interval,
      (_) => unawaited(
        store.appendAll(demoEventsAt(DateTime.now(), _rng, config: config)),
      ),
    );
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }
}
