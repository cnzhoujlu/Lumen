-- Lumen account sync schema (CloudBase PostgreSQL)
-- Synced: semester, period slots, courses + course slots, assignments, exams,
--          notices, schedules, preferences/devices.
-- Not synced: mistakes, resources (stay device-local).
--
-- Conventions:
--   * every business row carries owner_id = auth.uid() (text) and is guarded by RLS
--   * ids are client-generated text UUIDs so every device can upsert idempotently
--   * deleted_at is a tombstone; clients pull tombstones and delete locally
--   * updated_at is the client timestamp used for last-write-wins merging
--   * device_id records which device produced the last write

GRANT USAGE ON SCHEMA public TO authenticated;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO authenticated;

-- MARK: singleton settings

CREATE TABLE IF NOT EXISTS lumen_semester (
    owner_id     TEXT        PRIMARY KEY DEFAULT auth.uid(),
    start_date   DATE        NOT NULL,
    total_weeks  INTEGER     NOT NULL DEFAULT 18,
    updated_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
    device_id    TEXT        NOT NULL DEFAULT ''
);

CREATE TABLE IF NOT EXISTS lumen_period_slots (
    owner_id     TEXT        NOT NULL DEFAULT auth.uid(),
    slot_index   INTEGER     NOT NULL,
    start_minute INTEGER     NOT NULL,
    end_minute   INTEGER     NOT NULL,
    updated_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
    device_id    TEXT        NOT NULL DEFAULT '',
    PRIMARY KEY (owner_id, slot_index)
);

CREATE TABLE IF NOT EXISTS lumen_preferences (
    owner_id   TEXT        PRIMARY KEY DEFAULT auth.uid(),
    payload    JSONB       NOT NULL DEFAULT '{}'::jsonb,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    device_id  TEXT        NOT NULL DEFAULT ''
);

CREATE TABLE IF NOT EXISTS lumen_devices (
    owner_id     TEXT        NOT NULL DEFAULT auth.uid(),
    device_id    TEXT        NOT NULL,
    platform     TEXT        NOT NULL DEFAULT 'ios',
    provider     TEXT        NOT NULL DEFAULT '',
    last_seen_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (owner_id, device_id)
);

-- MARK: courses

CREATE TABLE IF NOT EXISTS lumen_courses (
    id          TEXT        PRIMARY KEY,
    owner_id    TEXT        NOT NULL DEFAULT auth.uid(),
    name        TEXT        NOT NULL,
    teacher     TEXT        NOT NULL DEFAULT '',
    color_key   TEXT        NOT NULL DEFAULT 'blue',
    color_hex   TEXT        NOT NULL DEFAULT '',
    source      TEXT        NOT NULL DEFAULT 'manual',
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at  TIMESTAMPTZ,
    device_id   TEXT        NOT NULL DEFAULT ''
);

CREATE TABLE IF NOT EXISTS lumen_course_slots (
    id           TEXT        PRIMARY KEY,
    owner_id     TEXT        NOT NULL DEFAULT auth.uid(),
    course_id    TEXT        NOT NULL,
    weekdays     INTEGER[]   NOT NULL DEFAULT '{}',
    start_period INTEGER     NOT NULL,
    end_period   INTEGER     NOT NULL,
    start_week   INTEGER     NOT NULL DEFAULT 1,
    end_week     INTEGER     NOT NULL DEFAULT 16,
    parity       TEXT        NOT NULL DEFAULT 'all',
    room         TEXT        NOT NULL DEFAULT '',
    teacher      TEXT        NOT NULL DEFAULT '',
    updated_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at   TIMESTAMPTZ,
    device_id    TEXT        NOT NULL DEFAULT ''
);

-- MARK: deadlines & notices

CREATE TABLE IF NOT EXISTS lumen_assignments (
    id                       TEXT        PRIMARY KEY,
    owner_id                 TEXT        NOT NULL DEFAULT auth.uid(),
    title                    TEXT        NOT NULL,
    course_name              TEXT        NOT NULL DEFAULT '',
    course_id                TEXT,
    due_date                 DATE        NOT NULL,
    due_minute               INTEGER     NOT NULL DEFAULT 1439,
    due_second               INTEGER     NOT NULL DEFAULT 0,
    notes                    TEXT        NOT NULL DEFAULT '',
    done                     BOOLEAN     NOT NULL DEFAULT FALSE,
    reminder_offsets         INTEGER[],
    source                   TEXT        NOT NULL DEFAULT 'manual',
    external_key             TEXT,
    source_platform          TEXT        NOT NULL DEFAULT '',
    source_package           TEXT        NOT NULL DEFAULT '',
    imported_from_screenshot BOOLEAN     NOT NULL DEFAULT FALSE,
    show_on_home             BOOLEAN     NOT NULL DEFAULT TRUE,
    created_at               TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at               TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at               TIMESTAMPTZ,
    device_id                TEXT        NOT NULL DEFAULT ''
);

CREATE TABLE IF NOT EXISTS lumen_exams (
    id            TEXT        PRIMARY KEY,
    owner_id      TEXT        NOT NULL DEFAULT auth.uid(),
    title         TEXT        NOT NULL,
    course_name   TEXT        NOT NULL DEFAULT '',
    course_id     TEXT,
    exam_date     DATE        NOT NULL,
    start_minute  INTEGER     NOT NULL DEFAULT 540,
    end_minute    INTEGER     NOT NULL DEFAULT 660,
    location      TEXT        NOT NULL DEFAULT '',
    notes         TEXT        NOT NULL DEFAULT '',
    done          BOOLEAN     NOT NULL DEFAULT FALSE,
    open_book     BOOLEAN,
    delivery_mode TEXT        NOT NULL DEFAULT 'offline',
    score_type    TEXT        NOT NULL DEFAULT 'raw',
    score_note    TEXT        NOT NULL DEFAULT '',
    show_on_home  BOOLEAN     NOT NULL DEFAULT TRUE,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at    TIMESTAMPTZ,
    device_id     TEXT        NOT NULL DEFAULT ''
);

CREATE TABLE IF NOT EXISTS lumen_notices (
    id               TEXT        PRIMARY KEY,
    owner_id         TEXT        NOT NULL DEFAULT auth.uid(),
    title            TEXT        NOT NULL,
    summary          TEXT        NOT NULL DEFAULT '',
    is_read          BOOLEAN     NOT NULL DEFAULT FALSE,
    deadline_date    DATE,
    deadline_minute  INTEGER,
    urgency          INTEGER     NOT NULL DEFAULT 1,
    show_on_home     BOOLEAN     NOT NULL DEFAULT TRUE,
    created_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at       TIMESTAMPTZ,
    device_id        TEXT        NOT NULL DEFAULT ''
);

-- MARK: calendar items

CREATE TABLE IF NOT EXISTS lumen_schedules (
    id               TEXT        PRIMARY KEY,
    owner_id         TEXT        NOT NULL DEFAULT auth.uid(),
    title            TEXT        NOT NULL,
    schedule_date    DATE        NOT NULL,
    start_minute     INTEGER     NOT NULL,
    end_minute       INTEGER     NOT NULL,
    location         TEXT        NOT NULL DEFAULT '',
    notes            TEXT        NOT NULL DEFAULT '',
    category         TEXT        NOT NULL DEFAULT 'study',
    tags             TEXT[]      NOT NULL DEFAULT '{}',
    color_hex        TEXT        NOT NULL DEFAULT '',
    image_file_names TEXT[]      NOT NULL DEFAULT '{}',
    link_url         TEXT        NOT NULL DEFAULT '',
    created_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at       TIMESTAMPTZ,
    device_id        TEXT        NOT NULL DEFAULT ''
);

-- MARK: indexes used by pull queries

CREATE INDEX IF NOT EXISTS lumen_courses_owner_updated_idx      ON lumen_courses (owner_id, updated_at);
CREATE INDEX IF NOT EXISTS lumen_course_slots_owner_updated_idx ON lumen_course_slots (owner_id, updated_at);
CREATE INDEX IF NOT EXISTS lumen_assignments_owner_updated_idx  ON lumen_assignments (owner_id, updated_at);
CREATE INDEX IF NOT EXISTS lumen_exams_owner_updated_idx        ON lumen_exams (owner_id, updated_at);
CREATE INDEX IF NOT EXISTS lumen_notices_owner_updated_idx      ON lumen_notices (owner_id, updated_at);
CREATE INDEX IF NOT EXISTS lumen_schedules_owner_updated_idx    ON lumen_schedules (owner_id, updated_at);
CREATE INDEX IF NOT EXISTS lumen_devices_owner_idx              ON lumen_devices (owner_id);

-- MARK: grants + row level security
-- One policy per table: a logged-in user can only read/write rows whose
-- owner_id equals their CloudBase auth uid. Apple and phone accounts are
-- separate users, so Apple-only accounts cannot be reached via phone login.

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
        EXECUTE format('GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE %I TO authenticated', tbl);
        EXECUTE format('ALTER TABLE %I ENABLE ROW LEVEL SECURITY', tbl);
        EXECUTE format('DROP POLICY IF EXISTS %I ON %I', tbl || '_owner_policy', tbl);
        EXECUTE format(
            'CREATE POLICY %I ON %I FOR ALL TO authenticated USING (owner_id = auth.uid()) WITH CHECK (owner_id = auth.uid())',
            tbl || '_owner_policy',
            tbl
        );
    END LOOP;
END $$;
