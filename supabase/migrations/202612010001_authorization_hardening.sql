-- Restrict direct moderator writes and enforce collaboration workflows.

create or replace function public.is_connectbook_administrator()
returns boolean
language sql
stable
security definer
set search_path = pg_catalog, public, auth, pg_temp
as $$
  select auth.uid() is not null and exists (
    select 1
    from public.roles
    where user_id = auth.uid()
      and role = 'admin'
  );
$$;

create or replace function public.transition_collaboration_request(
  p_request_id uuid,
  p_status text
)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public, auth, pg_temp
as $$
declare
  actor_id uuid := auth.uid();
  request_creator_id uuid;
  request_brand_id uuid;
  current_status text;
  actor_is_brand_owner boolean;
  allowed_transition boolean := false;
begin
  if actor_id is null then
    raise exception 'authentication required' using errcode = '42501';
  end if;
  if p_status is null or p_status not in (
    'accepted', 'declined', 'cancelled', 'completed'
  ) then
    raise exception 'invalid collaboration status' using errcode = '22023';
  end if;

  select r.creator_id, r.brand_id, r.status
  into request_creator_id, request_brand_id, current_status
  from public.collaboration_requests r
  where r.id = p_request_id
  for update;
  if not found then
    raise exception 'collaboration request not found' using errcode = 'P0002';
  end if;

  select exists (
    select 1
    from public.brand_profiles b
    where b.id = request_brand_id
      and b.owner_id = actor_id
  )
  into actor_is_brand_owner;

  allowed_transition :=
    (request_creator_id = actor_id
      and current_status = 'pending'
      and p_status in ('accepted', 'declined'))
    or ((request_creator_id = actor_id or actor_is_brand_owner)
      and current_status in ('pending', 'accepted')
      and p_status = 'cancelled')
    or (actor_is_brand_owner
      and current_status = 'accepted'
      and p_status = 'completed');

  if not allowed_transition then
    raise exception 'actor is not authorized for this collaboration transition'
      using errcode = '42501';
  end if;

  update public.collaboration_requests
  set status = p_status
  where id = p_request_id;
end;
$$;

create or replace function public.moderate_collaboration_request(
  p_request_id uuid,
  p_reason text
)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public, auth, pg_temp
as $$
declare
  collaboration_creator_id uuid;
  current_status text;
begin
  if auth.uid() is null or not public.is_connectbook_admin() then
    raise exception 'moderator access required' using errcode = '42501';
  end if;
  if length(trim(coalesce(p_reason, ''))) = 0 or length(p_reason) > 2000 then
    raise exception 'a moderation reason of at most 2000 characters is required'
      using errcode = '22023';
  end if;

  select creator_id, status
  into collaboration_creator_id, current_status
  from public.collaboration_requests
  where id = p_request_id
  for update;
  if not found then
    raise exception 'collaboration request not found' using errcode = 'P0002';
  end if;
  if current_status not in ('pending', 'accepted') then
    raise exception 'only pending or accepted requests can be cancelled'
      using errcode = '23514';
  end if;

  update public.collaboration_requests
  set status = 'cancelled'
  where id = p_request_id;

  insert into public.moderation_cases (
    subject_id, action, status, reviewer_id, notes, resolved_at
  )
  values (
    collaboration_creator_id,
    'review',
    'resolved',
    auth.uid(),
    format(
      'Collaboration request %s cancelled: %s',
      p_request_id,
      trim(p_reason)
    ),
    timezone('utc', now())
  );
end;
$$;

create or replace function public.transition_campaign_deliverable(
  p_deliverable_id uuid,
  p_status text
)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public, auth, pg_temp
as $$
declare
  actor_id uuid := auth.uid();
  deliverable_status text;
  collaboration_status text;
  creator_id uuid;
  brand_owner_id uuid;
  allowed_transition boolean := false;
begin
  if actor_id is null then
    raise exception 'authentication required' using errcode = '42501';
  end if;
  if p_status is null or p_status not in (
    'submitted', 'revision_requested', 'approved', 'rejected'
  ) then
    raise exception 'invalid deliverable status' using errcode = '22023';
  end if;

  select d.status, r.status, r.creator_id, b.owner_id
  into deliverable_status, collaboration_status, creator_id, brand_owner_id
  from public.campaign_deliverables d
  join public.collaboration_requests r on r.id = d.collaboration_id
  join public.brand_profiles b on b.id = r.brand_id
  where d.id = p_deliverable_id
  for update of d, r;
  if not found then
    raise exception 'campaign deliverable not found' using errcode = 'P0002';
  end if;

  allowed_transition :=
    (actor_id = creator_id
      and collaboration_status = 'accepted'
      and deliverable_status in ('draft', 'revision_requested')
      and p_status = 'submitted')
    or (actor_id = brand_owner_id
      and collaboration_status = 'accepted'
      and deliverable_status = 'submitted'
      and p_status in ('revision_requested', 'approved', 'rejected'));

  if not allowed_transition then
    raise exception 'actor is not authorized for this deliverable transition'
      using errcode = '42501';
  end if;

  update public.campaign_deliverables
  set status = p_status
  where id = p_deliverable_id;
end;
$$;

create or replace function public.moderate_campaign_deliverable(
  p_deliverable_id uuid,
  p_reason text
)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public, auth, pg_temp
as $$
declare
  deliverable_creator_id uuid;
  current_status text;
begin
  if auth.uid() is null or not public.is_connectbook_admin() then
    raise exception 'moderator access required' using errcode = '42501';
  end if;
  if length(trim(coalesce(p_reason, ''))) = 0 or length(p_reason) > 2000 then
    raise exception 'a moderation reason of at most 2000 characters is required'
      using errcode = '22023';
  end if;

  select r.creator_id, d.status
  into deliverable_creator_id, current_status
  from public.campaign_deliverables d
  join public.collaboration_requests r on r.id = d.collaboration_id
  where d.id = p_deliverable_id
  for update of d;
  if not found then
    raise exception 'campaign deliverable not found' using errcode = 'P0002';
  end if;
  if current_status <> 'submitted' then
    raise exception 'only submitted deliverables can be rejected'
      using errcode = '23514';
  end if;

  update public.campaign_deliverables
  set status = 'rejected'
  where id = p_deliverable_id;

  insert into public.moderation_cases (
    subject_id, action, status, reviewer_id, notes, resolved_at
  )
  values (
    deliverable_creator_id,
    'review',
    'resolved',
    auth.uid(),
    format(
      'Campaign deliverable %s rejected: %s',
      p_deliverable_id,
      trim(p_reason)
    ),
    timezone('utc', now())
  );
end;
$$;

create or replace function public.moderate_verification_application(
  p_application_id uuid,
  p_status text,
  p_review_notes text
)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public, auth, pg_temp
as $$
declare
  application_user_id uuid;
  current_status text;
  next_status_allowed boolean := false;
begin
  if auth.uid() is null or not public.is_connectbook_admin() then
    raise exception 'moderator access required' using errcode = '42501';
  end if;
  if p_status is null or p_status not in (
    'under_review', 'approved', 'rejected', 'more_info_required'
  ) or length(trim(coalesce(p_review_notes, ''))) = 0
    or length(p_review_notes) > 2000 then
    raise exception 'invalid verification status or review notes'
      using errcode = '22023';
  end if;

  select user_id, status
  into application_user_id, current_status
  from public.verification_applications
  where id = p_application_id
  for update;
  if not found then
    raise exception 'verification application not found' using errcode = 'P0002';
  end if;

  next_status_allowed :=
    (current_status = 'pending'
      and p_status in (
        'under_review', 'approved', 'rejected', 'more_info_required'
      ))
    or (current_status = 'under_review'
      and p_status in ('approved', 'rejected', 'more_info_required'))
    or (current_status = 'more_info_required'
      and p_status in ('under_review', 'approved', 'rejected'));
  if not next_status_allowed then
    raise exception 'invalid verification status transition'
      using errcode = '23514';
  end if;

  update public.verification_applications
  set status = p_status,
      reviewer_id = auth.uid(),
      review_notes = trim(p_review_notes),
      reviewed_at = case
        when p_status = 'under_review' then null
        else timezone('utc', now())
      end
  where id = p_application_id;

  insert into public.moderation_cases (
    subject_id, action, status, reviewer_id, notes, resolved_at
  )
  values (
    application_user_id,
    'review',
    case when p_status = 'under_review' then 'investigating' else 'resolved' end,
    auth.uid(),
    format(
      'Verification application %s %s: %s',
      p_application_id,
      p_status,
      trim(p_review_notes)
    ),
    case
      when p_status = 'under_review' then null
      else timezone('utc', now())
    end
  );
end;
$$;

-- Moderators review and moderate through audited RPCs, not broad table updates.
drop policy if exists "profiles owner update" on public.profiles;
create policy "profiles owner update" on public.profiles for update to authenticated
using (id = auth.uid())
with check (id = auth.uid());

drop policy if exists "blocks own delete" on public.blocked_users;
create policy "blocks own delete" on public.blocked_users for delete to authenticated
using (blocker_id = auth.uid());

drop policy if exists "posts owner update" on public.posts;
create policy "posts owner update" on public.posts for update to authenticated
using (author_id = auth.uid())
with check (author_id = auth.uid());

drop policy if exists "posts owner delete" on public.posts;
create policy "posts owner delete" on public.posts for delete to authenticated
using (author_id = auth.uid());

drop policy if exists "post media owner write" on public.post_media;
create policy "post media owner write" on public.post_media for all to authenticated
using (
  author_id = auth.uid()
  and exists (
    select 1
    from public.posts p
    where p.id = post_id
      and p.author_id = auth.uid()
  )
)
with check (
  author_id = auth.uid()
  and exists (
    select 1
    from public.posts p
    where p.id = post_id
      and p.author_id = auth.uid()
  )
);

drop policy if exists "likes own delete" on public.likes;
create policy "likes own delete" on public.likes for delete to authenticated
using (user_id = auth.uid());

drop policy if exists "comments owner update" on public.comments;
create policy "comments owner update" on public.comments for update to authenticated
using (author_id = auth.uid())
with check (author_id = auth.uid());

drop policy if exists "comments owner delete" on public.comments;
create policy "comments owner delete" on public.comments for delete to authenticated
using (author_id = auth.uid());

drop policy if exists "follows own delete" on public.follows;
create policy "follows own delete" on public.follows for delete to authenticated
using (follower_id = auth.uid() or following_id = auth.uid());

drop policy if exists "reports admin update" on public.reports;
revoke update on table public.reports from authenticated;

drop policy if exists "ad accounts owner update" on public.ad_accounts;
create policy "ad accounts owner update" on public.ad_accounts for update to authenticated
using (owner_id = auth.uid())
with check (owner_id = auth.uid());

drop policy if exists "ad campaigns owner update" on public.ad_campaigns;
create policy "ad campaigns owner update" on public.ad_campaigns for update to authenticated
using (
  owner_id = auth.uid()
  and exists (
    select 1 from public.ad_accounts a
    where a.id = account_id and a.owner_id = auth.uid()
  )
)
with check (
  owner_id = auth.uid()
  and exists (
    select 1 from public.ad_accounts a
    where a.id = account_id and a.owner_id = auth.uid()
  )
);

drop policy if exists "ad creatives owner update" on public.ad_creatives;
create policy "ad creatives owner update" on public.ad_creatives for update to authenticated
using (
  exists (
    select 1 from public.ad_campaigns c
    where c.id = campaign_id and c.owner_id = auth.uid()
  )
)
with check (
  exists (
    select 1 from public.ad_campaigns c
    where c.id = campaign_id and c.owner_id = auth.uid()
  )
);

drop policy if exists "promotion owner update" on public.promotion_campaigns;
create policy "promotion owner update" on public.promotion_campaigns for update to authenticated
using (owner_id = auth.uid())
with check (owner_id = auth.uid());

drop policy if exists "business owner update" on public.business_profiles;
create policy "business owner update" on public.business_profiles for update to authenticated
using (owner_id = auth.uid())
with check (owner_id = auth.uid());

drop policy if exists "products seller update" on public.marketplace_products;
create policy "products seller update" on public.marketplace_products for update to authenticated
using (seller_id = auth.uid())
with check (seller_id = auth.uid());

drop policy if exists "products seller delete" on public.marketplace_products;
create policy "products seller delete" on public.marketplace_products for delete to authenticated
using (seller_id = auth.uid());

drop policy if exists "creator profiles own update" on public.creator_profiles;
create policy "creator profiles own update" on public.creator_profiles for update to authenticated
using (user_id = auth.uid())
with check (user_id = auth.uid());

drop policy if exists "scheduled posts owner update" on public.scheduled_posts;
create policy "scheduled posts owner update" on public.scheduled_posts for update to authenticated
using (creator_id = auth.uid())
with check (creator_id = auth.uid());

drop policy if exists "brand profiles owner update" on public.brand_profiles;
create policy "brand profiles owner update" on public.brand_profiles for update to authenticated
using (owner_id = auth.uid())
with check (owner_id = auth.uid());

drop policy if exists "partnerships brand update" on public.partnership_campaigns;
create policy "partnerships brand update" on public.partnership_campaigns for update to authenticated
using (
  exists (
    select 1 from public.brand_profiles b
    where b.id = brand_id and b.owner_id = auth.uid()
  )
)
with check (
  exists (
    select 1 from public.brand_profiles b
    where b.id = brand_id and b.owner_id = auth.uid()
  )
);

drop policy if exists "verification owner update pending"
  on public.verification_applications;
drop policy if exists "verification admin update"
  on public.verification_applications;
revoke update on table public.verification_applications from authenticated;
grant update (account_type, reason, links)
  on table public.verification_applications to authenticated;
create policy "verification owner update pending"
  on public.verification_applications for update to authenticated
  using (user_id = auth.uid() and status = 'pending')
  with check (user_id = auth.uid() and status = 'pending');

drop policy if exists "verification documents admin delete"
  on public.verification_documents;
create policy "verification documents admin delete"
  on public.verification_documents for delete to authenticated
  using (public.is_connectbook_administrator());

drop policy if exists "collaboration participants update"
  on public.collaboration_requests;
revoke update on table public.collaboration_requests from authenticated;
grant update (message)
  on table public.collaboration_requests to authenticated;
create policy "collaboration brand message update"
  on public.collaboration_requests for update to authenticated
  using (
    status = 'pending'
    and exists (
      select 1
      from public.brand_profiles b
      where b.id = brand_id
        and b.owner_id = auth.uid()
    )
  )
  with check (
    status = 'pending'
    and exists (
      select 1
      from public.brand_profiles b
      where b.id = brand_id
        and b.owner_id = auth.uid()
    )
  );

drop policy if exists "deliverables participants update"
  on public.campaign_deliverables;
revoke update on table public.campaign_deliverables from authenticated;
grant update (title, media_paths)
  on table public.campaign_deliverables to authenticated;
create policy "deliverables creator content update"
  on public.campaign_deliverables for update to authenticated
  using (
    exists (
      select 1
      from public.collaboration_requests r
      where r.id = collaboration_id
        and r.creator_id = auth.uid()
        and r.status = 'accepted'
    )
  )
  with check (
    exists (
      select 1
      from public.collaboration_requests r
      where r.id = collaboration_id
        and r.creator_id = auth.uid()
        and r.status = 'accepted'
    )
  );

drop policy if exists "verification private owner delete" on storage.objects;
create policy "verification private owner delete"
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'verification-private'
    and (
      auth.uid()::text = (storage.foldername(name))[1]
      or public.is_connectbook_administrator()
    )
  );

revoke all on function public.is_connectbook_administrator()
  from public, anon;
grant execute on function public.is_connectbook_administrator()
  to authenticated;

revoke all on function public.transition_collaboration_request(uuid, text)
  from public, anon;
revoke all on function public.moderate_collaboration_request(uuid, text)
  from public, anon;
revoke all on function public.transition_campaign_deliverable(uuid, text)
  from public, anon;
revoke all on function public.moderate_campaign_deliverable(uuid, text)
  from public, anon;
revoke all on function public.moderate_verification_application(uuid, text, text)
  from public, anon;

grant execute on function public.transition_collaboration_request(uuid, text)
  to authenticated;
grant execute on function public.moderate_collaboration_request(uuid, text)
  to authenticated;
grant execute on function public.transition_campaign_deliverable(uuid, text)
  to authenticated;
grant execute on function public.moderate_campaign_deliverable(uuid, text)
  to authenticated;
grant execute on function public.moderate_verification_application(uuid, text, text)
  to authenticated;
