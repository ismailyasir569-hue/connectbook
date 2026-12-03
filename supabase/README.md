# ConnectBook Supabase migrations

These ordered migrations provide the Supabase schema used by ConnectBook.
Firebase remains a separate backend; applying these files does not migrate or
delete Firestore data.

## Migration order

| Version | File | Purpose |
| --- | --- | --- |
| `202611230001` | `migrations/202611230001_core_identity.sql` | Profiles, member roles, reports, blocking, and auth-user profile creation |
| `202611230002` | `migrations/202611230002_social_and_monetization.sql` | Posts, comments, likes, follows, chats, messages, subscriptions, and business domains |
| `202611230003` | `migrations/202611230003_rls_and_storage.sql` | Initial RLS policies, storage buckets, and protected post/profile fields |
| `202611230004` | `migrations/202611230004_triggers_indexes.sql` | Server-side counters, order events, baseline catalog rows, and indexes |
| `202611230005` | `migrations/202611230005_security_hardening.sql` | Chat policy recursion, follower visibility, and campaign/event policy fixes |
| `202611230006` | `migrations/202611230006_admin_dashboard.sql` | Admin dashboard RPCs and role/report/post moderation |
| `202611300001` | `migrations/202611300001_social_security_hardening.sql` | Final RLS/grants, server-managed state protection, safe follow and direct-chat RPCs, and Realtime |
| `202612010001` | `migrations/202612010001_authorization_hardening.sql` | Owner-only direct moderation writes, guarded collaboration/deliverable transitions, and audited moderator RPCs |
| `202612030001` | `migrations/202612030001_account_deletion.sql` | Account-deletion request audit records and RLS |

Migrations 007 through 009 are additive: they do not create duplicate tables.
They replace named policies from earlier migrations so each table/action has
one final ConnectBook policy. Do not edit an already-applied migration; add a
later version for future schema changes.

Migration 001 also places the `roles` table before the helper that reads it.
This fixes clean-install dependency ordering without changing the resulting
schema for projects where version 001 is already recorded; do not reapply or
repair that version on an existing project.

See the [PostgreSQL and Supabase verification plan](./VERIFICATION_PLAN.md)
for isolated local and hosted-test validation steps. The focused pgTAP suite
is in `tests/authorization_hardening.test.sql`; it creates disposable Auth
users and roles inside a transaction, then rolls them back. Do not execute it
against a hosted project or without approval to create test fixtures.
It has passed all 38 assertions on the disposable local Supabase stack. Local
migration replay and public-schema lint also passed; hosted role-matrix and
storage verification remain outstanding.

## Apply to a dedicated test project

First select and verify a dedicated non-production project. Confirm its project
ref, name, and isolation from production before linking or applying anything.

### Supabase CLI

```sh
npx supabase login
npx supabase link --project-ref <confirmed-non-production-project-ref>
npx supabase migration list
npx supabase db push --dry-run
```

Review the listed target and pending versions before applying. Then run:

```sh
npx supabase db push
```

Do not run `db reset` against a project containing data. Never put database
passwords, access tokens, or service-role keys in Flutter source or commit them
to the repository.

### Supabase SQL Editor

For a fresh, isolated test project only, open and execute
[`sql-editor/connectbook_test_project.sql`](./sql-editor/connectbook_test_project.sql)
once. It includes the migration files in order and has a transaction plus
fail-closed preflight checks. It aborts if it finds existing `public`
relations, target storage buckets/policies, migration records, or conflicting
functions and triggers. Existing Auth users are allowed and receive only
missing profile/member-role rows. The bundle includes all nine migrations
through `202612030001`. Do not remove those checks to force execution.

The SQL Editor route does not record versions in the Supabase CLI migration
history. Reconcile all nine versions with the CLI migration-repair workflow
before a later `db push`; otherwise the CLI may try to apply them again.

Migration 004 inserts baseline catalog data (eight marketplace categories and
two subscription plans). Migration 003 configures four storage buckets.
Migration 007 backfills existing Auth users into missing profile/member-role
rows using `ON CONFLICT DO NOTHING`; it does not change `auth.users`, create
test identities, or grant an administrator role. Migration 008 narrows direct
moderator writes and installs audited workflow RPCs without changing existing
rows. The SQL Editor bundle
preflight allows existing Auth users but rejects existing public-schema
relations, matching storage configuration, conflicting ConnectBook
functions/triggers, and applied migration history.

## Flutter integration

The app's Supabase Auth/profile/social/messaging repositories use:

- `profiles`, `roles`, and `follows`
- `chats`, `chat_participants`, and `messages`
- `get_or_create_direct_chat`, `follow_user`, and
  `accept_follow_request` for server-validated operations
- `transition_collaboration_request` and `transition_campaign_deliverable`
  for participant-authorized workflow changes
- `moderate_collaboration_request`, `moderate_campaign_deliverable`, and
  `moderate_verification_application` for reason-required moderator/admin
  operations

`messages` is added to the `supabase_realtime` publication for the app's message
stream. The migration grants API table privileges explicitly; RLS remains the
authorization boundary. Do not use a service-role key in the Flutter app.

Profiles for existing Auth users are backfilled as members without replacing
existing profile or role rows. New Supabase signups receive a profile and member
role from the Auth trigger.

## Security verification

RLS is enabled on every ConnectBook table. Before enabling the app against a
test project, verify:

- Anonymous users can read only explicitly public profiles, posts, media,
  comments, likes, active plans, and active marketplace/business listings.
- Members can update only their own editable profile fields, create posts and
  comments as themselves, and cannot set moderation or approval fields.
- Moderators cannot directly update other users' profiles, posts, comments,
  reports, verification decisions, collaboration statuses, or deliverable
  statuses. Moderation changes use role-checked RPCs.
- Follow status is selected by `follow_user`; public profiles are followed
  immediately, while restricted profiles create pending requests. Only the
  recipient can accept a request.
- Chat creation is atomic through `get_or_create_direct_chat`; only chat
  participants can read chat metadata/messages, and blocks prevent new direct
  messages.
- Moderators can use authorized post/report/comment moderation RPCs but cannot
  assign roles. Only an administrator can use `admin_set_user_role`.
- Creators accept/decline pending collaboration invitations and submit or
  resubmit deliverables. Either participant may cancel pending/accepted
  collaborations; only the brand owner completes an accepted collaboration or
  reviews a submitted deliverable. Moderators/admins may cancel eligible
  collaborations or reject submitted deliverables only through the
  reason-required moderation RPCs.
- Admin dashboard RPCs deny anonymous and member callers. Roles, reports,
  subscriptions, and profile rows remain filtered by RLS.
- Verification documents remain private. Payment, wallet, order, and billing
  state must remain server-authoritative; the app has no verified revenue
  ledger and must not represent placeholder billing as completed payment.

Use separate test identities for anonymous, owner, non-owner, moderator, and
administrator checks. Do not create hosted test identities or bootstrap a
hosted administrator without explicit approval. No remote migration or
complete hosted permission-matrix test has been run.

## Administrator bootstrap

The migrations never create an administrator. If one is explicitly approved,
bootstrap only from a trusted SQL session using the intended Auth UUID:

```sql
insert into public.roles (user_id, role, granted_by)
values ('<trusted-owner-auth-uuid>', 'admin', null)
on conflict (user_id) do update
set role = 'admin', granted_by = null, granted_at = timezone('utc', now());
```

Later role changes go through `admin_set_user_role`, which requires an existing
administrator and prevents removal of the final administrator.
