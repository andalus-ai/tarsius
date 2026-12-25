import 'dart:async';

import 'errors.dart';

/// Transport-neutral deadline and cancellation information for one provider
/// request. The gateway adapts its execution context to this type without
/// introducing a dependency from the provider package back to the gateway.
class ProviderExecutionContext {
  const ProviderExecutionContext({
    required this.deadline,
    required this.cancellation,
    required bool Function() isCancelled,
    DateTime Function()? clock,
  })  : _isCancelled = isCancelled,
        _clock = clock ?? DateTime.now;

  final DateTime deadline;
  final Stream<void> cancellation;
  final bool Function() _isCancelled;
  final DateTime Function() _clock;

  bool get isCancelled => _isCancelled();

  Duration get remaining {
    final value = deadline.difference(_clock().toUtc());
    return value.isNegative ? Duration.zero : value;
  }

  void throwIfCancelled() {
    if (isCancelled) throw ProviderRequestCancelledException();
    if (remaining == Duration.zero) throw ProviderRequestCancelledException();
  }
}

/// Signals that a provider HTTP operation was cancelled or its deadline elapsed.
class ProviderRequestCancelledException extends ProviderException {
  ProviderRequestCancelledException() : super('Provider request cancelled.');
}
