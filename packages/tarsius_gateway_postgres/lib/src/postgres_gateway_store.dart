library tarsius_gateway_postgres;

import 'dart:convert';

import 'package:postgres/postgres.dart';
import 'package:tarsius_core/tarsius_core.dart' hide Session;
import 'package:tarsius_gateway_directory/tarsius_gateway_directory.dart';
import 'package:tarsius_gateway_registry/tarsius_gateway_registry.dart';
import 'package:tarsius_gateway_outbox/tarsius_gateway_outbox.dart';

part 'postgres_gateway_store_base.dart';
part 'postgres_gateway_directory_store.dart';
part 'postgres_gateway_resource_store.dart';
part 'postgres_outbox_store.dart';

/// PostgreSQL implementation shared by the gateway directory and registry.
///
/// The caller owns [pool] and must close it during application shutdown.
/// All mutations use one database transaction and append an outbox/audit row
/// before commit. Authorization snapshots are loaded with one SQL statement.
class PostgresGatewayStore extends _PostgresGatewayStoreBase
    with _DirectoryStoreMixin, _ResourceStoreMixin {
  PostgresGatewayStore({required Pool<void> pool}) : super(pool: pool);
}
