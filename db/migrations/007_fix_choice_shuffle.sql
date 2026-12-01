-- 007_fix_choice_shuffle.sql : 선택지 순서가 문항별로 섞이지 않던 버그 수정 (PRD ATT-5, 공고 2.2절 7번)
-- 증상(006): 한 응시 안의 모든 문항이 같은 선택지 순서(예: 2134)를 받음
-- 원인: 선택지를 섞는 하위 질의가 바깥 문항을 참조하지 않아 한 번만 계산되어 재사용됨
-- 수정 전 커밋: 20fba46 / 증거: 세션 대화 기록(2026-11-30 19:31 KST, t03 A09 출력)

-- 응시 시작 (ATT-1, 2, 3, 5, ROLE-5, 6)
create or replace function public.qz_start_attempt(p_contest uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := public.qz_uid(); c public.qz_contests; v_count int; v_id uuid;
begin
  perform public.qz_my_role();   -- 역할이 없으면 막힘
  select * into c from public.qz_contests where id = p_contest for share;
  if not found then raise exception '막힘: 대회가 없습니다'; end if;
  if c.setter_id = v_uid then
    raise exception '막힘: 자기가 만든 대회에는 응시할 수 없습니다';
  end if;
  if not public.qz_can_attempt(p_contest, v_uid) then
    raise exception '막힘: 이 대회에 응시할 수 없습니다';
  end if;
  if now() < c.starts_at then raise exception '막힘: 아직 시작하지 않은 대회입니다'; end if;
  if now() >= c.ends_at then raise exception '막힘: 종료된 대회입니다'; end if;
  select count(*) into v_count from public.qz_questions q where q.contest_id = p_contest and q.approved;
  if v_count < 5 or v_count > 20 then
    raise exception '막힘: 승인한 문항이 5~20개여야 응시할 수 있습니다(지금 %개)', v_count;
  end if;

  insert into public.qz_attempts (contest_id, player_id)
  values (p_contest, v_uid)
  on conflict (contest_id, player_id) do nothing
  returning qz_attempts.id into v_id;
  if v_id is null then
    raise exception '막힘: 이 대회에는 이미 응시했습니다';
  end if;

  -- 문항 순서와 문항별 선택지 순서를 이 응시만을 위해 섞어 저장 (ATT-5)
  insert into public.qz_attempt_questions (attempt_id, question_id, position, choice_order)
  select v_id, s.id, s.pos,
         -- 문항마다 따로 섞이도록 바깥 행(s.id)을 참조하는 상관 하위 질의로 만든다.
         -- (참조가 없으면 DB가 한 번만 계산해 모든 문항에 같은 순서를 쓴다: 007에서 고친 버그)
         (select array_agg(x order by random()) from unnest(array[1,2,3,4]::smallint[]) x
           where s.id is not null)
    from (select q.id, row_number() over (order by random())::smallint as pos
            from public.qz_questions q
           where q.contest_id = p_contest and q.approved) s;
  return v_id;
end $$;

-- CREATE OR REPLACE는 기존 권한을 유지하지만, 확실히 하려고 다시 지정한다
revoke all on function public.qz_start_attempt(uuid) from public, anon, authenticated;
grant execute on function public.qz_start_attempt(uuid) to authenticated;
