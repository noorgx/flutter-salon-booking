# 1. Flutter + Riverpod on a Supabase back end kept in the same repo

Date: 2026-12-14. Status: accepted.

## Context
- One app for iOS and Android, a small team, and a back end that must enforce booking rules on its own.

## Decision
- Flutter 3.50.3 (Dart 3.14), Material 3 through `material_ui` (the Material library moved out of the framework in 3.47).
- Riverpod 3 for state: providers per data set, overridable in tests (widget tests override the streams, no mocks of Supabase).
- `go_router` for routes, so a push notification can open `/appointments/<id>`.
- Supabase back end in `supabase/` (migrations, RLS, Edge Functions, pgTAP), versioned with the app; local stack via the CLI.

## Consequences
- Booking rules live in Postgres, not in the app: an old app version or a direct API call cannot break them.
- Store builds need the user's Apple, Google, Stripe and Firebase accounts (ADR 6).
