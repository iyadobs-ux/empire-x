# EMPIRE X — سياق المشروع (المرجع الأول لأي محادثة جديدة: Claude / ChatGPT / Gemini / Manus)
آخر تحديث: 2026-12-01 19:20 (الرياض) · المستودع: iyadobs-ux/empire-x · الكود `EMPIRE-X-iPhone/` · الوثائق `EMPIRE-X-iPhone/docs/` · ضوابط العمل `CLAUDE.md`

## الأدوار
ChatGPT: إدارة/تخطيط/تدقيق · Claude: برمجة وإصلاحات وتكامل واختبارات تقنية فقط (قرار المالك 2026-12-01 لتقليل الاستهلاك) · Gemini: **ترجمة وأبحاث وإعداد محتوى** · Manus: اختبارات تنفيذية · المالك: الاعتماد.

## البيئات (فصل كامل)
| | Production | Staging |
|---|---|---|
| Supabase | `rjkytwrgtxrnpwkalfyv` | `mcsnjftcjagrlfnwxlqs` |
| الواجهة | main → empirexgame.com / admin.empirexgame.com | معاينة Vercel للفرع (الرابط غير مربوط بنطاق: D9) |

## الفروع
`main` (0616edc) = الإنتاج · `release/v1.0.0-stable` (a06a847) = نقطة الاستعادة · **`ux/phase-2-2` = العمل الجاري (Staging فقط، غير مدمج بقرار المالك)** · `docs/project-memory` = هذه الملفات (غير مدمجة) · فروع أخرى تاريخية (admin/control-center, audit/full-review, fix/*, hotfix/*, docs/*…).
تنبيه تعدد الجلسات: دُفع commit `94e29bc` على `ux/phase-2-2` من جلسة أخرى أثناء العمل — اجلب الفرع دائمًا قبل الدفع ولا تستخدم force.

## مراجع (على `ux/phase-2-2`)
`docs/audit/FINAL_SYSTEM_AUDIT.md` · `docs/ux/PLAYER_EXPERIENCE_BLUEPRINT.md` · `docs/ux/PHASE_2_2_PLAN.md` · `docs/MASTER_EXECUTION_PLAN.md` · `docs/audit/evidence/*` · `docs/i18n/README.md`. على main: `docs/audit/CLOSURE_REPORT.md`, `docs/BACKLOG.md`, `docs/MOBILE_TESTS.md`.

## ضوابط ثابتة
لا تعديل Production ولا دمج main بلا موافقة صريحة · لا مساس بأرصدة/معادلات/بيانات لاعبين · `econ_enforce_shares=0` · نسخة احتياطية مُتحقق منها قبل أي تحديث حساس لـ Production · لا خدمات مدفوعة · لا ادعاء بنجاح غير منفَّذ فعليًا.
