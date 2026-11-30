-- Harden grants on the Lumen sync tables.
--
-- CloudBase PG's default privileges grant SELECT to anon and ALL (including
-- TRUNCATE, which bypasses RLS) to authenticated on new tables. Revoke the
-- unnecessary privileges so:
--   * anon has no access at all (RLS also has no anon policy)
--   * authenticated can only SELECT/INSERT/UPDATE/DELETE (row-filtered by RLS)
--   * service_role keeps admin access for management

DO $$
DECLARE
    tbl TEXT;
BEGIN
    FOREACH tbl IN ARRAY ARRAY[
        'lumen_semester',
        'lumen_period_slots',
        'lumen_preferences',
        'lumen_devices',
        'lumen_courses',
        'lumen_course_slots',
        'lumen_assignments',
        'lumen_exams',
        'lumen_notices',
        'lumen_schedules'
    ] LOOP
        EXECUTE format('REVOKE ALL ON TABLE %I FROM anon', tbl);
        EXECUTE format('REVOKE ALL ON TABLE %I FROM public', tbl);
        EXECUTE format('REVOKE TRUNCATE, REFERENCES, TRIGGER ON TABLE %I FROM authenticated', tbl);
        EXECUTE format('GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE %I TO authenticated', tbl);
    END LOOP;
END $$;
