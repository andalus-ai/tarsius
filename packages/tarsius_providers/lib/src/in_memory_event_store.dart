import 'package:tarsius_core/tarsius_core.dart';

/// Bounded in-memory event store (oldest events are dropped past [maxEvents]).
class InMemoryEventStore implements EventStore {
  InMemoryEventStore({this.maxEvents = 50000});

  final int maxEvents;
  final List<OperationalEvent> _events = [];

  /// Synchronous bulk insert, used by seeding code.
  void addAll(Iterable<OperationalEvent> events) {
    _events.addAll(events);
    if (_events.length > maxEvents) {
      _events.removeRange(0, _events.length - maxEvents);
    }
  }

  @override
  Future<void> append(OperationalEvent event) async => addAll([event]);

  @override
  Future<void> appendAll(Iterable<OperationalEvent> events) async =>
      addAll(events);

  @override
  Future<List<OperationalEvent>> query(EventFilter filter) async {
    final out = _events.where(filter.matches).toList();
    if (filter.limit == null) return out;
    out.sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    return out.take(filter.limit!).toList();
  }
}
