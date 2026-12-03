BEGIN;
SELECT pg_advisory_xact_lock(hashtextextended('rivalt/schema',0));
CREATE TABLE IF NOT EXISTS schema_version (version integer PRIMARY KEY CHECK (version = 3));
DO $$ BEGIN
  IF to_regclass('schema_version') IS NOT NULL AND EXISTS (SELECT 1 FROM schema_version WHERE version <> 3) THEN
    RAISE EXCEPTION 'Fresh format-3 journal required; preserve retained databases and signed originals';
  END IF;
END $$;
INSERT INTO schema_version VALUES (3) ON CONFLICT DO NOTHING;
CREATE TABLE IF NOT EXISTS runs (
  run_id text PRIMARY KEY, binding jsonb NOT NULL, state jsonb NOT NULL,
  checkpoint text, checkpoint_slot bigint, synced_at timestamptz, error text,
  published_state jsonb, published_checkpoint text, published_checkpoint_slot bigint
);
CREATE OR REPLACE FUNCTION immutable_journal() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN RAISE EXCEPTION 'append-only journal'; END $$;
CREATE OR REPLACE FUNCTION immutable_run_binding() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.binding IS DISTINCT FROM OLD.binding OR NEW.run_id IS DISTINCT FROM OLD.run_id THEN
    RAISE EXCEPTION 'immutable run binding';
  END IF;
  RETURN NEW;
END $$;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'run_binding_immutable') THEN
    CREATE TRIGGER run_binding_immutable BEFORE UPDATE ON runs FOR EACH ROW EXECUTE FUNCTION immutable_run_binding();
  END IF;
END $$;
COMMIT;
