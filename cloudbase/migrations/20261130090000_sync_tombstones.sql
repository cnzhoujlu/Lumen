-- Sync tombstones: deletions are hard-deleted locally, then recorded here so
-- other devices can remove their copies on the next pull.

CREATE TABLE IF NOT EXISTS lumen_tombstones (
    owner_id   TEXT        NOT NULL DEFAULT auth.uid(),
    table_name TEXT        NOT NULL,
    row_id     TEXT        NOT NULL,
    deleted_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    device_id  TEXT        NOT NULL DEFAULT '',
    PRIMARY KEY (owner_id, table_name, row_id)
);

CREATE INDEX IF NOT EXISTS lumen_tombstones_owner_idx
    ON lumen_tombstones (owner_id, deleted_at);

GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE lumen_tombstones TO authenticated;
ALTER TABLE lumen_tombstones ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS lumen_tombstones_owner_policy ON lumen_tombstones;
CREATE POLICY lumen_tombstones_owner_policy ON lumen_tombstones
    FOR ALL TO authenticated
    USING (owner_id = auth.uid())
    WITH CHECK (owner_id = auth.uid());

REVOKE ALL ON TABLE lumen_tombstones FROM anon;
REVOKE ALL ON TABLE lumen_tombstones FROM public;
REVOKE TRUNCATE, REFERENCES, TRIGGER ON TABLE lumen_tombstones FROM authenticated;
