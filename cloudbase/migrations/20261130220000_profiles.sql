-- Account profile: display name + preset avatar only (no user uploads).
CREATE TABLE IF NOT EXISTS lumen_profiles (
    owner_id   TEXT        PRIMARY KEY DEFAULT auth.uid(),
    username   TEXT        NOT NULL,
    avatar_key TEXT        NOT NULL DEFAULT 'avatar-1',
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    device_id  TEXT        NOT NULL DEFAULT ''
);

ALTER TABLE lumen_profiles ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS lumen_profiles_owner_policy ON lumen_profiles;
CREATE POLICY lumen_profiles_owner_policy ON lumen_profiles
    FOR ALL TO authenticated
    USING (owner_id = auth.uid())
    WITH CHECK (owner_id = auth.uid());

GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE lumen_profiles TO authenticated;
REVOKE ALL ON TABLE lumen_profiles FROM anon;
REVOKE ALL ON TABLE lumen_profiles FROM public;
REVOKE TRUNCATE, REFERENCES, TRIGGER ON TABLE lumen_profiles FROM authenticated;
