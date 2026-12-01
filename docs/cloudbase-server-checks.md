# CloudBase server-side checks

All sensitive decisions run in PostgreSQL `SECURITY DEFINER` functions inside
CloudBase. The client only calls the RPC and renders the result; it never holds
the preview passcode, device limits, or the word list.

## Functions

| RPC | Purpose | Audit action |
| --- | --- | --- |
| `lumen_dev_auth(p_password)` | account permission + salted-hash passcode check | `dev_auth` |
| `lumen_device_gate(device, platform, provider)` | atomically enforces max 3 devices | `device_gate` |
| `lumen_device_remove(device)` | removes a device for the current account | `device_remove` |
| `lumen_validate_username(username)` | length + banned/reserved word check | `username_check` |

`lumen_developer_permissions`, `lumen_audit_log` and `lumen_banned_words` have
RLS enabled with no client policies, so the authenticated role cannot read or
write them directly. Only the functions above can.

`lumen_devices` is read-only for clients (`SELECT` only). Registration and
removal must go through the functions, otherwise the three-device rule could be
bypassed with a direct REST call.

## Sensitive word source and updates

- No runtime fetch of external links or word lists.
- The table stores `source`, `license`, `reviewed_by` and `added_at` per word.
- Candidate open-source source to review before import: `houbb/sensitive-word`
  (Apache-2.0). Confirm the LICENSE and the exact snapshot with a human reviewer;
  do not import an unreviewed snapshot.
- Import is an offline backend task: pull the licensed snapshot, record the
  commit/tag and license in the import record, have a reviewer sign off, then
  insert through a service-role job.
- Every insert/update/delete on `lumen_banned_words` fires
  `lumen_banned_words_audit`, writing `banned_word_change` to
  `lumen_audit_log`.
- The app ships no words and no list; it only calls `lumen_validate_username`.

## Developer preview access

The preview passcode is stored only as a salted hash in
`lumen_developer_permissions`; the repository and the app contain no passcode.
The Settings entry always asks for the passcode and calls `lumen_dev_auth`.
Accounts without a permission row are denied even with a valid passcode.
