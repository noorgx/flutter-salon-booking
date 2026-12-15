-- Salon booking core. A stylist cannot hold two active appointments at the same time (exclusion constraint).
create extension if not exists btree_gist;

create table public.salons (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  city text not null,
  timezone text not null default 'UTC',
  photo_path text,
  created_at timestamptz not null default now()
);
create table public.salon_members (
  salon_id uuid not null references public.salons on delete cascade,
  user_id uuid not null references auth.users on delete cascade,
  role text not null check (role in ('owner', 'stylist')),
  primary key (salon_id, user_id)
);
create table public.stylists (
  id uuid primary key default gen_random_uuid(),
  salon_id uuid not null references public.salons on delete cascade,
  user_id uuid references auth.users on delete set null,
  name text not null,
  active boolean not null default true
);
create table public.services (
  id uuid primary key default gen_random_uuid(),
  salon_id uuid not null references public.salons on delete cascade,
  name text not null,
  minutes int not null check (minutes between 10 and 300),
  price_cents int not null check (price_cents >= 0),
  currency text not null default 'usd',
  deposit_only boolean not null default false     -- pay a 20% deposit in the app, the rest at the salon
);
create table public.stylist_services (
  stylist_id uuid not null references public.stylists on delete cascade,
  service_id uuid not null references public.services on delete cascade,
  primary key (stylist_id, service_id)
);
create table public.shifts (                       -- weekly hours in the salon's time zone
  stylist_id uuid not null references public.stylists on delete cascade,
  weekday int not null check (weekday between 0 and 6),
  starts time not null,
  ends time not null check (ends > starts),
  primary key (stylist_id, weekday, starts)
);
create table public.appointments (
  id uuid primary key default gen_random_uuid(),
  salon_id uuid not null references public.salons on delete cascade,
  service_id uuid not null references public.services,
  stylist_id uuid not null references public.stylists,
  customer_id uuid not null references auth.users on delete cascade,
  client_ref uuid not null,                       -- set by the app; a resent offline request maps to the same row
  starts_at timestamptz not null,
  slot tstzrange not null,
  status text not null default 'awaiting_payment'
    check (status in ('awaiting_payment', 'booked', 'cancelled', 'done', 'no_show')),
  amount_due_cents int not null,                  -- set by trigger: full price or deposit
  currency text not null,
  hold_until timestamptz,
  payment_intent_id text unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (customer_id, client_ref),
  constraint appointments_no_overlap exclude using gist (stylist_id with =, slot with &&)
    where (status in ('awaiting_payment', 'booked'))
);
create index appointments_salon_time on public.appointments (salon_id, starts_at);
create index appointments_customer on public.appointments (customer_id, updated_at);

create table public.payments (
  id bigserial primary key,
  appointment_id uuid not null references public.appointments on delete cascade,
  stripe_event_id text not null unique,
  payment_intent_id text not null,
  amount_cents int not null,
  status text not null,
  created_at timestamptz not null default now()
);
create table public.device_tokens (
  token text primary key,
  user_id uuid not null references auth.users on delete cascade,
  platform text not null check (platform in ('android', 'ios', 'web')),
  updated_at timestamptz not null default now()
);
create table public.reminders (
  appointment_id uuid not null references public.appointments on delete cascade,
  kind text not null check (kind in ('day_before', 'two_hours')),
  sent_at timestamptz not null default now(),
  primary key (appointment_id, kind)
);

-- Server rules: slot, amount and status come from the service; inside the stylist's shift; in the future.
create or replace function public.prepare_appointment() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  svc public.services%rowtype;
  tz text;
  local_start timestamp;
  local_end timestamp;
begin
  select * into svc from public.services where id = new.service_id;
  if svc.id is null or svc.salon_id <> new.salon_id then
    raise exception 'service not offered by this salon' using errcode = '23514';
  end if;
  if not exists (select 1 from public.stylist_services ss join public.stylists s on s.id = ss.stylist_id
                 where ss.stylist_id = new.stylist_id and ss.service_id = new.service_id and s.active and s.salon_id = new.salon_id) then
    raise exception 'stylist does not offer this service' using errcode = '23514';
  end if;
  if new.starts_at < now() then raise exception 'cannot book in the past' using errcode = '23514'; end if;
  select timezone into tz from public.salons where id = new.salon_id;
  local_start := new.starts_at at time zone tz;
  local_end := local_start + make_interval(mins => svc.minutes);
  if not exists (select 1 from public.shifts sh where sh.stylist_id = new.stylist_id
                 and sh.weekday = extract(dow from local_start)::int
                 and local_start::time >= sh.starts and local_end::time <= sh.ends and local_end::date = local_start::date) then
    raise exception 'outside the stylist''s hours' using errcode = '23514';
  end if;
  new.slot := tstzrange(new.starts_at, new.starts_at + make_interval(mins => svc.minutes), '[)');
  new.amount_due_cents := case when svc.deposit_only then ceil(svc.price_cents * 0.2)::int else svc.price_cents end;
  new.currency := svc.currency;
  new.status := case when new.amount_due_cents = 0 then 'booked' else 'awaiting_payment' end;
  new.hold_until := case when new.amount_due_cents = 0 then null else now() + interval '10 minutes' end;
  return new;
end $$;
create trigger appointments_prepare before insert on public.appointments for each row execute function public.prepare_appointment();

create or replace function public.touch_updated_at() returns trigger language plpgsql as $$
begin new.updated_at := now(); return new; end $$;
create trigger appointments_touch before update on public.appointments for each row execute function public.touch_updated_at();

-- Free start times (salon time zone day), never other customers' appointments.
create or replace function public.open_slots(p_service uuid, p_stylist uuid, p_day date, p_step int default 15)
returns table (starts_at timestamptz)
language sql stable security definer set search_path = public as $$
  with svc as (select s.minutes, sa.timezone from public.services s join public.salons sa on sa.id = s.salon_id where s.id = p_service),
  c as (
    select (p_day + sh.starts + make_interval(mins => g * p_step)) at time zone svc.timezone as starts_at, svc.minutes
    from public.shifts sh, svc, generate_series(0, (extract(epoch from (sh.ends - sh.starts)) / 60 / p_step)::int) g
    where sh.stylist_id = p_stylist and sh.weekday = extract(dow from p_day)::int
      and sh.starts + make_interval(mins => g * p_step + svc.minutes) <= sh.ends
  )
  select c.starts_at from c where c.starts_at > now()
    and not exists (select 1 from public.appointments a where a.stylist_id = p_stylist and a.status in ('awaiting_payment', 'booked')
                    and a.slot && tstzrange(c.starts_at, c.starts_at + make_interval(mins => c.minutes), '[)'))
  order by 1
$$;

create or replace function public.release_holds() returns int
language sql security definer set search_path = public as $$
  with r as (update public.appointments set status = 'cancelled' where status = 'awaiting_payment' and hold_until < now() returning 1)
  select count(*)::int from r
$$;
create extension if not exists pg_cron;
select cron.schedule('release-appointment-holds', '* * * * *', $$select public.release_holds()$$);
alter publication supabase_realtime add table public.appointments;
