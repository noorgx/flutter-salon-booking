# 2. Offline-first: drift cache plus an outbox with idempotent requests

Date: 2026-12-14. Status: accepted.

## Context
- Salon customers book on the move: lifts, basements, trains. A booking typed offline must not be lost or sent twice.

## Decision
- drift (SQLite) stores the catalogue (cache-then-network: show the stored copy, refresh when online), the user's
  appointments (incremental sync on `updated_at`) and an `outbox` of booking requests.
- Every request gets a `client_ref` (UUID v4) on the phone. The server has `unique (customer_id, client_ref)` and
  `book_appointment()` returns the existing row for a known `client_ref`, so a resend after a lost answer is safe.
- `OutboxProcessor` sends oldest first, one run at a time. Rejections (`23P01` slot taken, `23514` outside hours)
  fail that item with a reason shown to the user; network errors stop the run and retry with backoff
  (2 s doubling to 5 min, 8 tries). It flushes on every offline-to-online change.
- No offline slot list: free times need the server. The user can still queue a request for a chosen time.

## Consequences
- Unit tests cover order, conflict, network stop, max attempts, concurrent flushes; a back-end test proves the resend
  returns the same appointment.
- A queued request can lose its slot to someone online; the app says so in plain words instead of failing silently.
