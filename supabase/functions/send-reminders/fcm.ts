// FCM HTTP v1: service-account JWT (RS256 via Web Crypto) -> OAuth token -> messages:send.
let cached: { token: string; exp: number } | null = null;
const b64url = (d: ArrayBuffer | string) => btoa(String.fromCharCode(...(typeof d === "string" ? new TextEncoder().encode(d) : new Uint8Array(d))))
  .replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");

// data.appointment_id lets the app open the right screen when the notification is tapped.
export const fcmMessage = (token: string, title: string, body: string, appointmentId: string) => ({
  message: { token, notification: { title, body }, data: { appointment_id: appointmentId, route: `/appointments/${appointmentId}` },
             android: { priority: "high", notification: { channel_id: "reminders" } }, apns: { payload: { aps: { sound: "default" } } } },
});

async function accessToken(sa: { client_email: string; private_key: string; token_uri: string }) {
  const now = Math.floor(Date.now() / 1000);
  if (cached && cached.exp > now + 60) return cached.token;
  const head = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claims = b64url(JSON.stringify({ iss: sa.client_email, scope: "https://www.googleapis.com/auth/firebase.messaging", aud: sa.token_uri, iat: now, exp: now + 3600 }));
  const key = await crypto.subtle.importKey("pkcs8", Uint8Array.from(atob(sa.private_key.replace(/-----[^-]+-----|\s/g, "")), (c) => c.charCodeAt(0)),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  const sig = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(`${head}.${claims}`));
  const r = await fetch(sa.token_uri, { method: "POST", headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion: `${head}.${claims}.${b64url(sig)}` }) });
  const t = await r.json();
  cached = { token: t.access_token, exp: now + t.expires_in };
  return t.access_token as string;
}

export async function fcmSend(token: string, title: string, body: string, appointmentId: string) {
  const sa = JSON.parse(Deno.env.get("FCM_SERVICE_ACCOUNT")!);
  const r = await fetch(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, { method: "POST",
    headers: { Authorization: `Bearer ${await accessToken(sa)}`, "Content-Type": "application/json" },
    body: JSON.stringify(fcmMessage(token, title, body, appointmentId)) });
  if (!r.ok) throw new Error(`fcm ${r.status}: ${await r.text()}`);
}
