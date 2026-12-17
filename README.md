# Salon & Clinic Booking App: Flutter, offline-first, own Supabase back end

Showcase project (not client work). iOS and Android app for salons and clinics: find a time, book, pay, get reminders. Works offline.

- **Offline booking:** requests queue on the phone (drift outbox) and send on reconnect, never twice (`client_ref`).
- **No double booking:** a Postgres exclusion constraint per stylist; overlap rejected as `23P01`.
- **Payments:** Stripe PaymentSheet (card, Apple Pay, Google Pay); only the signed webhook books.
- **Reminders:** `pg_cron` to FCM HTTP v1, day before and 2 hours before, each once.
- **Stack:** Flutter 3.50.3, Dart 3.14, Riverpod 3, drift, Supabase, Stripe, FCM, Codemagic.

![Booking with no signal](docs/screenshots/03-book-offline.png)

## Results

| What | Result |
|---|---|
| Flutter tests | 10 unit and widget tests: outbox order, slot taken while offline, network stop, give up after 8 tries, two flushes at once send once, backoff, deposit rounding, offline banner, rejected request, amount due |
| App API layer vs real back end | 4: catalogue through RLS, **offline resend returns the same appointment**, overlapping request rejected as taken (`23P01`), outside hours rejected (`23514`) |
| Database tests (pgTAP) | 14: server-set length, price, deposit and status; idempotent `client_ref`; overlap refused; free service booked at once; slots exclude taken times; RLS between customers; hold release |
| Edge Function tests | 5: PaymentSheet setup (one Stripe customer per user, intent reused), webhook (signature, duplicate event, late payment refund), push reminder built for the customer's device and never sent twice |
| Static analysis | `flutter analyze`: 0 issues |
| Android build | debug APK built in CI (Stripe, Firebase, drift native code compiled) |

## What testing found

1. **Lost answer, resend.** The API-layer test against the real back end resends an offline request: the server returns the same appointment for a known `client_ref`, so no duplicate.
2. **Slot taken while offline.** The queued item fails with "That time was taken while you were offline." and the rest of the queue keeps its order.
3. **Paid after the hold expired.** The webhook refunds instead of booking (Edge Function test).

## How it works

### Offline booking ([ADR 2](docs/adr/0002-offline-first-outbox.md))

```dart
await ref.read(localDbProvider).enqueue(request);          // saved first: survives app kill and lost signal
final result = await ref.read(outboxProcessorProvider).flush();
```

- Each request carries a `client_ref` UUID made on the phone; the server keeps `unique (customer_id, client_ref)` and
  `book_appointment()` returns the existing row for a known one. Lost answer, resend: same appointment.
- Sent oldest first. Slot taken while offline: that item fails with "That time was taken while you were offline."
  Network error: stop, keep order, retry with backoff 2 s to 5 min.
- Catalogue and my appointments come from drift first, then refresh (appointments sync incrementally on `updated_at`).

### No double booking ([ADR 3](docs/adr/0003-no-double-booking.md))

```sql
constraint appointments_no_overlap exclude using gist (stylist_id with =, slot with &&)
  where (status in ('awaiting_payment', 'booked'))
```

A trigger sets length, amount due (20% deposit, rounded up, for long services), status and a 10-minute hold; it
rejects past times, times outside the stylist's shift (salon time zone) and stylists who do not offer the service.

### Payments ([ADR 4](docs/adr/0004-payments-paymentsheet.md))

- `payment-sheet` function: RLS-checked appointment, one Stripe customer per user, PaymentIntent with
  `automatic_payment_methods` (card, Apple Pay, Google Pay) and an idempotency key.
- Only the signed webhook books. Same event twice: no change. Paid after the hold expired: refunded.

### Push reminders ([ADR 5](docs/adr/0005-push-reminders.md))

`pg_cron` (every 10 min) -> `pg_net` -> `send-reminders` -> FCM HTTP v1. Day before and 2 hours before, each once
(claim row first). A tap opens the appointment through `go_router`.

## Screenshots

Screens rendered by `app/test/screenshots` golden tests (real widgets and fonts, sample data).

<!-- gallery:screenshots:start -->
5 screenshots from local runs (showcase, not client data).

<table>
<tr><td width="50%" valign="top"><a href="docs/screenshots/01-salons.png"><img src="docs/screenshots/01-salons.png" alt="Salons list, served from the phone's drift cache first, then refreshed"></a><br><sub>Salons list, served from the phone's drift cache first, then refreshed</sub></td><td width="50%" valign="top"><a href="docs/screenshots/02-book.png"><img src="docs/screenshots/02-book.png" alt="Book: service, stylist and free slots; 20% deposit for long services"></a><br><sub>Book: service, stylist and free slots; 20% deposit for long services</sub></td></tr>
<tr><td width="50%" valign="top"><a href="docs/screenshots/03-book-offline.png"><img src="docs/screenshots/03-book-offline.png" alt="Booking with no signal: the request is saved to the outbox and sent on reconnect"></a><br><sub>Booking with no signal: the request is saved to the outbox and sent on reconnect</sub></td><td width="50%" valign="top"><a href="docs/screenshots/04-appointments-offline.png"><img src="docs/screenshots/04-appointments-offline.png" alt="Appointments offline: one request queued, one rejected because the slot was taken meanwhile"></a><br><sub>Appointments offline: one request queued, one rejected because the slot was taken meanwhile</sub></td></tr>
<tr><td width="50%" valign="top"><a href="docs/screenshots/05-appointments-online.png"><img src="docs/screenshots/05-appointments-online.png" alt="Appointments after sync: the queued booking confirmed once, never twice"></a><br><sub>Appointments after sync: the queued booking confirmed once, never twice</sub></td></tr>
</table>
<!-- gallery:screenshots:end -->

## Architecture

<!-- gallery:architecture:start -->
Nine draw.io diagrams; source in `docs/diagrams/architecture.drawio`. Click for full size.

<table>
<tr><td width="33%" valign="top"><a href="docs/diagrams/1-context.png"><img src="docs/diagrams/1-context.png" alt="1. System context"></a><br><sub>1. System context</sub></td><td width="33%" valign="top"><a href="docs/diagrams/2-containers.png"><img src="docs/diagrams/2-containers.png" alt="2. Containers"></a><br><sub>2. Containers</sub></td><td width="33%" valign="top"><a href="docs/diagrams/3-deployment.png"><img src="docs/diagrams/3-deployment.png" alt="3. Deployment"></a><br><sub>3. Deployment</sub></td></tr>
<tr><td width="33%" valign="top"><a href="docs/diagrams/4-data-flow.png"><img src="docs/diagrams/4-data-flow.png" alt="4. Data flow"></a><br><sub>4. Data flow</sub></td><td width="33%" valign="top"><a href="docs/diagrams/5-sequence.png"><img src="docs/diagrams/5-sequence.png" alt="5. Sequence"></a><br><sub>5. Sequence</sub></td><td width="33%" valign="top"><a href="docs/diagrams/6-use-cases.png"><img src="docs/diagrams/6-use-cases.png" alt="6. Use cases"></a><br><sub>6. Use cases</sub></td></tr>
<tr><td width="33%" valign="top"><a href="docs/diagrams/7-modules.png"><img src="docs/diagrams/7-modules.png" alt="7. Modules"></a><br><sub>7. Modules</sub></td><td width="33%" valign="top"><a href="docs/diagrams/8-data-model.png"><img src="docs/diagrams/8-data-model.png" alt="8. ERD"></a><br><sub>8. ERD</sub></td><td width="33%" valign="top"><a href="docs/diagrams/9-state-machines.png"><img src="docs/diagrams/9-state-machines.png" alt="9. State machine"></a><br><sub>9. State machine</sub></td></tr>
</table>
<!-- gallery:architecture:end -->

## Run it

```bash
npm ci
npx supabase start -x studio,logflare,vector,imgproxy,supavisor
docker run -d --name stripe-mock --network supabase_network_flutter-salon-booking stripe/stripe-mock:v0.207.0
cp supabase/functions/.env.example supabase/functions/.env && npx supabase stop && npx supabase start -x studio,logflare,vector,imgproxy,supavisor
npx supabase db reset && npx supabase test db
eval "$(npx supabase status -o env)" && export API_URL ANON_KEY SERVICE_ROLE_KEY
node --test tests/functions.test.mjs

cd app
flutter pub get && dart run build_runner build
flutter test --exclude-tags backend,screenshots
flutter test --tags backend
flutter run --dart-define=SUPABASE_URL=http://10.0.2.2:54321 --dart-define=SUPABASE_PUBLISHABLE_KEY=$ANON_KEY
```

Seeded logins (local only): `mia@example.test` / `Test-local-only1`.

## Cloud version

Release (Codemagic, [ADR 6](docs/adr/0006-ci-and-codemagic.md)):

`codemagic.yaml`: Android app bundle to the Play internal track; iOS IPA to TestFlight. Needs the owner's accounts:

| Needs | For |
|---|---|
| Stripe account | live keys, Apple Pay merchant id `merchant.example.salonbooking`, Google Pay |
| Firebase project | `google-services.json`, `GoogleService-Info.plist`, APNs key, `FCM_SERVICE_ACCOUNT` |
| Supabase project | `supabase db push`, `supabase functions deploy`, Vault secrets |
| Apple and Google developer accounts, Codemagic | signing, store upload |

Cost (estimate, list prices, 2026-12):

| Item | Monthly |
|---|---|
| Supabase Pro | $25 |
| Codemagic | free tier 500 macOS M2 min; pay as you go after |
| FCM | $0 |
| Stripe | 1.5% + 20p (UK cards) per payment, no monthly fee |
| Apple Developer / Google Play | $99 a year / $25 once |

## Decisions

<!-- gallery:decisions:start -->
- [1. Flutter + Riverpod on a Supabase back end kept in the same repo](docs/adr/0001-flutter-riverpod-supabase.md)
- [2. Offline-first: drift cache plus an outbox with idempotent requests](docs/adr/0002-offline-first-outbox.md)
- [3. Double booking prevented by a Postgres exclusion constraint](docs/adr/0003-no-double-booking.md)
- [4. Stripe PaymentSheet for card, Apple Pay and Google Pay; the webhook books](docs/adr/0004-payments-paymentsheet.md)
- [5. Push reminders: pg_cron -> send-reminders -> FCM HTTP v1](docs/adr/0005-push-reminders.md)
- [6. GitHub Actions for tests, Codemagic for signed store builds](docs/adr/0006-ci-and-codemagic.md)
<!-- gallery:decisions:end -->

## Limits

- Not published to the stores: release needs the owner's Stripe, Firebase, Supabase, Apple, Google and Codemagic accounts.
- Screens are golden-test renders with sample data, not device captures.
- Only the Android debug build was compiled in CI; iOS not built here.
