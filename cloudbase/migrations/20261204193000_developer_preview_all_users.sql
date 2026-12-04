-- Developer preview is now gated only by the shared developer passcode.
-- Any signed-in user who enters the correct password may open the preview.
-- The passcode hash remains server-side and is never exposed to clients.

CREATE OR REPLACE FUNCTION lumen_dev_auth(p_password TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    uid TEXT := auth.uid();
    rec RECORD;
    ok BOOLEAN := FALSE;
BEGIN
    IF uid IS NULL THEN
        RETURN jsonb_build_object('ok', FALSE, 'message', '未登录');
    END IF;

    -- Use the canonical developer row as the global passcode source. No
    -- per-user `enabled` check is performed any more.
    SELECT password_hash INTO rec
    FROM lumen_developer_permissions
    WHERE password_hash IS NOT NULL
      AND password_hash <> ''
    ORDER BY updated_at ASC
    LIMIT 1;

    IF NOT FOUND THEN
        INSERT INTO lumen_audit_log (owner_id, action, detail)
        VALUES (uid, 'dev_auth', jsonb_build_object('ok', FALSE, 'reason', 'not_configured'));
        RETURN jsonb_build_object('ok', FALSE, 'message', '开发者预览尚未配置');
    END IF;

    ok := encode(
        digest(split_part(rec.password_hash, '$', 2) || ':' || coalesce(p_password, ''), 'sha256'),
        'hex'
    ) = split_part(rec.password_hash, '$', 1);

    INSERT INTO lumen_audit_log (owner_id, action, detail)
    VALUES (uid, 'dev_auth', jsonb_build_object('ok', ok, 'scope', 'all_users'));

    RETURN jsonb_build_object(
        'ok', ok,
        'message', CASE WHEN ok THEN '' ELSE '口令不正确' END
    );
END;
$$;

REVOKE ALL ON FUNCTION lumen_dev_auth(TEXT) FROM public;
GRANT EXECUTE ON FUNCTION lumen_dev_auth(TEXT) TO authenticated;
