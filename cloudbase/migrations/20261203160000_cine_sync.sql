-- Opt-in Cinelife cloud backup. Poster file names are never stored here.
ALTER TABLE lumen_study_data
    ADD COLUMN IF NOT EXISTS cine JSONB NOT NULL DEFAULT '[]'::jsonb;
