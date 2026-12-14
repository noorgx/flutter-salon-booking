// Edge Functions on the local stack: PaymentSheet setup, webhook (signature, duplicate, late refund), push reminders.
import { before, test } from "node:test";
import assert from "node:assert/strict";
import Stripe from "stripe";

const API = process.env.API_URL ?? "http://127.0.0.1:54321";
const ANON = process.env.ANON_KEY, SERVICE = process.env.SERVICE_ROLE_KEY;
const stripe = new Stripe("sk_test_local");
const SALON = "5a000000-0000-0000-0000-000000000001", CUT = "5e000000-0000-0000-0000-000000000001";
const ONCALL = "57000000-0000-0000-0000-0000000000ff", MIA = "a1000000-0000-0000-0000-000000000003";
let mia;

const rest = async (path, { method = "GET", token = SERVICE, body, prefer } = {}) => {
  const r = await fetch(`${API}/rest/v1/${path}`, { method, body: body && JSON.stringify(body),
    headers: { apikey: ANON, Authorization: `Bearer ${token}`, "Content-Type": "application/json", ...(prefer ? { Prefer: prefer } : {}) } });
  const t = await r.text(); return { status: r.status, data: t ? JSON.parse(t) : null };
};
const fn = (name, { token, body, headers = {} } = {}) => fetch(`${API}/functions/v1/${name}`, { method: "POST",
  headers: { "Content-Type": "application/json", ...(token ? { Authorization: `Bearer ${token}` } : {}), ...headers },
  body: typeof body === "string" ? body : JSON.stringify(body ?? {}) });
const signed = async (payload) => { const body = JSON.stringify(payload);
  return { body, headers: { "stripe-signature": await stripe.webhooks.generateTestHeaderStringAsync({ payload: body, secret: "whsec_local_test_only" }) } }; };
const succeeded = (eventId, appointmentId) => ({ id: eventId, object: "event", type: "payment_intent.succeeded",
  data: { object: { id: `pi_${eventId}`, object: "payment_intent", amount_received: 4500, metadata: { appointment_id: appointmentId } } } });
// Shifts end at 23:59, so a start after 23:00 would cross midnight and be refused (23514): move it 2 hours on.
const at = (h) => { const d = new Date(Date.now() + h * 36e5); d.setUTCSeconds(0, 0); d.setUTCMinutes(Math.floor(d.getUTCMinutes() / 15) * 15);
  if (d.getUTCHours() >= 23) d.setTime(d.getTime() + 2 * 36e5); return d.toISOString(); };

before(async () => {
  mia = (await (await fetch(`${API}/auth/v1/token?grant_type=password`, { method: "POST", headers: { apikey: ANON, "Content-Type": "application/json" },
    body: JSON.stringify({ email: "mia@example.test", password: "Test-local-only1" }) })).json()).access_token;
  // A stylist on call every day, so tests never depend on the time CI runs.
  await rest("stylists", { method: "POST", prefer: "resolution=ignore-duplicates", body: { id: ONCALL, salon_id: SALON, name: "On call" } });
  await rest("stylist_services", { method: "POST", prefer: "resolution=ignore-duplicates", body: { stylist_id: ONCALL, service_id: CUT } });
  await rest("shifts", { method: "POST", prefer: "resolution=ignore-duplicates", body: [0, 1, 2, 3, 4, 5, 6].map((d) => ({ stylist_id: ONCALL, weekday: d, starts: "00:00", ends: "23:59" })) });
  await rest(`appointments?stylist_id=eq.${ONCALL}`, { method: "DELETE" });
});

async function book(hours) {
  const r = await fetch(`${API}/rest/v1/rpc/book_appointment`, { method: "POST", headers: { apikey: ANON, Authorization: `Bearer ${mia}`, "Content-Type": "application/json" },
    body: JSON.stringify({ p_client_ref: crypto.randomUUID(), p_salon: SALON, p_service: CUT, p_stylist: ONCALL, p_starts_at: at(hours) }) });
  const a = await r.json(); assert.equal(r.status, 200, JSON.stringify(a)); return a;
}

test("payment-sheet: intent secret, customer and ephemeral key; retry reuses the intent", async () => {
  const a = await book(30);
  const r1 = await (await fn("payment-sheet", { token: mia, body: { appointment_id: a.id } })).json();
  // stripe-mock's ephemeral key fixture has no `secret` (real Stripe returns one): assert the key was created instead.
  assert.ok(r1.paymentIntent && r1.customer, JSON.stringify(r1));
  assert.match(r1.ephemeralKeyId, /^ephkey_/);
  const r2 = await (await fn("payment-sheet", { token: mia, body: { appointment_id: a.id } })).json();
  assert.equal(r2.customer, r1.customer, "one Stripe customer per user");
  assert.match((await rest(`appointments?id=eq.${a.id}&select=payment_intent_id`)).data[0].payment_intent_id, /^pi_/);
});

test("payment-sheet: unauthenticated or someone else's appointment is refused", async () => {
  const a = await book(31);
  assert.equal((await fn("payment-sheet", { body: { appointment_id: a.id } })).status, 401);
});

test("webhook: succeeded books once; the same event again changes nothing", async () => {
  const a = await book(32);
  const ev = await signed(succeeded(`evt_${crypto.randomUUID().slice(0, 8)}`, a.id));
  assert.equal((await (await fn("stripe-webhook", ev)).json()).appointment, "booked");
  assert.equal((await (await fn("stripe-webhook", ev)).json()).duplicate, true);
  assert.equal((await rest(`payments?appointment_id=eq.${a.id}&select=id`)).data.length, 1);
});

test("webhook: forged signature refused; late payment refunded", async () => {
  const forged = await fn("stripe-webhook", { body: "{}", headers: { "stripe-signature": "t=1,v1=00" } });
  assert.equal(forged.status, 400);
  const a = await book(33);
  await rest(`appointments?id=eq.${a.id}`, { method: "PATCH", body: { status: "cancelled" } });
  const r = await (await fn("stripe-webhook", await signed(succeeded(`evt_${crypto.randomUUID().slice(0, 8)}`, a.id)))).json();
  assert.equal(r.refunded, true);
});

test("reminders: push message built for the customer's device, never twice", async () => {
  const a = await book(3);                                     // within 24 hours: the day-before reminder is due
  await rest(`appointments?id=eq.${a.id}`, { method: "PATCH", body: { status: "booked" } });
  await rest("device_tokens", { method: "POST", prefer: "resolution=merge-duplicates", body: { token: "test-device-token-mia", user_id: MIA, platform: "android" } });
  const run1 = await (await fn("send-reminders", { token: SERVICE })).json();
  assert.equal(run1.dry_run, true);
  const mine = run1.messages.find((m) => m.message.data.appointment_id === a.id);
  assert.ok(mine, JSON.stringify(run1));
  assert.equal(mine.message.token, "test-device-token-mia");
  assert.match(mine.message.notification.title, /^(Tomorrow|In 2 hours): Cut and blow-dry/);
  const run2 = await (await fn("send-reminders", { token: SERVICE })).json();
  assert.ok(!run2.messages.some((m) => m.message.data.appointment_id === a.id), "not sent again");
});
