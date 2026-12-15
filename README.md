# Salon & Clinic Booking App (Flutter)

Showcase project (not client work). iOS and Android app for salons and clinics: find a time, book, pay by card,
Apple Pay or Google Pay, get push reminders. Works offline: bookings made without signal are queued and sent when the
phone reconnects, never twice. Own Supabase back end in the same repo.

Flutter 3.50.3 · Dart 3.14 · Riverpod 3 · drift · Supabase · Stripe PaymentSheet · FCM HTTP v1 · Codemagic

| Salons | Book | Book, offline |
|---|---|---|
| ![Salons](docs/screens/salons.png) | ![Book](docs/screens/book.png) | ![Book offline](docs/screens/book-offline.png) |

| Appointments, offline: queued and rejected requests | Appointments, synced |
|---|---|
| ![Appointments offline](docs/screens/appointments-offline.png) | ![Appointments online](docs/screens/appointments-online.png) |

Screens rendered by `app/test/screenshots` (real widgets and fonts, sample data).

## Results

| What | Number |
|---|---|
| Flutter tests | 10 unit and widget tests: outbox order, slot taken while offline, network stop, give up after 8 tries, two flushes at once send once, backoff, deposit rounding, offline banner, rejected request, amount due |
| App API layer vs real back end | 4: catalogue through RLS, **offline resend returns the same appointment**, overlapping request rejected as taken (`23P01`), outside hours rejected (`23514`) |
| Database tests (pgTAP) | 14: server-set length, price, deposit and status; idempotent `client_ref`; overlap refused; free service booked at once; slots exclude taken times; RLS between customers; hold release |
| Edge Function tests | 5: PaymentSheet setup (one Stripe customer per user, intent reused), webhook (signature, duplicate event, late payment refund), push reminder built for the customer's device and never sent twice |
| Static analysis | `flutter analyze`: 0 issues |
| Android build | debug APK built in CI (Stripe, Firebase, drift native code compiled) |

## Offline booking ([ADR 2](docs/adr/0002-offline-first-outbox.md))

```dart
await ref.read(localDbProvider).enqueue(request);          // saved first: survives app kill and lost signal
final result = await ref.read(outboxProcessorProvider).flush();
```

- Each request carries a `client_ref` UUID made on the phone; the server keeps `unique (customer_id, client_ref)` and
  `book_appointment()` returns the existing row for a known one. Lost answer, resend: same appointment.
- Sent oldest first. Slot taken while offline: that item fails with "That time was taken while you were offline."
  Network error: stop, keep order, retry with backoff 2 s to 5 min.
- Catalogue and my appointments come from drift first, then refresh (appointments sync incrementally on `updated_at`).

## No double booking ([ADR 3](docs/adr/0003-no-double-booking.md))

```sql
constraint appointments_no_overlap exclude using gist (stylist_id with =, slot with &&)
  where (status in ('awaiting_payment', 'booked'))
```

A trigger sets length, amount due (20% deposit, rounded up, for long services), status and a 10-minute hold; it
rejects past times, times outside the stylist's shift (salon time zone) and stylists who do not offer the service.

## Payments ([ADR 4](docs/adr/0004-payments-paymentsheet.md))

- `payment-sheet` function: RLS-checked appointment, one Stripe customer per user, PaymentIntent with
  `automatic_payment_methods` (card, Apple Pay, Google Pay) and an idempotency key.
- Only the signed webhook books. Same event twice: no change. Paid after the hold expired: refunded.

## Push reminders ([ADR 5](docs/adr/0005-push-reminders.md))

`pg_cron` (every 10 min) -> `pg_net` -> `send-reminders` -> FCM HTTP v1. Day before and 2 hours before, each once
(claim row first). A tap opens the appointment through `go_router`.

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

## Release (Codemagic, [ADR 6](docs/adr/0006-ci-and-codemagic.md))

`codemagic.yaml`: Android app bundle to the Play internal track; iOS IPA to TestFlight. Needs the owner's accounts:

| Needs | For |
|---|---|
| Stripe account | live keys, Apple Pay merchant id `merchant.example.salonbooking`, Google Pay |
| Firebase project | `google-services.json`, `GoogleService-Info.plist`, APNs key, `FCM_SERVICE_ACCOUNT` |
| Supabase project | `supabase db push`, `supabase functions deploy`, Vault secrets |
| Apple and Google developer accounts, Codemagic | signing, store upload |

## Cost (estimate, list prices, 2026-12)

| Item | Monthly |
|---|---|
| Supabase Pro | $25 |
| Codemagic | free tier 500 macOS M2 min; pay as you go after |
| FCM | $0 |
| Stripe | 1.5% + 20p (UK cards) per payment, no monthly fee |
| Apple Developer / Google Play | $99 a year / $25 once |

## Docs

- Diagrams: [docs/diagrams/architecture.drawio](docs/diagrams/architecture.drawio), 9 pages (context, containers,
  deployment, data flow, sequence with failure paths, use cases, modules, ERD with the phone's cache, state machines),
  PNGs in `docs/diagrams/`.
- ADRs: [docs/adr](docs/adr).
