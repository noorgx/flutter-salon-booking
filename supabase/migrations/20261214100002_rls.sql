-- RLS: public catalogue, customers own their appointments, salon members see their salon.
create or replace function public.in_salon(p_salon uuid, p_roles text[] default array['owner', 'stylist'])
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.salon_members m where m.salon_id = p_salon and m.user_id = auth.uid() and m.role = any (p_roles))
$$;

alter table public.salons enable row level security;
alter table public.salon_members enable row level security;
alter table public.stylists enable row level security;
alter table public.services enable row level security;
alter table public.stylist_services enable row level security;
alter table public.shifts enable row level security;
alter table public.appointments enable row level security;
alter table public.payments enable row level security;
alter table public.device_tokens enable row level security;
alter table public.reminders enable row level security;

create policy "catalogue salons" on public.salons for select using (true);
create policy "catalogue stylists" on public.stylists for select using (active or public.in_salon(salon_id));
create policy "catalogue services" on public.services for select using (true);
create policy "catalogue stylist services" on public.stylist_services for select using (true);
create policy "catalogue shifts" on public.shifts for select using (true);
create policy "owner edits salon" on public.salons for update using (public.in_salon(id, array['owner']));
create policy "owner manages services" on public.services for all using (public.in_salon(salon_id, array['owner']))
  with check (public.in_salon(salon_id, array['owner']));
create policy "members see members" on public.salon_members for select using (public.in_salon(salon_id));

create policy "customer reads own" on public.appointments for select using (customer_id = auth.uid());
create policy "salon reads its appointments" on public.appointments for select using (public.in_salon(salon_id));
create policy "customer books for self" on public.appointments for insert to authenticated with check (customer_id = auth.uid());
create policy "salon updates status" on public.appointments for update using (public.in_salon(salon_id)) with check (public.in_salon(salon_id));
create policy "owner reads payments" on public.payments for select
  using (public.in_salon((select salon_id from public.appointments where id = appointment_id), array['owner']));
create policy "own device tokens" on public.device_tokens for all using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Idempotent booking for offline clients: the same client_ref returns the existing appointment instead of a duplicate.
create or replace function public.book_appointment(p_client_ref uuid, p_salon uuid, p_service uuid, p_stylist uuid, p_starts_at timestamptz)
returns public.appointments language plpgsql security invoker set search_path = public as $$
declare a public.appointments%rowtype;
begin
  select * into a from public.appointments where customer_id = auth.uid() and client_ref = p_client_ref;
  if found then return a; end if;
  insert into public.appointments (salon_id, service_id, stylist_id, customer_id, client_ref, starts_at, amount_due_cents, currency)
  values (p_salon, p_service, p_stylist, auth.uid(), p_client_ref, p_starts_at, 0, 'usd') returning * into a;
  return a;
end $$;

create or replace function public.cancel_appointment(p_id uuid) returns public.appointments
language plpgsql security definer set search_path = public as $$
declare a public.appointments%rowtype;
begin
  select * into a from public.appointments where id = p_id for update;
  if a.id is null then raise exception 'not found' using errcode = 'P0002'; end if;
  if a.customer_id <> auth.uid() and not public.in_salon(a.salon_id) then raise exception 'not yours' using errcode = '42501'; end if;
  if a.status not in ('awaiting_payment', 'booked') then return a; end if;
  if a.customer_id = auth.uid() and not public.in_salon(a.salon_id) and lower(a.slot) < now() + interval '12 hours' then
    raise exception 'cancel at least 12 hours ahead' using errcode = '23514';
  end if;
  update public.appointments set status = 'cancelled' where id = p_id returning * into a;
  return a;
end $$;

grant execute on function public.open_slots(uuid, uuid, date, int) to anon, authenticated;
grant execute on function public.book_appointment(uuid, uuid, uuid, uuid, timestamptz) to authenticated;
grant execute on function public.cancel_appointment(uuid) to authenticated;
revoke execute on function public.release_holds() from anon, authenticated;
