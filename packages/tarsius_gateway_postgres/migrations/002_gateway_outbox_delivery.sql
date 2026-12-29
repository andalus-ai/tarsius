-- Tarsius gateway outbox delivery state, migration 002.
-- Event facts remain immutable; mutable delivery state is stored separately.
BEGIN;

DROP INDEX IF EXISTS tarsius_gateway_outbox_pending_idx;

CREATE TABLE IF NOT EXISTS tarsius_gateway_outbox_delivery (
  event_id uuid PRIMARY KEY
    REFERENCES tarsius_gateway_audit_outbox (event_id)
    ON UPDATE RESTRICT ON DELETE CASCADE,
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'leased', 'published', 'dead_letter')),
  attempts integer NOT NULL DEFAULT 0 CHECK (attempts >= 0),
  available_at timestamptz NOT NULL DEFAULT now(),
  lease_token uuid,
  lease_until timestamptz,
  published_at timestamptz,
  dead_lettered_at timestamptz,
  last_error_code text CHECK (
    last_error_code IS NULL OR length(last_error_code) BETWEEN 1 AND 128
  ),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (
    (status = 'leased' AND lease_token IS NOT NULL AND lease_until IS NOT NULL)
    OR
    (status <> 'leased' AND lease_token IS NULL AND lease_until IS NULL)
  ),
  CHECK (
    (status = 'published' AND published_at IS NOT NULL)
    OR
    (status <> 'published' AND published_at IS NULL)
  ),
  CHECK (
    (status = 'dead_letter' AND dead_lettered_at IS NOT NULL)
    OR
    (status <> 'dead_letter' AND dead_lettered_at IS NULL)
  )
);

-- Preserve delivery state if this migration is applied to a database that
-- already contains rows from an earlier compatible outbox implementation.
INSERT INTO tarsius_gateway_outbox_delivery (
  event_id, status, attempts, available_at, published_at
)
SELECT
  event_id,
  CASE WHEN published_at IS NULL THEN 'pending' ELSE 'published' END,
  0,
  created_at,
  published_at
FROM tarsius_gateway_audit_outbox
ON CONFLICT (event_id) DO NOTHING;

-- Keep the legacy published_at column unused for migration replay compatibility.
-- Migration 002's delivery table is the sole source of delivery status.

CREATE INDEX IF NOT EXISTS tarsius_gateway_outbox_delivery_pending_idx
  ON tarsius_gateway_outbox_delivery (available_at, event_id)
  WHERE status = 'pending';

CREATE INDEX IF NOT EXISTS tarsius_gateway_outbox_delivery_expired_idx
  ON tarsius_gateway_outbox_delivery (lease_until, event_id)
  WHERE status = 'leased';

CREATE OR REPLACE FUNCTION tarsius_gateway_outbox_enqueue_delivery()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  INSERT INTO tarsius_gateway_outbox_delivery (event_id)
  VALUES (NEW.event_id);
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS tarsius_gateway_outbox_enqueue_delivery_trigger
  ON tarsius_gateway_audit_outbox;

CREATE TRIGGER tarsius_gateway_outbox_enqueue_delivery_trigger
AFTER INSERT ON tarsius_gateway_audit_outbox
FOR EACH ROW
EXECUTE FUNCTION tarsius_gateway_outbox_enqueue_delivery();

CREATE OR REPLACE FUNCTION tarsius_gateway_outbox_reject_event_update()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  RAISE EXCEPTION 'tarsius_gateway_outbox_events_are_immutable';
END;
$$;

DROP TRIGGER IF EXISTS tarsius_gateway_outbox_immutable_trigger
  ON tarsius_gateway_audit_outbox;

CREATE TRIGGER tarsius_gateway_outbox_immutable_trigger
BEFORE UPDATE ON tarsius_gateway_audit_outbox
FOR EACH ROW
EXECUTE FUNCTION tarsius_gateway_outbox_reject_event_update();

INSERT INTO tarsius_gateway_schema_migrations (version)
VALUES (2) ON CONFLICT (version) DO NOTHING;

COMMIT;
