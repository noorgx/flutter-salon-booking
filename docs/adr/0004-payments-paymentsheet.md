# 4. Stripe PaymentSheet for card, Apple Pay and Google Pay; the webhook books

Date: 2026-12-14. Status: accepted.

## Decision
- `payment-sheet` Edge Function: reads the appointment with the customer's JWT (RLS proves ownership), reuses one
  Stripe customer per user (`stripe_customers`), creates the PaymentIntent with `automatic_payment_methods` and
  `idempotencyKey: pi-<appointment id>`, and an ephemeral key. flutter_stripe's PaymentSheet then offers cards,
  Apple Pay and Google Pay without separate integrations.
- The app never marks an appointment paid. `stripe-webhook` verifies the signature, stores each event once
  (`payments.stripe_event_id` unique) and books only appointments still `awaiting_payment`; a payment after the hold
  expired is refunded (idempotency key per event).
- Android needs `FlutterFragmentActivity` and an AppCompat theme (done). iOS Apple Pay needs a merchant id in the
  user's Apple account.

## Consequences
- A closed app, a lost connection or a Stripe retry cannot double charge or lose a payment.
- CI uses stripe-mock; its ephemeral key fixture has no `secret`, so the test checks the key id instead.
