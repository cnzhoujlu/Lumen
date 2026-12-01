-- Account deletion (15-day freeze, cancellable) and per-category cloud cleanup.

CREATE TABLE IF NOT EXISTS lumen_account_deletions (
    owner_id     TEXT        PRIMARY KEY DEFAULT auth.uid(),
    status       TEXT        NOT NULL DEFAULT 'pending',
    requested_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    delete_after TIMESTAMPTZ NOT NULL DEFAULT (now() + INTERVAL '15 days'),
    updated_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE lumen_account_deletions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE lumen_account_deletions FROM anon, authenticated, public;

CREATE OR REPLACE FUNCTION lumen_request_account_deletion()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    uid TEXT := auth.uid();
    deadline TIMESTAMPTZ;
BEGIN
    IF uid IS NULL THEN
        RETURN jsonb_build_object('ok', FALSE, 'message', '未登录');
    END IF;
    INSERT INTO lumen_account_deletions (owner_id, status, requested_at, delete_after, updated_at)
    VALUES (uid, 'pending', now(), now() + INTERVAL '15 days', now())
    ON CONFLICT (owner_id) DO UPDATE
    SET status = 'pending',
        requested_at = now(),
        delete_after = now() + INTERVAL '15 days',
        updated_at = now()
    RETURNING delete_after INTO deadline;

    INSERT INTO lumen_audit_log (owner_id, action, detail)
    VALUES (uid, 'account_deletion_request', jsonb_build_object('delete_after', deadline));

    RETURN jsonb_build_object('ok', TRUE, 'delete_after', deadline, 'message', '注销申请已提交');
END;
$$;

CREATE OR REPLACE FUNCTION lumen_cancel_account_deletion()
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
    UPDATE lumen_account_deletions
    SET status = 'cancelled', updated_at = now()
    WHERE owner_id = uid AND status = 'pending';

    INSERT INTO lumen_audit_log (owner_id, action, detail)
    VALUES (uid, 'account_deletion_cancel', '{}'::jsonb);

    RETURN jsonb_build_object('ok', TRUE, 'message', '注销申请已撤回');
END;
$$;

CREATE OR REPLACE FUNCTION lumen_account_deletion_status()
RETURNS JSONB
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT jsonb_build_object(
        'pending', coalesce(status = 'pending', FALSE),
        'delete_after', delete_after
    )
    FROM lumen_account_deletions
    WHERE owner_id = auth.uid();
$$;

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

REVOKE ALL ON FUNCTION lumen_request_account_deletion() FROM public;
REVOKE ALL ON FUNCTION lumen_cancel_account_deletion() FROM public;
REVOKE ALL ON FUNCTION lumen_account_deletion_status() FROM public;
REVOKE ALL ON FUNCTION lumen_clear_cloud_data(TEXT) FROM public;

GRANT EXECUTE ON FUNCTION lumen_request_account_deletion() TO authenticated;
GRANT EXECUTE ON FUNCTION lumen_cancel_account_deletion() TO authenticated;
GRANT EXECUTE ON FUNCTION lumen_account_deletion_status() TO authenticated;
GRANT EXECUTE ON FUNCTION lumen_clear_cloud_data(TEXT) TO authenticated;
