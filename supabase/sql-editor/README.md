# ConnectBook SQL Editor bundle

`connectbook_test_project.sql` is a one-time, ordered bundle of the eight local
migrations in `supabase/migrations/`. It is prepared for the isolated test
project only. It has not been run against any database. The SQL cannot verify
which project is selected in Studio.

## Safety checks

The script starts a transaction and aborts unless the target is effectively a
fresh Supabase project. Its preflight rejects:

- Any existing table, view, or other relation in `public`
- Any of the four bucket IDs configured by migration 003
- Existing storage policies, Auth triggers, or ConnectBook functions that the
  migrations would create or replace
- Any of these migration versions already recorded in
  `supabase_migrations.schema_migrations`

These guards are intentionally conservative. If one fails, do not remove the
guard or rerun against a populated project; inspect the target schema and
migration history first. The script is single-use. If execution reports an
error, inspect the SQL Editor result before trying again.

The migrations create schema objects, RLS policies, functions, and triggers.
They also configure four storage buckets and insert baseline marketplace
categories and subscription plans. The preflight prevents those bucket and
catalog writes from overwriting existing project configuration. Existing
Auth users are preserved and receive profile/member-role rows through the
idempotent backfill in migration 007; no Auth users, test users, or
administrator accounts are created. Migration 008 adds reason-required
moderation RPCs and enforces the participant workflow without modifying
existing rows.

## SQL Editor usage

1. In Supabase Studio, verify the dashboard URL identifies the separately
   confirmed, non-production test project. Never rely on this file to detect
   the selected project.
2. Open `connectbook_test_project.sql` in the SQL Editor and execute it once.
   The file is the prepared script; there is no need to reconstruct or copy
   the migration statements individually.
3. Review the final verification result. If the script errors, stop and inspect
   the reported error; do not remove safeguards to force it through.

Applying SQL through Studio does not mark the versions as applied in the
Supabase CLI migration history. Do not run `supabase db push` afterward until
all eight versions have been reconciled using the official migration-repair
workflow and the remote schema has been verified.

## Review findings and limits

- None of the eight source migrations contains `DROP TABLE`, `TRUNCATE`, or
  `DELETE FROM`. `DROP` statements are limited to named triggers or policies
  with `IF EXISTS`.
- This bundle is not a production-readiness certification. Migration 007
  protects server-managed fields; migration 008 restricts direct moderator
  writes and adds role-checked, audited workflow and verification operations.
- The final migration grants table access explicitly and keeps RLS as the
  authorization boundary. Verify actual table privileges as well as policies
  before enabling the dashboard.
- The pgTAP suite under `supabase/tests/` creates disposable local fixtures;
  its 38 assertions passed on the disposable local stack. Obtain approval
  before future fixture runs and never run it on a hosted project.
- The bundle does not repair schema differences, overwrite existing profile or
  role rows, add test identities, bootstrap an administrator, or verify
  anon/member/moderator/admin behavior.
