// قالب رسالة «تسجيل لاعب جديد» — ذهبي وأسود، RTL، أنماط مضمّنة (متوافق مع Gmail وتطبيقات الجوال)
export type SignupData = {
  name?: string | null;
  public_id?: string | null;
  provider?: string | null;
  created_at: string;
  total_accounts?: number | null;
};

const GOLD = "#f5b73a", GOLD_DARK = "#c8901c", BLACK = "#0b0b0d", PANEL = "#16161a", LINE = "#2a2a30", TEXT = "#f2efe6", MUTED = "#a7a29a";

export function esc(s: unknown): string {
  return String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" } as Record<string, string>)[c]);
}

export function providerLabel(p?: string | null): string {
  const v = String(p || "email").toLowerCase();
  if (v === "google") return "Google";
  if (v === "email") return "البريد الإلكتروني";
  return v.charAt(0).toUpperCase() + v.slice(1);
}

// توقيت السعودية (UTC+3 بلا توقيت صيفي) — حتمي حتى يبقى محتوى إعادة المحاولة مطابقًا
export function riyadhTime(iso: string): string {
  const d = new Date(iso);
  if (isNaN(d.getTime())) return "—";
  const t = new Date(d.getTime() + 3 * 3600 * 1000);
  const p = (n: number) => String(n).padStart(2, "0");
  const days = ["الأحد", "الإثنين", "الثلاثاء", "الأربعاء", "الخميس", "الجمعة", "السبت"];
  const h = t.getUTCHours(), h12 = h % 12 || 12;
  return `${days[t.getUTCDay()]} ${t.getUTCFullYear()}/${p(t.getUTCMonth() + 1)}/${p(t.getUTCDate())} — ${p(h12)}:${p(t.getUTCMinutes())} ${h < 12 ? "ص" : "م"} (توقيت السعودية)`;
}

function row(label: string, value: string): string {
  return `<tr><td style="padding:12px 16px;border-bottom:1px solid ${LINE};color:${MUTED};font-size:14px;white-space:nowrap;width:42%">${esc(label)}</td>` +
    `<td style="padding:12px 16px;border-bottom:1px solid ${LINE};color:${TEXT};font-size:15px;font-weight:700">${value}</td></tr>`;
}

export function renderSignup(d: SignupData, o: { siteUrl: string; adminUrl?: string | null; test?: boolean }) {
  const subject = (o.test ? "[اختبار] " : "") + "🎉 تسجيل لاعب جديد | EMPIRE X";
  const name = d.name && String(d.name).trim() ? String(d.name).trim() : "غير متاح";
  const pid = d.public_id || "—";
  const prov = providerLabel(d.provider);
  const when = riyadhTime(d.created_at);
  const total = d.total_accounts == null ? "—" : Number(d.total_accounts).toLocaleString("en-US");
  const btn = (href: string, label: string, primary: boolean) =>
    `<a href="${esc(href)}" style="display:inline-block;margin:6px 4px;padding:12px 22px;border-radius:10px;text-decoration:none;font-weight:800;font-size:14px;` +
    (primary ? `background:${GOLD};color:${BLACK}` : `background:transparent;color:${GOLD};border:1px solid ${GOLD}`) + `">${esc(label)}</a>`;
  const html = `<!doctype html><html lang="ar" dir="rtl"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="color-scheme" content="dark light"><title>${esc(subject)}</title></head>
<body style="margin:0;padding:0;background:${BLACK};font-family:Tahoma,'Segoe UI',Arial,sans-serif;direction:rtl">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:${BLACK};padding:24px 12px"><tr><td align="center">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:560px;background:${PANEL};border:1px solid ${LINE};border-radius:16px;overflow:hidden">
<tr><td style="height:5px;background:linear-gradient(90deg,${GOLD_DARK},${GOLD},${GOLD_DARK});background-color:${GOLD}"></td></tr>
<tr><td align="center" style="padding:28px 20px 8px">
  <div style="font-size:30px;font-weight:900;letter-spacing:5px;color:${TEXT};direction:ltr">EMPIRE <span style="color:${GOLD}">X</span></div>
  <div style="font-size:15px;color:${GOLD};margin-top:4px;font-weight:700">امباير اكس</div>
  <div style="font-size:11px;color:${MUTED};letter-spacing:3px;margin-top:6px;direction:ltr">BUILD. RULE. DOMINATE.</div>
</td></tr>
<tr><td align="center" style="padding:14px 24px 6px">
  ${o.test ? `<div style="display:inline-block;background:#3a2c0b;color:${GOLD};border:1px solid ${GOLD_DARK};border-radius:20px;padding:3px 12px;font-size:12px;margin-bottom:10px">رسالة اختبار — بيانات تجريبية</div><br>` : ""}
  <div style="font-size:42px;line-height:1">🎉</div>
  <h1 style="margin:10px 0 6px;font-size:22px;color:${TEXT}">تسجيل لاعب جديد</h1>
  <p style="margin:0;color:${MUTED};font-size:15px">تم تسجيل لاعب جديد في لعبة امباير اكس.</p>
</td></tr>
<tr><td style="padding:18px 20px">
  <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:${BLACK};border:1px solid ${LINE};border-radius:12px;border-collapse:separate;overflow:hidden">
    ${row("👤 اسم اللاعب", esc(name))}
    ${row("🆔 معرّف اللاعب", `<span style="direction:ltr;unicode-bidi:isolate;font-family:Consolas,Menlo,monospace;color:${GOLD}">${esc(pid)}</span>`)}
    ${row("🔐 طريقة التسجيل", esc(prov))}
    ${row("🕒 تاريخ ووقت التسجيل", esc(when))}
    <tr><td style="padding:12px 16px;color:${MUTED};font-size:14px">📊 إجمالي الحسابات</td><td style="padding:12px 16px;color:${GOLD};font-size:20px;font-weight:900;direction:ltr;text-align:right">${esc(total)}</td></tr>
  </table>
</td></tr>
<tr><td align="center" style="padding:4px 20px 26px">${btn(o.siteUrl, "🌐 الموقع الرسمي", true)}${o.adminUrl ? btn(o.adminUrl, "🛡 لوحة الإدارة", false) : ""}</td></tr>
<tr><td style="padding:14px 20px;border-top:1px solid ${LINE};color:${MUTED};font-size:11px;text-align:center;line-height:1.7">
  إشعار آلي من نظام EMPIRE X — يُرسل مرة واحدة لكل حساب جديد.<br>لا تحتوي الرسالة على كلمات مرور أو بيانات دخول.
</td></tr>
</table></td></tr></table></body></html>`;
  const text = [
    subject, "", "تم تسجيل لاعب جديد في لعبة امباير اكس.", "",
    `اسم اللاعب: ${name}`, `معرّف اللاعب: ${pid}`, `طريقة التسجيل: ${prov}`, `تاريخ ووقت التسجيل: ${when}`, `إجمالي الحسابات: ${total}`, "",
    `الموقع الرسمي: ${o.siteUrl}`, ...(o.adminUrl ? [`لوحة الإدارة: ${o.adminUrl}`] : []),
  ].join("\n");
  return { subject, html, text };
}
