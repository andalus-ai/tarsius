-- Tarsius gateway PostgreSQL schema, migration 001.
-- Requires PostgreSQL 13+ (gen_random_uuid is built in).
BEGIN;

CREATE TABLE IF NOT EXISTS tarsius_gateway_schema_migrations (
  version integer PRIMARY KEY,
  applied_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS tarsius_gateway_organizations (
  organization_id text COLLATE "C" PRIMARY KEY CHECK (length(organization_id) BETWEEN 1 AND 512),
  status text NOT NULL CHECK (status IN ('active', 'disabled', 'deleted')),
  revision bigint NOT NULL CHECK (revision > 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS tarsius_gateway_applications (
  organization_id text COLLATE "C" NOT NULL,
  application_id text COLLATE "C" NOT NULL CHECK (length(application_id) BETWEEN 1 AND 512),
  status text NOT NULL CHECK (status IN ('active', 'disabled', 'deleted')),
  revision bigint NOT NULL CHECK (revision > 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (organization_id, application_id),
  FOREIGN KEY (organization_id)
    REFERENCES tarsius_gateway_organizations (organization_id)
    ON UPDATE RESTRICT ON DELETE RESTRICT
);

CREATE TABLE IF NOT EXISTS tarsius_gateway_environments (
  organization_id text COLLATE "C" NOT NULL,
  application_id text COLLATE "C" NOT NULL,
  environment_id text COLLATE "C" NOT NULL CHECK (length(environment_id) BETWEEN 1 AND 512),
  status text NOT NULL CHECK (status IN ('active', 'disabled', 'deleted')),
  revision bigint NOT NULL CHECK (revision > 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (organization_id, application_id, environment_id),
  FOREIGN KEY (organization_id, application_id)
    REFERENCES tarsius_gateway_applications (organization_id, application_id)
    ON UPDATE RESTRICT ON DELETE RESTRICT
);

CREATE TABLE IF NOT EXISTS tarsius_gateway_principals (
  principal_id text COLLATE "C" PRIMARY KEY CHECK (length(principal_id) BETWEEN 1 AND 512),
  display_name text NOT NULL CHECK (length(btrim(display_name)) > 0),
  email text,
  status text NOT NULL CHECK (status IN ('active', 'disabled', 'suspended', 'deleted')),
  revision bigint NOT NULL CHECK (revision > 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS tarsius_gateway_role_assignments (
  principal_id text COLLATE "C" NOT NULL REFERENCES tarsius_gateway_principals (principal_id)
    ON UPDATE RESTRICT ON DELETE CASCADE,
  role_id text COLLATE "C" NOT NULL CHECK (role_id IN ('viewer', 'auditor', 'developer', 'ops', 'admin')),
  organization_id text COLLATE "C",
  application_id text COLLATE "C",
  environment_id text COLLATE "C",
  CHECK (organization_id IS NOT NULL OR
         (application_id IS NULL AND environment_id IS NULL)),
  CHECK (application_id IS NOT NULL OR environment_id IS NULL),
  FOREIGN KEY (organization_id)
    REFERENCES tarsius_gateway_organizations (organization_id)
    ON UPDATE RESTRICT ON DELETE RESTRICT,
  FOREIGN KEY (organization_id, application_id)
    REFERENCES tarsius_gateway_applications (organization_id, application_id)
    ON UPDATE RESTRICT ON DELETE RESTRICT,
  FOREIGN KEY (organization_id, application_id, environment_id)
    REFERENCES tarsius_gateway_environments
      (organization_id, application_id, environment_id)
    ON UPDATE RESTRICT ON DELETE RESTRICT
);

CREATE UNIQUE INDEX IF NOT EXISTS tarsius_gateway_role_assignment_unique
  ON tarsius_gateway_role_assignments (
    principal_id, role_id,
    COALESCE(organization_id, ''),
    COALESCE(application_id, ''),
    COALESCE(environment_id, '')
  );

CREATE TABLE IF NOT EXISTS tarsius_gateway_identity_links (
  issuer text COLLATE "C" NOT NULL CHECK (length(issuer) BETWEEN 1 AND 2048),
  subject text COLLATE "C" NOT NULL CHECK (length(subject) BETWEEN 1 AND 512),
  principal_id text COLLATE "C" NOT NULL REFERENCES tarsius_gateway_principals (principal_id)
    ON UPDATE RESTRICT ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  created_by text NOT NULL CHECK (length(created_by) BETWEEN 1 AND 512),
  PRIMARY KEY (issuer, subject)
);

CREATE INDEX IF NOT EXISTS tarsius_gateway_identity_principal_idx
  ON tarsius_gateway_identity_links (principal_id);

CREATE TABLE IF NOT EXISTS tarsius_gateway_provider_bindings (
  organization_id text COLLATE "C" NOT NULL,
  application_id text COLLATE "C" NOT NULL,
  environment_id text COLLATE "C" NOT NULL,
  provider_id text COLLATE "C" NOT NULL CHECK (length(provider_id) BETWEEN 1 AND 512),
  enabled boolean NOT NULL,
  revision bigint NOT NULL CHECK (revision > 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (organization_id, application_id, environment_id, provider_id),
  FOREIGN KEY (organization_id, application_id, environment_id)
    REFERENCES tarsius_gateway_environments
      (organization_id, application_id, environment_id)
    ON UPDATE RESTRICT ON DELETE RESTRICT
);

CREATE TABLE IF NOT EXISTS tarsius_gateway_audit_outbox (
  event_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  event_type text NOT NULL,
  aggregate_type text NOT NULL,
  aggregate_key jsonb NOT NULL,
  actor_id text NOT NULL CHECK (length(actor_id) BETWEEN 1 AND 512),
  occurred_at timestamptz NOT NULL,
  payload jsonb NOT NULL,
  published_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS tarsius_gateway_outbox_pending_idx
  ON tarsius_gateway_audit_outbox (created_at, event_id)
  WHERE published_at IS NULL;

INSERT INTO tarsius_gateway_schema_migrations (version)
VALUES (1) ON CONFLICT (version) DO NOTHING;

COMMIT;
