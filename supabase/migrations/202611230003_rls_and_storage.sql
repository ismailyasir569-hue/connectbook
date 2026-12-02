-- Row Level Security policies and Storage configuration for ConnectBook.

-- Prevent users from elevating privileged profile fields or moderation state.
create or replace function public.protect_profile_privileges()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if not public.is_connectbook_admin() then
    if (new.verified is distinct from old.verified)
      or (new.premium is distinct from old.premium)
      or (new.is_creator is distinct from old.is_creator)
      or (new.is_business is distinct from old.is_business) then
      raise exception 'privileged profile fields require server authorization';
    end if;
  end if;
  return new;
end;
$$;
create trigger profiles_protect_privileges
before update on public.profiles
for each row execute function public.protect_profile_privileges();

create or replace function public.protect_post_server_fields()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if not public.is_connectbook_admin() then
    new.like_count := old.like_count;
    new.comment_count := old.comment_count;
    new.moderation_status := old.moderation_status;
  end if;
  return new;
end;
$$;

drop trigger if exists posts_protect_server_fields on public.posts;
create trigger posts_protect_server_fields
before update on public.posts
for each row execute function public.protect_post_server_fields();

-- Roles: users can read only their own role; privileged assignments are server-only.
create policy "roles own read" on public.roles for select
using (user_id = auth.uid() or public.is_connectbook_admin());

-- Profiles.
create policy "profiles public read" on public.profiles for select
using (visibility = 'public' or id = auth.uid() or public.is_connectbook_admin());
create policy "profiles owner update" on public.profiles for update
using (id = auth.uid() or public.is_connectbook_admin())
with check (id = auth.uid() or public.is_connectbook_admin());

-- Blocking and reports.
create policy "blocks own read" on public.blocked_users for select
using (blocker_id = auth.uid() or public.is_connectbook_admin());
create policy "blocks own insert" on public.blocked_users for insert
with check (blocker_id = auth.uid());
create policy "blocks own delete" on public.blocked_users for delete
using (blocker_id = auth.uid() or public.is_connectbook_admin());

create policy "reports own create" on public.reports for insert
with check (reporter_id = auth.uid());
create policy "reports own and admins read" on public.reports for select
using (reporter_id = auth.uid() or public.is_connectbook_admin());
create policy "reports admin update" on public.reports for update
using (public.is_connectbook_admin())
with check (public.is_connectbook_admin());

create policy "moderation admin read" on public.moderation_cases for select
using (public.is_connectbook_admin());
create policy "moderation admin write" on public.moderation_cases for all
using (public.is_connectbook_admin())
with check (public.is_connectbook_admin());

-- Social posts, media, likes and comments.
create policy "posts visible read" on public.posts for select
using ((moderation_status = 'visible' and visibility = 'public') or author_id = auth.uid() or public.is_connectbook_admin());
create policy "posts owner create" on public.posts for insert
with check (author_id = auth.uid() and moderation_status = 'visible');
create policy "posts owner update" on public.posts for update
using (author_id = auth.uid() or public.is_connectbook_admin())
with check (author_id = auth.uid() or public.is_connectbook_admin());
create policy "posts owner delete" on public.posts for delete
using (author_id = auth.uid() or public.is_connectbook_admin());

create policy "post media public read" on public.post_media for select
using (exists (select 1 from public.posts p where p.id = post_id and p.moderation_status = 'visible'));
create policy "post media owner write" on public.post_media for all
using (author_id = auth.uid() or public.is_connectbook_admin())
with check (author_id = auth.uid() or public.is_connectbook_admin());

create policy "likes read" on public.likes for select using (true);
create policy "likes own insert" on public.likes for insert with check (user_id = auth.uid());
create policy "likes own delete" on public.likes for delete using (user_id = auth.uid() or public.is_connectbook_admin());

create policy "comments visible read" on public.comments for select
using (moderation_status = 'visible' or author_id = auth.uid() or public.is_connectbook_admin());
create policy "comments own create" on public.comments for insert
with check (author_id = auth.uid() and moderation_status = 'visible');
create policy "comments owner update" on public.comments for update
using (author_id = auth.uid() or public.is_connectbook_admin())
with check (author_id = auth.uid() or public.is_connectbook_admin());
create policy "comments owner delete" on public.comments for delete
using (author_id = auth.uid() or public.is_connectbook_admin());

create policy "follows own read" on public.follows for select
using (follower_id = auth.uid() or following_id = auth.uid() or public.is_connectbook_admin());
create policy "follows own insert" on public.follows for insert with check (follower_id = auth.uid());
create policy "follows own delete" on public.follows for delete
using (follower_id = auth.uid() or following_id = auth.uid() or public.is_connectbook_admin());

-- Private chats and direct messages.
create policy "chats participants read" on public.chats for select
using (exists (select 1 from public.chat_participants cp where cp.chat_id = id and cp.user_id = auth.uid()) or public.is_connectbook_admin());
create policy "chats owner create" on public.chats for insert with check (created_by = auth.uid());

create policy "chat participants read" on public.chat_participants for select
using (exists (select 1 from public.chat_participants cp where cp.chat_id = chat_id and cp.user_id = auth.uid()) or public.is_connectbook_admin());
create policy "chat participants creator manage" on public.chat_participants for all
using (exists (select 1 from public.chats c where c.id = chat_id and c.created_by = auth.uid()) or public.is_connectbook_admin())
with check (exists (select 1 from public.chats c where c.id = chat_id and c.created_by = auth.uid()) or public.is_connectbook_admin());

create policy "messages participants read" on public.messages for select
using (exists (select 1 from public.chat_participants cp where cp.chat_id = messages.chat_id and cp.user_id = auth.uid()) or public.is_connectbook_admin());
create policy "messages participants insert" on public.messages for insert
with check (sender_id = auth.uid() and exists (select 1 from public.chat_participants cp where cp.chat_id = messages.chat_id and cp.user_id = auth.uid()));
create policy "messages admin update delete" on public.messages for all
using (public.is_connectbook_admin())
with check (public.is_connectbook_admin());

-- Verification: private submissions, owner read, admin review.
create policy "verification owner read" on public.verification_applications for select
using (user_id = auth.uid() or public.is_connectbook_admin());
create policy "verification owner create" on public.verification_applications for insert
with check (user_id = auth.uid() and status = 'pending');
create policy "verification owner update pending" on public.verification_applications for update
using (user_id = auth.uid() and status = 'pending')
with check (user_id = auth.uid() and status = 'pending');
create policy "verification admin update" on public.verification_applications for update
using (public.is_connectbook_admin())
with check (public.is_connectbook_admin());

create policy "verification documents owner read" on public.verification_documents for select
using (user_id = auth.uid() or public.is_connectbook_admin());
create policy "verification documents owner insert" on public.verification_documents for insert
with check (user_id = auth.uid());
create policy "verification documents admin delete" on public.verification_documents for delete
using (public.is_connectbook_admin());

-- Premium subscriptions are read-only to clients. Provider webhooks update through a server key.
create policy "plans public read" on public.subscription_plans for select using (is_active = true);
create policy "subscriptions owner read" on public.subscriptions for select
using (user_id = auth.uid() or public.is_connectbook_admin());

-- Advertising, promotion and analytics.
create policy "ad accounts owner read" on public.ad_accounts for select
using (owner_id = auth.uid() or public.is_connectbook_admin());
create policy "ad accounts owner insert" on public.ad_accounts for insert with check (owner_id = auth.uid());
create policy "ad accounts owner update" on public.ad_accounts for update
using (owner_id = auth.uid() or public.is_connectbook_admin())
with check (owner_id = auth.uid() or public.is_connectbook_admin());

create policy "ad campaigns owner read" on public.ad_campaigns for select
using (owner_id = auth.uid() or public.is_connectbook_admin());
create policy "ad campaigns owner insert" on public.ad_campaigns for insert
with check (owner_id = auth.uid() and status = 'draft');
create policy "ad campaigns owner update" on public.ad_campaigns for update
using (owner_id = auth.uid() or public.is_connectbook_admin())
with check (owner_id = auth.uid() or public.is_connectbook_admin());

create policy "ad creatives owner read" on public.ad_creatives for select
using (exists (select 1 from public.ad_campaigns c where c.id = campaign_id and (c.owner_id = auth.uid() or public.is_connectbook_admin())));
create policy "ad creatives owner insert" on public.ad_creatives for insert
with check (exists (select 1 from public.ad_campaigns c where c.id = campaign_id and c.owner_id = auth.uid()) and status = 'pending_review');
create policy "ad creatives owner update" on public.ad_creatives for update
using (exists (select 1 from public.ad_campaigns c where c.id = campaign_id and c.owner_id = auth.uid()) or public.is_connectbook_admin())
with check (exists (select 1 from public.ad_campaigns c where c.id = campaign_id and c.owner_id = auth.uid()) or public.is_connectbook_admin());

create policy "sponsored posts owner read" on public.ad_sponsored_posts for select
using (exists (select 1 from public.ad_campaigns c where c.id = campaign_id and (c.owner_id = auth.uid() or public.is_connectbook_admin())));
create policy "sponsored posts owner insert" on public.ad_sponsored_posts for insert
with check (exists (select 1 from public.ad_campaigns c where c.id = campaign_id and c.owner_id = auth.uid()) and status = 'pending_review');

create policy "ad events campaign owner read" on public.ad_events for select
using (exists (select 1 from public.ad_campaigns c where c.id = campaign_id and (c.owner_id = auth.uid() or public.is_connectbook_admin())));

create policy "promotion owner read" on public.promotion_campaigns for select
using (owner_id = auth.uid() or public.is_connectbook_admin());
create policy "promotion owner insert" on public.promotion_campaigns for insert
with check (owner_id = auth.uid() and status = 'draft');
create policy "promotion owner update" on public.promotion_campaigns for update
using (owner_id = auth.uid() or public.is_connectbook_admin())
with check (owner_id = auth.uid() or public.is_connectbook_admin());
create policy "promotion events owner read" on public.promotion_events for select
using (exists (select 1 from public.promotion_campaigns c where c.id = campaign_id and (c.owner_id = auth.uid() or public.is_connectbook_admin())));

-- Marketplace.
create policy "categories public read" on public.marketplace_categories for select using (is_active = true);
create policy "business owner read" on public.business_profiles for select
using (status = 'active' or owner_id = auth.uid() or public.is_connectbook_admin());
create policy "business owner create" on public.business_profiles for insert
with check (owner_id = auth.uid() and status = 'pending_review');
create policy "business owner update" on public.business_profiles for update
using (owner_id = auth.uid() or public.is_connectbook_admin())
with check (owner_id = auth.uid() or public.is_connectbook_admin());

create policy "products public read" on public.marketplace_products for select
using (status = 'active' or seller_id = auth.uid() or public.is_connectbook_admin());
create policy "products seller insert" on public.marketplace_products for insert
with check (seller_id = auth.uid() and status = 'draft');
create policy "products seller update" on public.marketplace_products for update
using (seller_id = auth.uid() or public.is_connectbook_admin())
with check (seller_id = auth.uid() or public.is_connectbook_admin());
create policy "products seller delete" on public.marketplace_products for delete
using (seller_id = auth.uid() or public.is_connectbook_admin());

create policy "orders participants read" on public.orders for select
using (buyer_id = auth.uid() or seller_id = auth.uid() or public.is_connectbook_admin());
create policy "orders buyer create" on public.orders for insert
with check (buyer_id = auth.uid() and status = 'pending');
create policy "order events participants read" on public.order_events for select
using (exists (select 1 from public.orders o where o.id = order_id and (o.buyer_id = auth.uid() or o.seller_id = auth.uid())) or public.is_connectbook_admin());

-- Creator tools.
create policy "creator profiles own read" on public.creator_profiles for select
using (user_id = auth.uid() or public.is_connectbook_admin());
create policy "creator profiles own create" on public.creator_profiles for insert
with check (user_id = auth.uid());
create policy "creator profiles own update" on public.creator_profiles for update
using (user_id = auth.uid() or public.is_connectbook_admin())
with check (user_id = auth.uid() or public.is_connectbook_admin());

create policy "scheduled posts owner read" on public.scheduled_posts for select
using (creator_id = auth.uid() or public.is_connectbook_admin());
create policy "scheduled posts owner create" on public.scheduled_posts for insert
with check (creator_id = auth.uid());
create policy "scheduled posts owner update" on public.scheduled_posts for update
using (creator_id = auth.uid() or public.is_connectbook_admin())
with check (creator_id = auth.uid() or public.is_connectbook_admin());

create policy "creator metrics owner read" on public.creator_metrics for select
using (creator_id = auth.uid() or public.is_connectbook_admin());

-- Brand partnerships.
create policy "brand profiles owner read" on public.brand_profiles for select
using (owner_id = auth.uid() or public.is_connectbook_admin());
create policy "brand profiles owner create" on public.brand_profiles for insert
with check (owner_id = auth.uid() and verification_status = 'pending');
create policy "brand profiles owner update" on public.brand_profiles for update
using (owner_id = auth.uid() or public.is_connectbook_admin())
with check (owner_id = auth.uid() or public.is_connectbook_admin());

create policy "partnerships participants read" on public.partnership_campaigns for select
using (exists (select 1 from public.brand_profiles b where b.id = brand_id and b.owner_id = auth.uid()) or public.is_connectbook_admin());
create policy "partnerships brand insert" on public.partnership_campaigns for insert
with check (exists (select 1 from public.brand_profiles b where b.id = brand_id and b.owner_id = auth.uid()) and status = 'draft');
create policy "partnerships brand update" on public.partnership_campaigns for update
using (exists (select 1 from public.brand_profiles b where b.id = brand_id and b.owner_id = auth.uid()) or public.is_connectbook_admin())
with check (exists (select 1 from public.brand_profiles b where b.id = brand_id and b.owner_id = auth.uid()) or public.is_connectbook_admin());

create policy "collaboration participants read" on public.collaboration_requests for select
using (creator_id = auth.uid() or exists (select 1 from public.brand_profiles b where b.id = brand_id and b.owner_id = auth.uid()) or public.is_connectbook_admin());
create policy "collaboration brand create" on public.collaboration_requests for insert
with check (exists (select 1 from public.brand_profiles b where b.id = brand_id and b.owner_id = auth.uid()) and status = 'pending');
create policy "collaboration participants update" on public.collaboration_requests for update
using (creator_id = auth.uid() or exists (select 1 from public.brand_profiles b where b.id = brand_id and b.owner_id = auth.uid()) or public.is_connectbook_admin())
with check (creator_id = auth.uid() or exists (select 1 from public.brand_profiles b where b.id = brand_id and b.owner_id = auth.uid()) or public.is_connectbook_admin());

create policy "deliverables participants read" on public.campaign_deliverables for select
using (exists (select 1 from public.collaboration_requests r where r.id = collaboration_id and (r.creator_id = auth.uid() or exists (select 1 from public.brand_profiles b where b.id = r.brand_id and b.owner_id = auth.uid()))) or public.is_connectbook_admin());
create policy "deliverables creator create" on public.campaign_deliverables for insert
with check (exists (select 1 from public.collaboration_requests r where r.id = collaboration_id and r.creator_id = auth.uid()) and status = 'draft');
create policy "deliverables participants update" on public.campaign_deliverables for update
using (exists (select 1 from public.collaboration_requests r where r.id = collaboration_id and (r.creator_id = auth.uid() or exists (select 1 from public.brand_profiles b where b.id = r.brand_id and b.owner_id = auth.uid()))) or public.is_connectbook_admin())
with check (exists (select 1 from public.collaboration_requests r where r.id = collaboration_id and (r.creator_id = auth.uid() or exists (select 1 from public.brand_profiles b where b.id = r.brand_id and b.owner_id = auth.uid()))) or public.is_connectbook_admin());

create policy "campaign metrics participants read" on public.campaign_metrics for select
using (exists (select 1 from public.partnership_campaigns p join public.brand_profiles b on b.id = p.brand_id where p.id = campaign_id and (b.owner_id = auth.uid() or collaboration_id in (select id from public.collaboration_requests where creator_id = auth.uid()))) or public.is_connectbook_admin());

-- Storage buckets.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('avatars', 'avatars', true, 5242880, array['image/jpeg','image/png','image/webp']),
  ('post-media', 'post-media', true, 52428800, array['image/jpeg','image/png','image/webp','video/mp4','video/quicktime']),
  ('business-media', 'business-media', true, 10485760, array['image/jpeg','image/png','image/webp']),
  ('verification-private', 'verification-private', false, 10485760, array['application/pdf','image/jpeg','image/png','image/webp'])
on conflict (id) do update set
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

-- Public read storage.
create policy "avatars public read" on storage.objects for select
using (bucket_id = 'avatars');
create policy "post media public read" on storage.objects for select
using (bucket_id = 'post-media');
create policy "business media public read" on storage.objects for select
using (bucket_id = 'business-media');

-- Authenticated users upload to their own first path segment.
create policy "avatars own upload" on storage.objects for insert
with check (bucket_id = 'avatars' and auth.uid()::text = (storage.foldername(name))[1]);
create policy "avatars own update" on storage.objects for update
using (bucket_id = 'avatars' and auth.uid()::text = (storage.foldername(name))[1]);
create policy "avatars own delete" on storage.objects for delete
using (bucket_id = 'avatars' and auth.uid()::text = (storage.foldername(name))[1]);

create policy "post media own upload" on storage.objects for insert
with check (bucket_id = 'post-media' and auth.uid()::text = (storage.foldername(name))[1]);
create policy "post media own manage" on storage.objects for all
using (bucket_id = 'post-media' and auth.uid()::text = (storage.foldername(name))[1]);

create policy "business media own upload" on storage.objects for insert
with check (bucket_id = 'business-media' and auth.uid()::text = (storage.foldername(name))[1]);
create policy "business media own manage" on storage.objects for all
using (bucket_id = 'business-media' and auth.uid()::text = (storage.foldername(name))[1]);

-- Verification documents are private and owner/admin only.
create policy "verification private owner read" on storage.objects for select
using (bucket_id = 'verification-private' and (auth.uid()::text = (storage.foldername(name))[1] or public.is_connectbook_admin()));
create policy "verification private owner upload" on storage.objects for insert
with check (bucket_id = 'verification-private' and auth.uid()::text = (storage.foldername(name))[1]);
create policy "verification private owner delete" on storage.objects for delete
using (bucket_id = 'verification-private' and (auth.uid()::text = (storage.foldername(name))[1] or public.is_connectbook_admin()));

create policy "ad events insert signed in" on public.ad_events for insert
with check (auth.uid() is not null);

create policy "promotion events insert signed in" on public.promotion_events for insert
with check (auth.uid() is not null);
