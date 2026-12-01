-- 006_attempt_functions.sql : 응시, 답안, 제출·채점, 이탈 기록, 내 답안, 순위표, 응시 목록
-- (PRD ATT-1~15, SC-1~8, LB-1~6, DESIGN 3장)
-- 시각은 모두 서버 시각 now()를 쓴다. 클라이언트가 보낸 시각·점수는 받지 않는다.

-- ── 내부 도우미 ──────────────────────────────────────────────────────────

-- 내 응시를 잠그고 돌려준다. 남의 응시면 막힘. (ATT-8)
create or replace function public.qz_lock_my_attempt(p_attempt uuid)
returns public.qz_attempts language plpgsql security definer set search_path = '' as $$
declare a public.qz_attempts;
begin
  select * into a from public.qz_attempts where id = p_attempt for update;
  if not found or a.player_id <> public.qz_uid() then
    raise exception '막힘: 내 응시가 아닙니다';
  end if;
  return a;
end $$;

-- 답 하나 저장 (검사 포함). 제출 전에만.
create or replace function public.qz_put_response(p_attempt uuid, p_question uuid, p_choice int)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_choice is null or p_choice not between 1 and 4 then
    raise exception '막힘: 선택지 번호는 1~4여야 합니다';
  end if;
  if not exists (select 1 from public.qz_attempt_questions aq
                  where aq.attempt_id = p_attempt and aq.question_id = p_question) then
    raise exception '막힘: 이 응시의 문항이 아닙니다';
  end if;
  insert into public.qz_responses (attempt_id, question_id, choice)
  values (p_attempt, p_question, p_choice)
  on conflict (attempt_id, question_id) do update set choice = excluded.choice;
end $$;

-- ── 응시 ────────────────────────────────────────────────────────────────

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
         (select array_agg(x order by random()) from unnest(array[1,2,3,4]::smallint[]) x)
    from (select q.id, row_number() over (order by random())::smallint as pos
            from public.qz_questions q
           where q.contest_id = p_contest and q.approved) s;
  return v_id;
end $$;

-- 내 응시 화면 데이터. 정답은 넣지 않는다. 응시가 없으면 0행. (ATT-4, 6, 11, 14)
create or replace function public.qz_my_attempt(p_contest uuid)
returns table (attempt_id uuid, started_at timestamptz, submitted_at timestamptz,
               deadline_at timestamptz, server_now timestamptz, remaining_seconds int,
               leave_count int, is_late boolean, score int, questions jsonb)
language sql stable security definer set search_path = '' as $$
  select a.id, a.started_at, a.submitted_at,
         a.started_at + interval '5 minutes',
         now(),
         greatest(0, ceil(extract(epoch from (a.started_at + interval '5 minutes' - now()))))::int,
         a.leave_count, a.is_late, a.score,
         coalesce((
           select jsonb_agg(jsonb_build_object(
                    'question_id', q.id,
                    'position', aq.position,
                    'body', q.body,
                    'choices', (select jsonb_agg(jsonb_build_object('no', o.cno, 'text', q.choices[o.cno])
                                                 order by o.ord)
                                  from unnest(aq.choice_order) with ordinality as o(cno, ord)),
                    'my_choice', r.choice)
                  order by aq.position)
             from public.qz_attempt_questions aq
             join public.qz_questions q on q.id = aq.question_id
             left join public.qz_responses r on r.attempt_id = aq.attempt_id and r.question_id = aq.question_id
            where aq.attempt_id = a.id), '[]'::jsonb)
    from public.qz_attempts a
   where a.contest_id = p_contest and a.player_id = auth.uid();
$$;

-- 답 하나 저장 (선택지를 누를 때마다) (ATT-7, 8, 10)
create or replace function public.qz_save_response(p_attempt uuid, p_question uuid, p_choice int)
returns void language plpgsql security definer set search_path = '' as $$
declare a public.qz_attempts;
begin
  a := public.qz_lock_my_attempt(p_attempt);
  if a.submitted_at is not null then raise exception '막힘: 이미 제출했습니다'; end if;
  perform public.qz_put_response(p_attempt, p_question, p_choice);
end $$;

-- 제출과 채점 (ATT-9~13, SC-1, SC-2)
-- p_responses: [{"question_id": "...", "choice": 1}, ...] (선택; 화면에서 마지막으로 고른 답을 함께 보냄)
create or replace function public.qz_submit_attempt(p_attempt uuid, p_responses jsonb default null)
returns table (result text, score int, is_late boolean, elapsed_seconds int)
language plpgsql security definer set search_path = '' as $$
declare a public.qz_attempts; v_late boolean; v_score int; v_item jsonb; v_now timestamptz := now();
begin
  a := public.qz_lock_my_attempt(p_attempt);
  if a.submitted_at is not null then raise exception '막힘: 이미 제출했습니다'; end if;

  if p_responses is not null then
    if jsonb_typeof(p_responses) <> 'array' then raise exception '막힘: 답안 형식이 잘못되었습니다'; end if;
    for v_item in select * from jsonb_array_elements(p_responses) loop
      begin
        perform public.qz_put_response(p_attempt, (v_item->>'question_id')::uuid, (v_item->>'choice')::int);
      exception when invalid_text_representation then
        raise exception '막힘: 답안 형식이 잘못되었습니다';
      end;
    end loop;
  end if;

  v_late := (v_now - a.started_at) > interval '5 minutes';   -- 300초 이하는 제때 (D-4)
  if v_late then
    v_score := 0;
  else
    select count(*) into v_score
      from public.qz_responses r
      join public.qz_questions q on q.id = r.question_id
     where r.attempt_id = p_attempt and r.choice = q.correct_choice;
  end if;

  update public.qz_attempts
     set submitted_at = v_now, score = v_score, is_late = v_late
   where id = p_attempt;

  return query select
    case when v_late then '지각: 제한 시간 5분이 지나 0점으로 처리했습니다'
         else '제출: 점수 ' || v_score || '점' end,
    v_score, v_late, floor(extract(epoch from (v_now - a.started_at)))::int;
end $$;

-- 화면 이탈 1회 기록 (ATT-14)
create or replace function public.qz_record_leave(p_attempt uuid)
returns int language plpgsql security definer set search_path = '' as $$
declare a public.qz_attempts; v int;
begin
  a := public.qz_lock_my_attempt(p_attempt);
  if a.submitted_at is not null then raise exception '막힘: 이미 제출했습니다'; end if;
  update public.qz_attempts set leave_count = leave_count + 1
   where id = p_attempt returning leave_count into v;
  return v;
end $$;

-- ── 결과 ────────────────────────────────────────────────────────────────

-- 내 답안과 점수. 정답은 공개 시각(종료 + 5분) 뒤에만. 제출 전이면 rows는 빈 배열. (SC-3~7)
create or replace function public.qz_my_answers(p_contest uuid)
returns table (attempt_id uuid, submitted_at timestamptz, score int, is_late boolean,
               elapsed_seconds int, reveal_at timestamptz, revealed boolean, rows jsonb)
language sql stable security definer set search_path = '' as $$
  with base as (
    select a.*, c.ends_at + interval '5 minutes' as reveal_at,
           (now() >= c.ends_at + interval '5 minutes') as revealed
      from public.qz_attempts a
      join public.qz_contests c on c.id = a.contest_id
     where a.contest_id = p_contest and a.player_id = auth.uid()
  )
  select b.id, b.submitted_at, b.score, b.is_late,
         case when b.submitted_at is null then null
              else floor(extract(epoch from (b.submitted_at - b.started_at)))::int end,
         b.reveal_at, b.revealed,
         case when b.submitted_at is null then '[]'::jsonb else coalesce((
           select jsonb_agg(
                    jsonb_build_object(
                      'position', aq.position,
                      'body', q.body,
                      'my_choice', r.choice,
                      'my_choice_text', case when r.choice is null then null else q.choices[r.choice] end)
                    || case when b.revealed
                            then jsonb_build_object('correct_choice', q.correct_choice,
                                                    'correct_choice_text', q.choices[q.correct_choice])
                            else '{}'::jsonb end
                    order by aq.position)
             from public.qz_attempt_questions aq
             join public.qz_questions q on q.id = aq.question_id
             left join public.qz_responses r on r.attempt_id = aq.attempt_id and r.question_id = aq.question_id
            where aq.attempt_id = b.id), '[]'::jsonb) end
    from base b;
$$;

-- 순위표: 제한 시간 안에 제출한 응시만. 이메일 없음. (LB-1~4, 외부인 허용)
create or replace function public.qz_leaderboard(p_contest uuid)
returns table (rank int, display_name text, score int, elapsed_seconds int)
language sql stable security definer set search_path = '' as $$
  select (rank() over (order by s.score desc, s.elapsed asc))::int,
         s.display_name, s.score, s.elapsed
    from (select p.display_name, a.score,
                 floor(extract(epoch from (a.submitted_at - a.started_at)))::int as elapsed
            from public.qz_attempts a
            join public.qz_profiles p on p.user_id = a.player_id
           where a.contest_id = p_contest
             and a.submitted_at is not null
             and a.is_late = false) s
   order by 1, s.display_name;
$$;

-- 출제자의 응시 목록 (이탈 횟수 포함). 내 대회만. (ATT-15)
create or replace function public.qz_attempt_list(p_contest uuid)
returns table (display_name text, started_at timestamptz, submitted_at timestamptz,
               score int, is_late boolean, leave_count int, elapsed_seconds int)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.qz_contests c
                  where c.id = p_contest and c.setter_id = public.qz_uid()) then
    raise exception '막힘: 내 대회가 아닙니다';
  end if;
  return query
    select p.display_name, a.started_at, a.submitted_at, a.score, a.is_late, a.leave_count,
           case when a.submitted_at is null then null
                else floor(extract(epoch from (a.submitted_at - a.started_at)))::int end
      from public.qz_attempts a
      join public.qz_profiles p on p.user_id = a.player_id
     where a.contest_id = p_contest
     order by a.started_at;
end $$;

-- ── 실행 권한 ────────────────────────────────────────────────────────────
revoke all on function public.qz_lock_my_attempt(uuid)              from public, anon, authenticated;
revoke all on function public.qz_put_response(uuid, uuid, int)      from public, anon, authenticated;
revoke all on function public.qz_start_attempt(uuid)                from public, anon, authenticated;
revoke all on function public.qz_my_attempt(uuid)                   from public, anon, authenticated;
revoke all on function public.qz_save_response(uuid, uuid, int)     from public, anon, authenticated;
revoke all on function public.qz_submit_attempt(uuid, jsonb)        from public, anon, authenticated;
revoke all on function public.qz_record_leave(uuid)                 from public, anon, authenticated;
revoke all on function public.qz_my_answers(uuid)                   from public, anon, authenticated;
revoke all on function public.qz_leaderboard(uuid)                  from public, anon, authenticated;
revoke all on function public.qz_attempt_list(uuid)                 from public, anon, authenticated;

grant execute on function public.qz_leaderboard(uuid)               to anon, authenticated;
grant execute on function public.qz_start_attempt(uuid)             to authenticated;
grant execute on function public.qz_my_attempt(uuid)                to authenticated;
grant execute on function public.qz_save_response(uuid, uuid, int)  to authenticated;
grant execute on function public.qz_submit_attempt(uuid, jsonb)     to authenticated;
grant execute on function public.qz_record_leave(uuid)              to authenticated;
grant execute on function public.qz_my_answers(uuid)                to authenticated;
grant execute on function public.qz_attempt_list(uuid)              to authenticated;
