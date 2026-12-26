part of tarsius_gateway_postgres;

mixin _ResourceStoreMixin on _PostgresGatewayStoreBase
    implements GatewayResourceStore {
    @override
    Future<GatewayResourceRecord?> findResource(GatewayResourceKey key) async {
      if (!key.isValid) return null;
      final table = _resourceTable(key);
      final rows = await _pool.execute(
        Sql.named('''
          SELECT status, revision FROM $table
          WHERE ${_keyPredicate(key)}
        '''),
        parameters: _keyParameters(key),
      );
      if (rows.isEmpty) return null;
      final row = rows.single.toColumnMap();
      return GatewayResourceRecord(
        key: key,
        kind: _resourceKind(key),
        status: _resourceStatus(row['status'] as String),
        revision: (row['revision'] as num).toInt(),
      );
    }
  
    @override
    Future<bool> putResource(
      GatewayResourceRecord record, {
      required String actorId,
    }) {
      _validateActor(actorId);
      final key = record.key;
      if (!key.isValid ||
          record.revision != 1 ||
          record.kind != _resourceKind(key) ||
          record.status != GatewayResourceStatus.active) {
        throw ArgumentError('invalid_resource_record');
      }
      return _pool.runTx((tx) async {
        if (key.isApplication || key.isEnvironment) {
          final parent = await tx.execute(
            Sql.named(key.isApplication
                ? 'SELECT status FROM tarsius_gateway_organizations WHERE organization_id = @org FOR UPDATE'
                : 'SELECT status FROM tarsius_gateway_applications WHERE organization_id = @org AND application_id = @app FOR UPDATE'),
            parameters: _keyParameters(key),
          );
          if (parent.isEmpty || parent.single[0] != 'active') {
            throw StateError('parent_resource_not_active');
          }
        }
        final table = _resourceTable(key);
        final columns = _resourceColumns(key);
        final values = _resourceValues(key);
        final params = _keyParameters(key);
        final names = columns.split(', ');
        final placeholders = names.map((name) => '@${_parameterName(name)}').join(', ');
        final rows = await tx.execute(
          Sql.named('''
            INSERT INTO $table ($columns, status, revision)
            VALUES ($placeholders, 'active', 1)
            ON CONFLICT DO NOTHING
            RETURNING revision
          '''),
          parameters: params,
        );
        if (rows.isEmpty) return false;
        await _appendEvent(
          tx,
          type: 'resource.created',
          aggregateType: record.kind.name,
          aggregateKey: values,
          actorId: actorId,
          payload: {'revision': 1},
        );
        return true;
      });
    }
  
    @override
    Future<bool> setResourceStatus(
      GatewayResourceKey key,
      GatewayResourceStatus status, {
      required int expectedRevision,
      required String actorId,
    }) {
      _validateActor(actorId);
      if (!key.isValid || expectedRevision <= 0) {
        throw ArgumentError('invalid_resource_update');
      }
      return _pool.runTx((tx) async {
        final table = _resourceTable(key);
        final rows = await tx.execute(
          Sql.named('''
            UPDATE $table
            SET status = @status, revision = revision + 1, updated_at = now()
            WHERE ${_keyPredicate(key)} AND revision = @expected
              AND NOT (status = 'deleted' AND @status <> 'deleted')
            RETURNING revision
          '''),
          parameters: {
            ..._keyParameters(key),
            'status': _resourceStatusName(status),
            'expected': expectedRevision,
          },
        );
        if (rows.isEmpty) return false;
        await _appendEvent(
          tx,
          type: 'resource.status_changed',
          aggregateType: _resourceKind(key).name,
          aggregateKey: _resourceValues(key),
          actorId: actorId,
          payload: {
            'status': _resourceStatusName(status),
            'revision': (rows.single[0] as num).toInt(),
          },
        );
        return true;
      });
    }
  
    @override
    Future<GatewayAuthorizationSnapshot> loadAuthorizationSnapshot(
      GatewayResourceKey key, {
      String? providerId,
    }) async {
      if (!key.isValid) throw ArgumentError('invalid_resource_key');
      final rows = await _pool.execute(
        Sql.named('''
          SELECT
            o.status AS org_status, o.revision AS org_revision,
            a.status AS app_status, a.revision AS app_revision,
            e.status AS env_status, e.revision AS env_revision,
            b.provider_id, b.enabled AS binding_enabled,
            b.revision AS binding_revision
          FROM (SELECT CAST(@org AS text) AS organization_id) requested
          LEFT JOIN tarsius_gateway_organizations o
            ON o.organization_id = requested.organization_id
          LEFT JOIN tarsius_gateway_applications a
            ON a.organization_id = requested.organization_id
            AND a.application_id = @app
          LEFT JOIN tarsius_gateway_environments e
            ON e.organization_id = requested.organization_id
            AND e.application_id = @app AND e.environment_id = @env
          LEFT JOIN tarsius_gateway_provider_bindings b
            ON b.organization_id = requested.organization_id
            AND b.application_id = @app AND b.environment_id = @env
            AND b.provider_id = @provider
        '''),
        parameters: {
          'org': key.organizationId,
          'app': key.applicationId,
          'env': key.environmentId,
          'provider': providerId,
        },
      );
      final row = rows.single.toColumnMap();
      final organization = row['org_status'] == null
          ? null
          : GatewayResourceRecord(
              key: GatewayResourceKey(organizationId: key.organizationId),
              kind: GatewayResourceKind.organization,
              status: _resourceStatus(row['org_status'] as String),
              revision: (row['org_revision'] as num).toInt(),
            );
      final application = row['app_status'] == null || key.applicationId == null
          ? null
          : GatewayResourceRecord(
              key: GatewayResourceKey(
                organizationId: key.organizationId,
                applicationId: key.applicationId,
              ),
              kind: GatewayResourceKind.application,
              status: _resourceStatus(row['app_status'] as String),
              revision: (row['app_revision'] as num).toInt(),
            );
      final environment = row['env_status'] == null || key.environmentId == null
          ? null
          : GatewayResourceRecord(
              key: key,
              kind: GatewayResourceKind.environment,
              status: _resourceStatus(row['env_status'] as String),
              revision: (row['env_revision'] as num).toInt(),
            );
      final binding = row['provider_id'] == null
          ? null
          : GatewayProviderBinding(
              resource: key,
              providerId: row['provider_id'] as String,
              enabled: row['binding_enabled'] as bool,
              revision: (row['binding_revision'] as num).toInt(),
            );
      return GatewayAuthorizationSnapshot(
        organization: organization,
        application: application,
        environment: environment,
        providerBinding: binding,
      );
    }
  
    @override
    Future<GatewayProviderBinding?> findProviderBinding(
      GatewayResourceKey resource,
      String providerId,
    ) async {
      if (!resource.isEnvironment || providerId.trim().isEmpty || providerId.length > 512) {
        throw ArgumentError('invalid_provider_binding');
      }
      final rows = await _pool.execute(
        Sql.named('''
          SELECT enabled, revision FROM tarsius_gateway_provider_bindings
          WHERE organization_id = @org AND application_id = @app
            AND environment_id = @env AND provider_id = @provider
        '''),
        parameters: {
          'org': resource.organizationId,
          'app': resource.applicationId,
          'env': resource.environmentId,
          'provider': providerId,
        },
      );
      if (rows.isEmpty) return null;
      final row = rows.single.toColumnMap();
      return GatewayProviderBinding(
        resource: resource,
        providerId: providerId,
        enabled: row['enabled'] as bool,
        revision: (row['revision'] as num).toInt(),
      );
    }
  
    @override
    Future<bool> putProviderBinding(
      GatewayProviderBinding binding, {
      required int? expectedRevision,
      required String actorId,
    }) {
      _validateActor(actorId);
      if (!binding.resource.isValid ||
          !binding.resource.isEnvironment ||
          binding.providerId.trim().isEmpty ||
          binding.providerId.length > 512 ||
          binding.revision <= 0 ||
          (expectedRevision != null && expectedRevision <= 0)) {
        throw ArgumentError('invalid_provider_binding');
      }
      return _pool.runTx((tx) async {
        final key = binding.resource;
        final environment = await tx.execute(
          Sql.named('''
            SELECT status FROM tarsius_gateway_environments
            WHERE organization_id = @org AND application_id = @app
              AND environment_id = @env
            FOR UPDATE
          '''),
          parameters: _bindingParameters(binding),
        );
        if (environment.isEmpty || environment.single[0] != 'active') {
          throw StateError('environment_not_active');
        }
        final rows = expectedRevision == null
            ? await tx.execute(
                Sql.named('''
                  INSERT INTO tarsius_gateway_provider_bindings
                    (organization_id, application_id, environment_id, provider_id,
                     enabled, revision)
                  VALUES (@org, @app, @env, @provider, @enabled, 1)
                  ON CONFLICT DO NOTHING RETURNING revision
                '''),
                parameters: _bindingParameters(binding),
              )
            : await tx.execute(
                Sql.named('''
                  UPDATE tarsius_gateway_provider_bindings
                  SET enabled = @enabled, revision = revision + 1, updated_at = now()
                  WHERE organization_id = @org AND application_id = @app
                    AND environment_id = @env AND provider_id = @provider
                    AND revision = @expected
                  RETURNING revision
                '''),
                parameters: {
                  ..._bindingParameters(binding),
                  'expected': expectedRevision,
                },
              );
        if (rows.isEmpty) return false;
        await _appendEvent(
          tx,
          type: 'provider_binding.changed',
          aggregateType: 'environment',
          aggregateKey: _resourceValues(key),
          actorId: actorId,
          payload: {
            'providerId': binding.providerId,
            'enabled': binding.enabled,
            'revision': (rows.single[0] as num).toInt(),
          },
        );
        return true;
      });
    }
}
