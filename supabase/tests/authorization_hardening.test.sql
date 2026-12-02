begin;

select plan(38);

select ok(
  to_regprocedure('public.transition_collaboration_request(uuid,text)') is not null,
  'participant collaboration transition RPC exists'
);
select ok(
  to_regprocedure('public.moderate_collaboration_request(uuid,text)') is not null,
  'moderator collaboration RPC exists'
);
select ok(
  to_regprocedure('public.transition_campaign_deliverable(uuid,text)') is not null,
  'participant deliverable transition RPC exists'
);
select ok(
  to_regprocedure('public.moderate_campaign_deliverable(uuid,text)') is not null,
  'moderator deliverable RPC exists'
);
select ok(
  to_regprocedure('public.moderate_verification_application(uuid,text,text)') is not null,
  'verification moderation RPC exists'
);
select ok(
  to_regprocedure('public.is_connectbook_administrator()') is not null,
  'administrator-only helper exists'
);
select is(
  has_table_privilege('authenticated', 'public.reports', 'UPDATE'),
  false,
  'authenticated clients cannot directly update reports'
);
select is(
  has_table_privilege(
    'authenticated', 'public.verification_applications', 'UPDATE'
  ),
  false,
  'authenticated clients have no table-wide verification update grant'
);
select is(
  has_column_privilege(
    'authenticated', 'public.verification_applications', 'reason', 'UPDATE'
  ),
  true,
  'owners can edit verification request content'
);
select is(
  has_column_privilege(
    'authenticated', 'public.verification_applications', 'status', 'UPDATE'
  ),
  false,
  'clients cannot update verification status'
);
select is(
  has_column_privilege(
    'authenticated', 'public.collaboration_requests', 'status', 'UPDATE'
  ),
  false,
  'clients cannot directly update collaboration status'
);
select is(
  has_column_privilege(
    'authenticated', 'public.collaboration_requests', 'message', 'UPDATE'
  ),
  true,
  'brand owners retain pending-request message editing'
);
select is(
  has_column_privilege(
    'authenticated', 'public.campaign_deliverables', 'status', 'UPDATE'
  ),
  false,
  'clients cannot directly update deliverable status'
);
select is(
  has_column_privilege(
    'authenticated', 'public.campaign_deliverables', 'media_paths', 'UPDATE'
  ),
  true,
  'creators retain deliverable content editing'
);
select ok(
  (select relrowsecurity from pg_class where oid = 'public.profiles'::regclass),
  'profiles remain protected by RLS'
);
select ok(
  not exists (
    select 1
    from pg_policies
    where schemaname in ('public', 'storage')
      and cmd in ('UPDATE', 'ALL', 'DELETE')
      and tablename <> 'moderation_cases'
      and position(
        'is_connectbook_admin()' in concat_ws(' ', qual, with_check)
      ) > 0
  ),
  'owner and workflow write policies do not grant moderator bypasses'
);

insert into auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
values
  (
    'c0000000-0000-4000-8000-000000000001', 'authenticated',
    'authenticated', 'admin-fixture@connectbook.invalid', '',
    timezone('utc', now()), '{}'::jsonb, '{}'::jsonb,
    timezone('utc', now()), timezone('utc', now())
  ),
  (
    'c0000000-0000-4000-8000-000000000002', 'authenticated',
    'authenticated', 'moderator-fixture@connectbook.invalid', '',
    timezone('utc', now()), '{}'::jsonb, '{}'::jsonb,
    timezone('utc', now()), timezone('utc', now())
  ),
  (
    'c0000000-0000-4000-8000-000000000003', 'authenticated',
    'authenticated', 'creator-fixture@connectbook.invalid', '',
    timezone('utc', now()), '{}'::jsonb, '{}'::jsonb,
    timezone('utc', now()), timezone('utc', now())
  ),
  (
    'c0000000-0000-4000-8000-000000000004', 'authenticated',
    'authenticated', 'brand-fixture@connectbook.invalid', '',
    timezone('utc', now()), '{}'::jsonb, '{}'::jsonb,
    timezone('utc', now()), timezone('utc', now())
  ),
  (
    'c0000000-0000-4000-8000-000000000005', 'authenticated',
    'authenticated', 'member-fixture@connectbook.invalid', '',
    timezone('utc', now()), '{}'::jsonb, '{}'::jsonb,
    timezone('utc', now()), timezone('utc', now())
  );

update public.roles set role = 'admin'
where user_id = 'c0000000-0000-4000-8000-000000000001';
update public.roles set role = 'moderator'
where user_id = 'c0000000-0000-4000-8000-000000000002';

insert into public.brand_profiles (id, owner_id, name)
values (
  'c1000000-0000-4000-8000-000000000001',
  'c0000000-0000-4000-8000-000000000004',
  'Test brand'
);

insert into public.partnership_campaigns (id, brand_id, title, status)
values (
  'c2000000-0000-4000-8000-000000000001',
  'c1000000-0000-4000-8000-000000000001',
  'Test campaign',
  'open'
);

insert into public.collaboration_requests (id, campaign_id, brand_id, creator_id)
values
  (
    'c3000000-0000-4000-8000-000000000001',
    'c2000000-0000-4000-8000-000000000001',
    'c1000000-0000-4000-8000-000000000001',
    'c0000000-0000-4000-8000-000000000003'
  ),
  (
    'c3000000-0000-4000-8000-000000000002',
    'c2000000-0000-4000-8000-000000000001',
    'c1000000-0000-4000-8000-000000000001',
    'c0000000-0000-4000-8000-000000000003'
  );

insert into public.campaign_deliverables (
  id, campaign_id, collaboration_id, title, status
)
values
  (
    'c4000000-0000-4000-8000-000000000001',
    'c2000000-0000-4000-8000-000000000001',
    'c3000000-0000-4000-8000-000000000001',
    'Submitted for moderation',
    'submitted'
  ),
  (
    'c4000000-0000-4000-8000-000000000002',
    'c2000000-0000-4000-8000-000000000001',
    'c3000000-0000-4000-8000-000000000002',
    'Creator submission',
    'draft'
  );

insert into public.verification_applications (
  id, user_id, account_type, reason
)
values (
  'c5000000-0000-4000-8000-000000000001',
  'c0000000-0000-4000-8000-000000000003',
  'creator',
  'Test verification application'
);

insert into public.verification_documents (
  id, application_id, user_id, storage_path, document_type
)
values (
  'c6000000-0000-4000-8000-000000000001',
  'c5000000-0000-4000-8000-000000000001',
  'c0000000-0000-4000-8000-000000000003',
  'verification-private/test-document',
  'identity'
);

set local role authenticated;
select set_config(
  'request.jwt.claim.sub', 'c0000000-0000-4000-8000-000000000002', true
);
select set_config('request.jwt.claim.role', 'authenticated', true);
update public.profiles
set display_name = 'Unauthorized moderator edit'
where id = 'c0000000-0000-4000-8000-000000000003';
reset role;
select is(
  (select display_name from public.profiles
   where id = 'c0000000-0000-4000-8000-000000000003'),
  'creator-fixture',
  'moderators cannot directly update another user profile'
);

set local role authenticated;
select set_config(
  'request.jwt.claim.sub', 'c0000000-0000-4000-8000-000000000002', true
);
select throws_ok(
  $$select public.admin_set_user_role(
    'c0000000-0000-4000-8000-000000000005', 'admin'
  )$$,
  '42501',
  'administrator access required',
  'moderators cannot assign administrator roles'
);
select lives_ok(
  $$select public.moderate_collaboration_request(
    'c3000000-0000-4000-8000-000000000001', 'Policy violation'
  )$$,
  'moderator can cancel a pending collaboration with a reason'
);
reset role;
select is(
  (select status from public.collaboration_requests
   where id = 'c3000000-0000-4000-8000-000000000001'),
  'cancelled',
  'moderation cancellation changes only the request status'
);

set local role authenticated;
select set_config(
  'request.jwt.claim.sub', 'c0000000-0000-4000-8000-000000000004', true
);
select throws_ok(
  $$select public.transition_collaboration_request(
    'c3000000-0000-4000-8000-000000000002', 'accepted'
  )$$,
  '42501',
  'actor is not authorized for this collaboration transition',
  'brand owner cannot accept a creator invitation'
);
reset role;

set local role authenticated;
select set_config(
  'request.jwt.claim.sub', 'c0000000-0000-4000-8000-000000000003', true
);
select lives_ok(
  $$select public.transition_collaboration_request(
    'c3000000-0000-4000-8000-000000000002', 'accepted'
  )$$,
  'creator can accept a pending collaboration'
);
reset role;
select is(
  (select status from public.collaboration_requests
   where id = 'c3000000-0000-4000-8000-000000000002'),
  'accepted',
  'creator acceptance persists'
);

set local role authenticated;
select set_config(
  'request.jwt.claim.sub', 'c0000000-0000-4000-8000-000000000003', true
);
select lives_ok(
  $$select public.transition_campaign_deliverable(
    'c4000000-0000-4000-8000-000000000002', 'submitted'
  )$$,
  'creator can submit a draft deliverable'
);
reset role;
select is(
  (select status from public.campaign_deliverables
   where id = 'c4000000-0000-4000-8000-000000000002'),
  'submitted',
  'creator submission persists'
);

set local role authenticated;
select set_config(
  'request.jwt.claim.sub', 'c0000000-0000-4000-8000-000000000004', true
);
select lives_ok(
  $$select public.transition_campaign_deliverable(
    'c4000000-0000-4000-8000-000000000002', 'approved'
  )$$,
  'brand owner can approve a submitted deliverable'
);
reset role;
select is(
  (select status from public.campaign_deliverables
   where id = 'c4000000-0000-4000-8000-000000000002'),
  'approved',
  'brand approval persists'
);

set local role authenticated;
select set_config(
  'request.jwt.claim.sub', 'c0000000-0000-4000-8000-000000000002', true
);
select lives_ok(
  $$select public.moderate_campaign_deliverable(
    'c4000000-0000-4000-8000-000000000001', 'Policy violation'
  )$$,
  'moderator can reject a submitted deliverable with a reason'
);
select lives_ok(
  $$select public.moderate_verification_application(
    'c5000000-0000-4000-8000-000000000001',
    'approved',
    'Verified during test'
  )$$,
  'moderator can review a pending verification application'
);
reset role;
select is(
  (select status from public.campaign_deliverables
   where id = 'c4000000-0000-4000-8000-000000000001'),
  'rejected',
  'moderator rejection persists'
);
select is(
  (select status from public.verification_applications
   where id = 'c5000000-0000-4000-8000-000000000001'),
  'approved',
  'verification decision persists'
);

set local role authenticated;
select set_config(
  'request.jwt.claim.sub', 'c0000000-0000-4000-8000-000000000005', true
);
select throws_ok(
  $$select public.moderate_verification_application(
    'c5000000-0000-4000-8000-000000000001',
    'rejected',
    'Not authorized'
  )$$,
  '42501',
  'moderator access required',
  'members cannot use verification moderation RPC'
);
reset role;

set local role authenticated;
select set_config(
  'request.jwt.claim.sub', 'c0000000-0000-4000-8000-000000000002', true
);
delete from public.verification_documents
where id = 'c6000000-0000-4000-8000-000000000001';
reset role;
select is(
  exists (
    select 1 from public.verification_documents
    where id = 'c6000000-0000-4000-8000-000000000001'
  ),
  true,
  'moderators cannot delete verification document rows'
);

set local role authenticated;
select set_config(
  'request.jwt.claim.sub', 'c0000000-0000-4000-8000-000000000001', true
);
select lives_ok(
  $$select public.admin_set_user_role(
    'c0000000-0000-4000-8000-000000000005', 'moderator'
  )$$,
  'administrator can assign a moderator role'
);
select throws_ok(
  $$select public.admin_set_user_role(
    'c0000000-0000-4000-8000-000000000001', 'member'
  )$$,
  '23514',
  'cannot remove the last administrator',
  'administrator cannot remove the final administrator'
);
select lives_ok(
  $$delete from public.verification_documents
    where id = 'c6000000-0000-4000-8000-000000000001'$$,
  'administrator retains verification document deletion'
);
reset role;
select is(
  (select role from public.roles
   where user_id = 'c0000000-0000-4000-8000-000000000005'),
  'moderator',
  'authorized role assignment persists'
);
select is(
  exists (
    select 1 from public.verification_documents
    where id = 'c6000000-0000-4000-8000-000000000001'
  ),
  false,
  'administrator document deletion persists'
);

select * from finish();
rollback;
