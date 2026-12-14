-- 0129: مشاريع حضرية جديدة تُضاف إلى نظام المشاريع الوطنية القائم (v2_proj_defs/v2_proj_start) — بلا نظام مكرر.
-- تستهلك ذهبًا وحديدًا (وحجرًا) وتمنح أثرًا فعليًا عبر أهداف التأثير الموجودة: mod.prod_mult / mod.tax_mult / ind.stability / ind.prosperity / adj.inv.
begin;
insert into public.v2_proj_defs (id, ord, icon, name_ar, name_en, desc_ar, cost, hours, hq_min, fx) values
 ('roads',9,'🛣️','الطرق والجسور','Roads & bridges','شبكة نقل: +2% إنتاج و+2 استقرار','{"gold":45000,"stone":25000,"iron":6000}',24,4,'[{"t":"mod.prod_mult","v":0.02},{"t":"ind.stability","v":2}]'),
 ('powergrid',10,'⚡','شبكة الكهرباء','Power grid','كهرباء مستقرة: +2% إنتاج و+2 استقرار','{"gold":55000,"iron":12000}',30,5,'[{"t":"mod.prod_mult","v":0.02},{"t":"ind.stability","v":2}]'),
 ('watergrid',11,'💧','شبكة المياه','Water network','مياه نظيفة: +3 استقرار و+2 ازدهار','{"gold":40000,"stone":18000,"iron":4000}',24,4,'[{"t":"ind.stability","v":3},{"t":"ind.prosperity","v":2}]'),
 ('schools',12,'🏫','المدارس والجامعات','Schools & universities','تعليم: +6 ازدهار و+1% إنتاج','{"gold":50000,"stone":12000,"iron":3000}',30,5,'[{"t":"ind.prosperity","v":6},{"t":"mod.prod_mult","v":0.01}]'),
 ('hospitals',13,'🏥','المستشفيات','Hospitals','رعاية صحية: +4 استقرار و+2 ازدهار','{"gold":52000,"iron":5000}',30,5,'[{"t":"ind.stability","v":4},{"t":"ind.prosperity","v":2}]'),
 ('parks',14,'🌳','الحدائق والمرافق العامة','Parks & public facilities','رضا الناس: +3 استقرار','{"gold":30000,"stone":10000}',12,3,'[{"t":"ind.stability","v":3}]'),
 ('indzone',15,'🏭','المنطقة الصناعية','Industrial zone','تصنيع: +3% إنتاج','{"gold":70000,"iron":20000}',36,6,'[{"t":"mod.prod_mult","v":0.03}]'),
 ('malls',16,'🏬','المراكز التجارية','Shopping centers','تجارة: +3% ضرائب','{"gold":60000,"iron":8000}',30,6,'[{"t":"mod.tax_mult","v":0.03}]'),
 ('tourism',17,'🏖️','المرافق السياحية','Tourism facilities','سياحة: +2% ضرائب و+5 ازدهار','{"gold":80000,"stone":15000,"iron":6000}',36,7,'[{"t":"mod.tax_mult","v":0.02},{"t":"ind.prosperity","v":5}]'),
 ('steel',18,'🔩','مجمّع الصلب الثقيل','Heavy steel complex','مشروع ضخم يستهلك الحديد: +3% إنتاج و+2% ضرائب','{"gold":300000,"iron":250000,"stone":60000}',60,12,'[{"t":"mod.prod_mult","v":0.03},{"t":"mod.tax_mult","v":0.02}]'),
 ('metro',19,'🚇','مترو العاصمة','Capital metro','نقل جماعي: +2% إنتاج و+4 استقرار و+3 ازدهار','{"gold":400000,"iron":150000,"stone":80000}',72,14,'[{"t":"mod.prod_mult","v":0.02},{"t":"ind.stability","v":4},{"t":"ind.prosperity","v":3}]')
on conflict (id) do nothing;
commit;
