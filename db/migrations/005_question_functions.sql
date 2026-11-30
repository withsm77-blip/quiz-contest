-- 005_question_functions.sql : 문항 초안, 승인, 승인 검사 (PRD Q-1~Q-6, DESIGN 3장)

-- ── 내부 도우미 ──────────────────────────────────────────────────────────

-- 문항 입력값 검사 (저장할 때). 초안이므로 승인 조건까지 요구하지는 않는다.
create or replace function public.qz_check_question_input(
  p_body text, p_choices text[], p_correct int, p_origin text)
returns void language plpgsql immutable security definer set search_path = '' as $$
begin
  if char_length(btrim(coalesce(p_body, ''))) < 1 or char_length(p_body) > 1000 then
    raise exception '막힘: 문항 본문은 1~1000자여야 합니다';
  end if;
  if p_choices is null or array_ndims(p_choices) <> 1 or cardinality(p_choices) <> 4 then
    raise exception '막힘: 선택지는 4개여야 합니다';
  end if;
  if p_correct is null or p_correct not between 1 and 4 then
    raise exception '막힘: 정답은 1~4 가운데 하나여야 합니다';
  end if;
  if p_origin is null or p_origin not in ('manual', 'ai') then
    raise exception '막힘: 잘못된 문항 출처 구분입니다';
  end if;
end $$;

-- 승인 조건 검사 (Q-5a~d). 문제가 없으면 NULL, 있으면 이유를 돌려준다.
create or replace function public.qz_question_problem(p_question uuid)
returns text language plpgsql stable security definer set search_path = '' as $$
declare q public.qz_questions; v_source text; v_problems text[] := '{}';
begin
  select * into q from public.qz_questions where id = p_question;
  if not found then return '문항이 없습니다'; end if;
  select c.source_text into v_source from public.qz_contests c where c.id = q.contest_id;

  -- Q-5a: 최상급 표현(본문 또는 선택지)이 있으면 판단 기준 필요
  if (q.body ~ '(가장|최초|최고|제일|최대|최소)'
      or exists (select 1 from unnest(q.choices) x where x ~ '(가장|최초|최고|제일|최대|최소)'))
     and btrim(q.criterion) = '' then
    v_problems := array_append(v_problems, '최상급 표현이 있어 판단 기준이 필요합니다');
  end if;
  -- Q-5b: 근거 문장이 자료에 그대로 있어야 함 (앞뒤 공백만 무시, D-5)
  if btrim(q.evidence) = '' then
    v_problems := array_append(v_problems, '근거 문장이 비어 있습니다');
  elsif strpos(coalesce(v_source, ''), btrim(q.evidence)) = 0 then
    v_problems := array_append(v_problems, '근거 문장이 대회의 자료에 그대로 있지 않습니다');
  end if;
  -- Q-5c: 근거의 출처 필요
  if btrim(q.evidence_source) = '' then
    v_problems := array_append(v_problems, '근거의 출처가 비어 있습니다');
  end if;
  -- Q-5d: 선택지 4개가 모두 비어 있지 않고 서로 달라야 함 (앞뒤 공백 무시)
  if exists (select 1 from unnest(q.choices) x where btrim(coalesce(x, '')) = '') then
    v_problems := array_append(v_problems, '비어 있는 선택지가 있습니다');
  elsif (select count(distinct btrim(x)) from unnest(q.choices) x) <> 4 then
    v_problems := array_append(v_problems, '선택지 4개가 서로 달라야 합니다');
  end if;

  if cardinality(v_problems) = 0 then return null; end if;
  return array_to_string(v_problems, ' / ');
end $$;

-- 문항 id로 그 대회를 찾아 「내 대회, 시작 전」을 확인하고 대회 행을 잠근다
create or replace function public.qz_lock_question_contest(p_question uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_contest uuid;
begin
  select q.contest_id into v_contest from public.qz_questions q where q.id = p_question;
  if v_contest is null then
    raise exception '막힘: 내 대회의 문항이 아닙니다';
  end if;
  perform public.qz_lock_my_upcoming_contest(v_contest);
  return v_contest;
end $$;

-- ── 공개 함수 (출제자용) ─────────────────────────────────────────────────

-- 내 대회의 문항 전체 (정답 포함). 내 대회가 아니면 막힘. (Q-6, SC-3: 출제자만 정답을 봄)
create or replace function public.qz_setter_questions(p_contest uuid)
returns table (id uuid, body text, choices text[], correct_choice smallint, approved boolean,
               criterion text, evidence text, evidence_source text, origin text,
               created_at timestamptz, problem text)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.qz_contests c
                  where c.id = p_contest and c.setter_id = public.qz_uid()) then
    raise exception '막힘: 내 대회가 아닙니다';
  end if;
  return query
    select q.id, q.body, q.choices, q.correct_choice, q.approved,
           q.criterion, q.evidence, q.evidence_source, q.origin, q.created_at,
           case when q.approved then null else public.qz_question_problem(q.id) end
      from public.qz_questions q
     where q.contest_id = p_contest
     order by q.approved desc, q.created_at;
end $$;

-- 문항 추가: 항상 초안으로 저장 (Q-1, Q-2, Q-3)
create or replace function public.qz_add_question(
  p_contest uuid, p_body text, p_choices text[], p_correct int,
  p_criterion text, p_evidence text, p_evidence_source text, p_origin text default 'manual')
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  perform public.qz_lock_my_upcoming_contest(p_contest);
  perform public.qz_check_question_input(p_body, p_choices, p_correct, p_origin);
  insert into public.qz_questions
    (contest_id, body, choices, correct_choice, approved, criterion, evidence, evidence_source, origin)
  values
    (p_contest, btrim(p_body), p_choices, p_correct, false,
     coalesce(p_criterion, ''), coalesce(p_evidence, ''), coalesce(p_evidence_source, ''), p_origin)
  returning qz_questions.id into v_id;
  return v_id;
end $$;

-- 문항 수정: 고치면 다시 초안이 된다 (CON-7)
create or replace function public.qz_update_question(
  p_question uuid, p_body text, p_choices text[], p_correct int,
  p_criterion text, p_evidence text, p_evidence_source text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_origin text;
begin
  perform public.qz_lock_question_contest(p_question);
  select q.origin into v_origin from public.qz_questions q where q.id = p_question;
  perform public.qz_check_question_input(p_body, p_choices, p_correct, v_origin);
  update public.qz_questions
     set body = btrim(p_body), choices = p_choices, correct_choice = p_correct,
         criterion = coalesce(p_criterion, ''), evidence = coalesce(p_evidence, ''),
         evidence_source = coalesce(p_evidence_source, ''), approved = false
   where id = p_question;
end $$;

-- 문항 삭제 (CON-7)
create or replace function public.qz_delete_question(p_question uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.qz_lock_question_contest(p_question);
  delete from public.qz_questions where id = p_question;
end $$;

-- 승인: 초안이고 Q-5a~d를 모두 지킬 때만 (Q-5, CON-7)
create or replace function public.qz_approve_question(p_question uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v_problem text;
begin
  perform public.qz_lock_question_contest(p_question);
  if (select q.approved from public.qz_questions q where q.id = p_question) then
    raise exception '막힘: 이미 승인한 문항입니다';
  end if;
  v_problem := public.qz_question_problem(p_question);
  if v_problem is not null then
    raise exception '막힘: %', v_problem;
  end if;
  update public.qz_questions set approved = true where id = p_question;
end $$;

-- 승인 취소 (CON-7)
create or replace function public.qz_unapprove_question(p_question uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.qz_lock_question_contest(p_question);
  update public.qz_questions set approved = false where id = p_question;
end $$;

-- ── 실행 권한 ────────────────────────────────────────────────────────────
revoke all on function public.qz_check_question_input(text, text[], int, text) from public, anon, authenticated;
revoke all on function public.qz_question_problem(uuid)                     from public, anon, authenticated;
revoke all on function public.qz_lock_question_contest(uuid)                from public, anon, authenticated;
revoke all on function public.qz_setter_questions(uuid)                     from public, anon, authenticated;
revoke all on function public.qz_add_question(uuid, text, text[], int, text, text, text, text) from public, anon, authenticated;
revoke all on function public.qz_update_question(uuid, text, text[], int, text, text, text)    from public, anon, authenticated;
revoke all on function public.qz_delete_question(uuid)                      from public, anon, authenticated;
revoke all on function public.qz_approve_question(uuid)                     from public, anon, authenticated;
revoke all on function public.qz_unapprove_question(uuid)                   from public, anon, authenticated;

grant execute on function public.qz_setter_questions(uuid)                  to authenticated;
grant execute on function public.qz_add_question(uuid, text, text[], int, text, text, text, text) to authenticated;
grant execute on function public.qz_update_question(uuid, text, text[], int, text, text, text)    to authenticated;
grant execute on function public.qz_delete_question(uuid)                   to authenticated;
grant execute on function public.qz_approve_question(uuid)                  to authenticated;
grant execute on function public.qz_unapprove_question(uuid)                to authenticated;
