-- Additive RLS hardening for deployments that have not yet applied migrations.
-- This migration can be applied after 202611230004_triggers_indexes.sql.

create or replace function public.is_chat_participant(target_chat_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.chat_participants
    where chat_id = target_chat_id
      and user_id = auth.uid()
  );
$$;

revoke all on function public.is_chat_participant(uuid) from public;
grant execute on function public.is_chat_participant(uuid) to authenticated;
grant execute on function public.is_chat_participant(uuid) to anon;

drop policy if exists "chats participants read" on public.chats;
create policy "chats participants read" on public.chats for select
using (public.is_chat_participant(id) or public.is_connectbook_admin());

drop policy if exists "chat participants read" on public.chat_participants;
create policy "chat participants read" on public.chat_participants for select
using (public.is_chat_participant(chat_id) or public.is_connectbook_admin());

drop policy if exists "messages participants read" on public.messages;
create policy "messages participants read" on public.messages for select
using (public.is_chat_participant(chat_id) or public.is_connectbook_admin());

drop policy if exists "profiles public read" on public.profiles;
create policy "profiles public read" on public.profiles for select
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

drop policy if exists "posts visible read" on public.posts;
create policy "posts visible read" on public.posts for select
using (
  (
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
  or author_id = auth.uid()
  or public.is_connectbook_admin()
);

drop policy if exists "post media public read" on public.post_media;
create policy "post media public read" on public.post_media for select
using (
  exists (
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
  or public.is_connectbook_admin()
);

drop policy if exists "likes read" on public.likes;
create policy "likes read" on public.likes for select
using (
  exists (
    select 1
    from public.posts p
    where p.id = post_id
      and (
        p.visibility = 'public'
        or p.author_id = auth.uid()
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
);

drop policy if exists "ad campaigns owner insert" on public.ad_campaigns;
create policy "ad campaigns owner insert" on public.ad_campaigns for insert
with check (
  owner_id = auth.uid()
  and status = 'draft'
  and exists (
    select 1
    from public.ad_accounts a
    where a.id = account_id
      and a.owner_id = auth.uid()
  )
);

drop policy if exists "ad campaigns owner update" on public.ad_campaigns;
create policy "ad campaigns owner update" on public.ad_campaigns for update
using (owner_id = auth.uid() or public.is_connectbook_admin())
with check (
  public.is_connectbook_admin()
  or (
    owner_id = auth.uid()
    and exists (
      select 1
      from public.ad_accounts a
      where a.id = account_id
        and a.owner_id = auth.uid()
    )
  )
);

drop policy if exists "ad events insert signed in" on public.ad_events;
create policy "ad events insert signed in" on public.ad_events for insert
with check (
  auth.uid() is not null
  and (viewer_id is null or viewer_id = auth.uid())
  and exists (
    select 1
    from public.ad_campaigns c
    where c.id = campaign_id
      and c.status in ('approved', 'running')
  )
  and (
    creative_id is null
    or exists (
      select 1
      from public.ad_creatives ac
      where ac.id = creative_id
        and ac.campaign_id = campaign_id
        and ac.status = 'approved'
    )
  )
);

drop policy if exists "promotion events insert signed in" on public.promotion_events;
create policy "promotion events insert signed in" on public.promotion_events for insert
with check (
  auth.uid() is not null
  and (viewer_id is null or viewer_id = auth.uid())
  and exists (
    select 1
    from public.promotion_campaigns c
    where c.id = campaign_id
      and c.status in ('approved', 'running')
  )
);
