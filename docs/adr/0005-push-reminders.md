# 5. Push reminders: pg_cron -> send-reminders -> FCM HTTP v1

Date: 2026-12-14. Status: accepted.

## Decision
- The app registers its FCM token (`register()` + `onRegistered`, the firebase_messaging 17 API) in `device_tokens` (RLS: own rows only).
- `pg_cron` calls `send-reminders` every 10 minutes through `pg_net` (URL and key from Vault). It claims a
  `reminders (appointment_id, kind)` row before sending, so two runs never send twice; on a send error the claim is
  removed and the next run retries. Kinds: day before, two hours before.
- FCM HTTP v1 with a service-account JWT signed in Web Crypto; messages carry `route` so a tap opens the appointment.
- Without `FCM_SERVICE_ACCOUNT` (local, CI) the function builds the messages and returns them (dry run), which the tests assert.

## Consequences
- No Firebase SDK on the server. Real delivery needs the user's Firebase project and an APNs key for iOS.
