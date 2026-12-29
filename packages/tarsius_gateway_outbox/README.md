# tarsius_gateway_outbox

Transport-neutral, pure-Dart contracts and a bounded dispatcher for durable
Tarsius gateway outbox events.

## Responsibilities

- Define immutable event, lease, store, publisher, and safe failure contracts.
- Claim bounded batches through a storage adapter and settle each delivery
  using a fenced lease token.
- Apply publish deadlines, capped exponential retry, maximum attempts, and
  terminal dead-letter handling.
- Keep transport clients, schedulers, process lifecycle, and database drivers
  outside the package.

## Delivery guarantee

The dispatcher provides **at-least-once** delivery, not exactly-once delivery.
A publisher can successfully send an event and lose its lease before the
acknowledgement is committed. The event may then be published again. Publishers
and downstream consumers must use the immutable event ID as their idempotency
key.

The dispatcher never stores raw exception messages. Publishers may throw
`GatewayOutboxPublishException` with a bounded, non-sensitive error code and a
retryability flag. Unexpected exceptions are reduced to `publish_failed`.

## Usage

Implement `GatewayOutboxStore` for the deployment's durable store and
`GatewayOutboxPublisher` for the chosen broker, webhook, or internal consumer.
Create one dispatcher and call `dispatchOnce()` from a host-owned scheduler:

```dart
final dispatcher = GatewayOutboxDispatcher(
  store: outboxStore,
  publisher: publisher,
  options: const GatewayOutboxDispatcherOptions(
    batchSize: 25,
    parallelism: 5,
    leaseDuration: Duration(seconds: 90),
    publishTimeout: Duration(seconds: 10),
    leaseSafetyMargin: Duration(seconds: 15),
  ),
);

final result = await dispatcher.dispatchOnce();
```

The dispatcher publishes in bounded parallel waves. Configuration is rejected
unless the lease covers the worst-case number of waves multiplied by the publish
timeout, plus the configured safety margin. Publishers receive an absolute
deadline and must cancel their underlying transport when it expires; the local
future timeout is only a final guard. The host owns polling cadence, process
shutdown, transport credentials, metrics export, and operational alerting. A
failed settlement is left for lease expiry and safe redelivery.

The optional `tarsius_gateway_postgres` package supplies a PostgreSQL
`GatewayOutboxStore` with `FOR UPDATE SKIP LOCKED`, lease reclamation, fenced
settlement, and immutable event rows.
