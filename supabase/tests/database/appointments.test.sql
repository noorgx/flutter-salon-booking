begin;
select plan(14);
create temp table t as select (date_trunc('week', now() at time zone 'UTC') + interval '8 days' + time '10:00') at time zone 'UTC' as tue10;
grant select on t to authenticated, anon;
set local role authenticated;
set local request.jwt.claims = '{"sub":"a1000000-0000-0000-0000-000000000003","role":"authenticated"}';

select lives_ok($$ select book_appointment('11111111-0000-0000-0000-000000000001', '5a000000-0000-0000-0000-000000000001',
  '5e000000-0000-0000-0000-000000000001', '57000000-0000-0000-0000-000000000001', (select tue10 from t)) $$, 'customer books a cut');
select results_eq($$ select amount_due_cents, status, upper(slot) - lower(slot) from appointments $$,
  $$ values (4500, 'awaiting_payment', interval '45 minutes') $$, 'amount, status and length come from the service');
select is((select count(*)::int from (select book_appointment('11111111-0000-0000-0000-000000000001', '5a000000-0000-0000-0000-000000000001',
  '5e000000-0000-0000-0000-000000000001', '57000000-0000-0000-0000-000000000001', (select tue10 from t))) x), 1,
  'resending the same offline request returns it again');
select is((select count(*)::int from appointments), 1, '... and does not create a second appointment');
select throws_ok($$ select book_appointment(gen_random_uuid(), '5a000000-0000-0000-0000-000000000001', '5e000000-0000-0000-0000-000000000003',
  '57000000-0000-0000-0000-000000000001', (select tue10 + interval '30 minutes' from t)) $$, '23P01', null,
  'a different request overlapping the same stylist is rejected');
select lives_ok($$ select book_appointment(gen_random_uuid(), '5a000000-0000-0000-0000-000000000001', '5e000000-0000-0000-0000-000000000003',
  '57000000-0000-0000-0000-000000000001', (select tue10 + interval '45 minutes' from t)) $$, 'back to back is fine');
select is((select status from appointments where amount_due_cents = 0), 'booked', 'a free service is booked at once');
select lives_ok($$ select book_appointment(gen_random_uuid(), '5a000000-0000-0000-0000-000000000001', '5e000000-0000-0000-0000-000000000002',
  '57000000-0000-0000-0000-000000000001', (select tue10 + interval '3 hours' from t)) $$, 'colour books with a deposit');
select is((select amount_due_cents from appointments where service_id = '5e000000-0000-0000-0000-000000000002'), 2400,
  'deposit is 20% of 120.00');
select throws_ok($$ select book_appointment(gen_random_uuid(), '5a000000-0000-0000-0000-000000000001', '5e000000-0000-0000-0000-000000000001',
  '57000000-0000-0000-0000-000000000001', (select tue10 + interval '7 hours 30 minutes' from t)) $$, '23514', 'outside the stylist''s hours',
  '17:30 + 45 minutes ends after 18:00');
select ok((select count(*) from open_slots('5e000000-0000-0000-0000-000000000001', '57000000-0000-0000-0000-000000000001',
  (select (tue10 at time zone 'UTC')::date from t)) where starts_at = (select tue10 from t)) = 0, 'a taken time is not offered');

set local request.jwt.claims = '{"sub":"a1000000-0000-0000-0000-000000000004","role":"authenticated"}';
select is((select count(*)::int from appointments), 0, 'another customer sees none of these');
set local request.jwt.claims = '{"sub":"a1000000-0000-0000-0000-000000000002","role":"authenticated"}';
select is((select count(*)::int from appointments), 3, 'the salon''s stylist sees the salon''s appointments');
reset role;
update appointments set hold_until = now() - interval '1 minute' where status = 'awaiting_payment';
select is(release_holds(), 2, 'expired unpaid holds are released');
select * from finish();
rollback;
