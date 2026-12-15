# 6. GitHub Actions for tests, Codemagic for signed store builds

Date: 2026-12-14. Status: accepted.

## Decision
- GitHub Actions, two jobs in parallel: `app` (analyze, unit and widget tests, debug APK) and `backend` (local
  Supabase, pgTAP, Edge Function tests on stripe-mock, a pg_cron reminder call, the app's API layer against it).
- `codemagic.yaml`: Android app bundle to the Play internal track and iOS IPA to TestFlight on a Mac mini M2.
  Not run here: it needs the user's Codemagic account, keystore and App Store Connect key.

## Consequences
- Every push proves the app compiles natively with Stripe, Firebase and drift, and that the back end rules hold.
- No macOS minutes are spent in this repo (iOS build only on Codemagic, with the user's budget).
