part of tarsius_gateway_postgres;

mixin _DirectoryStoreMixin on _PostgresGatewayStoreBase
    implements GatewayDirectoryStore {
    /// Provisions an existing Tarsius principal. This is an administrative
    /// composition-root operation, not automatic identity-provider provisioning.
    Future<void> provisionPrincipal(Principal principal, {required String actorId}) {
      _validateActor(actorId);
      _validatePrincipal(principal);
      return _pool.runTx((tx) async {
        await tx.execute(
          Sql.named('''
            INSERT INTO tarsius_gateway_principals
              (principal_id, display_name, email, status, revision)
            VALUES (@id, @name, @email, 'active', 1)
          '''),
          parameters: {
            'id': principal.id,
            'name': principal.displayName,
            'email': principal.email,
          },
        );
        for (final assignment in principal.assignments) {
          await _insertAssignment(tx, principal.id, assignment);
        }
        await _appendEvent(
          tx,
          type: 'principal.provisioned',
          aggregateType: 'principal',
          aggregateKey: {'principalId': principal.id},
          actorId: actorId,
          payload: {'revision': 1},
        );
      });
    }
  
    @override
    Future<DirectoryPrincipalRecord?> findByExternalIdentity({
      required String issuer,
      required String subject,
    }) async {
      final rows = await _pool.execute(
        Sql.named('''
          SELECT p.principal_id, p.display_name, p.email, p.status, p.revision,
            COALESCE((
              SELECT jsonb_agg(jsonb_build_object(
                'role', r.role_id,
                'organization', r.organization_id,
                'application', r.application_id,
                'environment', r.environment_id
              ) ORDER BY r.role_id, r.organization_id, r.application_id, r.environment_id)
              FROM tarsius_gateway_role_assignments r
              WHERE r.principal_id = p.principal_id
            ), '[]'::jsonb)::text AS assignments
          FROM tarsius_gateway_identity_links i
          JOIN tarsius_gateway_principals p ON p.principal_id = i.principal_id
          WHERE i.issuer = @issuer AND i.subject = @subject
        '''),
        parameters: {'issuer': issuer, 'subject': subject},
      );
      if (rows.isEmpty) return null;
      final row = rows.single.toColumnMap();
      final assignmentJson = _jsonValue(row['assignments']);
      final assignments = (assignmentJson as List<dynamic>)
          .map((value) => RoleAssignment.fromJson(
                Map<String, dynamic>.from(value as Map),
              ))
          .toList(growable: false);
      final principal = Principal(
        id: row['principal_id'] as String,
        displayName: row['display_name'] as String,
        email: row['email'] as String?,
        assignments: List.unmodifiable(assignments),
      );
      return DirectoryPrincipalRecord(
        principal: principal,
        status: _directoryStatus(row['status'] as String),
        revision: (row['revision'] as num).toInt(),
      );
    }
  
    @override
    Future<void> linkIdentity({
      required String issuer,
      required String subject,
      required String principalId,
      required String actorId,
      required DateTime at,
    }) {
      _validateActor(actorId);
      _validateIdentity(issuer, subject);
      if (principalId.trim().isEmpty || principalId.length > 512) {
        throw ArgumentError.value(principalId, 'principalId');
      }
      return _pool.runTx((tx) async {
        await tx.execute(
          Sql.named('''
            INSERT INTO tarsius_gateway_identity_links
              (issuer, subject, principal_id, created_by)
            VALUES (@issuer, @subject, @principal, @actor)
          '''),
          parameters: {
            'issuer': issuer,
            'subject': subject,
            'principal': principalId,
            'actor': actorId,
          },
        );
        final updated = await tx.execute(
          Sql.named('''
            UPDATE tarsius_gateway_principals
            SET revision = revision + 1, updated_at = @at
            WHERE principal_id = @principal
            RETURNING revision
          '''),
          parameters: {'principal': principalId, 'at': at.toUtc()},
        );
        if (updated.isEmpty) throw StateError('principal_not_found');
        await _appendEvent(
          tx,
          type: 'identity.linked',
          aggregateType: 'principal',
          aggregateKey: {'principalId': principalId},
          actorId: actorId,
          at: at,
          payload: {'issuer': issuer, 'subject': subject},
        );
      });
    }
  
    @override
    Future<void> unlinkIdentity({
      required String issuer,
      required String subject,
      required String actorId,
      required DateTime at,
    }) {
      _validateActor(actorId);
      _validateIdentity(issuer, subject);
      return _pool.runTx((tx) async {
        final removed = await tx.execute(
          Sql.named('''
            DELETE FROM tarsius_gateway_identity_links
            WHERE issuer = @issuer AND subject = @subject
            RETURNING principal_id
          '''),
          parameters: {'issuer': issuer, 'subject': subject},
        );
        if (removed.isEmpty) throw StateError('identity_link_not_found');
        final principalId = removed.single[0] as String;
        await tx.execute(
          Sql.named('''
            UPDATE tarsius_gateway_principals
            SET revision = revision + 1, updated_at = @at
            WHERE principal_id = @principal
          '''),
          parameters: {'principal': principalId, 'at': at.toUtc()},
        );
        await _appendEvent(
          tx,
          type: 'identity.unlinked',
          aggregateType: 'principal',
          aggregateKey: {'principalId': principalId},
          actorId: actorId,
          at: at,
          payload: {'issuer': issuer, 'subject': subject},
        );
      });
    }
  
    @override
    Future<void> setPrincipalStatus({
      required String principalId,
      required DirectoryPrincipalStatus status,
      required String actorId,
      required DateTime at,
    }) {
      _validateActor(actorId);
      _validatePrincipalId(principalId);
      return _pool.runTx((tx) async {
        final rows = await tx.execute(
          Sql.named('''
            UPDATE tarsius_gateway_principals
            SET status = @status, revision = revision + 1, updated_at = @at
            WHERE principal_id = @principal
            RETURNING revision
          '''),
          parameters: {
            'status': _directoryStatusName(status),
            'principal': principalId,
            'at': at.toUtc(),
          },
        );
        if (rows.isEmpty) throw StateError('principal_not_found');
        await _appendEvent(
          tx,
          type: 'principal.status_changed',
          aggregateType: 'principal',
          aggregateKey: {'principalId': principalId},
          actorId: actorId,
          at: at,
          payload: {
            'status': _directoryStatusName(status),
            'revision': (rows.single[0] as num).toInt(),
          },
        );
      });
    }
  
    @override
    Future<void> replaceAssignments({
      required String principalId,
      required List<RoleAssignment> assignments,
      required String actorId,
      required DateTime at,
    }) {
      _validateActor(actorId);
      _validatePrincipalId(principalId);
      _validateAssignments(assignments);
      return _pool.runTx((tx) async {
        final principalRows = await tx.execute(
          Sql.named('''
            UPDATE tarsius_gateway_principals
            SET revision = revision + 1, updated_at = @at
            WHERE principal_id = @principal
            RETURNING revision
          '''),
          parameters: {'principal': principalId, 'at': at.toUtc()},
        );
        if (principalRows.isEmpty) throw StateError('principal_not_found');
        await tx.execute(
          Sql.named('DELETE FROM tarsius_gateway_role_assignments WHERE principal_id = @principal'),
          parameters: {'principal': principalId},
        );
        for (final assignment in assignments) {
          await _insertAssignment(tx, principalId, assignment);
        }
        await _appendEvent(
          tx,
          type: 'principal.assignments_replaced',
          aggregateType: 'principal',
          aggregateKey: {'principalId': principalId},
          actorId: actorId,
          at: at,
          payload: {
            'assignmentCount': assignments.length,
            'revision': (principalRows.single[0] as num).toInt(),
          },
        );
      });
    }
  
    Future<void> _insertAssignment(
      Session tx,
      String principalId,
      RoleAssignment assignment,
    ) async {
      await tx.execute(
        Sql.named('''
          INSERT INTO tarsius_gateway_role_assignments
            (principal_id, role_id, organization_id, application_id, environment_id)
          VALUES (@principal, @role, @organization, @application, @environment)
        '''),
        parameters: {
          'principal': principalId,
          'role': assignment.roleId,
          'organization': assignment.organizationId,
          'application': assignment.applicationId,
          'environment': assignment.environmentId,
        },
      );
    }
}
