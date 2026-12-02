-- Final application access and state hardening.
-- This follows the core, social, RLS, trigger, security, and admin migrations.

create or replace function public.is_connectbook_admin()
returns boolean
language sql
stable
security definer
set search_path = pg_catalog, public, auth, pg_temp
as $$
  select exists (
    select 1
    from public.roles
    where user_id = auth.uid()
      and role in ('admin', 'moderator')
  );
$$;

create or replace function public.is_chat_participant(target_chat_id uuid)
returns boolean
language sql
stable
security definer
set search_path = pg_catalog, public, auth, pg_temp
as $$
  select auth.uid() is not null and exists (
    select 1
    from public.chat_participants
    where chat_id = target_chat_id
      and user_id = auth.uid()
  );
$$;

create or replace function public.can_send_chat_message(target_chat_id uuid)
returns boolean
language sql
stable
security definer
set search_path = pg_catalog, public, auth, pg_temp
as $$
  select public.is_chat_participant(target_chat_id)
    and not exists (
      select 1
      from public.chats c
      join public.chat_participants other_participant
        on other_participant.chat_id = c.id
       and other_participant.user_id <> auth.uid()
      join public.blocked_users b
        on (b.blocker_id = auth.uid()
            and b.blocked_id = other_participant.user_id)
        or (b.blocker_id = other_participant.user_id
            and b.blocked_id = auth.uid())
      where c.id = target_chat_id
        and not c.is_group
    );
$$;

create or replace function public.is_visible_comment_parent(
  p_parent_comment_id uuid,
  p_post_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = pg_catalog, public, auth, pg_temp
as $$
  select exists (
    select 1
    from public.comments c
    where c.id = p_parent_comment_id
      and c.post_id = p_post_id
      and c.moderation_status = 'visible'
  );
$$;

create or replace function public.get_or_create_direct_chat(
  p_other_user_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = pg_catalog, public, auth, pg_temp
as $$
declare
  current_user_id uuid := auth.uid();
  lock_key text;
  direct_chat_id uuid;
begin
  if current_user_id is null then
    raise exception 'authentication required' using errcode = '42501';
  end if;
  if p_other_user_id is null or p_other_user_id = current_user_id then
    raise exception 'a different user is required' using errcode = '22023';
  end if;
  if not exists (select 1 from auth.users where id = p_other_user_id) then
    raise exception 'user not found' using errcode = 'P0002';
  end if;
  if exists (
    select 1
    from public.blocked_users
    where (blocker_id = current_user_id and blocked_id = p_other_user_id)
       or (blocker_id = p_other_user_id and blocked_id = current_user_id)
  ) then
    raise exception 'messaging is unavailable for this user' using errcode = '42501';
  end if;

  lock_key := least(current_user_id::text, p_other_user_id::text)
    || ':' || greatest(current_user_id::text, p_other_user_id::text);
  perform pg_advisory_xact_lock(hashtextextended(lock_key, 0));

  select c.id
  into direct_chat_id
  from public.chats c
  where not c.is_group
    and exists (
      select 1
      from public.chat_participants cp
      where cp.chat_id = c.id
        and cp.user_id = current_user_id
    )
    and exists (
      select 1
      from public.chat_participants cp
      where cp.chat_id = c.id
        and cp.user_id = p_other_user_id
    )
    and (
      select count(*)
      from public.chat_participants cp
      where cp.chat_id = c.id
    ) = 2
  order by c.created_at
  limit 1;

  if direct_chat_id is null then
    insert into public.chats (is_group, created_by)
    values (false, current_user_id)
    returning id into direct_chat_id;

    insert into public.chat_participants (chat_id, user_id, is_admin)
    values
      (direct_chat_id, current_user_id, true),
      (direct_chat_id, p_other_user_id, false);
  end if;

  return direct_chat_id;
end;
$$;

create or replace function public.guard_client_state_fields()
returns trigger
language plpgsql
set search_path = pg_catalog, public, auth, pg_temp
as $$
declare
  field_name text;
  expected_insert_value jsonb;
  old_row jsonb;
  new_row jsonb := to_jsonb(new);
  argument_index integer;
begin
  if current_user in ('postgres', 'service_role')
    or coalesce(auth.role(), '') = 'service_role' then
    return new;
  end if;

  if tg_op = 'UPDATE' then
    old_row := to_jsonb(old);
  end if;

  for argument_index in 0..(tg_nargs / 2 - 1) loop
    field_name := tg_argv[argument_index * 2];
    expected_insert_value := tg_argv[argument_index * 2 + 1]::jsonb;

    if tg_op = 'INSERT' then
      if (new_row -> field_name) is distinct from expected_insert_value then
        raise exception 'field % is server-managed', field_name
          using errcode = '42501';
      end if;
    elsif (new_row -> field_name) is distinct from (old_row -> field_name) then
      raise exception 'field % is server-managed', field_name
        using errcode = '42501';
    end if;
  end loop;

  return new;
end;
$$;

create or replace function public.guard_follow_state()
returns trigger
language plpgsql
set search_path = pg_catalog, public, auth, pg_temp
as $$
begin
  if current_user in ('postgres', 'service_role')
    or coalesce(auth.role(), '') = 'service_role' then
    return new;
  end if;

  if tg_op = 'INSERT' then
    if new.follower_id is distinct from auth.uid()
      or new.status <> 'pending' then
      raise exception 'follow requests must be created by their follower as pending'
        using errcode = '42501';
    end if;
    return new;
  end if;

  if new.follower_id is distinct from old.follower_id
    or new.following_id is distinct from old.following_id then
    raise exception 'follow participants cannot be changed'
      using errcode = '42501';
  end if;

  if old.status = 'pending'
    and new.status = 'pending'
    and old.follower_id = auth.uid() then
    return new;
  end if;

  if old.status = 'pending'
    and new.status = 'accepted'
    and old.following_id = auth.uid() then
    return new;
  end if;

  raise exception 'only the recipient can accept a pending follow request'
    using errcode = '42501';
end;
$$;

create or replace function public.follow_user(p_following_id uuid)
returns text
language plpgsql
security definer
set search_path = pg_catalog, public, auth, pg_temp
as $$
declare
  current_user_id uuid := auth.uid();
  target_visibility text;
  follow_status text;
begin
  if current_user_id is null then
    raise exception 'authentication required' using errcode = '42501';
  end if;
  if p_following_id is null or p_following_id = current_user_id then
    raise exception 'a different user is required' using errcode = '22023';
  end if;

  select visibility
  into target_visibility
  from public.profiles
  where id = p_following_id
  for key share;
  if not found then
    raise exception 'profile not found' using errcode = 'P0002';
  end if;

  if exists (
    select 1
    from public.blocked_users
    where (blocker_id = current_user_id and blocked_id = p_following_id)
       or (blocker_id = p_following_id and blocked_id = current_user_id)
  ) then
    raise exception 'following is unavailable for this user' using errcode = '42501';
  end if;

  follow_status := case
    when target_visibility = 'public' then 'accepted'
    else 'pending'
  end;

  insert into public.follows (follower_id, following_id, status)
  values (current_user_id, p_following_id, follow_status)
  on conflict (follower_id, following_id) do nothing;

  select status
  into follow_status
  from public.follows
  where follower_id = current_user_id
    and following_id = p_following_id;

  return follow_status;
end;
$$;

create or replace function public.accept_follow_request(p_follower_id uuid)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public, auth, pg_temp
as $$
begin
  if auth.uid() is null then
    raise exception 'authentication required' using errcode = '42501';
  end if;
  if p_follower_id is null or p_follower_id = auth.uid() then
    raise exception 'a different user is required' using errcode = '22023';
  end if;
  if exists (
    select 1
    from public.blocked_users
    where (blocker_id = auth.uid() and blocked_id = p_follower_id)
       or (blocker_id = p_follower_id and blocked_id = auth.uid())
  ) then
    raise exception 'follow request is unavailable' using errcode = '42501';
  end if;

  update public.follows
  set status = 'accepted'
  where follower_id = p_follower_id
    and following_id = auth.uid()
    and status = 'pending';
  if not found then
    raise exception 'pending follow request not found' using errcode = 'P0002';
  end if;
end;
$$;

create or replace function public.guard_comment_identity()
returns trigger
language plpgsql
set search_path = pg_catalog, public, auth, pg_temp
as $$
begin
  if current_user in ('postgres', 'service_role')
    or coalesce(auth.role(), '') = 'service_role' then
    return new;
  end if;

  if new.author_id is distinct from old.author_id
    or new.post_id is distinct from old.post_id
    or new.parent_comment_id is distinct from old.parent_comment_id then
    raise exception 'comment author and parent cannot be changed'
      using errcode = '42501';
  end if;

  return new;
end;
$$;

create or replace function public.admin_moderate_comment(
  p_comment_id uuid,
  p_status text,
  p_reason text
)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public, auth, pg_temp
as $$
declare
  comment_author uuid;
  case_action text;
  case_status text;
begin
  if auth.uid() is null or not public.is_connectbook_admin() then
    raise exception 'moderator access required' using errcode = '42501';
  end if;
  if p_status is null or p_status not in ('visible', 'under_review', 'removed')
    or length(trim(coalesce(p_reason, ''))) = 0
    or length(p_reason) > 2000 then
    raise exception 'invalid moderation status or reason' using errcode = '22023';
  end if;

  select author_id into comment_author
  from public.comments
  where id = p_comment_id
  for update;
  if not found then
    raise exception 'comment not found' using errcode = 'P0002';
  end if;

  update public.comments
  set moderation_status = p_status
  where id = p_comment_id;

  case_action := case when p_status = 'removed' then 'content_removed' else 'review' end;
  case_status := case when p_status = 'under_review' then 'investigating' else 'resolved' end;
  insert into public.moderation_cases (
    subject_id, action, status, reviewer_id, notes, resolved_at
  )
  values (
    comment_author,
    case_action,
    case_status,
    auth.uid(),
    trim(p_reason),
    case when case_status = 'resolved' then timezone('utc', now()) else null end
  );
end;
$$;

create or replace function public.protect_post_server_fields()
returns trigger
language plpgsql
set search_path = pg_catalog, public, auth, pg_temp
as $$
begin
  if current_user in ('postgres', 'service_role')
    or coalesce(auth.role(), '') = 'service_role' then
    return new;
  end if;

  if tg_op = 'INSERT' then
    new.like_count := 0;
    new.comment_count := 0;
    new.moderation_status := 'visible';
  else
    new.like_count := old.like_count;
    new.comment_count := old.comment_count;
    new.moderation_status := old.moderation_status;
  end if;

  return new;
end;
$$;

create or replace function public.protect_profile_privileges()
returns trigger
language plpgsql
set search_path = pg_catalog, public, auth, pg_temp
as $$
begin
  if current_user in ('postgres', 'service_role')
    or coalesce(auth.role(), '') = 'service_role' then
    return new;
  end if;

  if (new.verified is distinct from old.verified)
    or (new.premium is distinct from old.premium)
    or (new.is_creator is distinct from old.is_creator)
    or (new.is_business is distinct from old.is_business) then
    raise exception 'privileged profile fields require trusted server authorization'
      using errcode = '42501';
  end if;

  return new;
end;
$$;

drop trigger if exists comments_guard_state on public.comments;
create trigger comments_guard_state
before insert or update on public.comments
for each row execute function public.guard_client_state_fields(
  'moderation_status', '"visible"'
);

drop trigger if exists comments_guard_identity on public.comments;
create trigger comments_guard_identity
before update on public.comments
for each row execute function public.guard_comment_identity();

drop trigger if exists reports_guard_state on public.reports;
create trigger reports_guard_state
before insert or update on public.reports
for each row execute function public.guard_client_state_fields(
  'status', '"open"',
  'resolved_by', 'null',
  'resolution', 'null',
  'resolved_at', 'null'
);

drop trigger if exists verification_applications_guard_state
  on public.verification_applications;
create trigger verification_applications_guard_state
before insert or update on public.verification_applications
for each row execute function public.guard_client_state_fields(
  'status', '"pending"',
  'reviewer_id', 'null',
  'review_notes', 'null',
  'reviewed_at', 'null'
);

drop trigger if exists follows_guard_state on public.follows;
create trigger follows_guard_state
before insert or update on public.follows
for each row execute function public.guard_follow_state();

drop trigger if exists ad_accounts_guard_state on public.ad_accounts;
create trigger ad_accounts_guard_state
before insert or update on public.ad_accounts
for each row execute function public.guard_client_state_fields(
  'status', '"pending"',
  'billing_status', '"not_configured"'
);

drop trigger if exists ad_campaigns_guard_state on public.ad_campaigns;
create trigger ad_campaigns_guard_state
before insert or update on public.ad_campaigns
for each row execute function public.guard_client_state_fields(
  'status', '"draft"',
  'approved_by', 'null',
  'approved_at', 'null'
);

drop trigger if exists ad_creatives_guard_state on public.ad_creatives;
create trigger ad_creatives_guard_state
before insert or update on public.ad_creatives
for each row execute function public.guard_client_state_fields(
  'status', '"pending_review"'
);

drop trigger if exists ad_sponsored_posts_guard_state
  on public.ad_sponsored_posts;
create trigger ad_sponsored_posts_guard_state
before insert or update on public.ad_sponsored_posts
for each row execute function public.guard_client_state_fields(
  'status', '"pending_review"'
);

drop trigger if exists promotion_campaigns_guard_state
  on public.promotion_campaigns;
create trigger promotion_campaigns_guard_state
before insert or update on public.promotion_campaigns
for each row execute function public.guard_client_state_fields(
  'status', '"draft"',
  'approved_by', 'null',
  'approved_at', 'null'
);

drop trigger if exists business_profiles_guard_state
  on public.business_profiles;
create trigger business_profiles_guard_state
before insert or update on public.business_profiles
for each row execute function public.guard_client_state_fields(
  'verified', 'false',
  'status', '"pending_review"'
);

drop trigger if exists marketplace_products_guard_state
  on public.marketplace_products;
create trigger marketplace_products_guard_state
before insert or update on public.marketplace_products
for each row execute function public.guard_client_state_fields(
  'status', '"draft"'
);

drop trigger if exists creator_profiles_guard_state on public.creator_profiles;
create trigger creator_profiles_guard_state
before insert or update on public.creator_profiles
for each row execute function public.guard_client_state_fields(
  'monetization_status', '"not_started"'
);

drop trigger if exists scheduled_posts_guard_state on public.scheduled_posts;
create trigger scheduled_posts_guard_state
before insert or update on public.scheduled_posts
for each row execute function public.guard_client_state_fields(
  'status', '"scheduled"',
  'published_post_id', 'null'
);

drop trigger if exists brand_profiles_guard_state on public.brand_profiles;
create trigger brand_profiles_guard_state
before insert or update on public.brand_profiles
for each row execute function public.guard_client_state_fields(
  'verification_status', '"pending"'
);

drop trigger if exists partnership_campaigns_guard_state
  on public.partnership_campaigns;
create trigger partnership_campaigns_guard_state
before insert or update on public.partnership_campaigns
for each row execute function public.guard_client_state_fields(
  'status', '"draft"'
);

drop trigger if exists posts_protect_server_fields on public.posts;
create trigger posts_protect_server_fields
before insert or update on public.posts
for each row execute function public.protect_post_server_fields();

-- Backfill existing Auth identities without overwriting existing profile/role rows.
insert into public.profiles (id, display_name, avatar_url, created_at, updated_at)
select
  u.id,
  coalesce(u.raw_user_meta_data->>'full_name', split_part(u.email, '@', 1)),
  u.raw_user_meta_data->>'avatar_url',
  u.created_at,
  u.created_at
from auth.users u
on conflict (id) do nothing;

insert into public.roles (user_id, role)
select u.id, 'member'
from auth.users u
on conflict (user_id) do nothing;

-- Replace overlapping RLS policy definitions with one final policy per action.
drop policy if exists "roles own read" on public.roles;
create policy "roles own read" on public.roles for select to authenticated
using (user_id = auth.uid() or public.is_connectbook_admin());

drop policy if exists "profiles public read" on public.profiles;
create policy "profiles public read" on public.profiles for select to anon, authenticated
using (
  visibility = 'public'
  or id = auth.uid()
  or public.is_connectbook_admin()
  or (
    visibility = 'followers'
    and exists (
      select 1
      from public.follows f
      where f.following_id = profiles.id
        and f.follower_id = auth.uid()
        and f.status = 'accepted'
    )
  )
);

drop policy if exists "profiles owner update" on public.profiles;
create policy "profiles owner update" on public.profiles for update to authenticated
using (id = auth.uid() or public.is_connectbook_admin())
with check (id = auth.uid() or public.is_connectbook_admin());

drop policy if exists "reports own create" on public.reports;
create policy "reports own create" on public.reports for insert to authenticated
with check (reporter_id = auth.uid() and status = 'open');

drop policy if exists "posts visible read" on public.posts;
create policy "posts visible read" on public.posts for select to anon, authenticated
using (
  author_id = auth.uid()
  or public.is_connectbook_admin()
  or (
    moderation_status = 'visible'
    and (
      visibility = 'public'
      or (
        visibility = 'followers'
        and exists (
          select 1
          from public.follows f
          where f.following_id = posts.author_id
            and f.follower_id = auth.uid()
            and f.status = 'accepted'
        )
      )
    )
  )
);

drop policy if exists "post media public read" on public.post_media;
create policy "post media public read" on public.post_media for select to anon, authenticated
using (
  exists (
    select 1
    from public.posts p
    where p.id = post_id
      and (
        p.author_id = auth.uid()
        or (
          p.moderation_status = 'visible'
          and (
            p.visibility = 'public'
            or public.is_connectbook_admin()
            or (
              p.visibility = 'followers'
              and exists (
                select 1
                from public.follows f
                where f.following_id = p.author_id
                  and f.follower_id = auth.uid()
                  and f.status = 'accepted'
              )
            )
          )
        )
      )
  )
);

drop policy if exists "post media owner write" on public.post_media;
create policy "post media owner write" on public.post_media for all to authenticated
using (
  public.is_connectbook_admin()
  or (
    author_id = auth.uid()
    and exists (
      select 1
      from public.posts p
      where p.id = post_id
        and p.author_id = auth.uid()
    )
  )
)
with check (
  public.is_connectbook_admin()
  or (
    author_id = auth.uid()
    and exists (
      select 1
      from public.posts p
      where p.id = post_id
        and p.author_id = auth.uid()
    )
  )
);

drop policy if exists "likes read" on public.likes;
create policy "likes read" on public.likes for select to anon, authenticated
using (
  exists (
    select 1
    from public.posts p
    where p.id = post_id
      and (
        p.author_id = auth.uid()
        or public.is_connectbook_admin()
        or (
          p.moderation_status = 'visible'
          and (
            p.visibility = 'public'
            or (
              p.visibility = 'followers'
              and exists (
                select 1
                from public.follows f
                where f.following_id = p.author_id
                  and f.follower_id = auth.uid()
                  and f.status = 'accepted'
              )
            )
          )
        )
      )
  )
);

drop policy if exists "likes own insert" on public.likes;
create policy "likes own insert" on public.likes for insert to authenticated
with check (
  user_id = auth.uid()
  and exists (
    select 1
    from public.posts p
    where p.id = post_id
      and p.moderation_status = 'visible'
      and (
        p.visibility = 'public'
        or p.author_id = auth.uid()
        or (
          p.visibility = 'followers'
          and exists (
            select 1
            from public.follows f
            where f.following_id = p.author_id
              and f.follower_id = auth.uid()
              and f.status = 'accepted'
          )
        )
      )
  )
);

drop policy if exists "comments visible read" on public.comments;
create policy "comments visible read" on public.comments for select to anon, authenticated
using (
  author_id = auth.uid()
  or public.is_connectbook_admin()
  or (
    moderation_status = 'visible'
    and exists (
      select 1
      from public.posts p
      where p.id = post_id
        and p.moderation_status = 'visible'
        and (
          p.visibility = 'public'
          or p.author_id = auth.uid()
          or (
            p.visibility = 'followers'
            and exists (
              select 1
              from public.follows f
              where f.following_id = p.author_id
                and f.follower_id = auth.uid()
                and f.status = 'accepted'
            )
          )
        )
    )
  )
  and (
      comments.parent_comment_id is null
      or public.is_visible_comment_parent(
        comments.parent_comment_id,
        comments.post_id
      )
  )
);

drop policy if exists "comments own create" on public.comments;
create policy "comments own create" on public.comments for insert to authenticated
with check (
  author_id = auth.uid()
  and moderation_status = 'visible'
  and exists (
    select 1
    from public.posts p
    where p.id = post_id
      and p.moderation_status = 'visible'
      and (
        p.visibility = 'public'
        or p.author_id = auth.uid()
        or (
          p.visibility = 'followers'
          and exists (
            select 1
            from public.follows f
            where f.following_id = p.author_id
              and f.follower_id = auth.uid()
              and f.status = 'accepted'
          )
        )
      )
  )
  and (
      comments.parent_comment_id is null
      or public.is_visible_comment_parent(
        comments.parent_comment_id,
        comments.post_id
      )
  )
);

drop policy if exists "follows own read" on public.follows;
create policy "follows own read" on public.follows for select to authenticated
using (
  follower_id = auth.uid()
  or following_id = auth.uid()
  or public.is_connectbook_admin()
);

drop policy if exists "follows own insert" on public.follows;

drop policy if exists "follows own update" on public.follows;

drop policy if exists "chats participants read" on public.chats;
create policy "chats participants read" on public.chats for select to authenticated
using (public.is_chat_participant(id));

drop policy if exists "chats owner create" on public.chats;

drop policy if exists "chat participants read" on public.chat_participants;
create policy "chat participants read" on public.chat_participants for select to authenticated
using (public.is_chat_participant(chat_id));

drop policy if exists "chat participants creator manage" on public.chat_participants;
drop policy if exists "chat participants own leave" on public.chat_participants;
create policy "chat participants own leave" on public.chat_participants for delete to authenticated
using (user_id = auth.uid());

drop policy if exists "messages participants read" on public.messages;
create policy "messages participants read" on public.messages for select to authenticated
using (public.is_chat_participant(chat_id));

drop policy if exists "messages participants insert" on public.messages;
create policy "messages participants insert" on public.messages for insert to authenticated
with check (
  sender_id = auth.uid()
  and moderation_status = 'visible'
  and public.can_send_chat_message(chat_id)
);

drop policy if exists "messages admin update delete" on public.messages;

-- The preceding storage FOR ALL policies already include INSERT.
drop policy if exists "post media own upload" on storage.objects;
drop policy if exists "business media own upload" on storage.objects;

-- All ConnectBook tables are RLS protected, including tables with read-only
-- policies and server-only mutations.
alter table public.roles enable row level security;
alter table public.profiles enable row level security;
alter table public.blocked_users enable row level security;
alter table public.reports enable row level security;
alter table public.moderation_cases enable row level security;
alter table public.posts enable row level security;
alter table public.post_media enable row level security;
alter table public.likes enable row level security;
alter table public.comments enable row level security;
alter table public.follows enable row level security;
alter table public.chats enable row level security;
alter table public.chat_participants enable row level security;
alter table public.messages enable row level security;
alter table public.verification_applications enable row level security;
alter table public.verification_documents enable row level security;
alter table public.subscription_plans enable row level security;
alter table public.subscriptions enable row level security;
alter table public.ad_accounts enable row level security;
alter table public.ad_campaigns enable row level security;
alter table public.ad_creatives enable row level security;
alter table public.ad_sponsored_posts enable row level security;
alter table public.ad_events enable row level security;
alter table public.promotion_campaigns enable row level security;
alter table public.promotion_events enable row level security;
alter table public.business_profiles enable row level security;
alter table public.marketplace_categories enable row level security;
alter table public.marketplace_products enable row level security;
alter table public.orders enable row level security;
alter table public.order_events enable row level security;
alter table public.creator_profiles enable row level security;
alter table public.scheduled_posts enable row level security;
alter table public.creator_metrics enable row level security;
alter table public.brand_profiles enable row level security;
alter table public.partnership_campaigns enable row level security;
alter table public.collaboration_requests enable row level security;
alter table public.campaign_deliverables enable row level security;
alter table public.campaign_metrics enable row level security;

-- Explicit API privileges; RLS remains the row-level authorization boundary.
revoke all privileges on table
  public.roles, public.profiles, public.blocked_users, public.reports,
  public.moderation_cases, public.posts, public.post_media, public.likes,
  public.comments, public.follows, public.chats, public.chat_participants,
  public.messages, public.verification_applications,
  public.verification_documents, public.subscription_plans,
  public.subscriptions, public.ad_accounts, public.ad_campaigns,
  public.ad_creatives, public.ad_sponsored_posts, public.ad_events,
  public.promotion_campaigns, public.promotion_events,
  public.business_profiles, public.marketplace_categories,
  public.marketplace_products, public.orders, public.order_events,
  public.creator_profiles, public.scheduled_posts, public.creator_metrics,
  public.brand_profiles, public.partnership_campaigns,
  public.collaboration_requests, public.campaign_deliverables,
  public.campaign_metrics
from public, anon, authenticated;

grant select, insert, update, delete on table
  public.roles, public.profiles, public.blocked_users, public.reports,
  public.moderation_cases, public.posts, public.post_media, public.likes,
  public.comments, public.follows, public.chats, public.chat_participants,
  public.messages, public.verification_applications,
  public.verification_documents, public.subscription_plans,
  public.subscriptions, public.ad_accounts, public.ad_campaigns,
  public.ad_creatives, public.ad_sponsored_posts, public.ad_events,
  public.promotion_campaigns, public.promotion_events,
  public.business_profiles, public.marketplace_categories,
  public.marketplace_products, public.orders, public.order_events,
  public.creator_profiles, public.scheduled_posts, public.creator_metrics,
  public.brand_profiles, public.partnership_campaigns,
  public.collaboration_requests, public.campaign_deliverables,
  public.campaign_metrics
to authenticated;

revoke insert, delete on table public.profiles from authenticated;
revoke insert, update, delete on table
  public.roles, public.moderation_cases,
  public.subscription_plans, public.subscriptions, public.order_events,
  public.creator_metrics, public.campaign_metrics
from authenticated;

revoke insert, update, delete on table public.chats from authenticated;
revoke insert, update on table public.chat_participants from authenticated;
revoke update, delete on table public.messages from authenticated;
revoke insert, update on table public.follows from authenticated;
revoke delete on table public.reports, public.orders from authenticated;

grant select on table
  public.profiles, public.posts, public.post_media, public.likes,
  public.comments, public.subscription_plans, public.marketplace_categories,
  public.marketplace_products, public.business_profiles, public.follows
to anon;

grant usage on schema public to anon, authenticated;

create index if not exists profiles_visibility_created_idx
  on public.profiles (visibility, created_at desc);
create index if not exists follows_accepted_following_idx
  on public.follows (following_id, follower_id)
  where status = 'accepted';
create index if not exists comments_author_created_idx
  on public.comments (author_id, created_at desc);
create index if not exists comments_parent_comment_idx
  on public.comments (parent_comment_id)
  where parent_comment_id is not null;
create index if not exists post_media_post_sort_idx
  on public.post_media (post_id, sort_order);
create index if not exists likes_user_created_idx
  on public.likes (user_id, created_at desc);
create index if not exists blocked_users_blocked_created_idx
  on public.blocked_users (blocked_id, created_at desc);
create index if not exists chat_participants_user_joined_idx
  on public.chat_participants (user_id, joined_at desc);
create index if not exists messages_sender_created_idx
  on public.messages (sender_id, created_at desc);
create index if not exists reports_reporter_created_idx
  on public.reports (reporter_id, created_at desc);

revoke all on function public.is_connectbook_admin() from public;
grant execute on function public.is_connectbook_admin() to anon, authenticated;

revoke all on function public.is_chat_participant(uuid) from public, anon;
grant execute on function public.is_chat_participant(uuid) to authenticated;

revoke all on function public.can_send_chat_message(uuid) from public, anon;
grant execute on function public.can_send_chat_message(uuid) to authenticated;

revoke all on function public.is_visible_comment_parent(uuid, uuid)
  from public;
grant execute on function public.is_visible_comment_parent(uuid, uuid)
  to anon, authenticated;

revoke all on function public.get_or_create_direct_chat(uuid) from public, anon;
grant execute on function public.get_or_create_direct_chat(uuid) to authenticated;

revoke all on function public.follow_user(uuid) from public, anon;
grant execute on function public.follow_user(uuid) to authenticated;

revoke all on function public.accept_follow_request(uuid) from public, anon;
grant execute on function public.accept_follow_request(uuid) to authenticated;

revoke all on function public.admin_moderate_comment(uuid, text, text)
  from public, anon;
grant execute on function public.admin_moderate_comment(uuid, text, text)
  to authenticated;

do $realtime$
begin
  if not exists (
    select 1 from pg_publication where pubname = 'supabase_realtime'
  ) then
    raise exception 'Supabase Realtime publication is unavailable';
  end if;

  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'messages'
  ) then
    execute 'alter publication supabase_realtime add table public.messages';
  end if;
end;
$realtime$;
