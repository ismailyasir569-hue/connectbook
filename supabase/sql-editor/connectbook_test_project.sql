-- ConnectBook SQL Editor bundle; source migrations are included verbatim below.
-- Target only: a fresh, dedicated non-production Supabase test project.
-- SQL Editor cannot verify the selected project ref; confirm it in Studio first.
-- This script has not been executed against any database.
-- One-time use. A failed preflight aborts the transaction; do not remove the guards.

BEGIN;

DO $connectbook_preflight$
DECLARE
  matching_history boolean;
BEGIN
  IF EXISTS (
    SELECT 1
    FROM information_schema.tables
    WHERE table_schema = 'public'
  ) THEN
    RAISE EXCEPTION 'ConnectBook SQL bundle requires an empty public schema; no changes applied';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM storage.buckets
    WHERE id IN ('avatars', 'post-media', 'business-media', 'verification-private')
  ) THEN
    RAISE EXCEPTION 'A ConnectBook storage bucket already exists; inspect configuration before applying';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_policies
    WHERE schemaname = 'storage'
      AND policyname IN (
        'avatars public read', 'post media public read', 'business media public read',
        'avatars own upload', 'avatars own update', 'avatars own delete',
        'post media own upload', 'post media own manage',
        'business media own upload', 'business media own manage',
        'verification private owner read', 'verification private owner upload',
        'verification private owner delete'
      )
  ) THEN
    RAISE EXCEPTION 'A ConnectBook storage policy already exists; inspect policy state before applying';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_trigger
    WHERE tgrelid = 'auth.users'::regclass
      AND tgname = 'on_auth_user_created'
      AND NOT tgisinternal
  ) THEN
    RAISE EXCEPTION 'ConnectBook Auth trigger already exists; inspect trigger state before applying';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname IN (
        'set_updated_at', 'is_connectbook_admin', 'is_connectbook_administrator',
        'handle_new_auth_user',
        'protect_profile_privileges', 'protect_post_server_fields',
        'sync_post_like_count', 'sync_post_comment_count', 'create_order_event',
        'is_chat_participant', 'admin_dashboard_overview',
        'admin_dashboard_activity', 'admin_set_user_role',
        'admin_moderate_post', 'admin_update_report',
        'can_send_chat_message', 'is_visible_comment_parent',
        'get_or_create_direct_chat', 'guard_client_state_fields',
        'guard_follow_state', 'follow_user', 'accept_follow_request',
        'guard_comment_identity', 'admin_moderate_comment',
        'transition_collaboration_request', 'moderate_collaboration_request',
        'transition_campaign_deliverable', 'moderate_campaign_deliverable',
        'moderate_verification_application'
      )
  ) THEN
    RAISE EXCEPTION 'A ConnectBook function already exists; inspect function state before applying';
  END IF;

  IF to_regclass('supabase_migrations.schema_migrations') IS NOT NULL THEN
    EXECUTE $history$
      SELECT EXISTS (
        SELECT 1
        FROM supabase_migrations.schema_migrations
        WHERE version IN (
          '202611230001', '202611230002', '202611230003',
          '202611230004', '202611230005', '202611230006',
          '202611300001', '202612010001', '202612030001'
        )
      )
    $history$ INTO matching_history;

    IF matching_history THEN
      RAISE EXCEPTION 'At least one ConnectBook migration is already recorded; inspect history before applying';
    END IF;
  END IF;
END;
$connectbook_preflight$;


-- ===== BEGIN 202611230001_core_identity.sql =====
-- ConnectBook core identity, moderation, and shared utilities.
-- Safe to run in a Supabase project. All privileged mutations remain server-only.

create extension if not exists pgcrypto;

create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  new.updated_at = timezone('utc', now());
  return new;
end;
$$;

create table if not exists public.roles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  role text not null default 'member' check (role in ('member', 'moderator', 'admin')),
  granted_by uuid references auth.users(id),
  granted_at timestamptz not null default timezone('utc', now())
);

create or replace function public.is_connectbook_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.roles
    where user_id = auth.uid()
      and role in ('admin', 'moderator')
  );
$$;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text unique,
  display_name text,
  avatar_url text,
  bio text,
  location text,
  website text,
  verified boolean not null default false,
  premium boolean not null default false,
  is_creator boolean not null default false,
  is_business boolean not null default false,
  visibility text not null default 'public' check (visibility in ('public', 'followers', 'private')),
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now())
);

create unique index if not exists profiles_username_normalized_idx
  on public.profiles (lower(username)) where username is not null;

create trigger profiles_set_updated_at
before update on public.profiles
for each row execute function public.set_updated_at();

create or replace function public.handle_new_auth_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, display_name, avatar_url)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'full_name', split_part(new.email, '@', 1)),
    new.raw_user_meta_data->>'avatar_url'
  )
  on conflict (id) do update
  set display_name = coalesce(public.profiles.display_name, excluded.display_name),
      avatar_url = coalesce(public.profiles.avatar_url, excluded.avatar_url);

  insert into public.roles (user_id, role)
  values (new.id, 'member')
  on conflict (user_id) do nothing;

  return new;
end;
$$;

create trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_auth_user();

create table if not exists public.blocked_users (
  blocker_id uuid not null references public.profiles(id) on delete cascade,
  blocked_id uuid not null references public.profiles(id) on delete cascade,
  reason text,
  created_at timestamptz not null default timezone('utc', now()),
  primary key (blocker_id, blocked_id),
  constraint blocked_users_not_self check (blocker_id <> blocked_id)
);

create table if not exists public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  target_type text not null check (target_type in ('profile', 'post', 'comment', 'product', 'chat', 'campaign')),
  target_id uuid not null,
  reason text not null,
  details text,
  status text not null default 'open' check (status in ('open', 'reviewing', 'resolved', 'dismissed')),
  resolved_by uuid references public.profiles(id),
  resolution text,
  created_at timestamptz not null default timezone('utc', now()),
  resolved_at timestamptz
);

create index if not exists reports_status_created_idx on public.reports(status, created_at desc);
create index if not exists reports_target_idx on public.reports(target_type, target_id);

create table if not exists public.moderation_cases (
  id uuid primary key default gen_random_uuid(),
  report_id uuid references public.reports(id) on delete set null,
  subject_id uuid not null references public.profiles(id) on delete cascade,
  action text not null default 'review' check (action in ('review', 'warning', 'content_removed', 'temporary_suspend', 'permanent_ban')),
  status text not null default 'open' check (status in ('open', 'investigating', 'resolved', 'appealed')),
  reviewer_id uuid references public.profiles(id),
  notes text,
  created_at timestamptz not null default timezone('utc', now()),
  resolved_at timestamptz
);

alter table public.roles enable row level security;
alter table public.profiles enable row level security;
alter table public.blocked_users enable row level security;
alter table public.reports enable row level security;
alter table public.moderation_cases enable row level security;
-- ===== END 202611230001_core_identity.sql =====

-- ===== BEGIN 202611230002_social_and_monetization.sql =====
-- ConnectBook social, advertising, premium, verification, marketplace,
-- creator tools, and brand partnership domains.

create table if not exists public.posts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references public.profiles(id) on delete cascade,
  text text not null,
  visibility text not null default 'public' check (visibility in ('public', 'followers', 'private')),
  moderation_status text not null default 'visible' check (moderation_status in ('visible', 'under_review', 'removed')),
  like_count integer not null default 0 check (like_count >= 0),
  comment_count integer not null default 0 check (comment_count >= 0),
  scheduled_for timestamptz,
  published_at timestamptz,
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now())
);
create index if not exists posts_author_created_idx on public.posts(author_id, created_at desc);
create index if not exists posts_visible_created_idx on public.posts(created_at desc) where moderation_status = 'visible';
create trigger posts_set_updated_at before update on public.posts for each row execute function public.set_updated_at();

create table if not exists public.post_media (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.posts(id) on delete cascade,
  author_id uuid not null references public.profiles(id) on delete cascade,
  storage_path text not null,
  media_type text not null check (media_type in ('image', 'video')),
  width integer,
  height integer,
  alt_text text,
  sort_order integer not null default 0,
  created_at timestamptz not null default timezone('utc', now())
);

create table if not exists public.likes (
  post_id uuid not null references public.posts(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default timezone('utc', now()),
  primary key (post_id, user_id)
);

create table if not exists public.comments (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.posts(id) on delete cascade,
  author_id uuid not null references public.profiles(id) on delete cascade,
  text text not null,
  parent_comment_id uuid references public.comments(id) on delete cascade,
  moderation_status text not null default 'visible' check (moderation_status in ('visible', 'under_review', 'removed')),
  created_at timestamptz not null default timezone('utc', now())
);
create index if not exists comments_post_created_idx on public.comments(post_id, created_at desc);

create table if not exists public.follows (
  follower_id uuid not null references public.profiles(id) on delete cascade,
  following_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'accepted' check (status in ('pending', 'accepted')),
  created_at timestamptz not null default timezone('utc', now()),
  primary key (follower_id, following_id),
  constraint follows_not_self check (follower_id <> following_id)
);

create table if not exists public.chats (
  id uuid primary key default gen_random_uuid(),
  is_group boolean not null default false,
  title text,
  created_by uuid not null references public.profiles(id),
  created_at timestamptz not null default timezone('utc', now())
);

create table if not exists public.chat_participants (
  chat_id uuid not null references public.chats(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  is_admin boolean not null default false,
  muted_at timestamptz,
  joined_at timestamptz not null default timezone('utc', now()),
  primary key (chat_id, user_id)
);

create table if not exists public.messages (
  id uuid primary key default gen_random_uuid(),
  chat_id uuid not null references public.chats(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete cascade,
  text text,
  media_path text,
  moderation_status text not null default 'visible' check (moderation_status in ('visible', 'under_review', 'removed')),
  created_at timestamptz not null default timezone('utc', now())
);
create index if not exists messages_chat_created_idx on public.messages(chat_id, created_at desc);

create table if not exists public.verification_applications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references public.profiles(id) on delete cascade,
  account_type text not null check (account_type in ('individual', 'business', 'creator', 'organization')),
  reason text not null,
  links jsonb not null default '[]'::jsonb,
  status text not null default 'pending' check (status in ('pending', 'under_review', 'approved', 'rejected', 'more_info_required')),
  reviewer_id uuid references public.profiles(id),
  review_notes text,
  submitted_at timestamptz not null default timezone('utc', now()),
  reviewed_at timestamptz
);

create table if not exists public.verification_documents (
  id uuid primary key default gen_random_uuid(),
  application_id uuid not null references public.verification_applications(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  storage_path text not null,
  document_type text not null,
  created_at timestamptz not null default timezone('utc', now())
);

create table if not exists public.subscription_plans (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  name text not null,
  description text,
  currency text not null default 'USD',
  monthly_amount_minor integer not null check (monthly_amount_minor >= 0),
  yearly_amount_minor integer not null check (yearly_amount_minor >= 0),
  entitlements jsonb not null default '{}'::jsonb,
  is_active boolean not null default true,
  created_at timestamptz not null default timezone('utc', now())
);

create table if not exists public.subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  plan_id uuid references public.subscription_plans(id),
  provider text not null default 'pending',
  provider_customer_id text,
  provider_subscription_id text,
  status text not null default 'inactive' check (status in ('inactive', 'trialing', 'active', 'past_due', 'cancelled', 'expired')),
  current_period_start timestamptz,
  current_period_end timestamptz,
  cancel_at_period_end boolean not null default false,
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now())
);
create index if not exists subscriptions_user_status_idx on public.subscriptions(user_id, status);
create trigger subscriptions_set_updated_at before update on public.subscriptions for each row execute function public.set_updated_at();

create table if not exists public.ad_accounts (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles(id) on delete cascade,
  name text not null,
  status text not null default 'pending' check (status in ('pending', 'active', 'disabled')),
  billing_status text not null default 'not_configured',
  created_at timestamptz not null default timezone('utc', now())
);

create table if not exists public.ad_campaigns (
  id uuid primary key default gen_random_uuid(),
  account_id uuid not null references public.ad_accounts(id) on delete cascade,
  owner_id uuid not null references public.profiles(id) on delete cascade,
  name text not null,
  objective text not null,
  status text not null default 'draft' check (status in ('draft', 'pending_review', 'approved', 'paused', 'running', 'completed', 'rejected')),
  daily_budget_minor integer check (daily_budget_minor >= 0),
  currency text not null default 'GHS',
  starts_at timestamptz,
  ends_at timestamptz,
  approved_by uuid references public.profiles(id),
  approved_at timestamptz,
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now())
);
create trigger ad_campaigns_set_updated_at before update on public.ad_campaigns for each row execute function public.set_updated_at();

create table if not exists public.ad_creatives (
  id uuid primary key default gen_random_uuid(),
  campaign_id uuid not null references public.ad_campaigns(id) on delete cascade,
  headline text not null,
  body text,
  destination_url text,
  media_path text,
  status text not null default 'pending_review' check (status in ('pending_review', 'approved', 'rejected')),
  created_at timestamptz not null default timezone('utc', now())
);

create table if not exists public.ad_sponsored_posts (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.posts(id) on delete cascade,
  campaign_id uuid not null references public.ad_campaigns(id) on delete cascade,
  status text not null default 'pending_review' check (status in ('pending_review', 'approved', 'paused', 'ended', 'rejected')),
  starts_at timestamptz,
  ends_at timestamptz,
  created_at timestamptz not null default timezone('utc', now())
);

create table if not exists public.ad_events (
  id uuid primary key default gen_random_uuid(),
  campaign_id uuid not null references public.ad_campaigns(id) on delete cascade,
  creative_id uuid references public.ad_creatives(id) on delete set null,
  event_type text not null check (event_type in ('impression', 'click', 'conversion')),
  viewer_id uuid references public.profiles(id),
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default timezone('utc', now())
);
create index if not exists ad_events_campaign_created_idx on public.ad_events(campaign_id, created_at desc);

create table if not exists public.promotion_campaigns (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles(id) on delete cascade,
  post_id uuid not null references public.posts(id) on delete cascade,
  name text not null,
  status text not null default 'draft' check (status in ('draft', 'pending_review', 'approved', 'running', 'paused', 'completed', 'rejected')),
  budget_minor integer check (budget_minor >= 0),
  currency text not null default 'GHS',
  starts_at timestamptz,
  ends_at timestamptz,
  approved_by uuid references public.profiles(id),
  approved_at timestamptz,
  created_at timestamptz not null default timezone('utc', now())
);

create table if not exists public.promotion_events (
  id uuid primary key default gen_random_uuid(),
  campaign_id uuid not null references public.promotion_campaigns(id) on delete cascade,
  event_type text not null check (event_type in ('impression', 'click', 'profile_visit', 'conversion')),
  viewer_id uuid references public.profiles(id),
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default timezone('utc', now())
);

create table if not exists public.business_profiles (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles(id) on delete cascade,
  name text not null,
  description text,
  category text,
  location text,
  website text,
  verified boolean not null default false,
  status text not null default 'pending_review' check (status in ('pending_review', 'active', 'suspended')),
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now())
);
create trigger business_profiles_set_updated_at before update on public.business_profiles for each row execute function public.set_updated_at();

create table if not exists public.marketplace_categories (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  slug text not null unique,
  sort_order integer not null default 0,
  is_active boolean not null default true
);

create table if not exists public.marketplace_products (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null references public.profiles(id) on delete cascade,
  business_id uuid references public.business_profiles(id) on delete set null,
  category_id uuid references public.marketplace_categories(id),
  title text not null,
  description text,
  price_minor integer not null check (price_minor >= 0),
  currency text not null default 'GHS',
  quantity integer not null default 1 check (quantity >= 0),
  condition text not null default 'new' check (condition in ('new', 'used', 'refurbished')),
  status text not null default 'draft' check (status in ('draft', 'pending_review', 'active', 'sold', 'paused', 'removed')),
  location text,
  media_paths text[] not null default '{}',
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now())
);
create index if not exists marketplace_products_search_idx on public.marketplace_products(status, category_id, created_at desc);
create trigger marketplace_products_set_updated_at before update on public.marketplace_products for each row execute function public.set_updated_at();

create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  buyer_id uuid not null references public.profiles(id),
  seller_id uuid not null references public.profiles(id),
  product_id uuid not null references public.marketplace_products(id),
  amount_minor integer not null check (amount_minor >= 0),
  currency text not null default 'GHS',
  status text not null default 'pending' check (status in ('pending', 'accepted', 'payment_pending', 'paid', 'shipped', 'delivered', 'completed', 'disputed', 'cancelled', 'refunded')),
  provider text,
  provider_reference text,
  idempotency_key text unique,
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now())
);
create trigger orders_set_updated_at before update on public.orders for each row execute function public.set_updated_at();

create table if not exists public.order_events (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  actor_id uuid references public.profiles(id),
  from_status text,
  to_status text not null,
  note text,
  created_at timestamptz not null default timezone('utc', now())
);

create table if not exists public.creator_profiles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references public.profiles(id) on delete cascade,
  category text,
  tagline text,
  monetization_status text not null default 'not_started' check (monetization_status in ('not_started', 'eligible', 'enabled', 'suspended')),
  created_at timestamptz not null default timezone('utc', now()),
  updated_at timestamptz not null default timezone('utc', now())
);
create trigger creator_profiles_set_updated_at before update on public.creator_profiles for each row execute function public.set_updated_at();

create table if not exists public.scheduled_posts (
  id uuid primary key default gen_random_uuid(),
  creator_id uuid not null references public.profiles(id) on delete cascade,
  post_text text not null,
  media_paths text[] not null default '{}',
  scheduled_for timestamptz not null,
  status text not null default 'scheduled' check (status in ('scheduled', 'published', 'cancelled', 'failed')),
  published_post_id uuid references public.posts(id),
  created_at timestamptz not null default timezone('utc', now())
);

create table if not exists public.creator_metrics (
  id uuid primary key default gen_random_uuid(),
  creator_id uuid not null references public.profiles(id) on delete cascade,
  metric_date date not null,
  followers integer not null default 0,
  profile_views integer not null default 0,
  reach integer not null default 0,
  engagements integer not null default 0,
  constraint creator_metrics_creator_date_unique unique (creator_id, metric_date)
);

create table if not exists public.brand_profiles (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles(id) on delete cascade,
  name text not null,
  description text,
  industry text,
  website text,
  verification_status text not null default 'pending' check (verification_status in ('pending', 'approved', 'rejected')),
  created_at timestamptz not null default timezone('utc', now())
);

create table if not exists public.partnership_campaigns (
  id uuid primary key default gen_random_uuid(),
  brand_id uuid not null references public.brand_profiles(id) on delete cascade,
  title text not null,
  brief text,
  budget_minor integer check (budget_minor >= 0),
  currency text not null default 'GHS',
  status text not null default 'draft' check (status in ('draft', 'open', 'reviewing', 'active', 'completed', 'cancelled')),
  starts_at timestamptz,
  ends_at timestamptz,
  created_at timestamptz not null default timezone('utc', now())
);

create table if not exists public.collaboration_requests (
  id uuid primary key default gen_random_uuid(),
  campaign_id uuid not null references public.partnership_campaigns(id) on delete cascade,
  brand_id uuid not null references public.brand_profiles(id) on delete cascade,
  creator_id uuid not null references public.profiles(id) on delete cascade,
  message text,
  status text not null default 'pending' check (status in ('pending', 'accepted', 'declined', 'cancelled', 'completed')),
  created_at timestamptz not null default timezone('utc', now())
);

create table if not exists public.campaign_deliverables (
  id uuid primary key default gen_random_uuid(),
  campaign_id uuid not null references public.partnership_campaigns(id) on delete cascade,
  collaboration_id uuid not null references public.collaboration_requests(id) on delete cascade,
  title text not null,
  media_paths text[] not null default '{}',
  status text not null default 'draft' check (status in ('draft', 'submitted', 'revision_requested', 'approved', 'rejected')),
  created_at timestamptz not null default timezone('utc', now())
);

create table if not exists public.campaign_metrics (
  id uuid primary key default gen_random_uuid(),
  campaign_id uuid not null references public.partnership_campaigns(id) on delete cascade,
  collaboration_id uuid references public.collaboration_requests(id) on delete cascade,
  metric_date date not null,
  impressions integer not null default 0,
  clicks integer not null default 0,
  conversions integer not null default 0,
  unique (campaign_id, collaboration_id, metric_date)
);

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
-- ===== END 202611230002_social_and_monetization.sql =====

-- ===== BEGIN 202611230003_rls_and_storage.sql =====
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
-- ===== END 202611230003_rls_and_storage.sql =====

-- ===== BEGIN 202611230004_triggers_indexes.sql =====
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
-- ===== END 202611230004_triggers_indexes.sql =====

-- ===== BEGIN 202611230005_security_hardening.sql =====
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
-- ===== END 202611230005_security_hardening.sql =====

-- ===== BEGIN 202611230006_admin_dashboard.sql =====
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
-- ===== END 202611230006_admin_dashboard.sql =====

-- ===== BEGIN 202611300001_social_security_hardening.sql =====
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
-- ===== END 202611300001_social_security_hardening.sql =====

-- ===== BEGIN 202612010001_authorization_hardening.sql =====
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
-- ===== END 202612010001_authorization_hardening.sql =====

-- ===== BEGIN 202612030001_account_deletion.sql =====
create table if not exists public.account_deletion_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid,
  status text not null default 'pending'
    check (status in ('pending', 'processing', 'completed', 'failed')),
  requested_at timestamptz not null default timezone('utc', now()),
  completed_at timestamptz,
  error_message text
);

create index if not exists account_deletion_requests_user_idx
  on public.account_deletion_requests (user_id, requested_at desc);

alter table public.account_deletion_requests enable row level security;

revoke all on table public.account_deletion_requests from anon, authenticated;
grant select on table public.account_deletion_requests to authenticated;

drop policy if exists "users view own deletion requests"
  on public.account_deletion_requests;
create policy "users view own deletion requests"
  on public.account_deletion_requests
  for select
  to authenticated
  using (user_id = auth.uid());
-- ===== END 202612030001_account_deletion.sql =====

COMMIT;

-- Post-application verification summary. This reports metadata only; it inserts
-- no test data and creates no administrator account.
SELECT 'public_tables' AS check_name, count(*)::text AS result
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p')
UNION ALL
SELECT 'rls_enabled_public_tables', count(*)::text
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p') AND c.relrowsecurity
UNION ALL
SELECT 'configured_connectbook_buckets', count(*)::text
FROM storage.buckets
WHERE id IN ('avatars', 'post-media', 'business-media', 'verification-private')
UNION ALL
SELECT 'baseline_marketplace_categories', count(*)::text
FROM public.marketplace_categories
UNION ALL
SELECT 'baseline_subscription_plans', count(*)::text
FROM public.subscription_plans;
