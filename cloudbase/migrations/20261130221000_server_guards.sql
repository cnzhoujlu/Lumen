-- Server-side guards for developer preview, device limits and username policy.
-- All checks run in PostgreSQL SECURITY DEFINER functions owned by the
-- management role; the client can only call them through PostgREST RPC and
-- cannot read the permission, audit or word tables directly.

CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE IF NOT EXISTS lumen_developer_permissions (
    owner_id      TEXT        PRIMARY KEY DEFAULT auth.uid(),
    enabled       BOOLEAN     NOT NULL DEFAULT FALSE,
    password_hash TEXT        NOT NULL,
    updated_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS lumen_audit_log (
    id         BIGSERIAL   PRIMARY KEY,
    owner_id   TEXT        NOT NULL,
    action     TEXT        NOT NULL,
    detail     JSONB       NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS lumen_banned_words (
    word        TEXT        PRIMARY KEY,
    source      TEXT        NOT NULL DEFAULT 'reviewed',
    license     TEXT        NOT NULL DEFAULT '',
    reviewed_by TEXT        NOT NULL DEFAULT '',
    added_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Only reserved product names are seeded here. The full reviewed word list is
-- imported by a separate audited backend task; no list is shipped in the app.
INSERT INTO lumen_banned_words (word, source, license, reviewed_by)
VALUES
    ('admin', 'lumen-reserved', 'internal', 'system'),
    ('administrator', 'lumen-reserved', 'internal', 'system'),
    ('root', 'lumen-reserved', 'internal', 'system'),
    ('official', 'lumen-reserved', 'internal', 'system'),
    ('support', 'lumen-reserved', 'internal', 'system'),
    ('system', 'lumen-reserved', 'internal', 'system'),
    ('moderator', 'lumen-reserved', 'internal', 'system'),
    ('lumen', 'lumen-reserved', 'internal', 'system')
ON CONFLICT (word) DO NOTHING;

-- Review/developer account: enabled, password stored only as salted SHA-256.
INSERT INTO lumen_developer_permissions (owner_id, enabled, password_hash)
VALUES (
    '2127321185792380930',
    TRUE,
    'a86b9e1e534cd765bf840f8c7c3a4e401a34af382226d646bd93ffc7711b93fa$f924b621ea81d66391fc5bb11d684ae4'
)
ON CONFLICT (owner_id) DO UPDATE
SET enabled = TRUE,
    password_hash = EXCLUDED.password_hash,
    updated_at = now();

-- Developer preview authorisation: account permission + server-side passcode.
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

    SELECT enabled, password_hash INTO rec
    FROM lumen_developer_permissions
    WHERE owner_id = uid;

    IF NOT FOUND OR NOT rec.enabled THEN
        INSERT INTO lumen_audit_log (owner_id, action, detail)
        VALUES (uid, 'dev_auth', jsonb_build_object('ok', FALSE, 'reason', 'no_permission'));
        RETURN jsonb_build_object('ok', FALSE, 'message', '当前账号没有开发者预览权限');
    END IF;

    ok := encode(
        digest(split_part(rec.password_hash, '$', 2) || ':' || coalesce(p_password, ''), 'sha256'),
        'hex'
    ) = split_part(rec.password_hash, '$', 1);

    INSERT INTO lumen_audit_log (owner_id, action, detail)
    VALUES (uid, 'dev_auth', jsonb_build_object('ok', ok));

    RETURN jsonb_build_object(
        'ok', ok,
        'message', CASE WHEN ok THEN '' ELSE '口令不正确' END
    );
END;
$$;

-- Device gate: at most three devices per account. The fourth device is denied
-- by the server, not by the client.
CREATE OR REPLACE FUNCTION lumen_device_gate(
    p_device_id TEXT,
    p_platform TEXT,
    p_provider TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    uid TEXT := auth.uid();
    total INTEGER := 0;
    already BOOLEAN := FALSE;
BEGIN
    IF uid IS NULL THEN
        RETURN jsonb_build_object('allowed', FALSE, 'message', '未登录');
    END IF;
    IF p_device_id IS NULL OR length(trim(p_device_id)) = 0 THEN
        RETURN jsonb_build_object('allowed', FALSE, 'message', '设备标识无效');
    END IF;

    SELECT count(*) INTO total
    FROM lumen_devices
    WHERE owner_id = uid;

    SELECT EXISTS(
        SELECT 1 FROM lumen_devices
        WHERE owner_id = uid AND device_id = p_device_id
    ) INTO already;

    IF already THEN
        UPDATE lumen_devices
        SET last_seen_at = now(),
            platform = coalesce(nullif(p_platform, ''), platform),
            provider = coalesce(nullif(p_provider, ''), provider)
        WHERE owner_id = uid AND device_id = p_device_id;

        INSERT INTO lumen_audit_log (owner_id, action, detail)
        VALUES (uid, 'device_gate', jsonb_build_object('allowed', TRUE, 'count', total, 'device', p_device_id));

        RETURN jsonb_build_object('allowed', TRUE, 'count', total);
    END IF;

    IF total >= 3 THEN
        INSERT INTO lumen_audit_log (owner_id, action, detail)
        VALUES (uid, 'device_gate', jsonb_build_object('allowed', FALSE, 'count', total, 'device', p_device_id, 'reason', 'limit'));
        RETURN jsonb_build_object(
            'allowed', FALSE,
            'count', total,
            'message', '该账号最多绑定 3 台设备，请先在已登录设备上移除旧设备'
        );
    END IF;

    INSERT INTO lumen_devices (owner_id, device_id, platform, provider, last_seen_at)
    VALUES (uid, p_device_id, coalesce(nullif(p_platform, ''), 'ios'), coalesce(p_provider, ''), now());

    INSERT INTO lumen_audit_log (owner_id, action, detail)
    VALUES (uid, 'device_gate', jsonb_build_object('allowed', TRUE, 'count', total + 1, 'device', p_device_id));

    RETURN jsonb_build_object('allowed', TRUE, 'count', total + 1);
END;
$$;

CREATE OR REPLACE FUNCTION lumen_device_remove(p_device_id TEXT)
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

    DELETE FROM lumen_devices
    WHERE owner_id = uid AND device_id = p_device_id;

    INSERT INTO lumen_audit_log (owner_id, action, detail)
    VALUES (uid, 'device_remove', jsonb_build_object('device', p_device_id));

    RETURN jsonb_build_object('ok', TRUE);
END;
$$;

-- Username policy: length + reviewed reserve/banned words. Full word-list
-- updates are a separate backend task with source, licence and reviewer fields.
CREATE OR REPLACE FUNCTION lumen_validate_username(p_username TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    uid TEXT := auth.uid();
    cleaned TEXT := btrim(coalesce(p_username, ''));
BEGIN
    IF uid IS NULL THEN
        RETURN jsonb_build_object('ok', FALSE, 'message', '未登录');
    END IF;

    IF char_length(cleaned) < 2 OR char_length(cleaned) > 20 THEN
        RETURN jsonb_build_object('ok', FALSE, 'message', '用户名需要 2–20 个字符');
    END IF;

    IF EXISTS (
        SELECT 1 FROM lumen_banned_words
        WHERE position(lower(word) IN lower(cleaned)) > 0
    ) THEN
        INSERT INTO lumen_audit_log (owner_id, action, detail)
        VALUES (uid, 'username_check', jsonb_build_object('ok', FALSE, 'reason', 'banned'));
        RETURN jsonb_build_object('ok', FALSE, 'message', '这个用户名不可用，请换一个');
    END IF;

    INSERT INTO lumen_audit_log (owner_id, action, detail)
    VALUES (uid, 'username_check', jsonb_build_object('ok', TRUE));

    RETURN jsonb_build_object('ok', TRUE, 'message', '');
END;
$$;

-- Lock down direct table access. Only the SECURITY DEFINER functions above can
-- read/write permissions, audit and the word list.
ALTER TABLE lumen_developer_permissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE lumen_audit_log ENABLE ROW LEVEL SECURITY;
ALTER TABLE lumen_banned_words ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE lumen_developer_permissions FROM anon, authenticated, public;
REVOKE ALL ON TABLE lumen_audit_log FROM anon, authenticated, public;
REVOKE ALL ON TABLE lumen_banned_words FROM anon, authenticated, public;
REVOKE ALL ON SEQUENCE lumen_audit_log_id_seq FROM anon, authenticated, public;

-- Devices are read-only for the client; registration/removal goes through the
-- functions so the three-device rule cannot be bypassed with direct REST calls.
REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON TABLE lumen_devices FROM authenticated;
GRANT SELECT ON TABLE lumen_devices TO authenticated;

REVOKE ALL ON FUNCTION lumen_dev_auth(TEXT) FROM public;
REVOKE ALL ON FUNCTION lumen_device_gate(TEXT, TEXT, TEXT) FROM public;
REVOKE ALL ON FUNCTION lumen_device_remove(TEXT) FROM public;
REVOKE ALL ON FUNCTION lumen_validate_username(TEXT) FROM public;

GRANT EXECUTE ON FUNCTION lumen_dev_auth(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION lumen_device_gate(TEXT, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION lumen_device_remove(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION lumen_validate_username(TEXT) TO authenticated;
