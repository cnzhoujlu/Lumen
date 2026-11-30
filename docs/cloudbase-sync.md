# CloudBase PostgreSQL sync

This directory is the source of truth for the account-sync schema. Migrations
must stay under `cloudbase/migrations/` so both the CloudBase CLI and MCP use the
same history.

## What syncs

| Table | Local model | Synced |
| --- | --- | --- |
| `lumen_semester` | `Semester` | yes |
| `lumen_period_slots` | `PeriodSlot` | yes |
| `lumen_courses` | `Course` | yes |
| `lumen_course_slots` | `CourseSlot` | yes |
| `lumen_assignments` | `Assignment` | yes |
| `lumen_exams` | `Exam` | yes |
| `lumen_notices` | `Notice` | yes |
| `lumen_schedules` | `ScheduleItem` | yes |
| `lumen_preferences` | `AppPreferences` (JSONB) | yes |
| `lumen_devices` | device presence | yes |
| — | `Mistake`, `StudyResource` | **no, device-local** |

## Multi-device rules

- Every row is owned by `owner_id = auth.uid()` and guarded by RLS. One
  CloudBase user can be signed in on any number of devices at once; there is no
  single-session restriction.
- Phone login creates/uses one CloudBase user per phone number, so any number of
  phones, iPads or other devices can share it.
- Apple login uses Apple's stable user identifier, so multiple Apple devices
  signed into the same Apple Account share the same CloudBase user. A pure Apple
  account has no phone number and therefore cannot be reached through phone
  login; a phone account is the cross-platform path.
- `device_id` records which device produced the latest write, for diagnostics
  and "last active device" UI.

## Conflict handling

- `updated_at` is the client timestamp used for last-write-wins per row.
- Deletes are soft (`deleted_at`) on the server; the app hard-deletes locally
  and records the id in `lumen_tombstones` (local `SyncTombstones` queue). The
  next sync pushes the tombstone; other devices pull it and delete their copy.
- IDs are client-generated UUIDs, so an upsert from any device is idempotent.
- One account per installation: local rows are never pushed into a different
  CloudBase user. Signing out and back in as the same user keeps syncing.

## Client implementation

`Lumen/Features/Sync/CloudSyncService.swift`:

1. Pulls every `lumen_*` table with the current access token.
2. Applies rows whose `updated_at` is newer than the local row.
3. Deletes local rows listed in `lumen_tombstones`.
4. Upserts the merged local snapshot and the pending tombstones.
5. Registers the device in `lumen_devices`.

Triggered on app launch/foreground and right after sign-in. Mistakes and
resources are intentionally absent.

## Apply

```bash
tcb login
# This environment is shared with another app, so fetch the remote history
# before the first migration on a fresh clone.
tcb db pg migration fetch -e kronoszhou-mobile-d1dfj9f083db8d
tcb db pg migration list  -e kronoszhou-mobile-d1dfj9f083db8d
tcb db pg migration up    -e kronoszhou-mobile-d1dfj9f083db8d --dry-run
tcb db pg migration up    -e kronoszhou-mobile-d1dfj9f083db8d
```

Only the `lumen_*` migrations live in this repository; the unrelated
`20261102*` history belongs to the other app sharing the environment. Fetch it
locally when needed, but do not commit it here.

After applying, verify with:

```sql
SELECT table_name FROM information_schema.tables
WHERE table_schema = 'public' AND table_name LIKE 'lumen_%'
ORDER BY table_name;
```
