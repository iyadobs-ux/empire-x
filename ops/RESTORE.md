# استعادة Production من النسخة الاحتياطية — الملاذ الأخير فقط

> الاستعادة **تستبدل** بيانات اليوم ببيانات لحظة النسخة: يضيع كل تقدم بعدها. لا تُنفَّذ إلا لتلف بيانات حقيقي، وبعد تجربة التراجع العادي (`03_rollback_to_0004.sql` و Vercel Instant Rollback). نفّذها معي خطوة بخطوة.

**بيئة مجانية من الجوال:** GitHub ← المستودع ← زر Code ← Codespaces ← Create (حساب شخصي: ساعات مجانية شهريًا). Codespace خاص بك وليس عامًا.

```bash
sudo apt-get update -qq && sudo apt-get install -y -qq postgresql-client gnupg   # أو عميل 17 كما في سير العمل
# ارفع ملف .dump.gpg (من Artifact empirex-prod-backup-<الرقم>) إلى Codespace بالسحب والإفلات، ثم:
sha256sum empirex-prod-*.dump.gpg     # طابِقه مع SHA256SUMS.txt
gpg --decrypt -o prod.dump empirex-prod-*.dump.gpg   # تطلب BACKUP_PASSPHRASE
pg_restore --list prod.dump | grep "TABLE DATA public" | head
# الاستعادة الفعلية تُحدَّد لاحقًا حسب نوع التلف (جدول واحد أو كامل) — لا تشغّل pg_restore على الإنتاج دون مراجعة.
rm -f prod.dump
```
لا تلصق رابط القاعدة أو كلمة المرور في أي محادثة؛ ضعهما في متغير بيئة داخل Codespace فقط (`read -s PROD_DB_URL`).
