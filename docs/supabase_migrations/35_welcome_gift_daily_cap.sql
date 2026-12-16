-- =============================================================================
-- 35 · Balayı hoş geldin hediyesi günde 3 kez (welcome_gift_daily_cap)
-- =============================================================================
-- Mobil v1.0.6+7 ve web, balayındaki kullanıcıya günde en çok 3 reklamsız
-- hediye (+20 soru) verir. Sunucu ise yalnızca welcome_gift_claimed bayrağına
-- baktığı için 2. ve 3. hediyeyi 'already_claimed' ile reddediyordu.
--
-- Değişiklikler:
--   1. user_ad_state.welcome_gift_count sütunu (bugün alınan hediye sayısı)
--   2. ad_state_for_today: gün dönünce sayacı da sıfırlar
--   3. ad_today_free_limit: hediye sayısı × welcome_gift_amount
--   4. claim_welcome_gift: ad_policy.welcome_gift_daily_cap'e (varsayılan 3)
--      kadar izin verir; welcome_gift_claimed, sınır dolunca true olur
--      (eski istemciler için geriye uyumlu)
--
-- Nasıl çalıştırılır: Supabase Dashboard -> SQL Editor -> tüm dosyayı yapıştır
-- -> RUN. İdempotenttir; 21_task193_ad_policy.sql'den sonra çalıştırılmalıdır.
-- =============================================================================

alter table public.user_ad_state
  add column if not exists welcome_gift_count int not null default 0;

-- Bugün hediyesini almış kullanıcılar sayaçta 1'den başlar
update public.user_ad_state
set welcome_gift_count = 1
where welcome_gift_claimed
  and welcome_gift_count = 0
  and ad_day = (now() at time zone 'Europe/Istanbul')::date;

create or replace function public.ad_state_for_today(p_uid uuid)
returns public.user_ad_state
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_today date := (now() at time zone 'Europe/Istanbul')::date;
  v_state public.user_ad_state%rowtype;
begin
  insert into public.user_ad_state (user_id, ad_day)
  values (p_uid, v_today)
  on conflict (user_id) do nothing;

  select * into v_state
  from public.user_ad_state s
  where s.user_id = p_uid
  for update;

  if v_state.ad_day is distinct from v_today then
    update public.user_ad_state
    set
      ad_day = v_today,
      welcome_gift_claimed = false,
      welcome_gift_count = 0,
      rewarded_today = 0,
      interstitials_today = 0,
      quizzes_today = 0,
      updated_at = now()
    where user_id = p_uid
    returning * into v_state;
  end if;

  return v_state;
end;
$$;

create or replace function public.ad_today_free_limit(
  p_state public.user_ad_state,
  p_config jsonb
)
returns int
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_today date := (now() at time zone 'Europe/Istanbul')::date;
  v_base int := coalesce((p_config->>'base_daily_free_limit')::int, 30);
  v_gift_amount int := coalesce((p_config->>'welcome_gift_amount')::int, 20);
  v_reward_amount int := coalesce((p_config->>'reward_amount')::int, 20);
  v_gift_count int := greatest(
    coalesce(p_state.welcome_gift_count, 0),
    case when coalesce(p_state.welcome_gift_claimed, false) then 1 else 0 end
  );
begin
  if p_state.ad_day is distinct from v_today then
    return v_base;
  end if;

  return v_base
    + (v_gift_count * v_gift_amount)
    + (greatest(0, coalesce(p_state.rewarded_today, 0)) * v_reward_amount);
end;
$$;

create or replace function public.claim_welcome_gift(
  p_event_id uuid,
  p_platform text default 'web'
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_config jsonb := public.ad_policy_config();
  v_state public.user_ad_state%rowtype;
  v_is_pro boolean := false;
  v_existing_uid uuid;
  v_honeymoon_days int := coalesce((v_config->>'honeymoon_active_days')::int, 3);
  v_gift_cap int := greatest(1, coalesce((v_config->>'welcome_gift_daily_cap')::int, 3));
  v_gift_count int;
  v_limit int;
  v_platform text := case when p_platform in ('android', 'ios', 'web') then p_platform else 'web' end;
begin
  if v_uid is null then
    raise exception 'Oturum açılmamış.' using errcode = '28000';
  end if;
  if p_event_id is null then
    raise exception 'event_id zorunlu.' using errcode = '22023';
  end if;

  v_state := public.ad_state_for_today(v_uid);

  select e.user_id into v_existing_uid
  from public.ad_reward_events e
  where e.event_id = p_event_id;
  if found then
    if v_existing_uid <> v_uid then
      raise exception 'Olay kimliği başka bir kullanıcıya ait.' using errcode = '42501';
    end if;
    return jsonb_build_object(
      'ok', true,
      'duplicate', true,
      'daily_free_limit', public.ad_today_free_limit(v_state, v_config),
      'ad_state', to_jsonb(v_state)
    );
  end if;

  select coalesce(p.is_pro, false) into v_is_pro
  from public.profiles p
  where p.id = v_uid;

  if v_is_pro then
    return jsonb_build_object(
      'ok', false,
      'duplicate', false,
      'reason', 'pro',
      'daily_free_limit', public.ad_today_free_limit(v_state, v_config),
      'ad_state', to_jsonb(v_state)
    );
  end if;

  if coalesce(v_state.active_days, 0) > v_honeymoon_days then
    return jsonb_build_object(
      'ok', false,
      'duplicate', false,
      'reason', 'not_honeymoon',
      'daily_free_limit', public.ad_today_free_limit(v_state, v_config),
      'ad_state', to_jsonb(v_state)
    );
  end if;

  v_gift_count := greatest(
    coalesce(v_state.welcome_gift_count, 0),
    case when coalesce(v_state.welcome_gift_claimed, false) then 1 else 0 end
  );

  if v_gift_count >= v_gift_cap then
    return jsonb_build_object(
      'ok', false,
      'duplicate', false,
      'reason', 'already_claimed',
      'daily_free_limit', public.ad_today_free_limit(v_state, v_config),
      'ad_state', to_jsonb(v_state)
    );
  end if;

  insert into public.ad_reward_events (event_id, user_id, kind, platform)
  values (p_event_id, v_uid, 'welcome_gift', v_platform);

  update public.user_ad_state
  set
    welcome_gift_count = v_gift_count + 1,
    welcome_gift_claimed = (v_gift_count + 1 >= v_gift_cap),
    updated_at = now()
  where user_id = v_uid
  returning * into v_state;

  v_limit := public.ad_today_free_limit(v_state, v_config);

  -- profiles.last_study_date'e dokunmadan yalnızca bugünkü limiti güncelle
  update public.profiles
  set
    daily_free_limit = v_limit,
    updated_at = now()
  where id = v_uid;

  return jsonb_build_object(
    'ok', true,
    'duplicate', false,
    'daily_free_limit', v_limit,
    'ad_state', to_jsonb(v_state)
  );
end;
$$;

revoke all on function public.claim_welcome_gift(uuid, text) from public, anon;
grant execute on function public.claim_welcome_gift(uuid, text) to authenticated;

-- =============================================================================
-- DOĞRULAMA (elle):
-- select column_name from information_schema.columns
-- where table_name = 'user_ad_state' and column_name = 'welcome_gift_count';
-- =============================================================================
