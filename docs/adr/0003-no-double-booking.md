# 3. Double booking prevented by a Postgres exclusion constraint

Date: 2026-12-14. Status: accepted.

## Decision
- `slot tstzrange` and `exclude using gist (stylist_id with =, slot with &&) where (status in ('awaiting_payment','booked'))`.
- A `BEFORE INSERT` trigger sets the slot from the service length, the amount due (full price, or a 20% deposit
  rounded up for `deposit_only` services), the status and a 10-minute hold. It rejects past times, times outside the
  stylist's shift in the salon's time zone, and stylists who do not offer the service (`23514`).
- `pg_cron` releases expired holds every minute.

## Consequences
- The app cannot set its own price or status. Concurrency is the database's job; pgTAP proves the overlap is refused.
