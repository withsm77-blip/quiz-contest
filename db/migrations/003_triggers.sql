-- 003_triggers.sql : 함수에 버그가 있어도 규칙이 깨지지 않게 하는 두 번째 방어선 (DESIGN 2.2절)
-- 모든 거절 메시지는 「막힘:」으로 시작한다.

-- ROLE-3: 역할과 사용자 번호는 바꿀 수 없다
create or replace function public.qz_trg_profiles_guard()
returns trigger language plpgsql set search_path = '' as $$
begin
  if new.user_id is distinct from old.user_id or new.role is distinct from old.role then
    raise exception '막힘: 역할은 바꿀 수 없습니다';
  end if;
  return new;
end $$;
create trigger qz_profiles_guard before update on public.qz_profiles
  for each row execute function public.qz_trg_profiles_guard();

-- CON-6, CON-7, D-3: 출제자는 바뀌지 않고, 시작 시각이 지난 대회는 고치거나 지울 수 없다
create or replace function public.qz_trg_contests_guard()
returns trigger language plpgsql set search_path = '' as $$
begin
  if old.starts_at <= now() then
    raise exception '막힘: 시작한 대회는 고칠 수 없습니다';
  end if;
  if tg_op = 'UPDATE' and new.setter_id is distinct from old.setter_id then
    raise exception '막힘: 출제자는 바꿀 수 없습니다';
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end $$;
create trigger qz_contests_guard before update or delete on public.qz_contests
  for each row execute function public.qz_trg_contests_guard();

-- CON-7: 시작 시각이 지난 대회의 문항은 추가·수정·삭제·승인·승인 취소할 수 없다
create or replace function public.qz_trg_questions_guard()
returns trigger language plpgsql set search_path = '' as $$
declare v_starts timestamptz;
begin
  if tg_op = 'UPDATE' and new.contest_id is distinct from old.contest_id then
    raise exception '막힘: 문항의 대회는 바꿀 수 없습니다';
  end if;
  select c.starts_at into v_starts
    from public.qz_contests c
   where c.id = case when tg_op = 'DELETE' then old.contest_id else new.contest_id end;
  -- 대회가 함께 지워지는 중(시작 전 대회 삭제)이면 v_starts가 없을 수 있다
  if v_starts is not null and v_starts <= now() then
    raise exception '막힘: 시작한 대회의 문항은 바꿀 수 없습니다';
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end $$;
create trigger qz_questions_guard before insert or update or delete on public.qz_questions
  for each row execute function public.qz_trg_questions_guard();

-- ATT-10, SC-1, ATT-14: 응시 기록의 보호
--  · 누구의 어느 대회 응시인지, 시작 시각은 바꿀 수 없다
--  · 제출한 응시는 아무것도 바꿀 수 없다
--  · 이탈 횟수는 줄어들 수 없다
--  · 응시 기록은 지울 수 없다
create or replace function public.qz_trg_attempts_guard()
returns trigger language plpgsql set search_path = '' as $$
begin
  if tg_op = 'DELETE' then
    raise exception '막힘: 응시 기록은 지울 수 없습니다';
  end if;
  if new.id is distinct from old.id
     or new.contest_id is distinct from old.contest_id
     or new.player_id is distinct from old.player_id
     or new.started_at is distinct from old.started_at then
    raise exception '막힘: 응시의 대상과 시작 시각은 바꿀 수 없습니다';
  end if;
  if old.submitted_at is not null then
    raise exception '막힘: 제출한 응시는 바꿀 수 없습니다';
  end if;
  if new.leave_count < old.leave_count then
    raise exception '막힘: 이탈 횟수는 줄일 수 없습니다';
  end if;
  return new;
end $$;
create trigger qz_attempts_guard before update or delete on public.qz_attempts
  for each row execute function public.qz_trg_attempts_guard();

-- ATT-5: 섞은 순서는 응시를 시작할 때 한 번 정하면 바꾸거나 지울 수 없다
create or replace function public.qz_trg_attempt_questions_guard()
returns trigger language plpgsql set search_path = '' as $$
begin
  raise exception '막힘: 문항 순서는 바꿀 수 없습니다';
end $$;
create trigger qz_attempt_questions_guard before update or delete on public.qz_attempt_questions
  for each row execute function public.qz_trg_attempt_questions_guard();

-- ATT-10: 제출한 응시의 답안은 넣거나 고치거나 지울 수 없다
create or replace function public.qz_trg_responses_guard()
returns trigger language plpgsql set search_path = '' as $$
declare v_submitted timestamptz; v_attempt uuid;
begin
  v_attempt := case when tg_op = 'DELETE' then old.attempt_id else new.attempt_id end;
  if tg_op = 'UPDATE' and (new.attempt_id is distinct from old.attempt_id
                           or new.question_id is distinct from old.question_id) then
    raise exception '막힘: 답안의 대상은 바꿀 수 없습니다';
  end if;
  select a.submitted_at into v_submitted from public.qz_attempts a where a.id = v_attempt;
  if v_submitted is not null then
    raise exception '막힘: 제출한 답안은 바꿀 수 없습니다';
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end $$;
create trigger qz_responses_guard before insert or update or delete on public.qz_responses
  for each row execute function public.qz_trg_responses_guard();

-- 트리거 함수는 아무도 직접 실행할 수 없게 한다 (DESIGN 1.1절 주의)
revoke all on function public.qz_trg_profiles_guard()          from public, anon, authenticated;
revoke all on function public.qz_trg_contests_guard()          from public, anon, authenticated;
revoke all on function public.qz_trg_questions_guard()         from public, anon, authenticated;
revoke all on function public.qz_trg_attempts_guard()          from public, anon, authenticated;
revoke all on function public.qz_trg_attempt_questions_guard() from public, anon, authenticated;
revoke all on function public.qz_trg_responses_guard()         from public, anon, authenticated;
