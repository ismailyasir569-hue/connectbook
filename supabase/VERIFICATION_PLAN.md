# ConnectBook PostgreSQL and Supabase verification plan

## Status and scope

Local verification status: all eight migrations replayed successfully on the
disposable local Supabase stack; public-schema lint passed; and the focused
authorization pgTAP suite passed all 38 assertions. Fixture rollback was
verified. No hosted or production database was linked or modified. This is not
a full authorization-matrix or publish-readiness certification. The six
original migrations
(`202611230001`–`202611230006`) and additive migrations
`202611300001_social_security_hardening.sql` and
`202612010001_authorization_hardening.sql` and
`202612030001_account_deletion.sql` are in scope.

Use two isolated stages:

1. A local Supabase stack, which provides PostgreSQL plus the Auth, Storage,
   roles, and Realtime objects these migrations depend on.
2. A dedicated hosted Supabase test project for validating hosted-project
   behavior after the local stage passes.

A plain PostgreSQL instance alone is not an adequate integration target: these
migrations reference Supabase schemas and roles.

## Ways to apply the migrations

These are different delivery mechanisms; they are not interchangeable:

| Route | What it does | Fit for ConnectBook |
| --- | --- | --- |
| Supabase CLI (`supabase db push`) | Applies pending, versioned migration files and records migration history. | Preferred after local and hosted-test verification. Confirm the linked ref and review `db push --dry-run` first. |
| CI/CD using Supabase CLI | Runs the same tracked CLI migration process from a protected deployment workflow. | Suitable after the test deployment is proven; protect project/database credentials as CI secrets and gate production on approval. |
| Supabase Studio SQL Editor | Executes SQL directly. The prepared `connectbook_test_project.sql` bundle wraps all eight files in order. | Test-only and fresh-project-only: its preflight rejects existing public relations, matching buckets, conflicting objects, or migration history. It does not record CLI migration versions. |
| Direct PostgreSQL client or GUI (for example `psql`, pgAdmin, or DBeaver) | Runs SQL statements against a database connection. | Technically possible, but not recommended here: it bypasses normal CLI migration tracking and the SQL Editor bundle's safeguards. If used in an isolated test, apply the files in order, stop on the first error, and reconcile history before using the CLI. |
| Local Supabase stack | Replays migrations into a disposable local PostgreSQL/Auth/Storage environment. | Verification only; it does not apply anything to the hosted ConnectBook project. |

`supabase migration repair` is not an application route: it changes recorded
migration history but does not execute the schema changes. `db diff` generates
migration SQL; it does not apply these migration files. Studio's SQL Editor is
the manual SQL route, not a separately tracked deployment mechanism.

## Safety gates

- Never link to or run SQL against the production ConnectBook project.
- Before any hosted test, verify the project ref, project name, and
  non-production status in Supabase Dashboard. Do not use the previously
  provided live ConnectBook project for this test; enter only a confirmed
  non-production project ref.
- The local `project_id` value `connectbook` in `config.jsonc` is not a remote
  project ref. Show and confirm the hosted test ref before linking or applying.
- Take a snapshot of the test project and verify its migration history and
  schema before applying anything. Do not use `db reset` on a linked/hosted
  database.
- Do not create test identities or an administrator account without explicit
  approval. Use disposable, approved test identities; keep service-role
  credentials out of Flutter and client tools.
- The SQL Editor bundle is one-time and fresh-project-only. Its checks cannot
  identify the currently selected Supabase project; verify the Dashboard ref
  yourself. The bundle does not record CLI migration history, so do not later
  `db push` until versions have been reconciled.

## Prerequisites to resolve

- The local config sets PostgreSQL major version 17; confirm the local test
  stack and hosted test project versions are compatible.
- `config.jsonc` enables seeding and points to `./seed.sql`, but
  `supabase/seed.sql` is absent. Before a local reset, either disable seeding
  for that test run or prepare and review an approved seed file. Do not use
  this as a reason to insert unapproved test data.
- The migrations require Supabase Auth (`auth.users`, `auth.uid()`,
  `auth.role()`), Storage (`storage.objects`, `storage.buckets`,
  `storage.foldername`), roles such as `anon` and `authenticated`, `pgcrypto`,
  and the `supabase_realtime` publication.

## Stage 1: local PostgreSQL/Supabase verification

Use the Supabase CLI local stack and Docker, with no remote link. Confirm
`supabase status` reports local endpoints before running database commands.
After resolving the seed setting, replay the migrations from an empty local
database and lint the resulting schema:

```sh
supabase start
supabase db reset
supabase migration list --local
supabase db lint --local
```

Run `supabase db reset` only against this disposable local stack; it recreates
that local database. Do not add `--linked`. A reset/replay failure is a failed
local verification: retain the error and fix the source or dependency before
proceeding. Do not treat successful Dart tests as SQL validation.

### Verify schema objects

After replay, run read-only catalog checks and compare their output with the
ordered migrations:

- Confirm all 37 expected ConnectBook tables exist in `public`, then review
  their RLS flags:

  ```sql
  select c.relname, c.relrowsecurity, c.relforcerowsecurity
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind in ('r', 'p')
  order by c.relname;
  ```

- Inspect foreign keys and their `ON DELETE` behavior:

  ```sql
  select conrelid::regclass as table_name,
         conname,
         pg_get_constraintdef(oid) as definition
  from pg_constraint
  where contype = 'f' and connamespace = 'public'::regnamespace
  order by 1, 2;
  ```

- Inspect public/Auth triggers, trigger functions, function owners, and
  `SECURITY DEFINER` settings. Confirm fixed search paths:

  ```sql
  select event_object_schema, event_object_table, trigger_name,
         action_timing, event_manipulation, action_statement
  from information_schema.triggers
  where event_object_schema in ('public', 'auth')
  order by 1, 2, 3;

  select n.nspname, p.proname, pg_get_userbyid(p.proowner) as owner,
         p.prosecdef, p.proconfig
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
  order by p.proname;
  ```

- Inspect policy command, target roles, `USING`, and `WITH CHECK` expressions;
  confirm the Realtime publication includes `public.messages`:

  ```sql
  select schemaname, tablename, policyname, roles, cmd, qual, with_check
  from pg_policies
  where schemaname in ('public', 'storage')
  order by 1, 2, 3;

  select pubname, schemaname, tablename
  from pg_publication_tables
  where pubname = 'supabase_realtime'
  order by 2, 3;
  ```

- Inspect table grants and function execution privileges for `anon`,
  `authenticated`, and `service_role`. RLS does not grant SQL privileges;
  verify both layers:

  ```sql
  select grantee, table_name, privilege_type
  from information_schema.role_table_grants
  where table_schema = 'public'
    and grantee in ('anon', 'authenticated', 'service_role')
  order by 1, 2, 3;

  select p.proname,
         has_function_privilege('anon', p.oid, 'EXECUTE') as anon_can_execute,
         has_function_privilege('authenticated', p.oid, 'EXECUTE')
           as authenticated_can_execute
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
  order by p.proname;
  ```

- Confirm generated migration history is exactly versions 001–006 followed by
  007 and 008, with no duplicate or skipped version.

These are schema checks, not a substitute for requests made as each role.

### Verify row-level behavior

The focused suite in `supabase/tests/authorization_hardening.test.sql` covers
moderator write restrictions, role assignment denial, participant workflow
transitions, reason-required moderation RPCs, and verification-document delete
authorization. Its 38 assertions passed on the local Supabase stack; disposable
Auth users and role fixtures are created in a transaction and rolled back.
Never run it against a hosted project. Obtain approval before future runs that
create fixtures. Additional tests should cover:

- Anonymous reads of public content and denial of private data and writes.
- A member reading/updating their own permitted rows, and a non-owner being
  denied those operations.
- Follow requests for public/restricted profiles, recipient acceptance,
  self-follow rejection, and block behavior.
- Chat creation, participant-only reads, blocked direct messaging, and message
  insertion as the authenticated sender.
- Members being unable to change moderation, approval, role, subscription,
  order, or verification state.
- Moderator access to intended moderation actions, and denial of role changes.
- Administrator role assignment, including rejection of removing the final
  administrator.
- Verification-document Storage access and representative owner/admin cases.

For each mutation test, assert both the expected result and the expected
denial. Keep any fixture creation in the disposable local database; obtain
approval before creating hosted test identities or assigning hosted roles.

## Stage 2: hosted Supabase test project

Only after local replay, lint, and tests pass:

1. Re-confirm and display the exact dedicated test project ref; verify it is
   not production and inspect its existing data/schema.
2. Review a backup/snapshot and migration-history listing.
3. If using the CLI, link only the confirmed test ref, inspect
   `supabase migration list`, then run `supabase db push --dry-run` and review
   the complete target plan before any application.
4. Apply only after explicit approval and only to that test project. Re-run
   catalog and role-matrix checks there.
5. If using the SQL Editor bundle instead, confirm the selected project ref
   first. Its preflight requires no existing public relations, conflicting
   ConnectBook objects, matching buckets, or prior migration records. Existing
   Auth users are allowed; migration 007 inserts only missing profiles and
   member-role rows. No admin is created.
6. If SQL Editor is used, do not mix it with `db push` until migration history
   is reconciled and the schema verified.

## Review items to test explicitly

- Migration 008 narrows direct moderator writes and adds audited RPCs for
  verification decisions, collaboration cancellation, and deliverable
  rejection. Confirm the tested runtime behavior matches the role matrix.
- Several foreign keys use `ON DELETE CASCADE`. Verify the resulting deletion
  behavior with disposable local fixtures before relying on it.
- The migrations contain bucket/catalog upserts. The SQL Editor preflight
  blocks matching existing bucket configuration and any public relations, but
  direct CLI application does not use that SQL Editor preflight.

## What remains unverified

Until the plan is executed, PostgreSQL parsing/execution, actual table/FK/
trigger creation, Supabase function ownership and grants, runtime RLS behavior,
Realtime behavior, hosted-project migration history, and the candidate test
project's non-production status remain unverified. No migration should be
described as tested or passed before those checks complete.
