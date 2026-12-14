-- 0130: توازن إنتاج الموارد — نمو إنتاج الخشب والحجر ×1.19 (بدل ×1.16) فقط؛ لا تغيير للضرائب/المصارف/ضريبة الثروة/منحنى الوقت.
-- يؤثر على الإنتاج المستقبلي لكل الدول (المستوى L: out × 1.19^(L-1)). النسخة السابقة محفوظة في جدول النسخ الاحتياطي أدناه.
begin;
create table if not exists public.v2_balance_backup_0130 as select code, g_out, now() as saved_at from public.building_defs where code in ('lumberyard','quarry');
alter table public.v2_balance_backup_0130 enable row level security;
update public.building_defs set g_out = 1.19 where code in ('lumberyard','quarry');
commit;
