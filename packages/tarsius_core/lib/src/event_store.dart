import 'operational_event.dart';

class EventFilter {
  const EventFilter({
    this.typePattern,
    this.applicationId,
    this.environmentId,
    this.from,
    this.to,
    this.attributes = const {},
    this.limit,
  });

  /// Exact type, or a prefix wildcard such as `workflow.*`; null/empty/`*` = all.
  final String? typePattern;
  final String? applicationId;
  final String? environmentId;
  final DateTime? from;
  final DateTime? to;
  final Map<String, String> attributes;

  /// When set, the newest [limit] matches are returned, newest first.
  final int? limit;

  static bool typeMatches(String? pattern, String type) {
    if (pattern == null || pattern.isEmpty || pattern == '*') return true;
    if (pattern.endsWith('*')) {
      return type.startsWith(pattern.substring(0, pattern.length - 1));
    }
    return pattern == type;
  }

  bool matches(OperationalEvent e) {
    if (!typeMatches(typePattern, e.type)) return false;
    if (applicationId != null && e.applicationId != applicationId) return false;
    if (environmentId != null && e.environmentId != environmentId) return false;
    if (from != null && e.occurredAt.isBefore(from!)) return false;
    if (to != null && e.occurredAt.isAfter(to!)) return false;
    for (final a in attributes.entries) {
      if (e.attr(a.key) != a.value) return false;
    }
    return true;
  }
}

/// Storage SPI for operational events. Async so remote stores (REST, Postgres)
/// can implement it; the in-memory store ships in tarsius_providers.
abstract interface class EventStore {
  Future<void> append(OperationalEvent event);
  Future<void> appendAll(Iterable<OperationalEvent> events);
  Future<List<OperationalEvent>> query(EventFilter filter);
}
