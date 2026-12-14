-- Local seed: two salons, stylists, services, customers. Test users only; password "Test-local-only1".
insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
                        created_at, updated_at, confirmation_token, recovery_token, email_change_token_new, email_change)
select '00000000-0000-0000-0000-000000000000', id, 'authenticated', 'authenticated', email,
       extensions.crypt('Test-local-only1', extensions.gen_salt('bf')), now(), '{"provider":"email","providers":["email"]}',
       jsonb_build_object('full_name', name), now(), now(), '', '', '', ''
from (values
  ('a1000000-0000-0000-0000-000000000001'::uuid, 'owner@northside.example.test', 'Nia Owner'),
  ('a1000000-0000-0000-0000-000000000002'::uuid, 'jo@northside.example.test', 'Jo Stylist'),
  ('a1000000-0000-0000-0000-000000000003'::uuid, 'mia@example.test', 'Mia Customer'),
  ('a1000000-0000-0000-0000-000000000004'::uuid, 'leo@example.test', 'Leo Customer')
) u(id, email, name);
insert into auth.identities (id, user_id, provider_id, identity_data, provider, created_at, updated_at)
select gen_random_uuid(), id, id::text, jsonb_build_object('sub', id::text, 'email', email), 'email', now(), now() from auth.users;

insert into public.salons (id, name, city, timezone) values
  ('5a000000-0000-0000-0000-000000000001', 'Northside Hair', 'Leeds', 'UTC'),
  ('5a000000-0000-0000-0000-000000000002', 'Glow Skin Clinic', 'Madrid', 'Europe/Madrid');
insert into public.salon_members values
  ('5a000000-0000-0000-0000-000000000001', 'a1000000-0000-0000-0000-000000000001', 'owner'),
  ('5a000000-0000-0000-0000-000000000001', 'a1000000-0000-0000-0000-000000000002', 'stylist');
insert into public.stylists (id, salon_id, user_id, name) values
  ('57000000-0000-0000-0000-000000000001', '5a000000-0000-0000-0000-000000000001', 'a1000000-0000-0000-0000-000000000002', 'Jo'),
  ('57000000-0000-0000-0000-000000000002', '5a000000-0000-0000-0000-000000000001', null, 'Ravi'),
  ('57000000-0000-0000-0000-000000000003', '5a000000-0000-0000-0000-000000000002', null, 'Dr. Vega');
insert into public.services (id, salon_id, name, minutes, price_cents, currency, deposit_only) values
  ('5e000000-0000-0000-0000-000000000001', '5a000000-0000-0000-0000-000000000001', 'Cut and blow-dry', 45, 4500, 'usd', false),
  ('5e000000-0000-0000-0000-000000000002', '5a000000-0000-0000-0000-000000000001', 'Colour', 120, 12000, 'usd', true),
  ('5e000000-0000-0000-0000-000000000003', '5a000000-0000-0000-0000-000000000001', 'Fringe trim', 15, 0, 'usd', false),
  ('5e000000-0000-0000-0000-000000000004', '5a000000-0000-0000-0000-000000000002', 'Facial', 60, 7000, 'eur', false);
insert into public.stylist_services values
  ('57000000-0000-0000-0000-000000000001', '5e000000-0000-0000-0000-000000000001'),
  ('57000000-0000-0000-0000-000000000001', '5e000000-0000-0000-0000-000000000002'),
  ('57000000-0000-0000-0000-000000000001', '5e000000-0000-0000-0000-000000000003'),
  ('57000000-0000-0000-0000-000000000002', '5e000000-0000-0000-0000-000000000001'),
  ('57000000-0000-0000-0000-000000000003', '5e000000-0000-0000-0000-000000000004');
insert into public.shifts (stylist_id, weekday, starts, ends)
select s.id, d, '09:00', '18:00' from public.stylists s, generate_series(1, 6) d;   -- Monday to Saturday
