-- 008_fix_approval_checks.sql : 승인 검사 우회 수정 (사례 3, 리뷰어 지적 1·2·4)
-- 근거: 공고 2.5절 3번, PRD Q-5. 수정 전 커밋 e67e713, 재현 시험 db/tests/t05_review_findings.sql
--  ① 승인 뒤 자료를 바꾸면, 근거가 자료에서 사라진 승인 문항을 초안으로 되돌린다(qz_save_source)
--  ② 「비어 있음」·「서로 다름」 판단에서 앞뒤의 모든 공백 문자(줄바꿈, 탭, NBSP, 전각 공백, 폭 없는 공백)를 지운다(qz_norm)
--     근거 문장은 공백을 지운 뒤 5자 이상이어야 한다(「.」 한 글자 같은 근거를 막음)
--  ③ 선택지 배열은 1번부터 시작하는 4칸이어야 하고, 선택지 하나는 200자까지(qz_check_question_input)
--  ④ 출제자 화면에 승인한 문항의 문제도 보여 준다(qz_setter_questions)

-- 앞뒤 공백 문자를 모두 지운다. \s(공백·탭·줄바꿈 등) + NBSP(00A0) + 전각 공백(3000) + 폭 없는 공백(200B) + BOM(FEFF)
create or replace function public.qz_norm(p text)
returns text language sql immutable set search_path = '' as $$
  select regexp_replace(coalesce(p, ''), '^[\s 　​﻿]+|[\s 　​﻿]+$', '', 'g');
$$;

-- 문항 입력값 검사 (저장할 때)
create or replace function public.qz_check_question_input(
  p_body text, p_choices text[], p_correct int, p_origin text)
returns void language plpgsql immutable security definer set search_path = '' as $$
begin
  if char_length(public.qz_norm(p_body)) < 1 or char_length(p_body) > 1000 then
    raise exception '막힘: 문항 본문은 1~1000자여야 합니다';
  end if;
  if p_choices is null or array_ndims(p_choices) <> 1 or cardinality(p_choices) <> 4
     or array_lower(p_choices, 1) <> 1 then
    raise exception '막힘: 선택지는 1번부터 4번까지 4개여야 합니다';
  end if;
  if exists (select 1 from unnest(p_choices) x where char_length(coalesce(x, '')) > 200) then
    raise exception '막힘: 선택지는 하나에 200자까지입니다';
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
declare q public.qz_questions; v_source text; v_ev text; v_problems text[] := '{}';
begin
  select * into q from public.qz_questions where id = p_question;
  if not found then return '문항이 없습니다'; end if;
  select c.source_text into v_source from public.qz_contests c where c.id = q.contest_id;
  v_ev := public.qz_norm(q.evidence);

  -- Q-5a: 최상급 표현(본문 또는 선택지)이 있으면 판단 기준 필요
  if (q.body ~ '(가장|최초|최고|제일|최대|최소)'
      or exists (select 1 from unnest(q.choices) x where x ~ '(가장|최초|최고|제일|최대|최소)'))
     and public.qz_norm(q.criterion) = '' then
    v_problems := array_append(v_problems, '최상급 표현이 있어 판단 기준이 필요합니다');
  end if;
  -- Q-5b: 근거 문장이 자료에 그대로 있어야 함 (앞뒤 공백 문자만 무시, D-5)
  if v_ev = '' then
    v_problems := array_append(v_problems, '근거 문장이 비어 있습니다');
  elsif char_length(v_ev) < 5 then
    v_problems := array_append(v_problems, '근거 문장이 너무 짧습니다(공백을 빼고 5자 이상)');
  elsif strpos(coalesce(v_source, ''), v_ev) = 0 then
    v_problems := array_append(v_problems, '근거 문장이 대회의 자료에 그대로 있지 않습니다');
  end if;
  -- Q-5c: 근거의 출처 필요
  if public.qz_norm(q.evidence_source) = '' then
    v_problems := array_append(v_problems, '근거의 출처가 비어 있습니다');
  end if;
  -- Q-5d: 선택지 4개(1~4번)가 모두 비어 있지 않고 서로 달라야 함 (앞뒤 공백 문자 무시)
  if array_lower(q.choices, 1) <> 1 or cardinality(q.choices) <> 4 then
    v_problems := array_append(v_problems, '선택지는 1번부터 4번까지 4개여야 합니다');
  elsif exists (select 1 from unnest(q.choices) x where public.qz_norm(x) = '') then
    v_problems := array_append(v_problems, '비어 있는 선택지가 있습니다');
  elsif (select count(distinct public.qz_norm(x)) from unnest(q.choices) x) <> 4 then
    v_problems := array_append(v_problems, '선택지 4개가 서로 달라야 합니다');
  end if;

  if cardinality(v_problems) = 0 then return null; end if;
  return array_to_string(v_problems, ' / ');
end $$;

-- 자료 저장: 내 대회, 시작 전. 저장한 뒤 승인 조건을 더 이상 지키지 않는 승인 문항은 초안으로 되돌린다.
create or replace function public.qz_save_source(p_contest uuid, p_text text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.qz_lock_my_upcoming_contest(p_contest);
  if char_length(coalesce(p_text, '')) > 20000 then
    raise exception '막힘: 자료는 20000자까지입니다';
  end if;
  update public.qz_contests set source_text = coalesce(p_text, '') where id = p_contest;
  update public.qz_questions q set approved = false
   where q.contest_id = p_contest and q.approved
     and public.qz_question_problem(q.id) is not null;
end $$;

-- 내 대회의 문항 전체 (정답 포함). 승인한 문항의 문제도 보여 준다.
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
           public.qz_question_problem(q.id)
      from public.qz_questions q
     where q.contest_id = p_contest
     order by q.approved desc, q.created_at;
end $$;

-- 실행 권한: 새 도우미 함수는 아무도 직접 실행하지 못하게 한다. 나머지는 기존 권한을 유지하되 다시 지정한다.
revoke all on function public.qz_norm(text)                                    from public, anon, authenticated;
revoke all on function public.qz_check_question_input(text, text[], int, text) from public, anon, authenticated;
revoke all on function public.qz_question_problem(uuid)                        from public, anon, authenticated;
revoke all on function public.qz_save_source(uuid, text)                       from public, anon, authenticated;
revoke all on function public.qz_setter_questions(uuid)                        from public, anon, authenticated;
grant execute on function public.qz_save_source(uuid, text)  to authenticated;
grant execute on function public.qz_setter_questions(uuid)   to authenticated;
