import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2.120.0";
import Stripe from "npm:stripe@23.3.0";

export const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

export const admin = (): SupabaseClient =>
  createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });

export const asUser = (req: Request): SupabaseClient =>
  createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
    auth: { persistSession: false }, global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } } });

// STRIPE_API_HOST points at stripe-mock locally and in CI; unset in production.
export const stripe = new Stripe(Deno.env.get("STRIPE_SECRET_KEY") ?? "sk_test_local", {
  httpClient: Stripe.createFetchHttpClient(),
  ...(Deno.env.get("STRIPE_API_HOST") ? { host: Deno.env.get("STRIPE_API_HOST"), port: Deno.env.get("STRIPE_API_PORT") ?? "12111",
    protocol: (Deno.env.get("STRIPE_API_PROTOCOL") ?? "http") as "http" | "https" } : {}),
});
export const cryptoProvider = Stripe.createSubtleCryptoProvider();
export const STRIPE_API_VERSION = Stripe.API_VERSION;
