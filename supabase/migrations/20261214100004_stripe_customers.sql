-- One Stripe customer per user, so PaymentSheet can offer saved cards and wallets.
create table public.stripe_customers (
  user_id uuid primary key references auth.users on delete cascade,
  customer_id text not null unique,
  created_at timestamptz not null default now()
);
alter table public.stripe_customers enable row level security;   -- service role only
