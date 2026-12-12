-- 0125: إصلاح تعارض: الواجهة و v2_budget_set يسمحان بضريبة 5–50% بينما قيد empire_state كان 5–35% ⇒ خطأ خام عند 36–50%.
alter table public.empire_state drop constraint if exists empire_state_tax_rate_check;
alter table public.empire_state add constraint empire_state_tax_rate_check check (tax_rate >= 0.05 and tax_rate <= 0.50);
