-- ConnectBook server-authoritative counters and baseline catalog data.

create or replace function public.sync_post_like_count()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_op = 'INSERT' then
    update public.posts set like_count = like_count + 1 where id = new.post_id;
  elsif tg_op = 'DELETE' then
    update public.posts set like_count = greatest(like_count - 1, 0) where id = old.post_id;
  end if;
  return coalesce(new, old);
end;
$$;

drop trigger if exists likes_sync_post_count on public.likes;
create trigger likes_sync_post_count
after insert or delete on public.likes
for each row execute function public.sync_post_like_count();

create or replace function public.sync_post_comment_count()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_op = 'INSERT' then
    update public.posts set comment_count = comment_count + 1 where id = new.post_id;
  elsif tg_op = 'DELETE' then
    update public.posts set comment_count = greatest(comment_count - 1, 0) where id = old.post_id;
  end if;
  return coalesce(new, old);
end;
$$;

drop trigger if exists comments_sync_post_count on public.comments;
create trigger comments_sync_post_count
after insert or delete on public.comments
for each row execute function public.sync_post_comment_count();

create or replace function public.create_order_event()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  actor uuid;
begin
  actor := auth.uid();
  insert into public.order_events(order_id, actor_id, from_status, to_status, note)
  values (new.id, actor, old.status, new.status, 'Order status changed');
  return new;
end;
$$;

drop trigger if exists orders_create_event on public.orders;
create trigger orders_create_event
after update of status on public.orders
for each row when (old.status is distinct from new.status)
execute function public.create_order_event();

-- Baseline public catalog. These plans do not activate billing.
insert into public.marketplace_categories (name, slug, sort_order)
values
  ('Electronics', 'electronics', 10),
  ('Fashion', 'fashion', 20),
  ('Food', 'food', 30),
  ('Services', 'services', 40),
  ('Vehicles', 'vehicles', 50),
  ('Property', 'property', 60),
  ('Education', 'education', 70),
  ('Other', 'other', 80)
on conflict (slug) do update set
  name = excluded.name,
  sort_order = excluded.sort_order,
  is_active = true;

insert into public.subscription_plans (code, name, description, currency, monthly_amount_minor, yearly_amount_minor, entitlements, is_active)
values
  ('free', 'Free', 'Connect, share, and use the free ConnectBook experience.', 'GHS', 0, 0,
   '{"ad_free":false,"analytics":"basic","profile_customization":"basic"}'::jsonb, true),
  ('premium_monthly', 'Premium Monthly', 'Ad-free experience and advanced account analytics.', 'GHS', 2999, 29990,
   '{"ad_free":true,"analytics":"advanced","profile_customization":"premium"}'::jsonb, true)
on conflict (code) do update set
  name = excluded.name,
  description = excluded.description,
  currency = excluded.currency,
  monthly_amount_minor = excluded.monthly_amount_minor,
  yearly_amount_minor = excluded.yearly_amount_minor,
  entitlements = excluded.entitlements,
  is_active = true;

create index if not exists posts_published_idx on public.posts(published_at desc) where published_at is not null;
create index if not exists marketplace_product_status_category_idx on public.marketplace_products(status, category_id);
create index if not exists scheduled_posts_due_idx on public.scheduled_posts(status, scheduled_for);
create index if not exists verification_status_idx on public.verification_applications(status, submitted_at desc);
create index if not exists promotion_status_idx on public.promotion_campaigns(status, created_at desc);
create index if not exists ad_campaign_status_idx on public.ad_campaigns(status, created_at desc);
