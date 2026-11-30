// EMPIRE X — signup-notifications: إشعار بريدي عند تسجيل لاعب جديد (يُستدعى من pg_cron أو من مسؤول لرسالة اختبار)
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import { handle } from "./handler.ts";

const url = Deno.env.get("SUPABASE_URL")!;
const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const db = createClient(url, service, { auth: { persistSession: false, autoRefreshToken: false } });

Deno.serve((req) => handle(req, {
  env: (k) => Deno.env.get(k),
  rpc: async (fn, args) => { const r = await db.rpc(fn, args); return { data: r.data, error: r.error ? { message: r.error.message } : null }; },
  getUser: async (jwt) => { const r = await db.auth.getUser(jwt); return r.data?.user ? { id: r.data.user.id } : null; },
  totalAccounts: async () => { const r = await db.rpc("signup_notify_total_accounts"); return r.error || r.data == null ? null : Number(r.data); },
  fetch: (u, i) => fetch(u, i),
  sleep: (ms) => new Promise((r) => setTimeout(r, ms)),
  now: () => Date.now(),
  log: (m) => console.log(m),
}));
