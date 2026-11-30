-- 004_profile_contest_functions.sql : 프로필과 대회 함수 (DESIGN 3장)
-- 모든 함수: SECURITY DEFINER + search_path = '' + PUBLIC 실행 권한 회수 후 필요한 역할에만 허용

-- ── 내부 도우미 (아무에게도 실행 권한을 주지 않음) ─────────────────────────

-- 로그인한 사용자 번호. 없으면 막힘
create or replace function public.qz_uid()
returns uuid language plpgsql stable security definer set search_path = '' as $$
declare v uuid := auth.uid();
begin
  if v is null then raise exception '막힘: 로그인이 필요합니다'; end if;
  return v;
end $$;

-- 로그인한 사용자의 역할. 역할을 정하지 않았으면 막힘
create or replace function public.qz_my_role()
returns text language plpgsql stable security definer set search_path = '' as $$
declare v text;
begin
  select p.role into v from public.qz_profiles p where p.user_id = public.qz_uid();
  if v is null then raise exception '막힘: 먼저 역할을 정하세요'; end if;
  return v;
end $$;

-- 대회 시각 검사: 시작은 지금 이후, 길이는 6분~24시간 (CON-2, CON-3)
create or replace function public.qz_check_contest_times(p_starts timestamptz, p_ends timestamptz)
returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if p_starts is null or p_ends is null then
    raise exception '막힘: 시작 시각과 종료 시각을 모두 넣으세요';
  end if;
  if p_starts <= now() then
    raise exception '막힘: 시작 시각은 지금 이후여야 합니다';
  end if;
  if p_ends - p_starts < interval '6 minutes' or p_ends - p_starts > interval '24 hours' then
    raise exception '막힘: 대회 길이는 6분 이상 24시간 이하여야 합니다';
  end if;
end $$;

-- 내 대회이고 아직 시작 전인지 확인하고 대회 행을 잠근다 (CON-6, CON-7)
create or replace function public.qz_lock_my_upcoming_contest(p_contest uuid)
returns public.qz_contests language plpgsql security definer set search_path = '' as $$
declare c public.qz_contests;
begin
  select * into c from public.qz_contests where id = p_contest for update;
  if not found or c.setter_id <> public.qz_uid() then
    raise exception '막힘: 내 대회가 아닙니다';
  end if;
  if c.starts_at <= now() then
    raise exception '막힘: 시작한 대회는 고칠 수 없습니다';
  end if;
  return c;
end $$;

-- 응시 자격 판단의 유일한 곳 (ROLE-5, ROLE-6, PRD D-1)
-- 현재 정책: player는 응시 가능, setter는 자기 대회가 아닐 때만 응시 가능
-- D-1이 바뀌면 이 함수만 고친다.
create or replace function public.qz_can_attempt(p_contest uuid, p_user uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1
      from public.qz_profiles p
      join public.qz_contests c on c.id = p_contest
     where p.user_id = p_user
       and (p.role = 'player' or (p.role = 'setter' and c.setter_id <> p_user))
  );
$$;

-- ── 공개 함수 ────────────────────────────────────────────────────────────

-- 내 프로필 (없으면 0행) (ROLE-4)
create or replace function public.qz_my_profile()
returns table (user_id uuid, display_name text, role text)
language sql stable security definer set search_path = '' as $$
  select p.user_id, p.display_name, p.role
    from public.qz_profiles p
   where p.user_id = auth.uid();
$$;

-- 역할 선택: 한 번만 (ROLE-2, ROLE-3)
create or replace function public.qz_choose_role(p_role text, p_display_name text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := public.qz_uid(); v_name text := btrim(coalesce(p_display_name, ''));
begin
  if p_role is null or p_role not in ('setter', 'player') then
    raise exception '막힘: 역할은 출제자(setter) 또는 응시자(player)여야 합니다';
  end if;
  if char_length(v_name) < 1 or char_length(v_name) > 30 then
    raise exception '막힘: 표시 이름은 1~30자여야 합니다';
  end if;
  insert into public.qz_profiles (user_id, display_name, role)
  values (v_uid, v_name, p_role)
  on conflict (user_id) do nothing;
  if not found then
    raise exception '막힘: 역할은 이미 정해졌고 바꿀 수 없습니다';
  end if;
end $$;

-- 대회 목록 (외부인 포함) (CON-8)
create or replace function public.qz_list_contests()
returns table (id uuid, title text, starts_at timestamptz, ends_at timestamptz,
               setter_name text, status text)
language sql stable security definer set search_path = '' as $$
  select c.id, c.title, c.starts_at, c.ends_at, p.display_name,
         case when now() < c.starts_at then 'upcoming'
              when now() < c.ends_at then 'running'
              else 'ended' end
    from public.qz_contests c
    join public.qz_profiles p on p.user_id = c.setter_id
   order by c.starts_at desc;
$$;

-- 대회 한 개의 공개 정보 + 내 상태 (외부인 포함) (CON-5)
-- 문항 본문과 정답은 넣지 않는다. 자료는 그 대회의 출제자에게만 준다.
create or replace function public.qz_get_contest(p_contest uuid)
returns table (id uuid, title text, starts_at timestamptz, ends_at timestamptz,
               reveal_at timestamptz, server_now timestamptz, setter_name text,
               approved_count int, is_owner boolean, my_role text,
               can_attempt boolean, my_attempt_status text, source_text text)
language sql stable security definer set search_path = '' as $$
  select c.id, c.title, c.starts_at, c.ends_at,
         c.ends_at + interval '5 minutes',
         now(),
         sp.display_name,
         (select count(*)::int from public.qz_questions q where q.contest_id = c.id and q.approved),
         (auth.uid() is not null and c.setter_id = auth.uid()),
         (select me.role from public.qz_profiles me where me.user_id = auth.uid()),
         (auth.uid() is not null and public.qz_can_attempt(c.id, auth.uid())),
         coalesce((select case when a.submitted_at is null then 'in_progress' else 'submitted' end
                     from public.qz_attempts a
                    where a.contest_id = c.id and a.player_id = auth.uid()), 'none'),
         case when auth.uid() is not null and c.setter_id = auth.uid() then c.source_text end
    from public.qz_contests c
    join public.qz_profiles sp on sp.user_id = c.setter_id
   where c.id = p_contest;
$$;

-- 대회 개최: 출제자만 (CON-1~3)
create or replace function public.qz_create_contest(p_title text, p_starts_at timestamptz, p_ends_at timestamptz)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid; v_title text := btrim(coalesce(p_title, ''));
begin
  if public.qz_my_role() <> 'setter' then
    raise exception '막힘: 출제자만 대회를 개최할 수 있습니다';
  end if;
  if char_length(v_title) < 1 or char_length(v_title) > 100 then
    raise exception '막힘: 대회 이름은 1~100자여야 합니다';
  end if;
  perform public.qz_check_contest_times(p_starts_at, p_ends_at);
  insert into public.qz_contests (setter_id, title, starts_at, ends_at)
  values (public.qz_uid(), v_title, p_starts_at, p_ends_at)
  returning qz_contests.id into v_id;
  return v_id;
end $$;

-- 대회 수정: 내 대회, 시작 전, 새 시각도 조건 충족 (CON-6, CON-7)
create or replace function public.qz_update_contest(p_contest uuid, p_title text, p_starts_at timestamptz, p_ends_at timestamptz)
returns void language plpgsql security definer set search_path = '' as $$
declare v_title text := btrim(coalesce(p_title, ''));
begin
  perform public.qz_lock_my_upcoming_contest(p_contest);
  if char_length(v_title) < 1 or char_length(v_title) > 100 then
    raise exception '막힘: 대회 이름은 1~100자여야 합니다';
  end if;
  perform public.qz_check_contest_times(p_starts_at, p_ends_at);
  update public.qz_contests
     set title = v_title, starts_at = p_starts_at, ends_at = p_ends_at
   where id = p_contest;
end $$;

-- 대회 삭제: 내 대회, 시작 전 (D-3)
create or replace function public.qz_delete_contest(p_contest uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.qz_lock_my_upcoming_contest(p_contest);
  delete from public.qz_contests where id = p_contest;
end $$;

-- 자료 저장: 내 대회, 시작 전 (Q-4, D-3)
create or replace function public.qz_save_source(p_contest uuid, p_text text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.qz_lock_my_upcoming_contest(p_contest);
  if char_length(coalesce(p_text, '')) > 20000 then
    raise exception '막힘: 자료는 20000자까지입니다';
  end if;
  update public.qz_contests set source_text = coalesce(p_text, '') where id = p_contest;
end $$;

-- ── 실행 권한 ────────────────────────────────────────────────────────────
-- 1) 모두 회수 (Postgres는 새 함수의 EXECUTE를 기본으로 PUBLIC에 준다)
revoke all on function public.qz_uid()                                         from public, anon, authenticated;
revoke all on function public.qz_my_role()                                     from public, anon, authenticated;
revoke all on function public.qz_check_contest_times(timestamptz, timestamptz) from public, anon, authenticated;
revoke all on function public.qz_lock_my_upcoming_contest(uuid)                from public, anon, authenticated;
revoke all on function public.qz_can_attempt(uuid, uuid)                       from public, anon, authenticated;
revoke all on function public.qz_my_profile()                                  from public, anon, authenticated;
revoke all on function public.qz_choose_role(text, text)                       from public, anon, authenticated;
revoke all on function public.qz_list_contests()                               from public, anon, authenticated;
revoke all on function public.qz_get_contest(uuid)                             from public, anon, authenticated;
revoke all on function public.qz_create_contest(text, timestamptz, timestamptz) from public, anon, authenticated;
revoke all on function public.qz_update_contest(uuid, text, timestamptz, timestamptz) from public, anon, authenticated;
revoke all on function public.qz_delete_contest(uuid)                          from public, anon, authenticated;
revoke all on function public.qz_save_source(uuid, text)                       from public, anon, authenticated;
-- 2) 필요한 역할에만 허용
grant execute on function public.qz_list_contests()  to anon, authenticated;
grant execute on function public.qz_get_contest(uuid) to anon, authenticated;
grant execute on function public.qz_my_profile()                                  to authenticated;
grant execute on function public.qz_choose_role(text, text)                       to authenticated;
grant execute on function public.qz_create_contest(text, timestamptz, timestamptz) to authenticated;
grant execute on function public.qz_update_contest(uuid, text, timestamptz, timestamptz) to authenticated;
grant execute on function public.qz_delete_contest(uuid)                          to authenticated;
grant execute on function public.qz_save_source(uuid, text)                       to authenticated;
