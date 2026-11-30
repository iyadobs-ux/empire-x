// منطق الوظيفة (قابل للاختبار): المصادقة، حجز الدفعة، الإرسال عبر Resend، تسجيل النتيجة
import { renderSignup, type SignupData } from "./email.ts";

export type Deps = {
  env: (k: string) => string | undefined;
  rpc: (fn: string, args: Record<string, unknown>) => Promise<{ data: unknown; error: { message: string } | null }>;
  getUser: (jwt: string) => Promise<{ id: string } | null>;
  totalAccounts: () => Promise<number | null>;
  fetch: typeof fetch;
  sleep: (ms: number) => Promise<void>;
  now: () => number;
  log?: (msg: string) => void;
};

const CORS = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-cron-secret", "Access-Control-Allow-Methods": "POST, OPTIONS" };
const json = (status: number, body: unknown) => new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json; charset=utf-8", ...CORS } });

type SendResult = { ok: boolean; id?: string; status: number; error?: string; retryable: boolean };

// المستلم يُضبط كسرّ للوظيفة (NOTIFY_TO) — لا عناوين بريد داخل الكود
function recipients(d: Deps): string[] {
  return (d.env("NOTIFY_TO") || "").replace(/[\u200B-\u200D\uFEFF"'<>]/g, "").split(/[,;\s]+/).map((x) => x.trim()).filter((x) => /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(x));
}

// إرسال واحد إلى Resend بمفتاح Idempotency ثابت؛ يصنّف الأخطاء: مؤقت (يُعاد) أو دائم
export async function sendEmail(d: Deps, idem: string, msg: { subject: string; html: string; text: string }): Promise<SendResult> {
  // تنظيف المفتاح من مسافات/أسطر/علامات اقتباس أُلصقت معه (رأس HTTP بقيمة غير صالحة يُفشل fetch قبل الإرسال)
  // يقبل أيضًا قيمة أُلصقت مع بادئة (مثل «RESEND_API_KEY=» أو «Bearer ») ويستخرج المفتاح نفسه فقط
  const raw = (d.env("RESEND_API_KEY") || "").replace(/[\s\u200B-\u200D\uFEFF"']/g, "");
  if (!raw) return { ok: false, status: 0, error: "RESEND_NOT_CONFIGURED", retryable: false };
  const key = (raw.match(/re_[A-Za-z0-9_-]{8,}/) || [""])[0];
  if (!key) return { ok: false, status: 0, error: `RESEND_KEY_FORMAT len=${raw.length} has_re=${raw.includes("re_")}`, retryable: false };
  const to = recipients(d);
  if (!to.length) return { ok: false, status: 0, error: "NOTIFY_TO_NOT_CONFIGURED", retryable: false };
  const from = d.env("NOTIFY_FROM") || "notifications@empirexgame.com";
  const ctl = new AbortController();
  const timer = setTimeout(() => ctl.abort(), 15000);
  try {
    const r = await d.fetch("https://api.resend.com/emails", {
      method: "POST", signal: ctl.signal,
      headers: { "Authorization": `Bearer ${key}`, "Content-Type": "application/json", "Idempotency-Key": idem, "User-Agent": "empirex-signup-notify/1" },
      body: JSON.stringify({ from: `EMPIRE X | امباير اكس <${from}>`, to, subject: msg.subject, html: msg.html, text: msg.text, tags: [{ name: "category", value: "signup_notification" }] }),
    });
    let b: Record<string, unknown> = {};
    try { b = await r.json(); } catch { /* جسم غير JSON */ }
    if (r.ok && typeof b.id === "string") return { ok: true, id: b.id, status: r.status, retryable: false };
    const name = String(b.name || ""), message = String(b.message || "").slice(0, 200);
    // 429/5xx مؤقت؛ 409 «طلب متزامن بنفس المفتاح» مؤقت؛ 409 «مفتاح بمحتوى مختلف» و4xx الأخرى دائمة
    const retryable = r.status === 429 || r.status >= 500 || (r.status === 409 && /concurrent/i.test(name + message));
    return { ok: false, status: r.status, error: `${r.status} ${name} ${message}`.trim(), retryable };
  } catch (e) {
    const er = e as Error;
    if (er?.name === "AbortError") return { ok: false, status: 0, error: "TIMEOUT", retryable: true };
    // تفاصيل آمنة للتشخيص: نوع الخطأ ونصه بعد حجب أي مفتاح
    const why = `${er?.name || "Error"}: ${String(er?.message || "").replace(/re_[A-Za-z0-9_-]+/g, "re_***").replace(/Bearer\s+\S+/gi, "Bearer ***")}`.slice(0, 160);
    d.log?.(`resend fetch failed: ${why}`);
    return { ok: false, status: 0, error: `NETWORK ${why}`, retryable: true };
  } finally { clearTimeout(timer); }
}

function opts(d: Deps, test = false) {
  const admin = (d.env("ADMIN_URL") || "").trim();
  return { siteUrl: d.env("SITE_URL") || "https://empirexgame.com", adminUrl: /^https:\/\//.test(admin) ? admin : null, test };
}

async function runCron(d: Deps): Promise<Response> {
  const t0 = d.now();
  const c = await d.rpc("signup_notify_claim", { p_limit: null });
  if (c.error) return json(500, { ok: false, error: "CLAIM_FAILED" });
  const claim = c.data as { enabled: boolean; items: { user_id: string; idem_key: string; attempt: number; data: SignupData }[]; held_by_cap?: number };
  if (!claim.enabled) return json(200, { ok: true, enabled: false, processed: 0 });
  const out = { sent: 0, retry: 0, failed: 0 };
  for (const it of claim.items) {
    if (d.now() - t0 > 50000) {  // لا نتجاوز مهلة الوظيفة: الباقي يعود للطابور
      await d.rpc("signup_notify_result", { p_user: it.user_id, p_ok: false, p_resend_id: null, p_http: 0, p_error: "DEFERRED", p_retryable: true });
      out.retry++; continue;
    }
    const msg = renderSignup(it.data, opts(d));
    const r = await sendEmail(d, it.idem_key, msg);
    const st = await d.rpc("signup_notify_result", { p_user: it.user_id, p_ok: r.ok, p_resend_id: r.id ?? null, p_http: r.status, p_error: r.error ?? null, p_retryable: r.retryable });
    const s = String(st.data || "");
    if (s === "sent") out.sent++; else if (s === "retry") out.retry++; else out.failed++;
    d.log?.(`signup ${it.user_id.slice(0, 8)} attempt=${it.attempt} -> ${s}${r.ok ? "" : " (" + r.status + ")"}`);
    await d.sleep(150);  // أقل بكثير من حد Resend (10 طلبات/ثانية لكل الفريق)
  }
  return json(200, { ok: true, processed: claim.items.length, ...out, held_by_cap: claim.held_by_cap ?? 0 });
}

async function runTest(d: Deps, who: string): Promise<Response> {
  const minute = Math.floor(d.now() / 60000);
  const idem = `test-${who}-${minute}`;  // ضغطات متكررة خلال الدقيقة نفسها = رسالة واحدة
  const data: SignupData = { name: "لاعب تجريبي", public_id: "EX-TEST0000", provider: "email", created_at: new Date(minute * 60000).toISOString(), total_accounts: await d.totalAccounts() };
  const r = await sendEmail(d, idem, renderSignup(data, opts(d, true)));
  await d.rpc("signup_notify_log_test", { p_ok: r.ok, p_resend_id: r.id ?? null, p_http: r.status, p_error: r.error ?? null, p_idem: idem });
  return json(r.ok ? 200 : 502, { ok: r.ok, resend_id: r.id ?? null, status: r.status, error: r.ok ? null : r.error });
}

export async function handle(req: Request, d: Deps): Promise<Response> {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return json(405, { ok: false, error: "METHOD_NOT_ALLOWED" });
  let body: { mode?: string } = {};
  try { body = await req.json(); } catch { /* جسم فارغ */ }
  const mode = body.mode || "cron";
  try {
    if (mode === "cron") {
      const secret = req.headers.get("x-cron-secret") || "";
      const ok = await d.rpc("signup_notify_auth", { p_secret: secret });
      if (ok.error || ok.data !== true) return json(401, { ok: false, error: "UNAUTHORIZED" });
      return await runCron(d);
    }
    if (mode === "test") {
      // رسالة اختبار: إما من قاعدة البيانات بسر Vault، أو من مسؤول بجلسته
      const secret = req.headers.get("x-cron-secret") || "";
      if (secret) {
        const ok = await d.rpc("signup_notify_auth", { p_secret: secret });
        if (ok.error || ok.data !== true) return json(401, { ok: false, error: "UNAUTHORIZED" });
        return await runTest(d, "db");
      }
      const jwt = (req.headers.get("authorization") || "").replace(/^Bearer\s+/i, "");
      if (!jwt) return json(401, { ok: false, error: "UNAUTHORIZED" });
      const u = await d.getUser(jwt);
      if (!u) return json(401, { ok: false, error: "UNAUTHORIZED" });
      const a = await d.rpc("signup_notify_is_admin", { p_user: u.id });
      if (a.error || a.data !== true) return json(403, { ok: false, error: "FORBIDDEN" });
      return await runTest(d, u.id);
    }
    return json(400, { ok: false, error: "BAD_MODE" });
  } catch (_e) {
    return json(500, { ok: false, error: "INTERNAL" });  // لا تفاصيل داخلية ولا مفاتيح في الرد
  }
}
