// Stripe -> here (no Supabase JWT; signature verified). payment_intent.succeeded books the appointment once.
import { admin, cryptoProvider, json, stripe } from "../_shared/clients.ts";

Deno.serve(async (req) => {
  const body = await req.text();
  let event;
  try {
    event = await stripe.webhooks.constructEventAsync(body, req.headers.get("stripe-signature") ?? "",
      Deno.env.get("STRIPE_WEBHOOK_SECRET") ?? "", undefined, cryptoProvider);
  } catch (e) {
    return json({ error: `invalid signature: ${(e as Error).message}` }, 400);
  }
  if (event.type !== "payment_intent.succeeded") return json({ received: true, ignored: event.type });
  const pi = event.data.object as { id: string; amount_received: number; metadata: { appointment_id?: string } };
  const appointmentId = pi.metadata?.appointment_id;
  if (!appointmentId) return json({ error: "no appointment_id" }, 400);
  const db = admin();
  const { error } = await db.from("payments").insert({ appointment_id: appointmentId, stripe_event_id: event.id,
    payment_intent_id: pi.id, amount_cents: pi.amount_received, status: "succeeded" });
  if (error?.code === "23505") return json({ received: true, duplicate: true });
  if (error) return json({ error: error.message }, 500);
  const { data: booked } = await db.from("appointments").update({ status: "booked", hold_until: null })
    .eq("id", appointmentId).eq("status", "awaiting_payment").select("id");
  if (booked?.length) return json({ received: true, appointment: "booked" });
  await stripe.refunds.create({ payment_intent: pi.id }, { idempotencyKey: `refund-${event.id}` });
  await db.from("payments").update({ status: "refunded_late" }).eq("stripe_event_id", event.id);
  return json({ received: true, appointment: "not awaiting payment", refunded: true });
});
