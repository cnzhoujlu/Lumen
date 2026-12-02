-- Server-side gate for the future CloudBase aggregated AI service.
-- Disabled by default; only the designated developer account may enable it.
CREATE TABLE IF NOT EXISTS lumen_ai_config (
    id           TEXT        PRIMARY KEY DEFAULT 'default',
    enabled      BOOLEAN     NOT NULL DEFAULT FALSE,
    text_model   TEXT        NOT NULL DEFAULT 'deepseek-v4-flash',
    vision_model TEXT        NOT NULL DEFAULT 'glm-4.1v-flash',
    updated_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);

INSERT INTO lumen_ai_config (id, enabled)
VALUES ('default', FALSE)
ON CONFLICT (id) DO NOTHING;

CREATE TABLE IF NOT EXISTS lumen_ai_usage (
    id         BIGSERIAL   PRIMARY KEY,
    owner_id   TEXT        NOT NULL,
    model      TEXT        NOT NULL,
    action     TEXT        NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE lumen_ai_config ENABLE ROW LEVEL SECURITY;
ALTER TABLE lumen_ai_usage ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE lumen_ai_config FROM anon, authenticated, public;
REVOKE ALL ON TABLE lumen_ai_usage FROM anon, authenticated, public;
REVOKE ALL ON SEQUENCE lumen_ai_usage_id_seq FROM anon, authenticated, public;

CREATE OR REPLACE FUNCTION lumen_ai_gate()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    uid TEXT := auth.uid();
    cfg RECORD;
    allowed BOOLEAN := FALSE;
BEGIN
    SELECT enabled, text_model, vision_model INTO cfg
    FROM lumen_ai_config WHERE id = 'default';

    allowed := uid = '2127411672170631168' AND coalesce(cfg.enabled, FALSE);

    RETURN jsonb_build_object(
        'allowed', allowed,
        'status', CASE WHEN allowed THEN 'ready' ELSE '云端AI识别正在构建' END,
        'text_model', cfg.text_model,
        'vision_model', cfg.vision_model
    );
END;
$$;

REVOKE ALL ON FUNCTION lumen_ai_gate() FROM public;
GRANT EXECUTE ON FUNCTION lumen_ai_gate() TO authenticated;
