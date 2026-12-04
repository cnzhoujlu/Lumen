-- Lumen Unlimited: entitlements, device seats and subscription audit.
-- Payment integration is intentionally not wired yet; this migration only
-- defines the durable data model and server-side limit enforcement helpers.

CREATE TABLE IF NOT EXISTS lumen_entitlements (
    owner_id       TEXT        PRIMARY KEY,
    plan           TEXT        NOT NULL DEFAULT 'free' CHECK (plan IN ('free', 'unlimited')),
    source         TEXT        NOT NULL DEFAULT 'free',
    is_lifetime    BOOLEAN     NOT NULL DEFAULT FALSE,
    device_limit   INTEGER     NOT NULL DEFAULT 1 CHECK (device_limit BETWEEN 1 AND 6),
    cloud_retention_days INTEGER NOT NULL DEFAULT 7 CHECK (cloud_retention_days >= 0),
    started_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    expires_at     TIMESTAMPTZ,
    updated_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS lumen_devices (
    owner_id       TEXT        NOT NULL,
    device_id      TEXT        NOT NULL,
    device_name    TEXT        NOT NULL DEFAULT '',
    platform       TEXT        NOT NULL DEFAULT 'ios',
    last_seen_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (owner_id, device_id)
);

CREATE TABLE IF NOT EXISTS lumen_subscription_events (
    id             BIGSERIAL   PRIMARY KEY,
    owner_id       TEXT        NOT NULL,
    event_type     TEXT        NOT NULL,
    plan           TEXT        NOT NULL DEFAULT 'free',
    amount_cents   INTEGER,
    currency       TEXT        NOT NULL DEFAULT 'CNY',
    metadata       JSONB       NOT NULL DEFAULT '{}'::jsonb,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_lumen_devices_owner
    ON lumen_devices (owner_id, last_seen_at DESC);

ALTER TABLE lumen_entitlements ENABLE ROW LEVEL SECURITY;
ALTER TABLE lumen_devices ENABLE ROW LEVEL SECURITY;
ALTER TABLE lumen_subscription_events ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE lumen_entitlements FROM anon, authenticated, public;
REVOKE ALL ON TABLE lumen_devices FROM anon, authenticated, public;
REVOKE ALL ON TABLE lumen_subscription_events FROM anon, authenticated, public;

-- Current public functions are SECURITY DEFINER, so no client write policies
-- are intentional. Only server-side functions mutate entitlements.

CREATE OR REPLACE FUNCTION lumen_my_entitlement()
RETURNS JSONB
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT COALESCE(
        (SELECT jsonb_build_object(
            'plan', plan,
            'source', source,
            'is_lifetime', is_lifetime,
            'device_limit', device_limit,
            'cloud_retention_days', cloud_retention_days,
            'started_at', started_at,
            'expires_at', expires_at
         ) FROM lumen_entitlements WHERE owner_id = auth.uid()),
        jsonb_build_object(
            'plan', 'free',
            'source', 'free',
            'is_lifetime', FALSE,
            'device_limit', 1,
            'cloud_retention_days', 7
        )
    );
$$;

CREATE OR REPLACE FUNCTION lumen_register_device(
    p_device_id TEXT,
    p_device_name TEXT DEFAULT '',
    p_platform TEXT DEFAULT 'ios'
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    uid TEXT := auth.uid();
    v_plan TEXT := 'free';
    v_device_limit INTEGER := 1;
    active_count INTEGER;
BEGIN
    IF uid IS NULL THEN
        RETURN jsonb_build_object('ok', FALSE, 'message', 'not signed in');
    END IF;

    SELECT plan, device_limit
      INTO v_plan, v_device_limit
      FROM lumen_entitlements
     WHERE owner_id = uid;

    IF NOT FOUND THEN
        v_plan := 'free';
        v_device_limit := 1;
    END IF;

    SELECT count(*) INTO active_count
    FROM lumen_devices
    WHERE owner_id = uid
      AND last_seen_at > now() - INTERVAL '30 days';

    IF NOT EXISTS (SELECT 1 FROM lumen_devices WHERE owner_id = uid AND device_id = p_device_id)
       AND active_count >= v_device_limit THEN
        RETURN jsonb_build_object(
            'ok', FALSE,
            'reason', 'device_limit',
            'limit', v_device_limit
        );
    END IF;

    INSERT INTO lumen_devices (owner_id, device_id, device_name, platform, last_seen_at)
    VALUES (uid, p_device_id, coalesce(p_device_name, ''), coalesce(p_platform, 'ios'), now())
    ON CONFLICT (owner_id, device_id) DO UPDATE
    SET device_name = EXCLUDED.device_name,
        platform = EXCLUDED.platform,
        last_seen_at = now();

    RETURN jsonb_build_object(
        'ok', TRUE,
        'plan', v_plan,
        'device_limit', v_device_limit
    );
END;
$$;

-- All accounts that already had data before the public release are treated as
-- lifetime buyers. The app also mirrors this migration locally for test builds.
INSERT INTO lumen_entitlements (
    owner_id, plan, source, is_lifetime, device_limit, cloud_retention_days,
    started_at, updated_at
)
SELECT DISTINCT
    owner_id, 'unlimited', 'existing_user_migration', TRUE, 6, 0, now(), now()
FROM lumen_study_data
WHERE owner_id IS NOT NULL
ON CONFLICT (owner_id) DO UPDATE
SET plan = 'unlimited',
    source = CASE WHEN lumen_entitlements.source = 'free' THEN 'existing_user_migration' ELSE lumen_entitlements.source END,
    is_lifetime = TRUE,
    device_limit = 6,
    cloud_retention_days = 0,
    updated_at = now();

-- Keep new accounts on the free defaults explicitly.
CREATE OR REPLACE FUNCTION lumen_ensure_entitlement()
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    uid TEXT := auth.uid();
BEGIN
    IF uid IS NULL THEN
        RETURN;
    END IF;
    INSERT INTO lumen_entitlements (owner_id, plan, source, is_lifetime, device_limit, cloud_retention_days)
    VALUES (uid, 'free', 'free', FALSE, 1, 7)
    ON CONFLICT (owner_id) DO NOTHING;
END;
$$;
