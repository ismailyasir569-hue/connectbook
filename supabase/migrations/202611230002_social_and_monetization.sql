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
