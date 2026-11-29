-- EMPIRE X — 0013: واجهات القراءة للوحة (المؤشرات، اللاعبون، السيرفرات) + الاقتصاد، المتجر والمالية، الدعم، التحليلات، الدول، حالة اللعبة.
-- إضافي وآمن للتكرار. لا بوابات دفع ولا معاملات وهمية. المؤشرات غير المتوفرة تُعاد null (لا تُعرض صفرًا).

-- ===== الدول (بيانات عامة منفصلة عن تقدم اللاعبين)
create table if not exists public.game_countries(code text primary key check (code ~ '^[a-z]{2}$'), name_ar text not null, name_en text not null default '', flag text not null default '',
  government text, population bigint, resources jsonb not null default '[]', sectors jsonb not null default '[]', companies jsonb not null default '[]', sports jsonb not null default '[]',
  indicators jsonb not null default '{}', national_days jsonb not null default '[]', perks jsonb not null default '[]', enabled boolean not null default true, updated_by uuid, updated_at timestamptz not null default now());
alter table public.game_countries enable row level security; revoke all on public.game_countries from anon, authenticated;
insert into public.game_countries(code,name_ar,flag) values
 ('is','آيسلندا','🇮🇸'),
 ('az','أذربيجان','🇦🇿'),
 ('tf','أراض فرنسية جنوبية وأنتارتيكية','🇹🇫'),
 ('am','أرمينيا','🇦🇲'),
 ('au','أستراليا','🇦🇺'),
 ('af','أفغانستان','🇦🇫'),
 ('al','ألبانيا','🇦🇱'),
 ('de','ألمانيا','🇩🇪'),
 ('ao','أنغولا','🇦🇴'),
 ('uz','أوزبكستان','🇺🇿'),
 ('ug','أوغندا','🇺🇬'),
 ('ua','أوكرانيا','🇺🇦'),
 ('ie','أيرلندا','🇮🇪'),
 ('et','إثيوبيا','🇪🇹'),
 ('er','إريتريا','🇪🇷'),
 ('es','إسبانيا','🇪🇸'),
 ('ee','إستونيا','🇪🇪'),
 ('il','إسرائيل','🇮🇱'),
 ('id','إندونيسيا','🇮🇩'),
 ('ir','إيران','🇮🇷'),
 ('it','إيطاليا','🇮🇹'),
 ('ar','الأرجنتين','🇦🇷'),
 ('jo','الأردن','🇯🇴'),
 ('uy','الأوروغواي','🇺🇾'),
 ('ec','الإكوادور','🇪🇨'),
 ('ae','الإمارات العربية المتحدة','🇦🇪'),
 ('br','البرازيل','🇧🇷'),
 ('pt','البرتغال','🇵🇹'),
 ('ba','البوسنة والهرسك','🇧🇦'),
 ('me','الجبل الأسود','🇲🇪'),
 ('dz','الجزائر','🇩🇿'),
 ('dk','الدنمارك','🇩🇰'),
 ('sa','السعودية','🇸🇦'),
 ('sv','السلفادور','🇸🇻'),
 ('sn','السنغال','🇸🇳'),
 ('sd','السودان','🇸🇩'),
 ('se','السويد','🇸🇪'),
 ('eh','الصحراء الغربية','🇪🇭'),
 ('so','الصومال','🇸🇴'),
 ('cn','الصين','🇨🇳'),
 ('iq','العراق','🇮🇶'),
 ('ga','الغابون','🇬🇦'),
 ('ph','الفلبين','🇵🇭'),
 ('cm','الكاميرون','🇨🇲'),
 ('kw','الكويت','🇰🇼'),
 ('hu','المجر','🇭🇺'),
 ('ma','المغرب','🇲🇦'),
 ('mx','المكسيك','🇲🇽'),
 ('gb','المملكة المتحدة','🇬🇧'),
 ('no','النرويج','🇳🇴'),
 ('at','النمسا','🇦🇹'),
 ('ne','النيجر','🇳🇪'),
 ('in','الهند','🇮🇳'),
 ('us','الولايات المتحدة','🇺🇸'),
 ('jp','اليابان','🇯🇵'),
 ('ye','اليمن','🇾🇪'),
 ('gr','اليونان','🇬🇷'),
 ('pg','بابوا غينيا الجديدة','🇵🇬'),
 ('py','باراغواي','🇵🇾'),
 ('pk','باكستان','🇵🇰'),
 ('bs','باهاماس','🇧🇸'),
 ('bn','بروناي','🇧🇳'),
 ('be','بلجيكا','🇧🇪'),
 ('bg','بلغاريا','🇧🇬'),
 ('bz','بليز','🇧🇿'),
 ('bd','بنغلاديش','🇧🇩'),
 ('pa','بنما','🇵🇦'),
 ('bj','بنين','🇧🇯'),
 ('bt','بوتان','🇧🇹'),
 ('bw','بوتسوانا','🇧🇼'),
 ('pr','بورتوريكو','🇵🇷'),
 ('bf','بوركينا فاسو','🇧🇫'),
 ('mm','بورما','🇲🇲'),
 ('bi','بوروندي','🇧🇮'),
 ('pl','بولندا','🇵🇱'),
 ('bo','بوليفيا','🇧🇴'),
 ('pe','بيرو','🇵🇪'),
 ('tz','تانزانيا','🇹🇿'),
 ('th','تايلاند','🇹🇭'),
 ('tw','تايوان','🇹🇼'),
 ('tm','تركمانستان','🇹🇲'),
 ('tr','تركيا','🇹🇷'),
 ('tt','ترينيداد وتوباغو','🇹🇹'),
 ('td','تشاد','🇹🇩'),
 ('cl','تشيلي','🇨🇱'),
 ('tg','توغو','🇹🇬'),
 ('tn','تونس','🇹🇳'),
 ('tl','تيمور الشرقية','🇹🇱'),
 ('jm','جامايكا','🇯🇲'),
 ('gl','جرينلاند','🇬🇱'),
 ('sb','جزر سليمان','🇸🇧'),
 ('fk','جزر فوكلاند','🇫🇰'),
 ('cf','جمهورية أفريقيا الوسطى','🇨🇫'),
 ('cz','جمهورية التشيك','🇨🇿'),
 ('do','جمهورية الدومينيكان','🇩🇴'),
 ('cg','جمهورية الكونغو','🇨🇬'),
 ('cd','جمهورية الكونغو الديمقراطية','🇨🇩'),
 ('za','جنوب أفريقيا','🇿🇦'),
 ('ss','جنوب السودان','🇸🇸'),
 ('ge','جورجيا','🇬🇪'),
 ('dj','جيبوتي','🇩🇯'),
 ('rw','رواندا','🇷🇼'),
 ('ru','روسيا','🇷🇺'),
 ('by','روسيا البيضاء','🇧🇾'),
 ('ro','رومانيا','🇷🇴'),
 ('zm','زامبيا','🇿🇲'),
 ('zw','زيمبابوي','🇿🇼'),
 ('ci','ساحل العاج','🇨🇮'),
 ('lk','سريلانكا','🇱🇰'),
 ('sk','سلوفاكيا','🇸🇰'),
 ('si','سلوفينيا','🇸🇮'),
 ('sz','سوازيلاند','🇸🇿'),
 ('sy','سوريا','🇸🇾'),
 ('sr','سورينام','🇸🇷'),
 ('ch','سويسرا','🇨🇭'),
 ('sl','سيراليون','🇸🇱'),
 ('rs','صربيا','🇷🇸'),
 ('tj','طاجيكستان','🇹🇯'),
 ('om','عمان','🇴🇲'),
 ('gm','غامبيا','🇬🇲'),
 ('gh','غانا','🇬🇭'),
 ('gt','غواتيمالا','🇬🇹'),
 ('gy','غيانا','🇬🇾'),
 ('gn','غينيا','🇬🇳'),
 ('gq','غينيا الاستوائية','🇬🇶'),
 ('gw','غينيا بيساو','🇬🇼'),
 ('vu','فانواتو','🇻🇺'),
 ('fr','فرنسا','🇫🇷'),
 ('ps','فلسطين','🇵🇸'),
 ('ve','فنزويلا','🇻🇪'),
 ('fi','فنلندا','🇫🇮'),
 ('vn','فيتنام','🇻🇳'),
 ('fj','فيجي','🇫🇯'),
 ('cy','قبرص','🇨🇾'),
 ('qa','قطر','🇶🇦'),
 ('kg','قيرغيزستان','🇰🇬'),
 ('kz','كازاخستان','🇰🇿'),
 ('nc','كاليدونيا الجديدة','🇳🇨'),
 ('hr','كرواتيا','🇭🇷'),
 ('kh','كمبوديا','🇰🇭'),
 ('ca','كندا','🇨🇦'),
 ('cu','كوبا','🇨🇺'),
 ('kr','كوريا الجنوبية','🇰🇷'),
 ('kp','كوريا الشمالية','🇰🇵'),
 ('cr','كوستاريكا','🇨🇷'),
 ('xk','كوسوفو','🇽🇰'),
 ('co','كولومبيا','🇨🇴'),
 ('ke','كينيا','🇰🇪'),
 ('lv','لاتفيا','🇱🇻'),
 ('la','لاوس','🇱🇦'),
 ('lb','لبنان','🇱🇧'),
 ('lu','لوكسمبورغ','🇱🇺'),
 ('ly','ليبيا','🇱🇾'),
 ('lr','ليبيريا','🇱🇷'),
 ('lt','ليتوانيا','🇱🇹'),
 ('ls','ليسوتو','🇱🇸'),
 ('mw','مالاوي','🇲🇼'),
 ('ml','مالي','🇲🇱'),
 ('my','ماليزيا','🇲🇾'),
 ('mg','مدغشقر','🇲🇬'),
 ('eg','مصر','🇪🇬'),
 ('mk','مقدونيا الشمالية','🇲🇰'),
 ('mn','منغوليا','🇲🇳'),
 ('mr','موريتانيا','🇲🇷'),
 ('mz','موزمبيق','🇲🇿'),
 ('md','مولدوفا','🇲🇩'),
 ('na','ناميبيا','🇳🇦'),
 ('np','نيبال','🇳🇵'),
 ('ng','نيجيريا','🇳🇬'),
 ('ni','نيكاراغوا','🇳🇮'),
 ('nz','نيوزيلندا','🇳🇿'),
 ('ht','هايتي','🇭🇹'),
 ('hn','هندوراس','🇭🇳'),
 ('nl','هولندا','🇳🇱')
on conflict (code) do nothing;

-- ===== حالة اللعبة والخصائص
create table if not exists public.game_flags(key text primary key, value jsonb not null, note text, updated_by uuid, updated_at timestamptz not null default now());
insert into public.game_flags(key,value,note) values ('maintenance_mode','false','وضع الصيانة لكل اللاعبين (المسؤولون يستمرون)'),('registration_open','true','التسجيل والانضمام للاعبين الجدد'),
 ('min_client_version','"0"','أقل إصدار مسموح للعبة'),('update_message','""','رسالة التحديث'),('global_banner','""','تنبيه عام أعلى اللعبة'),
 ('feature_events','true','عرض الأحداث الحية'),('feature_missions','true','عرض المهام'),('feature_rewards','true','الجوائز والأكواد'),('feature_tickets','true','تذاكر الدعم داخل اللعبة')
on conflict (key) do nothing;
alter table public.game_flags enable row level security; revoke all on public.game_flags from anon, authenticated;
insert into public.game_settings(key,value) values ('last_backup_at','null') on conflict (key) do nothing;

-- ===== الاقتصاد
create table if not exists public.econ_snapshots(day date not null, server_id uuid not null, totals jsonb not null, players int not null, primary key(day,server_id));
create table if not exists public.econ_setting_bounds(key text primary key, min numeric not null, max numeric not null, label_ar text not null, impact_ar text not null);
insert into public.econ_setting_bounds(key,min,max,label_ar,impact_ar) values
 ('res_max_hourly',10000,200000,'أقصى زيادة موارد في الساعة','يرفع/يخفض السقف الذي يقبله الخادم لنمو الموارد'),
 ('res_burst',10000,300000,'دفعة استثنائية في الساعة','هامش إضافي للأحداث والمكافآت داخل اللعبة'),
 ('stock_daily_vol',10000,5000000,'حد الشراء اليومي في البورصة','يحد من المراجحة؛ البيع لا يُقيد'),
 ('stock_max_hold',100,100000,'أقصى حيازة لكل سهم','يمنع الاحتكار'),('stock_max_qty',10,10000,'أقصى كمية في العملية','يحد حجم الصفقة الواحدة'),
 ('stock_slip',0.005,0.1,'تحمل تغير السعر','نسبة تغير السعر المسموحة بين العرض والتنفيذ'),('stock_halt',0.1,0.5,'إيقاف التداول عند تغير','يوقف السهم مؤقتًا عند تغير سريع'),
 ('gift_cap_daily',0,100000,'حد الهدايا بين اللاعبين يوميًا','يحد تحويل الموارد بين الحسابات'),('reward_max_each',1000,1000000,'أقصى مورد في جائزة','حد الأمان لحملات الجوائز'),
 ('reward_max_diamonds',0,100000,'أقصى ألماس في جائزة','حد الأمان لحملات الجوائز'),('event_res_max',0,500000,'أقصى أثر موارد لحدث','حد آثار الأحداث'),('event_stock_pct_max',1,30,'أقصى أثر حدث على سهم %','حد تأثير الأحداث على الأسعار')
on conflict (key) do update set min=excluded.min,max=excluded.max,label_ar=excluded.label_ar,impact_ar=excluded.impact_ar;
alter table public.econ_snapshots enable row level security; alter table public.econ_setting_bounds enable row level security; revoke all on public.econ_snapshots, public.econ_setting_bounds from anon, authenticated;

create or replace function public._econ_totals(p_server uuid) returns jsonb language sql stable security definer set search_path=public, pg_temp as $$
  select jsonb_build_object('gold',coalesce(sum((sp.state->'res'->>'gold')::numeric) filter (where sp.state->'res'->>'gold' ~ '^-?[0-9.]+$'),0),
    'food',coalesce(sum((sp.state->'res'->>'food')::numeric) filter (where sp.state->'res'->>'food' ~ '^-?[0-9.]+$'),0),
    'oil',coalesce(sum((sp.state->'res'->>'oil')::numeric) filter (where sp.state->'res'->>'oil' ~ '^-?[0-9.]+$'),0),
    'iron',coalesce(sum((sp.state->'res'->>'iron')::numeric) filter (where sp.state->'res'->>'iron' ~ '^-?[0-9.]+$'),0),
    'diamonds',coalesce(sum(sp.diamonds),0),'players',count(*)) from public.server_players sp where sp.server_id=p_server $$;
create or replace function public.admin_economy() returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare s record; d date:=(now() at time zone 'utc')::date;
begin perform public._admin_require('economy.view');
  for s in select id from public.servers loop
    insert into public.econ_snapshots(day,server_id,totals,players) select d,s.id,t,(t->>'players')::int from public._econ_totals(s.id) t on conflict do nothing; end loop;
  return jsonb_build_object(
   'servers',(select coalesce(jsonb_agg(jsonb_build_object('id',sv.id,'name',sv.name,'totals',public._econ_totals(sv.id),
       'week_ago',(select totals from public.econ_snapshots e where e.server_id=sv.id and e.day<=d-7 order by day desc limit 1),
       'first_snapshot',(select min(day) from public.econ_snapshots e where e.server_id=sv.id))),'[]') from public.servers sv),
   'ledger_24h',(select coalesce(jsonb_object_agg(kind,c),'{}') from (select kind,count(*) c from public.econ_ledger where created_at>now()-interval '1 day' group by kind) q),
   'ledger_7d',(select coalesce(jsonb_object_agg(kind,c),'{}') from (select kind,count(*) c from public.econ_ledger where created_at>now()-interval '7 days' group by kind) q),
   'top_stocks_7d',(select coalesce(jsonb_agg(q order by q.n desc),'[]') from (select detail->>'sym' sym,count(*) n,sum(coalesce((detail->>'amount')::numeric,0)) volume from public.econ_ledger where kind in ('stock_buy','stock_sell') and created_at>now()-interval '7 days' group by 1 order by 2 desc limit 10) q),
   'prices',(select coalesce(jsonb_agg(jsonb_build_object('server',ss.server_id,'sym',ss.sym,'kind',c.kind,'perf',ss.perf,'net_shares',ss.net_shares,'price',round(c.base*ss.perf,2))),'[]') from public.stock_state ss join public.stock_catalog c using(sym)),
   'granted_7d',(select coalesce(jsonb_object_agg(kind,tot),'{}') from (select kind,jsonb_object_agg(k,v) tot from (select l.kind,k,sum(v::numeric) v from public.econ_ledger l,jsonb_each_text(coalesce(l.result->'applied',l.result)-'items'-'version') e(k,v)
       where l.kind in ('reward','mission','event','admin_gift','admin_adjust') and l.created_at>now()-interval '7 days' and v ~ '^-?[0-9.]+$' group by 1,2) z group by kind) q),
   'suspicious',jsonb_build_object('flagged',(select count(*) from public.server_players where flagged),'save_rejected_24h',(select count(*) from public.audit_log where action='save_rejected' and created_at>now()-interval '1 day'),
      'near_daily_cap',(select coalesce(jsonb_agg(q),'[]') from (select user_id,sum((detail->>'amount')::numeric) vol from public.econ_ledger where kind='stock_buy' and created_at>now()-interval '1 day' group by 1 having sum((detail->>'amount')::numeric)>0.8*public.setting('stock_daily_vol') limit 20) q)),
   'event_effects',(select coalesce(jsonb_agg(jsonb_build_object('event',e.id,'title',e.title_ar,'effects',e.effects,'applied',(select count(*) from public.live_event_applied a where a.event_id=e.id))),'[]') from public.live_events e where exists(select 1 from jsonb_array_elements(e.effects) z where z->>'type'='stock')),
   'settings',(select jsonb_agg(jsonb_build_object('key',b.key,'value',(select value from public.game_settings g where g.key=b.key),'min',b.min,'max',b.max,'label',b.label_ar,'impact',b.impact_ar) order by b.key) from public.econ_setting_bounds b),
   'enforcement',jsonb_build_object('econ_enforce_shares',(select value from public.game_settings where key='econ_enforce_shares'),'editable',false));
end $$;
create or replace function public.admin_econ_preview(p_key text,p_value numeric) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare b public.econ_setting_bounds; cur numeric;
begin perform public._admin_require('economy.view');
  select * into b from public.econ_setting_bounds where key=p_key; if not found then return jsonb_build_object('error','UNKNOWN_SETTING'); end if;
  cur:=public.setting(p_key);
  return jsonb_build_object('key',p_key,'current',cur,'new',p_value,'change_pct',case when cur<>0 then round(100*(p_value-cur)/cur,1) end,'in_range',p_value between b.min and b.max,'min',b.min,'max',b.max,'impact',b.impact_ar); end $$;
create or replace function public.admin_econ_set(p_key text,p_value numeric,p_reason text) returns void language plpgsql security definer set search_path=public, pg_temp as $$
declare b public.econ_setting_bounds; rs text:=public._admin_reason(p_reason); old jsonb;
begin perform public._admin_require('economy.settings'); perform public._admin_rate('econ_set',30);
  if p_key='econ_enforce_shares' then raise exception 'REQUIRES_SEPARATE_APPROVAL'; end if;
  select * into b from public.econ_setting_bounds where key=p_key; if not found then raise exception 'UNKNOWN_SETTING'; end if;
  if p_value is null or p_value<b.min or p_value>b.max then raise exception 'OUT_OF_RANGE'; end if;
  select value into old from public.game_settings where key=p_key;
  insert into public.game_settings(key,value) values(p_key,to_jsonb(p_value)) on conflict(key) do update set value=excluded.value;
  perform public._admin_audit('economy.setting','setting',p_key,jsonb_build_object('value',old),jsonb_build_object('value',p_value),rs); end $$;

-- ===== المتجر والمالية (إدارة الكتالوج والسجلات فقط؛ لا بوابة دفع)
create table if not exists public.store_products(id text primary key check (id ~ '^[a-z0-9_-]{2,40}$'), name_ar text not null, name_en text not null default '',
  kind text not null check (kind in ('diamonds','bundle','welcome','seasonal','offer')), price_sar numeric not null check (price_sar>=0 and price_sar<=10000), diamonds int not null default 0 check (diamonds between 0 and 1000000),
  bundle jsonb not null default '{}', discount_pct int not null default 0 check (discount_pct between 0 and 90), starts_at timestamptz, ends_at timestamptz, active boolean not null default false, sort int not null default 0,
  updated_by uuid, updated_at timestamptz not null default now());
create table if not exists public.store_promos(id uuid primary key default gen_random_uuid(), code_hash text not null unique, hint text, pct int not null check (pct between 1 and 90), max_uses int not null default 100, uses int not null default 0,
  expires_at timestamptz, active boolean not null default true, created_by uuid, created_at timestamptz not null default now());
create table if not exists public.refund_requests(id bigserial primary key, purchase_id uuid not null references public.purchases(id), user_id uuid not null, reason text not null, status text not null default 'requested' check (status in ('requested','approved','rejected')),
  handled_by uuid, handled_at timestamptz, note text, created_at timestamptz not null default now(), unique(purchase_id));
alter table public.store_products enable row level security; alter table public.store_promos enable row level security; alter table public.refund_requests enable row level security;
revoke all on public.store_products, public.store_promos, public.refund_requests from anon, authenticated;
create or replace function public.admin_store() returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
begin perform public._admin_require('store.view');
  return jsonb_build_object('products',(select coalesce(jsonb_agg(to_jsonb(p) order by sort,id),'[]') from public.store_products p),
    'promos',(select coalesce(jsonb_agg(jsonb_build_object('id',id,'hint',hint,'pct',pct,'max_uses',max_uses,'uses',uses,'expires_at',expires_at,'active',active) order by created_at desc),'[]') from public.store_promos)); end $$;
create or replace function public.admin_store_save(p jsonb,p_reason text default null) returns text language plpgsql security definer set search_path=public, pg_temp as $$
declare old public.store_products; b jsonb:='{}';
begin perform public._admin_require('store.edit');
  if p->>'id' !~ '^[a-z0-9_-]{2,40}$' or char_length(btrim(coalesce(p->>'name_ar',''))) not between 2 and 80 then raise exception 'BAD_VALUE'; end if;
  if p ? 'bundle' and p->'bundle'<>'{}'::jsonb then b:=public._validate_bundle(p->'bundle',false); end if;
  if coalesce((p->>'active')::boolean,false) and not public.admin_has('store.publish') then raise exception 'FORBIDDEN:store.publish'; end if;
  select * into old from public.store_products where id=p->>'id';
  insert into public.store_products(id,name_ar,name_en,kind,price_sar,diamonds,bundle,discount_pct,starts_at,ends_at,active,sort,updated_by)
  values(p->>'id',btrim(p->>'name_ar'),coalesce(p->>'name_en',''),coalesce(p->>'kind','diamonds'),(p->>'price_sar')::numeric,coalesce((p->>'diamonds')::int,0),b,coalesce((p->>'discount_pct')::int,0),
    (p->>'starts_at')::timestamptz,(p->>'ends_at')::timestamptz,coalesce((p->>'active')::boolean,false),coalesce((p->>'sort')::int,0),auth.uid())
  on conflict(id) do update set name_ar=excluded.name_ar,name_en=excluded.name_en,kind=excluded.kind,price_sar=excluded.price_sar,diamonds=excluded.diamonds,bundle=excluded.bundle,discount_pct=excluded.discount_pct,
    starts_at=excluded.starts_at,ends_at=excluded.ends_at,active=excluded.active,sort=excluded.sort,updated_by=auth.uid(),updated_at=now();
  perform public._admin_audit(case when old.id is null then 'store.create' else 'store.edit' end,'product',p->>'id',to_jsonb(old),p,p_reason); return p->>'id'; end $$;
create or replace function public.admin_store_promo(p_code text,p_pct int,p_max int,p_expires timestamptz) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare c text:=upper(btrim(coalesce(p_code,''))); i uuid;
begin perform public._admin_require('store.publish');
  if c='' then c:=upper(substr(replace(gen_random_uuid()::text,'-',''),1,10)); end if; if c !~ '^[A-Z0-9-]{6,32}$' then raise exception 'BAD_CODE'; end if;
  insert into public.store_promos(code_hash,hint,pct,max_uses,expires_at,created_by) values(encode(sha256(convert_to(c,'UTF8')),'hex'),left(c,3)||'…',p_pct,p_max,p_expires,auth.uid()) returning id into i;
  perform public._admin_audit('store.promo','promo',i::text,null,jsonb_build_object('pct',p_pct,'max',p_max,'hint',left(c,3)||'…'),null); return jsonb_build_object('id',i,'code',c);
exception when unique_violation then raise exception 'CODE_EXISTS'; end $$;
create or replace function public.admin_finance(p_days int default 30) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare since timestamptz:=now()-make_interval(days=>least(greatest(p_days,1),365));
begin perform public._admin_require('finance.view');
  return jsonb_build_object('days',p_days,
   'totals',(select jsonb_build_object('revenue',coalesce(sum(amount_sar) filter (where status='paid'),0),'paid',count(*) filter (where status='paid'),'failed',count(*) filter (where status<>'paid'),'payers',count(distinct user_id) filter (where status='paid')) from public.purchases where created_at>=since),
   'prev_revenue',(select coalesce(sum(amount_sar),0) from public.purchases where status='paid' and created_at>=since-(now()-since) and created_at<since),
   'by_day',(select coalesce(jsonb_agg(q order by q.d),'[]') from (select (created_at at time zone 'utc')::date d,sum(amount_sar) filter (where status='paid') revenue,count(*) n from public.purchases where created_at>=since group by 1) q),
   'by_product',(select coalesce(jsonb_agg(q order by q.revenue desc nulls last),'[]') from (select product_id,sum(amount_sar) filter (where status='paid') revenue,count(*) n from public.purchases where created_at>=since group by 1) q),
   'by_server',(select coalesce(jsonb_agg(q),'[]') from (select p.server_id,s.name,sum(p.amount_sar) filter (where p.status='paid') revenue,count(*) n from public.purchases p left join public.servers s on s.id=p.server_id where p.created_at>=since group by 1,2) q),
   'recent',(select coalesce(jsonb_agg(q),'[]') from (select p.id,p.created_at,p.user_id,pr.display_name,p.product_id,p.amount_sar,p.diamonds,p.provider,p.status from public.purchases p left join public.profiles pr on pr.id=p.user_id order by p.created_at desc limit 100) q),
   'refunds',(select coalesce(jsonb_agg(to_jsonb(r) order by r.created_at desc),'[]') from public.refund_requests r)); end $$;
create or replace function public.admin_refund_decide(p_id bigint,p_approve boolean,p_note text) returns void language plpgsql security definer set search_path=public, pg_temp as $$
declare r public.refund_requests; rs text:=public._admin_reason(p_note);
begin perform public._admin_require('finance.refunds');
  select * into r from public.refund_requests where id=p_id for update; if not found then raise exception 'NOT_FOUND'; end if; if r.status<>'requested' then raise exception 'ALREADY_DECIDED'; end if;
  update public.refund_requests set status=case when p_approve then 'approved' else 'rejected' end,handled_by=auth.uid(),handled_at=now(),note=rs where id=p_id;
  perform public._admin_audit('finance.refund','refund',p_id::text,jsonb_build_object('status',r.status),jsonb_build_object('status',case when p_approve then 'approved' else 'rejected' end,'note','القرار يُسجَّل فقط؛ الاسترداد الفعلي يتم عبر مزود الدفع'),rs); end $$;

-- ===== الدعم الفني
create table if not exists public.tickets(id bigserial primary key, ref text unique, user_id uuid not null, server_id uuid, category text not null check (category in ('complaint','report','bug','account','purchase','cheat','chat')),
  subject text not null, status text not null default 'open' check (status in ('open','pending','resolved','closed')), priority text not null default 'normal' check (priority in ('low','normal','high','urgent')),
  assignee uuid, created_at timestamptz not null default now(), updated_at timestamptz not null default now(), first_response_at timestamptz, resolved_at timestamptz);
create table if not exists public.ticket_messages(id bigserial primary key, ticket_id bigint not null references public.tickets(id) on delete cascade, author uuid not null, staff boolean not null default false, internal boolean not null default false, body text not null, created_at timestamptz not null default now());
alter table public.tickets enable row level security; alter table public.ticket_messages enable row level security; revoke all on public.tickets, public.ticket_messages from anon, authenticated;
create or replace function public.player_ticket_create(p_category text,p_subject text,p_body text,p_server uuid default null) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare i bigint; rf text;
begin if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  if (select count(*) from public.tickets where user_id=auth.uid() and created_at>now()-interval '1 day')>=5 then raise exception 'RATE_LIMIT'; end if;
  if p_category not in ('complaint','report','bug','account','purchase','cheat','chat') then raise exception 'BAD_VALUE'; end if;
  if char_length(btrim(coalesce(p_subject,''))) not between 3 and 120 or char_length(btrim(coalesce(p_body,''))) not between 5 and 4000 then raise exception 'BAD_TEXT'; end if;
  insert into public.tickets(user_id,server_id,category,subject) values(auth.uid(),p_server,p_category,btrim(p_subject)) returning id into i;
  rf:='EX-T-'||lpad(i::text,6,'0'); update public.tickets set ref=rf where id=i;
  insert into public.ticket_messages(ticket_id,author,body) values(i,auth.uid(),btrim(p_body));
  return jsonb_build_object('id',i,'ref',rf); end $$;
create or replace function public.player_tickets() returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
begin if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id',t.id,'ref',t.ref,'category',t.category,'subject',t.subject,'status',t.status,'updated_at',t.updated_at,
    'messages',(select coalesce(jsonb_agg(jsonb_build_object('staff',m.staff,'body',m.body,'at',m.created_at) order by m.id),'[]') from public.ticket_messages m where m.ticket_id=t.id and not m.internal)) order by t.updated_at desc),'[]')
    from public.tickets t where t.user_id=auth.uid()); end $$;
create or replace function public.player_ticket_reply(p_ticket bigint,p_body text) returns void language plpgsql security definer set search_path=public, pg_temp as $$
begin if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  if not exists(select 1 from public.tickets where id=p_ticket and user_id=auth.uid() and status<>'closed') then raise exception 'NOT_FOUND'; end if;
  if char_length(btrim(coalesce(p_body,''))) not between 1 and 4000 then raise exception 'BAD_TEXT'; end if;
  insert into public.ticket_messages(ticket_id,author,body) values(p_ticket,auth.uid(),btrim(p_body)); update public.tickets set updated_at=now(),status=case when status='resolved' then 'open' else status end where id=p_ticket; end $$;
create or replace function public.admin_tickets(p_status text default null,p_assignee uuid default null,p_limit int default 200) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
begin perform public._admin_require('support.view');
  return jsonb_build_object('tickets',(select coalesce(jsonb_agg(jsonb_build_object('id',t.id,'ref',t.ref,'user_id',t.user_id,'player',p.display_name,'public_id',p.public_id,'category',t.category,'subject',t.subject,'status',t.status,'priority',t.priority,
      'assignee',t.assignee,'assignee_name',(select display_name from public.profiles where id=t.assignee),'created_at',t.created_at,'updated_at',t.updated_at,'first_response_at',t.first_response_at,
      'messages',(select coalesce(jsonb_agg(jsonb_build_object('id',m.id,'staff',m.staff,'internal',m.internal,'body',m.body,'at',m.created_at,'author',(select display_name from public.profiles where id=m.author)) order by m.id),'[]') from public.ticket_messages m where m.ticket_id=t.id))
      order by case t.priority when 'urgent' then 0 when 'high' then 1 when 'normal' then 2 else 3 end,t.updated_at desc),'[]')
     from (select * from public.tickets where (p_status is null or status=p_status) and (p_assignee is null or assignee=p_assignee) order by updated_at desc limit least(greatest(p_limit,1),500)) t left join public.profiles p on p.id=t.user_id),
   'report',jsonb_build_object('open',(select count(*) from public.tickets where status in ('open','pending')),'resolved_7d',(select count(*) from public.tickets where resolved_at>now()-interval '7 days'),
     'avg_first_response_min',(select round(avg(extract(epoch from first_response_at-created_at)/60)) from public.tickets where first_response_at is not null and created_at>now()-interval '30 days'),
     'by_agent',(select coalesce(jsonb_agg(q),'[]') from (select m.author,p.display_name,count(*) replies from public.ticket_messages m left join public.profiles p on p.id=m.author where m.staff and m.created_at>now()-interval '30 days' group by 1,2) q)),
   'chat_reports_open',(select count(*) from public.reports where status='open')); end $$;
create or replace function public.admin_ticket_reply(p_ticket bigint,p_body text,p_internal boolean default false) returns void language plpgsql security definer set search_path=public, pg_temp as $$
declare t public.tickets;
begin perform public._admin_require('support.reply');
  select * into t from public.tickets where id=p_ticket for update; if not found then raise exception 'NOT_FOUND'; end if;
  if char_length(btrim(coalesce(p_body,''))) not between 1 and 4000 then raise exception 'BAD_TEXT'; end if;
  insert into public.ticket_messages(ticket_id,author,staff,internal,body) values(p_ticket,auth.uid(),true,coalesce(p_internal,false),btrim(p_body));
  update public.tickets set updated_at=now(),first_response_at=case when not coalesce(p_internal,false) then coalesce(first_response_at,now()) else first_response_at end,status=case when not coalesce(p_internal,false) and status='open' then 'pending' else status end where id=p_ticket;
  if not coalesce(p_internal,false) then perform public._notify('player',t.user_id,t.server_id,null,null,'message','💬 رد على تذكرتك '||t.ref,left(btrim(p_body),300),null,null,'ticket',p_ticket::text); end if;
  perform public._admin_audit('support.reply','ticket',p_ticket::text,null,jsonb_build_object('internal',coalesce(p_internal,false)),null); end $$;
create or replace function public.admin_ticket_update(p_ticket bigint,p_status text,p_priority text,p_assignee uuid,p_reason text default null) returns void language plpgsql security definer set search_path=public, pg_temp as $$
declare t public.tickets;
begin perform public._admin_require('support.reply');
  select * into t from public.tickets where id=p_ticket for update; if not found then raise exception 'NOT_FOUND'; end if;
  if p_assignee is distinct from t.assignee then perform public._admin_require('support.assign'); if p_assignee is not null and not exists(select 1 from public.admin_members where user_id=p_assignee and active) then raise exception 'BAD_ASSIGNEE'; end if; end if;
  if p_status in ('closed') then perform public._admin_require('support.manage'); else perform public._admin_require('support.reply'); end if;
  if p_status is not null and p_status not in ('open','pending','resolved','closed') or p_priority is not null and p_priority not in ('low','normal','high','urgent') then raise exception 'BAD_VALUE'; end if;
  update public.tickets set status=coalesce(p_status,status),priority=coalesce(p_priority,priority),assignee=case when p_assignee is distinct from t.assignee then p_assignee else assignee end,
    resolved_at=case when p_status in ('resolved','closed') then coalesce(resolved_at,now()) else resolved_at end,updated_at=now() where id=p_ticket;
  perform public._admin_audit('support.update','ticket',p_ticket::text,jsonb_build_object('status',t.status,'priority',t.priority,'assignee',t.assignee),jsonb_build_object('status',coalesce(p_status,t.status),'priority',coalesce(p_priority,t.priority),'assignee',p_assignee),p_reason); end $$;

-- ===== الدول
create or replace function public.admin_countries() returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
begin perform public._admin_require('countries.view');
  return (select coalesce(jsonb_agg(to_jsonb(c)||jsonb_build_object('taken',(select coalesce(jsonb_agg(jsonb_build_object('server',sp.server_id,'player',p.display_name)),'[]') from public.server_players sp left join public.profiles p on p.id=sp.user_id where sp.country_id=c.code)) order by c.name_ar),'[]') from public.game_countries c); end $$;
create or replace function public.admin_country_save(p_code text,p jsonb,p_reason text default null) returns void language plpgsql security definer set search_path=public, pg_temp as $$
declare old public.game_countries; k text;
begin perform public._admin_require('countries.edit');
  select * into old from public.game_countries where code=p_code for update; if not found then raise exception 'NOT_FOUND'; end if;
  for k in select jsonb_object_keys(p) loop if k not in ('name_ar','name_en','government','population','resources','sectors','companies','sports','indicators','national_days','perks','enabled') then raise exception 'UNKNOWN_KEY:%',k; end if; end loop;
  if p ? 'population' and ((p->>'population')::numeric<0 or (p->>'population')::numeric>3e9) then raise exception 'OUT_OF_RANGE'; end if;
  if pg_column_size(p)>20000 then raise exception 'TOO_LARGE'; end if;
  update public.game_countries set name_ar=coalesce(nullif(btrim(p->>'name_ar'),''),name_ar),name_en=coalesce(p->>'name_en',name_en),government=coalesce(p->>'government',government),population=coalesce((p->>'population')::bigint,population),
    resources=coalesce(p->'resources',resources),sectors=coalesce(p->'sectors',sectors),companies=coalesce(p->'companies',companies),sports=coalesce(p->'sports',sports),indicators=coalesce(p->'indicators',indicators),
    national_days=coalesce(p->'national_days',national_days),perks=coalesce(p->'perks',perks),enabled=coalesce((p->>'enabled')::boolean,enabled),updated_by=auth.uid(),updated_at=now() where code=p_code;
  perform public._admin_audit('country.edit','country',p_code,to_jsonb(old),p,p_reason); end $$;

-- ===== حالة اللعبة
create or replace function public.game_status() returns jsonb language sql stable security definer set search_path=public, pg_temp as $$
  select coalesce(jsonb_object_agg(key,value),'{}') from public.game_flags where key in ('maintenance_mode','registration_open','min_client_version','update_message','global_banner','feature_events','feature_missions','feature_rewards','feature_tickets') $$;
create or replace function public.admin_game_state() returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
begin perform public._admin_require('game.view'); perform public._apply_server_schedule();
  return jsonb_build_object('flags',(select jsonb_agg(jsonb_build_object('key',key,'value',value,'note',note,'updated_at',updated_at,'by',(select display_name from public.profiles where id=updated_by)) order by key) from public.game_flags),
   'servers',(select jsonb_agg(jsonb_build_object('id',id,'name',name,'status',status,'opens_at',opens_at) order by created_at) from public.servers),
   'errors_24h',(select count(*) from public.error_log where created_at>now()-interval '1 day'),
   'recent_errors',(select coalesce(jsonb_agg(q),'[]') from (select id,created_at,user_id,left(message,200) message from public.error_log order by id desc limit 20) q),
   'save_rejected_24h',(select count(*) from public.audit_log where action='save_rejected' and created_at>now()-interval '1 day'),
   'stock_halts',(select count(*) from public.stock_state ss where public.stock_halted(ss.server_id,ss.sym)),
   'db',jsonb_build_object('size_mb',round(pg_database_size(current_database())/1048576.0,1),'connections',(select count(*) from pg_stat_activity where datname=current_database()),'version',current_setting('server_version'),'now',now()),
   'last_backup',(select value from public.game_settings where key='last_backup_at')); end $$;
create or replace function public.admin_set_flag(p_key text,p_value jsonb,p_reason text) returns void language plpgsql security definer set search_path=public, pg_temp as $$
declare old jsonb; rs text:=public._admin_reason(p_reason);
begin if p_key in ('maintenance_mode','registration_open') then perform public._admin_require('game.maintenance'); else perform public._admin_require('game.flags'); end if;
  select value into old from public.game_flags where key=p_key; if not found then raise exception 'UNKNOWN_FLAG'; end if;
  if jsonb_typeof(old) is distinct from jsonb_typeof(p_value) then raise exception 'BAD_VALUE'; end if;
  if jsonb_typeof(p_value)='string' and char_length(p_value#>>'{}')>300 then raise exception 'BAD_VALUE'; end if;
  update public.game_flags set value=p_value,updated_by=auth.uid(),updated_at=now() where key=p_key;
  perform public._admin_audit('game.flag','flag',p_key,jsonb_build_object('value',old),jsonb_build_object('value',p_value),rs); end $$;

-- ===== لوحة المؤشرات
create or replace function public._tracking_since() returns date language sql stable security definer set search_path=public, pg_temp as $$ select min(day) from public.player_activity $$;
create or replace function public.admin_dashboard(p_days int default 30) returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
declare d int:=least(greatest(coalesce(p_days,30),1),365); since timestamptz:=now()-make_interval(days=>d); prev timestamptz:=since-make_interval(days=>d); ts date;
begin perform public._admin_require('dashboard.view'); perform public._lift_expired_suspensions(); perform public._apply_server_schedule(); perform public._activate_due_events();
  ts:=public._tracking_since();
  return jsonb_build_object('days',d,'generated_at',now(),'tracking_since',ts,
   'accounts',jsonb_build_object('total',(select count(*) from public.profiles),
      'new_today',(select count(*) from public.profiles where created_at>=date_trunc('day',now())),'new_7d',(select count(*) from public.profiles where created_at>now()-interval '7 days'),
      'new_30d',(select count(*) from public.profiles where created_at>now()-interval '30 days'),
      'new_period',(select count(*) from public.profiles where created_at>=since),'new_prev_period',(select count(*) from public.profiles where created_at>=prev and created_at<since)),
   'activity',jsonb_build_object(
      'online_now',(select count(distinct id) from (select id from public.profiles where last_seen>now()-interval '5 minutes' union select user_id from public.server_players where last_saved>now()-interval '5 minutes') o),
      'dau',(select count(distinct user_id) from public.server_players where last_saved>now()-interval '1 day'),
      'wau',(select count(distinct user_id) from public.server_players where last_saved>now()-interval '7 days'),
      'mau',(select count(distinct user_id) from public.server_players where last_saved>now()-interval '30 days'),
      'inactive_30d',(select count(*) from public.profiles p where not exists(select 1 from public.server_players sp where sp.user_id=p.id and sp.last_saved>now()-interval '30 days')),
      'avg_session_min',(select round(avg(extract(epoch from last_at-started_at)/60)::numeric,1) from public.player_sessions where started_at>=since and saves>1),
      'sessions_period',(select count(*) from public.player_sessions where started_at>=since)),
   'moderation',jsonb_build_object('banned',(select count(*) from public.profiles where banned and suspended_until is null),'suspended',(select count(*) from public.profiles where banned and suspended_until is not null),
      'flagged',(select count(*) from public.server_players where flagged),'reports_open',(select count(*) from public.reports where status='open'),'tickets_open',(select count(*) from public.tickets where status in ('open','pending'))),
   'servers',(select jsonb_agg(jsonb_build_object('id',s.id,'name',s.name,'status',s.status,'capacity',s.max_players,'players',(select count(*) from public.server_players sp where sp.server_id=s.id),
      'active_24h',(select count(*) from public.server_players sp where sp.server_id=s.id and sp.last_saved>now()-interval '1 day')) order by s.created_at) from public.servers s),
   'countries',jsonb_build_object('per_server',174,'taken',(select count(*) from public.server_players),'capacity_total',(select coalesce(sum(least(max_players,174)),0) from public.servers)),
   'avg_level',(select round(avg(public.state_level(state))::numeric,1) from public.server_players where state is not null),
   'economy',jsonb_build_object('trades_total',(select count(*) from public.econ_ledger where kind in ('stock_buy','stock_sell')),'trades_period',(select count(*) from public.econ_ledger where kind in ('stock_buy','stock_sell') and created_at>=since),
      'trades_prev_period',(select count(*) from public.econ_ledger where kind in ('stock_buy','stock_sell') and created_at>=prev and created_at<since)),
   'finance',jsonb_build_object('purchases_total',(select count(*) from public.purchases where status='paid'),'revenue_total',(select coalesce(sum(amount_sar),0) from public.purchases where status='paid'),
      'revenue_period',(select coalesce(sum(amount_sar),0) from public.purchases where status='paid' and created_at>=since),'revenue_prev_period',(select coalesce(sum(amount_sar),0) from public.purchases where status='paid' and created_at>=prev and created_at<since)),
   'content',jsonb_build_object('events_active',(select count(*) from public.live_events e where public._event_status(e)='active'),'events_scheduled',(select count(*) from public.live_events e where public._event_status(e)='scheduled'),
      'missions_live',(select count(*) from public.missions where state='published' and starts_at<=now() and (ends_at is null or ends_at>now())),
      'rewards_claimed',(select count(*) from public.reward_claims)+(select count(*) from public.gift_claims),'rewards_claimed_period',(select count(*) from public.reward_claims where claimed_at>=since),'missions_claimed_period',(select count(*) from public.mission_claims where claimed_at>=since)),
   'system',jsonb_build_object('db_size_mb',round(pg_database_size(current_database())/1048576.0,1),'errors_24h',(select count(*) from public.error_log where created_at>now()-interval '1 day'),
      'save_rejected_24h',(select count(*) from public.audit_log where action='save_rejected' and created_at>now()-interval '1 day'),'maintenance',(select value from public.game_flags where key='maintenance_mode'),
      'econ_enforce_shares',(select value from public.game_settings where key='econ_enforce_shares')),
   'series',jsonb_build_object(
      'signups',(select coalesce(jsonb_agg(jsonb_build_object('d',g::date,'v',(select count(*) from public.profiles where created_at>=g and created_at<g+interval '1 day')) order by g),'[]') from generate_series(date_trunc('day',since),date_trunc('day',now()),interval '1 day') g),
      'active',(select coalesce(jsonb_agg(jsonb_build_object('d',g::date,'v',case when ts is null or g::date<ts then null else (select count(distinct user_id) from public.player_activity a where a.day=g::date) end) order by g),'[]') from generate_series(date_trunc('day',since),date_trunc('day',now()),interval '1 day') g),
      'trades',(select coalesce(jsonb_agg(jsonb_build_object('d',g::date,'v',(select count(*) from public.econ_ledger where kind in ('stock_buy','stock_sell') and created_at>=g and created_at<g+interval '1 day')) order by g),'[]') from generate_series(date_trunc('day',since),date_trunc('day',now()),interval '1 day') g),
      'revenue',(select coalesce(jsonb_agg(jsonb_build_object('d',g::date,'v',(select coalesce(sum(amount_sar),0) from public.purchases where status='paid' and created_at>=g and created_at<g+interval '1 day')) order by g),'[]') from generate_series(date_trunc('day',since),date_trunc('day',now()),interval '1 day') g)));
end $$;

-- ===== اللاعبون
create or replace function public._mask_email(e text) returns text language sql immutable set search_path=public, pg_temp as $$
  select case when e is null or position('@' in e)<2 then null else left(e,1)||'•••@'||split_part(e,'@',2) end $$;
create or replace function public.admin_players_search(p jsonb) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare pii boolean:=public.admin_has('players.pii'); q text:=nullif(btrim(coalesce(p->>'q','')),''); lim int:=least(greatest(coalesce((p->>'limit')::int,50),1),200); off int:=greatest(coalesce((p->>'offset')::int,0),0);
  srt text:=coalesce(p->>'sort','created_at'); dir text:=case when lower(coalesce(p->>'dir','desc'))='asc' then 'asc' else 'desc' end; res jsonb; tot int;
begin perform public._admin_require('players.view');
  if srt not in ('created_at','last_active','level','name','violations','spent') then srt:='created_at'; end if;
  with base as (
    select pr.id user_id,pr.display_name name,pr.public_id,pr.banned,pr.suspended_until,pr.warnings,pr.created_at,pr.last_seen,u.email,sp.server_id,s.name server_name,sp.country_id,
      sp.last_saved,sp.violations,sp.flagged,public.state_level(coalesce(sp.state,'{}')) level,
      (select coalesce(sum(amount_sar),0) from public.purchases pu where pu.user_id=pr.id and pu.status='paid') spent,
      greatest(pr.last_seen,sp.last_saved) last_active
    from public.profiles pr left join auth.users u on u.id=pr.id left join public.server_players sp on sp.user_id=pr.id left join public.servers s on s.id=sp.server_id),
  f as (select * from base b where
      (q is null or b.name ilike '%'||q||'%' or b.public_id ilike q||'%' or b.user_id::text=q or (pii and b.email ilike '%'||q||'%'))
      and (p->>'server' is null or b.server_id::text=p->>'server') and (p->>'country' is null or b.country_id=p->>'country')
      and (p->>'level_min' is null or b.level>=(p->>'level_min')::int) and (p->>'level_max' is null or b.level<=(p->>'level_max')::int)
      and (p->>'reg_from' is null or b.created_at>=(p->>'reg_from')::timestamptz) and (p->>'reg_to' is null or b.created_at<(p->>'reg_to')::timestamptz)
      and (p->>'active_within_days' is null or b.last_active>now()-make_interval(days=>(p->>'active_within_days')::int))
      and (p->>'status' is null or (p->>'status'='banned' and b.banned and b.suspended_until is null) or (p->>'status'='suspended' and b.banned and b.suspended_until is not null) or (p->>'status'='active' and not b.banned))
      and (p->>'online' is null or ((p->>'online')::boolean = (b.last_active>now()-interval '5 minutes')))
      and (p->>'flagged' is null or b.flagged=(p->>'flagged')::boolean) and (p->>'min_violations' is null or b.violations>=(p->>'min_violations')::int)
      and (p->>'buyers' is null or ((p->>'buyers')::boolean = (b.spent>0))))
  select (select count(*) from f),(select coalesce(jsonb_agg(jsonb_build_object('user_id',user_id,'name',name,'public_id',public_id,'email',case when pii then email else public._mask_email(email) end,
      'server_id',server_id,'server',server_name,'country',country_id,'level',level,'created_at',created_at,'last_active',last_active,'online',last_active>now()-interval '5 minutes',
      'status',case when banned and suspended_until is null then 'banned' when banned then 'suspended' else 'active' end,'violations',coalesce(violations,0),'flagged',coalesce(flagged,false),'warnings',warnings,'spent',spent)),'[]')
    from (select * from f order by
      case when srt='created_at' and dir='desc' then extract(epoch from created_at) end desc nulls last, case when srt='created_at' and dir='asc' then extract(epoch from created_at) end asc nulls last,
      case when srt='last_active' and dir='desc' then extract(epoch from last_active) end desc nulls last, case when srt='last_active' and dir='asc' then extract(epoch from last_active) end asc nulls last,
      case when srt='level' and dir='desc' then level end desc nulls last, case when srt='level' and dir='asc' then level end asc nulls last,
      case when srt='violations' and dir='desc' then violations end desc nulls last, case when srt='spent' and dir='desc' then spent end desc nulls last,
      case when srt='name' and dir='asc' then name end asc, case when srt='name' and dir='desc' then name end desc
      limit lim offset off) x) into tot,res;
  return jsonb_build_object('total',tot,'rows',res,'pii',pii);
end $$;
create or replace function public.admin_player(p_user uuid) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare pii boolean:=public.admin_has('players.pii'); pr public.profiles; u record;
begin perform public._admin_require('players.view');
  select * into pr from public.profiles where id=p_user; if not found then raise exception 'NO_PLAYER'; end if;
  select email,created_at,last_sign_in_at,coalesce(raw_app_meta_data->>'provider','email') provider into u from auth.users where id=p_user;  -- أعمدة آمنة فقط (لا كلمات مرور ولا رموز)
  return jsonb_build_object(
   'profile',jsonb_build_object('user_id',pr.id,'name',pr.display_name,'public_id',pr.public_id,'avatar',pr.avatar,'banned',pr.banned,'ban_reason',pr.ban_reason,'suspended_until',pr.suspended_until,'warnings',pr.warnings,
      'created_at',pr.created_at,'last_seen',pr.last_seen,'email',case when pii then u.email else public._mask_email(u.email) end,'provider',u.provider,'last_sign_in_at',u.last_sign_in_at,
      'admin_role',(select role from public.admin_members where user_id=pr.id)),
   'servers',(select coalesce(jsonb_agg(jsonb_build_object('server_id',sp.server_id,'server',s.name,'country',sp.country_id,'country_name',(select name_ar from public.game_countries where code=sp.country_id),
      'level',public.state_level(coalesce(sp.state,'{}')),'state_version',sp.state_version,'last_saved',sp.last_saved,'joined_at',sp.created_at,'violations',sp.violations,'flagged',sp.flagged,'diamonds',sp.diamonds,'score',sp.score,
      'res',sp.state->'res','buildings',sp.state->'lv','army',sp.state->'army','army_total',(select coalesce(sum(v::numeric),0) from jsonb_each_text(case when jsonb_typeof(sp.state->'army')='object' then sp.state->'army' else '{}' end) e(k,v) where v ~ '^[0-9.]+$'),
      'territories',(select count(*) from jsonb_object_keys(case when jsonb_typeof(sp.state->'own')='object' then sp.state->'own' else '{}' end)),
      'companies',sp.state->'comp','shares',sp.state->'sh','infra_keys',(select coalesce(jsonb_agg(k),'[]') from jsonb_object_keys(case when jsonb_typeof(sp.state->'inf')='object' then sp.state->'inf' else '{}' end) k),
      'tutorial_done',coalesce((sp.state->>'tutDone')::boolean,false),'state_keys',(select coalesce(jsonb_agg(k),'[]') from jsonb_object_keys(coalesce(sp.state,'{}')) k)) order by sp.created_at),'[]')
      from public.server_players sp left join public.servers s on s.id=sp.server_id where sp.user_id=p_user),
   'trades',(select coalesce(jsonb_agg(jsonb_build_object('at',created_at,'server',server_id,'kind',kind,'detail',detail-'by') order by id desc),'[]') from (select * from public.econ_ledger where user_id=p_user order by id desc limit 100) l),
   'purchases',(select coalesce(jsonb_agg(jsonb_build_object('at',created_at,'product',product_id,'amount_sar',amount_sar,'diamonds',diamonds,'status',status,'provider',provider) order by created_at desc),'[]') from public.purchases where user_id=p_user),
   'missions',(select coalesce(jsonb_agg(jsonb_build_object('mission',m.name_ar,'period',c.period,'at',c.claimed_at,'server',c.server_id) order by c.claimed_at desc),'[]') from public.mission_claims c join public.missions m on m.id=c.mission_id where c.user_id=p_user),
   'missions_open',(select coalesce(jsonb_agg(jsonb_build_object('mission',m.name_ar,'server',sp.server_id,'progress',public._mission_progress(m,sp))),'[]') from public.missions m join public.server_players sp on sp.user_id=p_user
      where m.state='published' and m.starts_at<=now() and (m.ends_at is null or m.ends_at>now()) and public._target_match(m.target,sp)
      and not exists(select 1 from public.mission_claims c where c.mission_id=m.id and c.user_id=p_user and c.server_id=sp.server_id and c.period=public._mission_period(m))),
   'rewards',(select coalesce(jsonb_agg(jsonb_build_object('campaign',c.name,'via',rc.via,'at',rc.claimed_at,'applied',rc.applied) order by rc.claimed_at desc),'[]') from public.reward_claims rc join public.reward_campaigns c on c.id=rc.campaign_id where rc.user_id=p_user),
   'gifts',(select coalesce(jsonb_agg(jsonb_build_object('message',g.message,'payload',g.payload,'at',gc.claimed_at) order by gc.claimed_at desc),'[]') from public.gift_claims gc join public.gifts g on g.id=gc.gift_id where gc.user_id=p_user),
   'items',(select coalesce(jsonb_agg(jsonb_build_object('type',item_type,'id',item_id,'source',source,'at',acquired_at)),'[]') from public.player_items where user_id=p_user),
   'sessions',jsonb_build_object('count',(select count(*) from public.player_sessions where user_id=p_user),'total_min',(select round(coalesce(sum(extract(epoch from last_at-started_at)),0)/60) from public.player_sessions where user_id=p_user),
      'active_days',(select count(distinct day) from public.player_activity where user_id=p_user),'tracking_since',public._tracking_since(),
      'recent',(select coalesce(jsonb_agg(jsonb_build_object('start',started_at,'end',last_at,'saves',saves) order by started_at desc),'[]') from (select * from public.player_sessions where user_id=p_user order by started_at desc limit 20) s)),
   'reports',(select coalesce(jsonb_agg(jsonb_build_object('id',id,'reason',reason,'status',status,'at',created_at) order by created_at desc),'[]') from public.reports where target=p_user),
   'chat_sanctions',(select coalesce(jsonb_agg(jsonb_build_object('kind',kind,'until',until,'reason',reason,'active',until>now()) order by created_at desc),'[]') from public.chat_sanctions where user_id=p_user),
   'notes',(select coalesce(jsonb_agg(jsonb_build_object('body',n.body,'at',n.created_at,'author',(select display_name from public.profiles where id=n.author)) order by n.id desc),'[]') from public.admin_notes n where n.user_id=p_user),
   'admin_actions',(select coalesce(jsonb_agg(jsonb_build_object('at',a.at,'action',a.action,'by',(select display_name from public.profiles where id=a.actor),'role',a.actor_role,'before',a.before,'after',a.after,'reason',a.reason) order by a.id desc),'[]')
      from (select * from public.admin_audit where target_type='player' and target_id=p_user::text order by id desc limit 100) a),
   'tickets',(select coalesce(jsonb_agg(jsonb_build_object('ref',ref,'subject',subject,'status',status,'at',created_at) order by created_at desc),'[]') from public.tickets where user_id=p_user),
   'pii',pii);
end $$;

-- ===== السيرفرات
create or replace function public.admin_servers() returns jsonb language plpgsql security definer set search_path=public, pg_temp as $$
begin perform public._admin_require('servers.view'); perform public._apply_server_schedule();
  return (select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'name',s.name,'status',s.status,'capacity',s.max_players,'is_private',s.is_private,'has_code',s.join_code is not null,'opens_at',s.opens_at,'season',s.season,'created_at',s.created_at,
    'players',(select count(*) from public.server_players sp where sp.server_id=s.id),'active_24h',(select count(*) from public.server_players sp where sp.server_id=s.id and sp.last_saved>now()-interval '1 day'),
    'active_7d',(select count(*) from public.server_players sp where sp.server_id=s.id and sp.last_saved>now()-interval '7 days'),'flagged',(select count(*) from public.server_players sp where sp.server_id=s.id and sp.flagged),
    'trades_24h',(select count(*) from public.econ_ledger l where l.server_id=s.id and l.kind in ('stock_buy','stock_sell') and l.created_at>now()-interval '1 day'),
    'halted',(select count(*) from public.stock_state ss where ss.server_id=s.id and public.stock_halted(ss.server_id,ss.sym)),
    'errors_24h',(select count(*) from public.error_log e where e.created_at>now()-interval '1 day' and (e.context->>'server'=s.id::text or exists(select 1 from public.server_players sp where sp.server_id=s.id and sp.user_id=e.user_id)))) order by s.created_at),'[]') from public.servers s); end $$;
create or replace function public.admin_server(p_id uuid) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
begin perform public._admin_require('servers.view');
  if not exists(select 1 from public.servers where id=p_id) then raise exception 'NO_SERVER'; end if;
  return jsonb_build_object('server',(select to_jsonb(s)-'join_code' from public.servers s where id=p_id),
   'players',(select coalesce(jsonb_agg(jsonb_build_object('user_id',sp.user_id,'name',p.display_name,'country',sp.country_id,'level',public.state_level(coalesce(sp.state,'{}')),'last_saved',sp.last_saved,'flagged',sp.flagged) order by sp.last_saved desc nulls last),'[]')
      from public.server_players sp left join public.profiles p on p.id=sp.user_id where sp.server_id=p_id),
   'countries',jsonb_build_object('taken',(select coalesce(jsonb_agg(country_id),'[]') from public.server_players where server_id=p_id),
      'available',(select coalesce(jsonb_agg(code order by name_ar),'[]') from public.game_countries c where c.enabled and not exists(select 1 from public.server_players sp where sp.server_id=p_id and sp.country_id=c.code))),
   'activity_14d',(select coalesce(jsonb_agg(jsonb_build_object('d',g::date,'v',(select count(distinct user_id) from public.player_activity a where a.server_id=p_id and a.day=g::date)) order by g),'[]') from generate_series(date_trunc('day',now()-interval '13 days'),date_trunc('day',now()),interval '1 day') g),
   'economy',jsonb_build_object('totals',public._econ_totals(p_id),'ledger_7d',(select coalesce(jsonb_object_agg(kind,c),'{}') from (select kind,count(*) c from public.econ_ledger where server_id=p_id and created_at>now()-interval '7 days' group by kind) q),
      'stocks',(select coalesce(jsonb_agg(jsonb_build_object('sym',ss.sym,'perf',ss.perf,'net',ss.net_shares,'halted',public.stock_halted(ss.server_id,ss.sym))),'[]') from public.stock_state ss where ss.server_id=p_id)),
   'events',(select coalesce(jsonb_agg(jsonb_build_object('id',e.id,'title',e.title_ar,'status',public._event_status(e))),'[]') from public.live_events e where e.target->'servers' ? p_id::text),
   'errors',(select coalesce(jsonb_agg(jsonb_build_object('at',e.created_at,'message',left(e.message,200))),'[]') from (select * from public.error_log e where exists(select 1 from public.server_players sp where sp.server_id=p_id and sp.user_id=e.user_id) order by id desc limit 30) e),
   'notifications',(select coalesce(jsonb_agg(jsonb_build_object('id',id,'title',title,'kind',kind,'at',scheduled_at,'canceled',canceled_at is not null) order by id desc),'[]') from (select * from public.notifications where server_id=p_id order by id desc limit 20) n)); end $$;

-- ===== التحليلات (من إشارات الخادم الفعلية فقط؛ ما لا يتوفر يُعاد null)
create or replace function public.admin_analytics(p_days int default 30) returns jsonb language plpgsql stable security definer set search_path=public, pg_temp as $$
declare d int:=least(greatest(coalesce(p_days,30),7),365); ts date:=public._tracking_since(); since date:=(now() at time zone 'utc')::date-d; users int; payers int; rev numeric;
begin perform public._admin_require('analytics.view');
  select count(*) into users from public.profiles; select count(distinct user_id),coalesce(sum(amount_sar),0) into payers,rev from public.purchases where status='paid' and created_at>=since;
  return jsonb_build_object('days',d,'tracking_since',ts,
   'dau_wau_mau',(select coalesce(jsonb_agg(jsonb_build_object('d',g::date,
      'dau',case when ts is null or g::date<ts then null else (select count(distinct user_id) from public.player_activity a where a.day=g::date) end,
      'wau',case when ts is null or g::date-6<ts then null else (select count(distinct user_id) from public.player_activity a where a.day between g::date-6 and g::date) end,
      'mau',case when ts is null or g::date-29<ts then null else (select count(distinct user_id) from public.player_activity a where a.day between g::date-29 and g::date) end) order by g),'[]')
      from generate_series(since::timestamp,(now() at time zone 'utc')::date::timestamp,interval '1 day') g),
   'retention',(select jsonb_object_agg('d'||k,case when ts is null then null else (select case when count(*)=0 then null else round(100.0*count(*) filter (where exists(select 1 from public.player_activity a where a.user_id=p.id and a.day=(p.created_at at time zone 'utc')::date+k))/count(*),1) end
        from public.profiles p where (p.created_at at time zone 'utc')::date>=ts and (p.created_at at time zone 'utc')::date+k<=(now() at time zone 'utc')::date and (p.created_at at time zone 'utc')::date>=since-30) end) from unnest(array[1,3,7,30]) k),
   'churn_pct',(select case when count(*)=0 then null else round(100.0*count(*) filter (where last_active<now()-interval '14 days')/count(*),1) end from (select max(last_saved) last_active from public.server_players group by user_id) q),
   'sessions',jsonb_build_object('avg_min',(select round(avg(extract(epoch from last_at-started_at)/60)::numeric,1) from public.player_sessions where started_at>=since and saves>1),
      'per_player',(select round(count(*)::numeric/nullif(count(distinct user_id),0),2) from public.player_sessions where started_at>=since),'note','المدة تقديرية بين أول وآخر حفظ في الجلسة'),
   'funnel',jsonb_build_object('registered',users,'joined_server',(select count(distinct user_id) from public.server_players),'saved_progress',(select count(distinct user_id) from public.server_players where state is not null),
      'tutorial_done',(select count(distinct user_id) from public.server_players where coalesce((state->>'tutDone')::boolean,false))),
   'top_countries',(select coalesce(jsonb_agg(q order by q.n desc),'[]') from (select country_id,(select name_ar from public.game_countries where code=country_id) name,count(*) n from public.server_players group by 1 order by 3 desc limit 10) q),
   'top_servers',(select coalesce(jsonb_agg(q order by q.n desc),'[]') from (select a.server_id,s.name,count(distinct a.user_id) n from public.player_activity a join public.servers s on s.id=a.server_id where a.day>=(now() at time zone 'utc')::date-7 group by 1,2) q),
   'top_missions',(select coalesce(jsonb_agg(q order by q.n desc),'[]') from (select m.name_ar,count(*) n from public.mission_claims c join public.missions m on m.id=c.mission_id where c.claimed_at>=since group by 1 order by 2 desc limit 10) q),
   'top_events',(select coalesce(jsonb_agg(q order by q.n desc),'[]') from (select e.title_ar,count(*) n from public.live_event_responses r join public.live_events e on e.id=r.event_id where r.created_at>=since group by 1 order by 2 desc limit 10) q),
   'monetization',jsonb_build_object('revenue',rev,'payers',payers,'conversion_pct',case when users=0 then null else round(100.0*payers/users,2) end,'arpu',case when users=0 then null else round(rev/users,2) end,'arppu',case when payers=0 then null else round(rev/payers,2) end,
      'revenue_by_month',(select coalesce(jsonb_agg(q order by q.m),'[]') from (select to_char(created_at,'YYYY-MM') m,sum(amount_sar) revenue from public.purchases where status='paid' group by 1) q)),
   'acquisition',null,'acquisition_note','لا تتوفر بيانات مصادر اكتساب موثوقة حاليًا');
end $$;

grant execute on function public.game_status() to anon, authenticated;
grant execute on function public.admin_economy(), public.admin_econ_preview(text,numeric), public.admin_econ_set(text,numeric,text), public.admin_store(), public.admin_store_save(jsonb,text), public.admin_store_promo(text,int,int,timestamptz),
  public.admin_finance(int), public.admin_refund_decide(bigint,boolean,text), public.player_ticket_create(text,text,text,uuid), public.player_tickets(), public.player_ticket_reply(bigint,text),
  public.admin_tickets(text,uuid,int), public.admin_ticket_reply(bigint,text,boolean), public.admin_ticket_update(bigint,text,text,uuid,text), public.admin_countries(), public.admin_country_save(text,jsonb,text),
  public.admin_game_state(), public.admin_set_flag(text,jsonb,text), public.admin_dashboard(int), public.admin_players_search(jsonb), public.admin_player(uuid), public.admin_servers(), public.admin_server(uuid), public.admin_analytics(int) to authenticated;
revoke execute on function public._econ_totals(uuid), public._tracking_since(), public._mask_email(text) from public, anon, authenticated;
grant execute on all functions in schema public to service_role;

-- لا تنفيذ لأي دالة من الدور العام أو الزائر (Supabase يمنح PUBLIC افتراضيًا عند الإنشاء)
revoke execute on all functions in schema public from public, anon;
grant execute on function public.game_status() to anon, authenticated;
