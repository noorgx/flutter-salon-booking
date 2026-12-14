// Every 10 minutes (pg_cron -> pg_net). Push reminders the day before and two hours before, each once.
// FCM_DRY_RUN=true builds the FCM v1 messages without calling Google (local and CI); otherwise FCM_SERVICE_ACCOUNT is required.
import { admin, json } from "../_shared/clients.ts";
import { fcmMessage, fcmSend } from "./fcm.ts";

type Due = { appointment_id: string; customer_id: string; starts_at: string; kind: string; service: string; salon: string };

Deno.serve(async () => {
  const db = admin();
  const dry = Deno.env.get("FCM_DRY_RUN") === "true" || !Deno.env.get("FCM_SERVICE_ACCOUNT");
  const { data: due, error } = await db.rpc("due_reminders");
  if (error) return json({ error: error.message }, 500);
  const out = { due: due?.length ?? 0, sent: 0, no_device: 0, dry_run: dry, messages: [] as unknown[] };
  for (const d of (due ?? []) as Due[]) {
    const { data: tokens } = await db.from("device_tokens").select("token").eq("user_id", d.customer_id);
    if (!tokens?.length) { out.no_device++; continue; }
    const { data: claim } = await db.from("reminders").insert({ appointment_id: d.appointment_id, kind: d.kind }).select().maybeSingle();
    if (!claim) continue;                                   // another run got it first
    const title = d.kind === "day_before" ? `Tomorrow: ${d.service}` : `In 2 hours: ${d.service}`;
    const body = `${d.salon}, ${new Date(d.starts_at).toUTCString().slice(17, 22)} UTC`;
    try {
      for (const t of tokens) {
        if (dry) out.messages.push(fcmMessage(t.token, title, body, d.appointment_id)); else await fcmSend(t.token, title, body, d.appointment_id);
        out.sent++;
      }
    } catch (e) {
      await db.from("reminders").delete().match({ appointment_id: d.appointment_id, kind: d.kind });   // retry next run
      throw e;
    }
  }
  return json(out);
});
