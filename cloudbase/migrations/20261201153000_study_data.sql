-- Optional cloud backup for GPA and ledger data. Disabled by default in the
-- client; the user must opt in per category before anything is uploaded.
CREATE TABLE IF NOT EXISTS lumen_study_data (
    owner_id   TEXT        PRIMARY KEY DEFAULT auth.uid(),
    gpa        JSONB       NOT NULL DEFAULT '[]'::jsonb,
    ledger     JSONB       NOT NULL DEFAULT '[]'::jsonb,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE lumen_study_data ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS lumen_study_data_owner ON lumen_study_data;
CREATE POLICY lumen_study_data_owner ON lumen_study_data
    FOR ALL TO authenticated
    USING (owner_id = auth.uid())
    WITH CHECK (owner_id = auth.uid());

GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE lumen_study_data TO authenticated;
REVOKE ALL ON TABLE lumen_study_data FROM anon, public;
REVOKE TRUNCATE, REFERENCES, TRIGGER ON TABLE lumen_study_data FROM authenticated;
