-- Remove the former CloudBase AI gate and its configuration.
-- The app no longer calls CloudBase AI models. AI runs only through the
-- controlled `lumenAI` proxy, which reads DEEPSEEK_API_KEY from its own
-- server-side environment.
DROP FUNCTION IF EXISTS lumen_ai_gate();
DROP TABLE IF EXISTS lumen_ai_usage;
DROP TABLE IF EXISTS lumen_ai_config;
