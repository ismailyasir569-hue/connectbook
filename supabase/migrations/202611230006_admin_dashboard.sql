-- Secure admin dashboard reads and privileged actions.

create or replace function public.admin_dashboard_overview()
returns jsonb
language plpgsql
stable
security definer
set search_path = public, auth, pg_temp
as $$
begin
  if auth.uid() is null or not public.is_connectbook_admin() then
    raise exception 'administrator access required' using errcode = '42501';
  end if;

  return jsonb_build_object(
    'totalUsers', (select count(*) from auth.users),
    'activeUsers30d', (
      select count(*)
      from auth.users
      where last_sign_in_at >= now() - interval '30 days'
    ),
    'totalPosts', (select count(*) from public.posts),
    'openReports', (
      select count(*) from public.reports where status = 'open'
    ),
    'totalReports', (select count(*) from public.reports),
    'activeSubscriptions', (
      select count(*)
      from public.subscriptions
      where status in ('active', 'trialing')
    ),
    'revenueMinor', null,
    'revenueAvailable', false
  );
end;
$$;

create or replace function public.admin_dashboard_activity(p_days integer default 30)
returns table (
  day date,
  "newUsers" bigint,
  "newPosts" bigint,
  reports bigint
)
language plpgsql
stable
security definer
set search_path = public, auth, pg_temp
as $$
begin
  if auth.uid() is null or not public.is_connectbook_admin() then
    raise exception 'administrator access required' using errcode = '42501';
  end if;
  if p_days is null or p_days < 7 or p_days > 90 then
    raise exception 'activity range must be between 7 and 90 days'
      using errcode = '22023';
  end if;

  return query
  with days as (
    select gs.generated_day::date as activity_day
    from generate_series(
      current_date - (p_days - 1),
      current_date,
      interval '1 day'
    ) as gs(generated_day)
  )
  select
    days.activity_day,
    (
      select count(*)
      from auth.users u
      where u.created_at >= (days.activity_day::timestamp at time zone 'UTC')
        and u.created_at < ((days.activity_day + 1)::timestamp at time zone 'UTC')
    ),
    (
      select count(*)
      from public.posts p
      where p.created_at >= (days.activity_day::timestamp at time zone 'UTC')
        and p.created_at < ((days.activity_day + 1)::timestamp at time zone 'UTC')
    ),
    (
      select count(*)
      from public.reports r
      where r.created_at >= (days.activity_day::timestamp at time zone 'UTC')
        and r.created_at < ((days.activity_day + 1)::timestamp at time zone 'UTC')
    )
  from days
  order by days.activity_day;
end;
$$;

create or replace function public.admin_set_user_role(
  p_user_id uuid,
  p_role text
)
returns void
language plpgsql
security definer
set search_path = public, auth, pg_temp
as $$
begin
  if auth.uid() is null or not exists (
    select 1
    from public.roles
    where user_id = auth.uid()
      and role = 'admin'
  ) then
    raise exception 'administrator access required' using errcode = '42501';
  end if;
  perform pg_advisory_xact_lock(714208361);
  if not exists (
    select 1
    from public.roles
    where user_id = auth.uid()
      and role = 'admin'
  ) then
    raise exception 'administrator access required' using errcode = '42501';
  end if;
  if p_role is null or p_role not in ('member', 'moderator', 'admin') then
    raise exception 'invalid role' using errcode = '22023';
  end if;
  if not exists (select 1 from auth.users where id = p_user_id) then
    raise exception 'user not found' using errcode = 'P0002';
  end if;
  if p_role <> 'admin'
    and exists (
      select 1
      from public.roles
      where user_id = p_user_id
        and role = 'admin'
    )
    and (select count(*) from public.roles where role = 'admin') <= 1 then
    raise exception 'cannot remove the last administrator' using errcode = '23514';
  end if;

  insert into public.roles (user_id, role, granted_by, granted_at)
  values (p_user_id, p_role, auth.uid(), timezone('utc', now()))
  on conflict (user_id) do update
  set role = excluded.role,
      granted_by = excluded.granted_by,
      granted_at = excluded.granted_at;
end;
$$;

create or replace function public.admin_moderate_post(
  p_post_id uuid,
  p_status text,
  p_reason text
)
returns void
language plpgsql
security definer
set search_path = public, auth, pg_temp
as $$
declare
  post_author uuid;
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

  select author_id into post_author
  from public.posts
  where id = p_post_id
  for update;
  if not found then
    raise exception 'post not found' using errcode = 'P0002';
  end if;

  update public.posts
  set moderation_status = p_status,
      updated_at = timezone('utc', now())
  where id = p_post_id;

  case_action := case when p_status = 'removed' then 'content_removed' else 'review' end;
  case_status := case when p_status = 'under_review' then 'investigating' else 'resolved' end;
  insert into public.moderation_cases (
    subject_id, action, status, reviewer_id, notes, resolved_at
  )
  values (
    post_author,
    case_action,
    case_status,
    auth.uid(),
    trim(p_reason),
    case when case_status = 'resolved' then timezone('utc', now()) else null end
  );
end;
$$;

create or replace function public.admin_update_report(
  p_report_id uuid,
  p_status text,
  p_resolution text
)
returns void
language plpgsql
security definer
set search_path = public, auth, pg_temp
as $$
begin
  if auth.uid() is null or not public.is_connectbook_admin() then
    raise exception 'moderator access required' using errcode = '42501';
  end if;
  if p_status is null or p_status not in ('open', 'reviewing', 'resolved', 'dismissed')
    or length(coalesce(p_resolution, '')) > 2000
    or (p_status in ('resolved', 'dismissed')
      and length(trim(coalesce(p_resolution, ''))) = 0) then
    raise exception 'invalid report status or resolution' using errcode = '22023';
  end if;

  update public.reports
  set status = p_status,
      resolution = nullif(trim(p_resolution), ''),
      resolved_by = case
        when p_status in ('resolved', 'dismissed') then auth.uid()
        else null
      end,
      resolved_at = case
        when p_status in ('resolved', 'dismissed') then timezone('utc', now())
        else null
      end
  where id = p_report_id;

  if not found then
    raise exception 'report not found' using errcode = 'P0002';
  end if;
end;
$$;

revoke all on function public.admin_dashboard_overview() from public, anon;
revoke all on function public.admin_dashboard_activity(integer) from public, anon;
revoke all on function public.admin_set_user_role(uuid, text) from public, anon;
revoke all on function public.admin_moderate_post(uuid, text, text) from public, anon;
revoke all on function public.admin_update_report(uuid, text, text) from public, anon;

grant execute on function public.admin_dashboard_overview() to authenticated;
grant execute on function public.admin_dashboard_activity(integer) to authenticated;
grant execute on function public.admin_set_user_role(uuid, text) to authenticated;
grant execute on function public.admin_moderate_post(uuid, text, text) to authenticated;
grant execute on function public.admin_update_report(uuid, text, text) to authenticated;
