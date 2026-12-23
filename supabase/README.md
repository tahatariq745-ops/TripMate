# TripMate V8 database

This directory contains the additive Supabase database migration, the Dart RPC contract, and reproducible database tests. It does not contain a service-role key, database password, or OAuth secret.

## Install

Open the Supabase project used by the app, open **SQL Editor**, and execute the entire file `migrations/202612130001_tripmate.sql`. It runs in one transaction. It creates only TripMate's `tm_` tables, functions, policies, indexes and the `tripmate_private` helper schema. It does not replace existing authentication users or unrelated tables. The same migration can be executed again safely.

The migration must run with the database owner's migration/SQL Editor permissions. Do not execute it from Flutter. Flutter calls only the authenticated RPCs through the project's publishable key and the user's session.

After installation, run `select public.tm_load();` only through an authenticated app session, or use the transactional smoke test below. An SQL Editor session without user claims should correctly receive `TM_AUTH_REQUIRED` from `tm_load()`.

## Data model

| Table | Purpose | Read access |
| --- | --- | --- |
| `tm_trips` | Shared trip document, owner and revision | Current trip members |
| `tm_members` | Canonical account UUIDs and owner/member roles | Current trip members |
| `tm_private_data` | Personal expenses and reminders, independently versioned | That user, while still a member |
| `tm_preferences` | Saved destinations, hidden destinations and dark mode | That user |
| `tm_invitations` | In-app invitations with a seven-day expiry | Trip owner or exact invited account email |
| `tm_settlements` | Pending, confirmed and rejected transfer acknowledgements | Current trip members |
| `tm_activity_log` | Server-written shared-trip events | Current trip members |

The shared document preserves the existing Flutter model shape without mixing members' personal spending or reminders into shared JSON. Membership and settlements are normalized because their authorization and financial rules must be enforced independently of a client document.

## Authorization and consistency

- Every RPC requires a real confirmed Supabase account. Account IDs come from `auth.uid()`, not an editable request field.
- The owner creates the trip and may change its settings, invite/remove members or delete it. Other members may change itinerary activities, shared checklist tasks and shared expenses.
- An invite does not give access until the intended signed-in account accepts it. Invitations use a normalized exact email match. There is no email sending from these database functions.
- Every table has row-level security. Direct authenticated `INSERT`, `UPDATE` and `DELETE` privileges are revoked. Validated RPCs perform writes with explicitly checked caller privileges.
- RPCs use `SECURITY DEFINER` only because direct table writes are forbidden. Each function has an empty `search_path`, schema-qualified application references, and restricted execute grants. Helper functions that calculate or mutate data are not callable by the client.
- A trip-scoped transaction lock serializes shared writes, membership changes and settlements. Shared documents, private documents and preferences use independent revision checks. A stale changed document returns `TM_CONFLICT`; it never silently overwrites newer work. Retrying an already-applied identical document returns its saved revision without another write.
- Shared expense amounts and budgets are integers in **paisa**, not floating-point rupees. Split remainders follow the saved participant array order. Amounts, participant uniqueness/membership, IDs, required fields, dates and document sizes are checked on the server.
- Trip start/end fields are Pakistan calendar dates. Activity instants are stored as ISO timestamps and checked against their date in **Asia/Karachi**, because the current destination catalogue is in Pakistan. A future international catalogue must add a destination time-zone field before changing this rule.
- Personal records have a separate table and separate revision. A shared snapshot includes only the current user's personal data. Member display names are limited to 120 characters; member email addresses are not included in the roster.
- Removing a member is blocked when shared expenses, assigned tasks or settlement records still reference them. Deleting a trip cascades its own data and leaves accounts and other trips intact.

## Settlements

A settlement is a bookkeeping acknowledgement; it does not send money.

The debtor can submit a pending transfer. Only its recipient can confirm receipt. The recipient can also directly record money already received. Pending and rejected records do not affect balances. The server checks that the sender is currently a debtor, the recipient is currently a creditor, and the amount does not exceed either outstanding balance. It rechecks those conditions when a pending record is confirmed.

Confirmation captures `expense_ids`, the current set of shared expense IDs. Those exact records can no longer be changed or removed, so a confirmed payment cannot be made inconsistent by rewriting the expense history. New expenses can still be added; they remain editable until a later confirmation includes them. Confirmed transfer records are immutable. A sender or receiver can reject/cancel a pending record.

## Realtime and privacy

The migration adds `tm_trips`, `tm_invitations`, `tm_settlements` and `tm_activity_log` to the standard `supabase_realtime` publication when it exists. INSERT/UPDATE delivery follows their read policies. Changes trigger a fresh authorized snapshot; the client does not trust a realtime payload as its database state.

Supabase does not apply RLS filtering to Postgres Changes DELETE events. For that reason, tables whose primary keys contain account IDs (`tm_members`, `tm_private_data`, `tm_preferences`) are deliberately excluded from this publication. Their changes and revoked access are picked up by the app's periodic pull. A DELETE event on a published table may carry its opaque ID; the published tables' default replica identities do not include private documents or account identifiers in a deletion payload. The app also works through pull synchronization if realtime is unavailable.

## Limits and deployment boundaries

One shared/private JSON document is limited to 500 KB. A trip supports up to 30 members, 1,000 activities, 1,000 tasks and 1,000 shared expenses. Private records support 1,000 expenses and 500 reminders. Trip duration is at most 365 days. Preferences have a 20 KB cap. These are explicit application limits, not a claim that a device can render all records at once without additional pagination.

The app requests the latest 50 activity entries per trip. It does not store passwords, tokens, private expense details or private reminder contents in that log. Supabase's own Auth/API/database logs remain in its dashboard. No log export, centralized crash reporting, payment processing or bulk email service is added here.

Local SQL tests do not prove hosted Realtime delivery, SMTP delivery, OAuth settings, multi-connection throughput or behavior on every Supabase extension version. Those are deployment checks. No hosted database change should be reported as applied until its actual execution succeeds.

## Run local database tests

The tests use a pinned PGlite build of PostgreSQL in memory; they do not connect to Supabase or any hosted database. Node.js and npm are required for this optional developer test only, not for Flutter.

```sh
cd supabase/tests
npm ci
npm test
```

`run_local.mjs` creates a minimal local `auth.users` fixture table and JWT-claim helper, applies the migration twice, and tests real SQL privileges, RLS, RPC validation and arithmetic. Fixtures are rolled back. The checks include owner/member/outsider isolation, denied direct writes, stale revisions, exact retries, private data isolation, invitation permissions, deterministic paisa splits, recipient-only confirmations, overpayment rejection, locked settled expenses and safe cascade deletion.

For post-install verification, `tests/hosted_smoke.sql` is a portable SQL script for the Supabase SQL Editor. Execute the **whole file** as the database owner. It uses unique synthetic account IDs, sends no email, exercises authenticated/anonymous privileges, and rolls back all fixtures and temporary helpers. Its checks were also executed against the local runtime. Local verification passed **29 database test groups plus 27 portable smoke assertions**. The separate Flutter repository test file covers four account-switch/error-mapping cases.

The migration is written using PostgreSQL features supported by Supabase's current PostgreSQL installations. The local verification runtime reports **PGlite 0.6.3 / PostgreSQL 19.0**; that is not a claim about the hosted project's PostgreSQL version.

## Primary references

- [Supabase row-level security](https://supabase.com/docs/guides/database/postgres/row-level-security)
- [Supabase database functions, search paths and execute grants](https://supabase.com/docs/guides/database/functions)
- [Supabase Postgres Changes and DELETE limitations](https://supabase.com/docs/guides/realtime/postgres-changes)
- [Supabase managing user data](https://supabase.com/docs/guides/auth/managing-user-data)
- [PGlite project](https://github.com/electric-sql/pglite)
