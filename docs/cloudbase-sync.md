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
- Deletes are soft (`deleted_at`); clients pull tombstones and remove the local
  row. Nothing is hard-deleted by the app.
- IDs are client-generated UUIDs, so an upsert from any device is idempotent.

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
