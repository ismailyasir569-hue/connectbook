-- Account deletion audit and request records.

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

create policy "users view own deletion requests"
  on public.account_deletion_requests
  for select
  to authenticated
  using (user_id = auth.uid());
