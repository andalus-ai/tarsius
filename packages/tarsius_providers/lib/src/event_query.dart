import 'errors.dart';

enum EventFn { count, rate, sum, avg, ratio }

/// Tiny query language over operational events:
///
///   count(type{k=v,...}) [by label]      events in the trailing window
///   rate(type{...})                      events per second
///   sum(type{...} @attr) / avg(... @attr) numeric attribute aggregates
///   ratio(type{...})                     matching events / all events of type
///
/// `application` and `environment` matchers act as scope; all other matchers
/// are attribute filters (and form the numerator of `ratio`).
class EventQuery {
  const EventQuery({
    required this.fn,
    required this.typePattern,
    this.application,
    this.environment,
    this.matchers = const {},
    this.valueAttr,
    this.groupBy,
  });

  final EventFn fn;
  final String typePattern;
  final String? application;
  final String? environment;
  final Map<String, String> matchers;
  final String? valueAttr;
  final String? groupBy;

  static final _pattern = RegExp(
    r'^\s*(count|rate|sum|avg|ratio)\(\s*([A-Za-z0-9_.*\-]+)\s*(?:\{([^}]*)\})?\s*(?:@\s*([A-Za-z0-9_]+))?\s*\)\s*(?:by\s+([A-Za-z0-9_]+))?\s*$',
  );

  factory EventQuery.parse(String expression) {
    final m = _pattern.firstMatch(expression);
    if (m == null) {
      throw ProviderException(
          'Invalid event query "$expression". Example: count(workflow.execution.completed{status=failed}) by workflow');
    }
    final fn = EventFn.values.byName(m.group(1)!);
    final matchers = <String, String>{};
    String? app;
    String? env;
    for (final part in (m.group(3) ?? '').split(',')) {
      final t = part.trim();
      if (t.isEmpty) continue;
      final i = t.indexOf('=');
      if (i <= 0) throw ProviderException('Invalid matcher "$t" in "$expression"');
      final k = t.substring(0, i).trim();
      var v = t.substring(i + 1).trim();
      final quoted = v.length >= 2 &&
          ((v.startsWith('"') && v.endsWith('"')) || (v.startsWith("'") && v.endsWith("'")));
      if (quoted) v = v.substring(1, v.length - 1);
      if (k == 'application') {
        app = v;
      } else if (k == 'environment') {
        env = v;
      } else {
        matchers[k] = v;
      }
    }
    final valueAttr = m.group(4);
    if ((fn == EventFn.sum || fn == EventFn.avg) && valueAttr == null) {
      throw ProviderException('${fn.name}() needs an attribute, e.g. ${fn.name}(type @durationMs)');
    }
    return EventQuery(
      fn: fn,
      typePattern: m.group(2)!,
      application: app,
      environment: env,
      matchers: matchers,
      valueAttr: valueAttr,
      groupBy: m.group(5),
    );
  }
}
