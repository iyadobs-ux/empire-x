-- تراجع 0119: يحذف كائنات التصنيف والسياحة والدوري (لا يمس بيانات 0100-0118).
begin;
drop function if exists public.v2_sport_play(uuid,text), public.v2_sport_up(text,text), public.v2_sport_state(), public.v2_tour_claim(text), public.v2_ind_gold(uuid,numeric), public.v2_tour_collect(uuid), public.v2_lm_up(text,text), public.v2_tour_state(), public.v2_tour_rate(uuid), public.v2_rank_state(text), public.v2_rank_score(uuid,text);
drop table if exists public.v2_sport_log, public.v2_sport_pts, public.v2_sport, public.v2_tour, public.v2_lm, public.v2_lm_defs;
delete from public.game_settings where key in ('v2.tour_cap_h','v2.sport_cost','v2.sport_cd_min','v2.sport_day_max','v2.sport_up_base','v2.sport_prize');
commit;
