-- db/schema.sql : 마감 판의 DB 정의 (공고 2.7.2항)
-- 대상: Supabase 프로젝트 uzvhewibxujrngrvxggb 의 public 스키마에서 qz_ 로 시작하는 객체 전부
-- 만든 방법(2026-12-11, Supabase MCP, 마이그레이션 008 적용 뒤):
--   1) 테이블·제약·인덱스·RLS·정책·테이블 권한·트리거·함수 권한을 시스템 카탈로그에서 조회해 SQL로 내보냄
--      (pg_attribute, pg_constraint, pg_get_indexdef, pg_class.relrowsecurity, pg_policies,
--       information_schema.role_table_grants, pg_get_triggerdef, has_function_privilege)
--   2) 함수 39개는 본문이 길어 db/migrations/의 최신 정의(001~008)를 모았고, DB의 실제 본문(pg_proc.prosrc)과
--      md5로 하나씩 대조해 39개 모두 같음을 확인함(다른 것 0, DB에만 있는 것 0). 008 적용 뒤 다시 내보냄
-- 정책(policy): 0개. 일부러 만들지 않았다. RLS가 켜져 있고 정책이 없으면 모든 행이 거절된다.
--   데이터 접근은 아래 SECURITY DEFINER 함수로만 한다(docs/DESIGN.md 1.1절).
-- anon·authenticated의 qz_ 테이블 직접 권한: 0건(조회로 확인).
-- 빈 DB에서 이 파일을 순서대로 실행하면 같은 구조가 만들어진다(auth.users는 Supabase가 제공).

-- ═══════════════════════════════ 1. 테이블과 제약 ═══════════════════════════════

create table public.qz_profiles (
  user_id uuid not null,
  display_name text not null,
  role text not null,
  created_at timestamp with time zone not null default now(),
  constraint qz_profiles_pkey PRIMARY KEY (user_id),
  constraint qz_profiles_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE,
  constraint qz_profiles_display_name_check CHECK (((char_length(btrim(display_name)) >= 1) AND (char_length(btrim(display_name)) <= 30))),
  constraint qz_profiles_role_check CHECK ((role = ANY (ARRAY['setter'::text, 'player'::text])))
);

create table public.qz_contests (
  id uuid not null default gen_random_uuid(),
  setter_id uuid not null,
  title text not null,
  starts_at timestamp with time zone not null,
  ends_at timestamp with time zone not null,
  source_text text not null default ''::text,
  created_at timestamp with time zone not null default now(),
  constraint qz_contests_pkey PRIMARY KEY (id),
  constraint qz_contests_setter_id_fkey FOREIGN KEY (setter_id) REFERENCES qz_profiles(user_id) ON DELETE CASCADE,
  constraint qz_contests_duration_chk CHECK ((((ends_at - starts_at) >= '00:06:00'::interval) AND ((ends_at - starts_at) <= '24:00:00'::interval))),
  constraint qz_contests_source_text_check CHECK ((char_length(source_text) <= 20000)),
  constraint qz_contests_title_check CHECK (((char_length(btrim(title)) >= 1) AND (char_length(btrim(title)) <= 100)))
);

create table public.qz_questions (
  id uuid not null default gen_random_uuid(),
  contest_id uuid not null,
  body text not null,
  choices text[] not null,
  correct_choice smallint not null,
  approved boolean not null default false,
  criterion text not null default ''::text,
  evidence text not null default ''::text,
  evidence_source text not null default ''::text,
  origin text not null default 'manual'::text,
  created_at timestamp with time zone not null default now(),
  constraint qz_questions_pkey PRIMARY KEY (id),
  constraint qz_questions_contest_id_fkey FOREIGN KEY (contest_id) REFERENCES qz_contests(id) ON DELETE CASCADE,
  constraint qz_questions_body_check CHECK (((char_length(btrim(body)) >= 1) AND (char_length(btrim(body)) <= 1000))),
  constraint qz_questions_choices_check CHECK (((cardinality(choices) = 4) AND (array_ndims(choices) = 1))),
  constraint qz_questions_correct_choice_check CHECK (((correct_choice >= 1) AND (correct_choice <= 4))),
  constraint qz_questions_criterion_check CHECK ((char_length(criterion) <= 1000)),
  constraint qz_questions_evidence_check CHECK ((char_length(evidence) <= 2000)),
  constraint qz_questions_evidence_source_check CHECK ((char_length(evidence_source) <= 500)),
  constraint qz_questions_origin_check CHECK ((origin = ANY (ARRAY['manual'::text, 'ai'::text])))
);

create table public.qz_attempts (
  id uuid not null default gen_random_uuid(),
  contest_id uuid not null,
  player_id uuid not null,
  started_at timestamp with time zone not null default now(),
  submitted_at timestamp with time zone,
  score integer,
  is_late boolean not null default false,
  leave_count integer not null default 0,
  constraint qz_attempts_pkey PRIMARY KEY (id),
  constraint qz_attempts_one_per_player UNIQUE (contest_id, player_id),
  constraint qz_attempts_contest_id_fkey FOREIGN KEY (contest_id) REFERENCES qz_contests(id) ON DELETE CASCADE,
  constraint qz_attempts_player_id_fkey FOREIGN KEY (player_id) REFERENCES qz_profiles(user_id) ON DELETE CASCADE,
  constraint qz_attempts_late_zero CHECK (((is_late = false) OR (score = 0))),
  constraint qz_attempts_leave_count_check CHECK ((leave_count >= 0)),
  constraint qz_attempts_score_check CHECK ((score >= 0)),
  constraint qz_attempts_submit_consistency CHECK ((((submitted_at IS NULL) AND (score IS NULL) AND (is_late = false)) OR ((submitted_at IS NOT NULL) AND (score IS NOT NULL) AND (submitted_at >= started_at))))
);

create table public.qz_attempt_questions (
  attempt_id uuid not null,
  question_id uuid not null,
  "position" smallint not null,
  choice_order smallint[] not null,
  constraint qz_attempt_questions_pkey PRIMARY KEY (attempt_id, question_id),
  constraint qz_attempt_questions_attempt_id_position_key UNIQUE (attempt_id, "position"),
  constraint qz_attempt_questions_attempt_id_fkey FOREIGN KEY (attempt_id) REFERENCES qz_attempts(id) ON DELETE CASCADE,
  constraint qz_attempt_questions_question_id_fkey FOREIGN KEY (question_id) REFERENCES qz_questions(id) ON DELETE CASCADE,
  constraint qz_attempt_questions_choice_order_check CHECK (((cardinality(choice_order) = 4) AND (choice_order @> ARRAY[(1)::smallint, (2)::smallint, (3)::smallint, (4)::smallint]))),
  constraint qz_attempt_questions_position_check CHECK (("position" >= 1))
);

create table public.qz_responses (
  attempt_id uuid not null,
  question_id uuid not null,
  choice smallint not null,
  constraint qz_responses_pkey PRIMARY KEY (attempt_id, question_id),
  constraint qz_responses_attempt_id_question_id_fkey FOREIGN KEY (attempt_id, question_id) REFERENCES qz_attempt_questions(attempt_id, question_id) ON DELETE CASCADE,
  constraint qz_responses_choice_check CHECK (((choice >= 1) AND (choice <= 4)))
);

-- ═══════════════════════════════ 2. 인덱스 ═══════════════════════════════

create index qz_attempts_player_idx on public.qz_attempts using btree (player_id);
create index qz_contests_setter_idx on public.qz_contests using btree (setter_id);
create index qz_contests_starts_idx on public.qz_contests using btree (starts_at);
create index qz_questions_contest_idx on public.qz_questions using btree (contest_id);

-- ═══════════════════════════════ 3. 함수 (39개) ═══════════════════════════════
-- 모두 SET search_path = ''. SECURITY DEFINER 32개, SECURITY INVOKER 7개(트리거 함수 6개, qz_norm)
-- qz_norm은 다른 함수가 쓰므로 맨 앞에 둔다.

create or replace function public.qz_norm(p text)
returns text language sql immutable set search_path = '' as $$
  select regexp_replace(coalesce(p, ''), '^[\s 　​﻿]+|[\s 　​﻿]+$', '', 'g');
$$;

create or replace function public.qz_trg_profiles_guard()
returns trigger language plpgsql set search_path = '' as $$
begin
  if new.user_id is distinct from old.user_id or new.role is distinct from old.role then
    raise exception '막힘: 역할은 바꿀 수 없습니다';
  end if;
  return new;
end $$;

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

create or replace function public.qz_trg_attempt_questions_guard()
returns trigger language plpgsql set search_path = '' as $$
begin
  raise exception '막힘: 문항 순서는 바꿀 수 없습니다';
end $$;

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

create or replace function public.qz_uid()
returns uuid language plpgsql stable security definer set search_path = '' as $$
declare v uuid := auth.uid();
begin
  if v is null then raise exception '막힘: 로그인이 필요합니다'; end if;
  return v;
end $$;

create or replace function public.qz_my_role()
returns text language plpgsql stable security definer set search_path = '' as $$
declare v text;
begin
  select p.role into v from public.qz_profiles p where p.user_id = public.qz_uid();
  if v is null then raise exception '막힘: 먼저 역할을 정하세요'; end if;
  return v;
end $$;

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

create or replace function public.qz_my_profile()
returns table (user_id uuid, display_name text, role text)
language sql stable security definer set search_path = '' as $$
  select p.user_id, p.display_name, p.role
    from public.qz_profiles p
   where p.user_id = auth.uid();
$$;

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

create or replace function public.qz_delete_contest(p_contest uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.qz_lock_my_upcoming_contest(p_contest);
  delete from public.qz_contests where id = p_contest;
end $$;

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

create or replace function public.qz_delete_question(p_question uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.qz_lock_question_contest(p_question);
  delete from public.qz_questions where id = p_question;
end $$;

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

create or replace function public.qz_unapprove_question(p_question uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.qz_lock_question_contest(p_question);
  update public.qz_questions set approved = false where id = p_question;
end $$;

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

create or replace function public.qz_save_response(p_attempt uuid, p_question uuid, p_choice int)
returns void language plpgsql security definer set search_path = '' as $$
declare a public.qz_attempts;
begin
  a := public.qz_lock_my_attempt(p_attempt);
  if a.submitted_at is not null then raise exception '막힘: 이미 제출했습니다'; end if;
  perform public.qz_put_response(p_attempt, p_question, p_choice);
end $$;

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

-- ═══════════════════════════════ 4. 트리거 (두 번째 방어선) ═══════════════════════════════

CREATE TRIGGER qz_attempt_questions_guard BEFORE DELETE OR UPDATE ON public.qz_attempt_questions FOR EACH ROW EXECUTE FUNCTION qz_trg_attempt_questions_guard();
CREATE TRIGGER qz_attempts_guard BEFORE DELETE OR UPDATE ON public.qz_attempts FOR EACH ROW EXECUTE FUNCTION qz_trg_attempts_guard();
CREATE TRIGGER qz_contests_guard BEFORE DELETE OR UPDATE ON public.qz_contests FOR EACH ROW EXECUTE FUNCTION qz_trg_contests_guard();
CREATE TRIGGER qz_profiles_guard BEFORE UPDATE ON public.qz_profiles FOR EACH ROW EXECUTE FUNCTION qz_trg_profiles_guard();
CREATE TRIGGER qz_questions_guard BEFORE INSERT OR DELETE OR UPDATE ON public.qz_questions FOR EACH ROW EXECUTE FUNCTION qz_trg_questions_guard();
CREATE TRIGGER qz_responses_guard BEFORE INSERT OR DELETE OR UPDATE ON public.qz_responses FOR EACH ROW EXECUTE FUNCTION qz_trg_responses_guard();

-- ═══════════════════════════════ 5. RLS와 테이블 권한 ═══════════════════════════════
-- 정책 0개 + 직접 권한 회수 = 브라우저(publishable 키)에서 테이블을 직접 읽거나 쓸 수 없음

alter table public.qz_attempt_questions enable row level security;
alter table public.qz_attempt_questions force row level security;
revoke all on table public.qz_attempt_questions from anon, authenticated, public;
alter table public.qz_attempts enable row level security;
alter table public.qz_attempts force row level security;
revoke all on table public.qz_attempts from anon, authenticated, public;
alter table public.qz_contests enable row level security;
alter table public.qz_contests force row level security;
revoke all on table public.qz_contests from anon, authenticated, public;
alter table public.qz_profiles enable row level security;
alter table public.qz_profiles force row level security;
revoke all on table public.qz_profiles from anon, authenticated, public;
alter table public.qz_questions enable row level security;
alter table public.qz_questions force row level security;
revoke all on table public.qz_questions from anon, authenticated, public;
alter table public.qz_responses enable row level security;
alter table public.qz_responses force row level security;
revoke all on table public.qz_responses from anon, authenticated, public;

-- ═══════════════════════════════ 6. 함수 실행 권한 ═══════════════════════════════
-- Postgres는 새 함수의 EXECUTE를 기본으로 PUBLIC에 주므로 먼저 모두 회수한다.

revoke all on function public.qz_add_question(uuid,text,text[],integer,text,text,text,text) from public, anon, authenticated;
revoke all on function public.qz_approve_question(uuid) from public, anon, authenticated;
revoke all on function public.qz_attempt_list(uuid) from public, anon, authenticated;
revoke all on function public.qz_can_attempt(uuid,uuid) from public, anon, authenticated;
revoke all on function public.qz_check_contest_times(timestamp with time zone,timestamp with time zone) from public, anon, authenticated;
revoke all on function public.qz_check_question_input(text,text[],integer,text) from public, anon, authenticated;
revoke all on function public.qz_choose_role(text,text) from public, anon, authenticated;
revoke all on function public.qz_create_contest(text,timestamp with time zone,timestamp with time zone) from public, anon, authenticated;
revoke all on function public.qz_delete_contest(uuid) from public, anon, authenticated;
revoke all on function public.qz_delete_question(uuid) from public, anon, authenticated;
revoke all on function public.qz_get_contest(uuid) from public, anon, authenticated;
revoke all on function public.qz_leaderboard(uuid) from public, anon, authenticated;
revoke all on function public.qz_list_contests() from public, anon, authenticated;
revoke all on function public.qz_lock_my_attempt(uuid) from public, anon, authenticated;
revoke all on function public.qz_lock_my_upcoming_contest(uuid) from public, anon, authenticated;
revoke all on function public.qz_lock_question_contest(uuid) from public, anon, authenticated;
revoke all on function public.qz_my_answers(uuid) from public, anon, authenticated;
revoke all on function public.qz_my_attempt(uuid) from public, anon, authenticated;
revoke all on function public.qz_my_profile() from public, anon, authenticated;
revoke all on function public.qz_my_role() from public, anon, authenticated;
revoke all on function public.qz_norm(text) from public, anon, authenticated;
revoke all on function public.qz_put_response(uuid,uuid,integer) from public, anon, authenticated;
revoke all on function public.qz_question_problem(uuid) from public, anon, authenticated;
revoke all on function public.qz_record_leave(uuid) from public, anon, authenticated;
revoke all on function public.qz_save_response(uuid,uuid,integer) from public, anon, authenticated;
revoke all on function public.qz_save_source(uuid,text) from public, anon, authenticated;
revoke all on function public.qz_setter_questions(uuid) from public, anon, authenticated;
revoke all on function public.qz_start_attempt(uuid) from public, anon, authenticated;
revoke all on function public.qz_submit_attempt(uuid,jsonb) from public, anon, authenticated;
revoke all on function public.qz_trg_attempt_questions_guard() from public, anon, authenticated;
revoke all on function public.qz_trg_attempts_guard() from public, anon, authenticated;
revoke all on function public.qz_trg_contests_guard() from public, anon, authenticated;
revoke all on function public.qz_trg_profiles_guard() from public, anon, authenticated;
revoke all on function public.qz_trg_questions_guard() from public, anon, authenticated;
revoke all on function public.qz_trg_responses_guard() from public, anon, authenticated;
revoke all on function public.qz_uid() from public, anon, authenticated;
revoke all on function public.qz_unapprove_question(uuid) from public, anon, authenticated;
revoke all on function public.qz_update_contest(uuid,text,timestamp with time zone,timestamp with time zone) from public, anon, authenticated;
revoke all on function public.qz_update_question(uuid,text,text[],integer,text,text,text) from public, anon, authenticated;

-- 외부인(anon)도 쓰는 공개 함수는 3개뿐: 대회 목록, 대회 정보, 순위표
grant execute on function public.qz_add_question(uuid,text,text[],integer,text,text,text,text) to authenticated;
grant execute on function public.qz_approve_question(uuid) to authenticated;
grant execute on function public.qz_attempt_list(uuid) to authenticated;
grant execute on function public.qz_choose_role(text,text) to authenticated;
grant execute on function public.qz_create_contest(text,timestamp with time zone,timestamp with time zone) to authenticated;
grant execute on function public.qz_delete_contest(uuid) to authenticated;
grant execute on function public.qz_delete_question(uuid) to authenticated;
grant execute on function public.qz_get_contest(uuid) to anon, authenticated;
grant execute on function public.qz_leaderboard(uuid) to anon, authenticated;
grant execute on function public.qz_list_contests() to anon, authenticated;
grant execute on function public.qz_my_answers(uuid) to authenticated;
grant execute on function public.qz_my_attempt(uuid) to authenticated;
grant execute on function public.qz_my_profile() to authenticated;
grant execute on function public.qz_record_leave(uuid) to authenticated;
grant execute on function public.qz_save_response(uuid,uuid,integer) to authenticated;
grant execute on function public.qz_save_source(uuid,text) to authenticated;
grant execute on function public.qz_setter_questions(uuid) to authenticated;
grant execute on function public.qz_start_attempt(uuid) to authenticated;
grant execute on function public.qz_submit_attempt(uuid,jsonb) to authenticated;
grant execute on function public.qz_unapprove_question(uuid) to authenticated;
grant execute on function public.qz_update_contest(uuid,text,timestamp with time zone,timestamp with time zone) to authenticated;
grant execute on function public.qz_update_question(uuid,text,text[],integer,text,text,text) to authenticated;
