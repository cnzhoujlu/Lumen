-- Multi-semester support. Existing single-semester rows remain readable via
-- the legacy `start_date` / `total_weeks` columns; new clients also store the
-- complete semester list in `semesters` and the active semester in the legacy
-- columns for older clients.

ALTER TABLE lumen_semester
    ADD COLUMN IF NOT EXISTS name TEXT NOT NULL DEFAULT '我的学期';

ALTER TABLE lumen_semester
    ADD COLUMN IF NOT EXISTS semesters JSONB NOT NULL DEFAULT '[]'::jsonb;
