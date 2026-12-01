-- Extend per-category cloud cleanup to the opt-in GPA/ledger backup.
CREATE OR REPLACE FUNCTION lumen_clear_cloud_data(p_category TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    uid TEXT := auth.uid();
BEGIN
    IF uid IS NULL THEN
        RETURN jsonb_build_object('ok', FALSE, 'message', '未登录');
    END IF;

    IF p_category IN ('study', 'all') THEN
        DELETE FROM lumen_study_data WHERE owner_id = uid;
    END IF;

    IF p_category IN ('schedule', 'all') THEN
        DELETE FROM lumen_assignments WHERE owner_id = uid;
        DELETE FROM lumen_exams WHERE owner_id = uid;
        DELETE FROM lumen_notices WHERE owner_id = uid;
        DELETE FROM lumen_schedules WHERE owner_id = uid;
        DELETE FROM lumen_course_slots WHERE owner_id = uid;
        DELETE FROM lumen_courses WHERE owner_id = uid;
        DELETE FROM lumen_semester WHERE owner_id = uid;
        DELETE FROM lumen_period_slots WHERE owner_id = uid;
    END IF;

    IF p_category IN ('profile', 'all') THEN
        DELETE FROM lumen_profiles WHERE owner_id = uid;
    END IF;

    INSERT INTO lumen_audit_log (owner_id, action, detail)
    VALUES (uid, 'cloud_data_clear', jsonb_build_object('category', p_category));

    RETURN jsonb_build_object('ok', TRUE, 'message', '云端副本已删除');
END;
$$;

REVOKE ALL ON FUNCTION lumen_clear_cloud_data(TEXT) FROM public;
GRANT EXECUTE ON FUNCTION lumen_clear_cloud_data(TEXT) TO authenticated;
