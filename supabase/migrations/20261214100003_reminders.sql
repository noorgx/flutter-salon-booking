-- Push reminders: the day before (within 24 h) and two hours before. pg_cron -> pg_net -> send-reminders.
create or replace function public.due_reminders()
returns table (appointment_id uuid, customer_id uuid, starts_at timestamptz, kind text, service text, salon text)
language sql stable security definer set search_path = public as $$
  select a.id, a.customer_id, a.starts_at, k.kind, s.name, sa.name
  from public.appointments a join public.services s on s.id = a.service_id join public.salons sa on sa.id = a.salon_id
  cross join (values ('day_before', interval '24 hours'), ('two_hours', interval '2 hours')) k(kind, lead)
  where a.status = 'booked' and a.starts_at > now() and a.starts_at <= now() + k.lead
    and (k.kind = 'two_hours' or a.starts_at > now() + interval '2 hours')
    and not exists (select 1 from public.reminders r where r.appointment_id = a.id and r.kind = k.kind)
$$;
revoke execute on function public.due_reminders() from anon, authenticated;

create extension if not exists pg_net;
create or replace function public.invoke_reminders() returns bigint
language plpgsql security definer set search_path = public as $$
declare
  url text := (select decrypted_secret from vault.decrypted_secrets where name = 'functions_url');
  key text := (select decrypted_secret from vault.decrypted_secrets where name = 'service_role_key');
begin
  if url is null or key is null then return null; end if;
  return net.http_post(url := url || '/send-reminders', body := '{}'::jsonb,
                       headers := jsonb_build_object('Authorization', 'Bearer ' || key, 'Content-Type', 'application/json'));
end $$;
revoke execute on function public.invoke_reminders() from anon, authenticated;
select cron.schedule('send-appointment-reminders', '*/10 * * * *', $$select public.invoke_reminders()$$);
