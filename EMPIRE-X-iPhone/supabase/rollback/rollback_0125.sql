-- التراجع (يفشل إن وُجدت دولة بضريبة >35%؛ أعدها أولًا إلى 35%)
update public.empire_state set tax_rate = 0.35 where tax_rate > 0.35;
alter table public.empire_state drop constraint if exists empire_state_tax_rate_check;
alter table public.empire_state add constraint empire_state_tax_rate_check check (tax_rate >= 0.05 and tax_rate <= 0.35);
