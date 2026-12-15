// POST {appointment_id, stripe_version?} with the customer's JWT -> what flutter_stripe's PaymentSheet needs:
// a PaymentIntent client secret (automatic payment methods: cards, Apple Pay, Google Pay), customer, ephemeral key.
import { admin, asUser, json, STRIPE_API_VERSION, stripe } from "../_shared/clients.ts";

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ error: "POST only" }, 405);
  const { appointment_id, stripe_version } = await req.json().catch(() => ({}));
  if (!appointment_id) return json({ error: "appointment_id required" }, 400);
  const user = asUser(req);
  const { data: { user: me } } = await user.auth.getUser();
  if (!me) return json({ error: "sign in first" }, 401);
  const { data: a } = await user.from("appointments").select("id, status, amount_due_cents, currency, hold_until, payment_intent_id")
    .eq("id", appointment_id).maybeSingle();                          // RLS: only the customer's own appointment
  if (!a) return json({ error: "appointment not found" }, 404);
  if (a.status !== "awaiting_payment") return json({ error: `appointment is ${a.status}` }, 409);
  if (a.hold_until && new Date(a.hold_until) < new Date()) return json({ error: "hold expired, book again" }, 409);

  const db = admin();
  let { data: sc } = await db.from("stripe_customers").select("customer_id").eq("user_id", me.id).maybeSingle();
  if (!sc) {
    const customer = await stripe.customers.create({ email: me.email, metadata: { user_id: me.id } }, { idempotencyKey: `customer-${me.id}` });
    await db.from("stripe_customers").upsert({ user_id: me.id, customer_id: customer.id });
    sc = { customer_id: customer.id };
  }
  const intent = await stripe.paymentIntents.create({
    amount: a.amount_due_cents, currency: a.currency, customer: sc.customer_id,
    automatic_payment_methods: { enabled: true }, metadata: { appointment_id: a.id },
  }, { idempotencyKey: `pi-${a.id}` });
  await db.from("appointments").update({ payment_intent_id: intent.id }).eq("id", a.id);
  const key = await stripe.ephemeralKeys.create({ customer: sc.customer_id }, { apiVersion: stripe_version ?? STRIPE_API_VERSION });
  return json({ paymentIntent: intent.client_secret, paymentIntentId: intent.id, ephemeralKey: key.secret, ephemeralKeyId: key.id, customer: sc.customer_id,
                publishableKey: Deno.env.get("STRIPE_PUBLISHABLE_KEY") ?? "pk_test_local" });
});
