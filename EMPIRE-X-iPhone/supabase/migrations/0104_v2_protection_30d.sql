-- 0104: حماية المبتدئين 30 يومًا (اختبارية). تسري على الدول المؤسَّسة بعد التطبيق فقط؛ الجاهزية (قصر 8 + قوة 10000 + FTUE) بلا تغيير.
insert into public.game_settings (key, value) values ('v2.protection_max_days','30')
on conflict (key) do update set value = excluded.value where public.game_settings.value = '14'::jsonb;
