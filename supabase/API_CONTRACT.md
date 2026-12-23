# TripMate V8 RPC contract, schema version 1

The Dart adapter is `lib/data/cloud_repository.dart`. All RPCs are in `public`, require the current authenticated user's access token, and return safe application failures through `CloudFailure`.

The app's local `me` identity is a UI convenience. Every database document uses canonical Supabase account UUIDs. Never send `me`, a display name or an email as an expense participant or task assignee.

## RPCs

| Function | Parameters | Result |
| --- | --- | --- |
| `tm_load` | None | Complete authorized snapshot described below |
| `tm_save_trip` | `p_id text`, `p_document jsonb`, `p_expected_revision bigint` | `{revision, updated_at}` |
| `tm_save_private` | `p_trip_id text`, `p_document jsonb`, `p_expected_revision bigint` | `{revision, updated_at}` |
| `tm_save_preferences` | `p_document jsonb`, `p_expected_revision bigint` | `{revision, updated_at}` |
| `tm_delete_trip` | `p_id text`, `p_expected_revision bigint` | Void; owner only |
| `tm_invite_member` | `p_trip_id text`, `p_email text` | `{id, trip_id, email, status, expires_at}` |
| `tm_accept_invite` | `p_invite_id uuid` | `{trip_id}` |
| `tm_decline_invite` | `p_invite_id uuid` | Void; recipient only |
| `tm_revoke_invite` | `p_invite_id uuid` | Void; trip owner only |
| `tm_remove_member` | `p_trip_id text`, `p_user_id uuid` | Void; owner only, guarded references |
| `tm_record_settlement` | `p_trip_id text`, `p_id text`, `p_from_user_id uuid`, `p_to_user_id uuid`, `p_amount bigint`, `p_notes text = ''` | Settlement object |
| `tm_confirm_settlement` | `p_settlement_id text` | Void; recipient only |
| `tm_reject_settlement` | `p_settlement_id text` | Void; sender or recipient |

`p_expected_revision = 0` means create when missing. A save of the current identical document is an idempotent success even if its nonnegative expected revision is stale. A changed stale document conflicts. Invalid or negative revisions are rejected. Do not automatically replace a local conflict with a server revision and force the write; the user must choose which work to keep.

## Snapshot

```json
{
  "schema_version": 1,
  "server_time": "ISO timestamp",
  "trips": [{
    "id": "client-generated-text-id",
    "owner_id": "UUID",
    "my_role": "owner",
    "revision": 1,
    "document": {},
    "updated_at": "ISO timestamp",
    "members": [{"user_id":"UUID","name":"Display name","role":"owner"}],
    "private_document": {"expenses":[],"reminders":[]},
    "private_revision": 0,
    "settlements": [],
    "invitations": [],
    "activity": []
  }],
  "preferences": {
    "document": {"favorites":[],"hiddenDestinations":[],"darkMode":false},
    "revision":0
  },
  "invitations": []
}
```

Trip invitations are pending invitations visible only to its owner. Top-level invitations are pending, unexpired invitations addressed to the current user's confirmed email. Top-level invitation fields are `id, trip_id, trip_title, invited_by, inviter_name, status, created_at, expires_at`.

Settlement fields are `id, trip_id, from_user_id, to_user_id, amount, status, notes, expense_ids, created_by, confirmed_by, created_at, confirmed_at`. Amount is integer paisa. `status` is `pending`, `confirmed` or `rejected`. `expense_ids` is empty while pending; on confirmation it captures the shared expense records that are now locked. Confirmed records alone change balances.

Activity entries contain `id, actor_id, event, metadata, created_at`. They are newest first, limited to 50. Event identifiers include `trip_created`, `trip_updated`, `member_invited`, `member_joined`, `member_removed`, `settlement_requested`, `settlement_confirmed` and `settlement_rejected`. Metadata contains only the relevant record ID. Private writes do not create shared events.

## Documents

Shared trip exact keys:

```text
id, title, destination, start, end, budget, group, purpose,
activities, tasks, expenses
```

- Destination: `name, region, category, asset, lat, lng, description` plus optional `photo, credit`.
- `start` and `end`: `YYYY-MM-DD` calendar dates. `budget`: integer paisa. `group`: boolean.
- Activity: `id, title, date, place, notes, done`. `date` is an ISO timestamp; current catalogue day validation uses Asia/Karachi.
- Task: `id, title, assignee, done`. Assignee is a current member UUID.
- Expense: `id, title, category, amount, payer, participants, date, personal`. Amount is positive integer paisa. Payer and each unique participant must be current members. Preserve participant order. `personal` must be false.

Private document exact keys are `expenses, reminders`.

- Private expenses have the same shape, with `personal: true`, the current user's UUID as payer and `[currentUserUuid]` as participants.
- Reminder: `id, title, kind, when, location, radius, activityId, minutesBefore, done`. `kind` is `dateTime`, `location` or `activity`. `when` and `location` may be null. `activityId` may be absent/null; a new activity reminder must reference an existing shared activity. If that activity is later removed, the same saved reminder may remain so unrelated private saves continue to work. Its notification is skipped and the UI offers deletion or reselection. `radius` is an integer from 50 through 100000 metres. `minutesBefore` is an integer from 0 through 10080. Location reminders require a destination object; date/time reminders require an ISO timestamp.

Preference exact keys: `favorites, hiddenDestinations, darkMode`.

## Error codes consumed by the UI

`auth_required`, `account_changed`, `network`, `setup_required`, `conflict`, `not_member`, `owner_required`, `member_has_records`, `balance_changed`, `settled_expense_locked`, `recipient_required`, `party_required`, `invitation_expired`, `already_member`, `member_limit`, `group_required`, `validation`, `permission`, `server`, `invalid_response`.

The adapter does not display raw SQL errors or server responses. A network timeout does not prove the server rejected a write. Retry with the same record ID and document so the idempotency checks can resolve that uncertainty safely.
