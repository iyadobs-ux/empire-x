-- 0138 (الدفعة 11): تحسينات أداء مبنية على Supabase Advisors (Staging، 2026-12-17) — لا تغيير منطقي. لم يُطبَّق على أي بيئة خارجية.
-- (1) auth_rls_initplan: تغليف auth.uid()/auth.role()/auth.jwt() في (select ...) داخل السياسات لتُقيَّم مرة واحدة للاستعلام لا لكل صف.
--     تلقائي وآمن للإعادة: يعدّل فقط السياسات التي فيها نداء غير مغلّف؛ لا يغيّر الأدوار ولا نوع الأمر ولا الدلالة.
do $$ declare r record; u text; c text; begin
  for r in select schemaname s, tablename t, policyname p, qual, with_check from pg_policies
           where schemaname='public' and (coalesce(qual,'')||coalesce(with_check,'')) ~ 'auth\.(uid|role|jwt)\(\)'
             and (coalesce(qual,'')||coalesce(with_check,'')) !~ 'SELECT auth\.(uid|role|jwt)\(\)'
  loop
    u := case when r.qual is null then '' else ' using ('||regexp_replace(r.qual,'auth\.(uid|role|jwt)\(\)','(select auth.\1())','g')||')' end;
    c := case when r.with_check is null then '' else ' with check ('||regexp_replace(r.with_check,'auth\.(uid|role|jwt)\(\)','(select auth.\1())','g')||')' end;
    execute format('alter policy %I on %I.%I%s%s', r.p, r.s, r.t, u, c);
  end loop;
end $$;
-- (2) unindexed_foreign_keys: فهارس للمفاتيح الأجنبية التي تشير إلى جداول اللاعبين (empires/profiles/servers/v2_alliances/tickets)
--     في جداول تنمو مع النشاط. مستثنى: جداول *_defs (ثابتة وصغيرة) وجداول admin_* (صغيرة جدًا). الأسماء ثابتة ومقيّدة بـ if not exists.
create index if not exists ix_b11_alliance_members_user_id on public.alliance_members (user_id);
create index if not exists ix_b11_alliances_owner on public.alliances (owner);
create index if not exists ix_b11_blocks_blocked on public.blocks (blocked);
create index if not exists ix_b11_chat_group_members_user_id on public.chat_group_members (user_id);
create index if not exists ix_b11_chat_groups_owner on public.chat_groups (owner);
create index if not exists ix_b11_chat_sanctions_user_id on public.chat_sanctions (user_id);
create index if not exists ix_b11_econ_ledger_server_id on public.econ_ledger (server_id);
create index if not exists ix_b11_friendships_b on public.friendships (b);
create index if not exists ix_b11_gift_claims_user_id on public.gift_claims (user_id);
create index if not exists ix_b11_gifts_server_id on public.gifts (server_id);
create index if not exists ix_b11_gifts_user_id on public.gifts (user_id);
create index if not exists ix_b11_land_cells_owner_empire_id on public.land_cells (owner_empire_id);
create index if not exists ix_b11_offers_server_id on public.offers (server_id);
create index if not exists ix_b11_purchases_server_id on public.purchases (server_id);
create index if not exists ix_b11_purchases_user_id on public.purchases (user_id);
create index if not exists ix_b11_reports_reporter on public.reports (reporter);
create index if not exists ix_b11_reports_target on public.reports (target);
create index if not exists ix_b11_server_players_user_id on public.server_players (user_id);
create index if not exists ix_b11_ticket_messages_ticket_id on public.ticket_messages (ticket_id);
create index if not exists ix_b11_v2_agreements_a on public.v2_agreements (a);
create index if not exists ix_b11_v2_agreements_b on public.v2_agreements (b);
create index if not exists ix_b11_v2_alliance_chat_alliance_id on public.v2_alliance_chat (alliance_id);
create index if not exists ix_b11_v2_alliance_chat_empire_id on public.v2_alliance_chat (empire_id);
create index if not exists ix_b11_v2_alliance_members_alliance_id on public.v2_alliance_members (alliance_id);
create index if not exists ix_b11_v2_alliances_owner_empire on public.v2_alliances (owner_empire);
create index if not exists ix_b11_v2_event_claims_empire_id on public.v2_event_claims (empire_id);
create index if not exists ix_b11_v2_intel_reports_empire_id on public.v2_intel_reports (empire_id);
create index if not exists ix_b11_v2_intel_reports_target on public.v2_intel_reports (target);
create index if not exists ix_b11_v2_joint_ally on public.v2_joint (ally);
create index if not exists ix_b11_v2_ops_attacker on public.v2_ops (attacker);
create index if not exists ix_b11_v2_ops_target on public.v2_ops (target);
create index if not exists ix_b11_v2_org_members_empire_id on public.v2_org_members (empire_id);
create index if not exists ix_b11_v2_org_motions_proposer on public.v2_org_motions (proposer);
create index if not exists ix_b11_v2_org_motions_target on public.v2_org_motions (target);
create index if not exists ix_b11_v2_org_votes_empire_id on public.v2_org_votes (empire_id);
create index if not exists ix_b11_v2_purchases_empire_id on public.v2_purchases (empire_id);
create index if not exists ix_b11_v2_rel_b on public.v2_rel (b);
create index if not exists ix_b11_v2_sanctions_from_empire on public.v2_sanctions (from_empire);
create index if not exists ix_b11_v2_sanctions_to_empire on public.v2_sanctions (to_empire);
create index if not exists ix_b11_v2_season_awards_empire_id on public.v2_season_awards (empire_id);
create index if not exists ix_b11_v2_sport_log_a on public.v2_sport_log (a);
create index if not exists ix_b11_v2_sport_log_b on public.v2_sport_log (b);
create index if not exists ix_b11_v2_threats_empire_id on public.v2_threats (empire_id);
create index if not exists ix_b11_v2_trade_offers_buyer on public.v2_trade_offers (buyer);
create index if not exists ix_b11_v2_trade_offers_seller on public.v2_trade_offers (seller);
create index if not exists ix_b11_v2_train_queue_empire_id on public.v2_train_queue (empire_id);
create index if not exists ix_b11_v2_treaties_a on public.v2_treaties (a);
create index if not exists ix_b11_v2_treaties_b on public.v2_treaties (b);
create index if not exists ix_b11_v2_wev_resp_empire_id on public.v2_wev_resp (empire_id);
create index if not exists ix_b11_world_events_server_id on public.world_events (server_id);
