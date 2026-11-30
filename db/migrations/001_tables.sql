-- 001_tables.sql : qz_ 테이블, 제약, 외래 키 (DESIGN 2.2절)
-- 공고 2.7.3항의 필수 테이블·열 이름을 그대로 쓰고, 필요한 열과 테이블을 더한다.

create table public.qz_profiles (
  user_id      uuid primary key references auth.users(id) on delete cascade,
  display_name text not null check (char_length(btrim(display_name)) between 1 and 30),
  role         text not null check (role in ('setter', 'player')),
  created_at   timestamptz not null default now()
);

create table public.qz_contests (
  id          uuid primary key default gen_random_uuid(),
  setter_id   uuid not null references public.qz_profiles(user_id) on delete cascade,
  title       text not null check (char_length(btrim(title)) between 1 and 100),
  starts_at   timestamptz not null,
  ends_at     timestamptz not null,
  source_text text not null default '' check (char_length(source_text) <= 20000),   -- 추가: 대회의 자료 (Q-4)
  created_at  timestamptz not null default now(),
  -- CON-3: 대회 길이 6분 이상 24시간 이하
  constraint qz_contests_duration_chk
    check (ends_at - starts_at between interval '6 minutes' and interval '24 hours')
);
create index qz_contests_setter_idx on public.qz_contests(setter_id);
create index qz_contests_starts_idx on public.qz_contests(starts_at);

create table public.qz_questions (
  id              uuid primary key default gen_random_uuid(),
  contest_id      uuid not null references public.qz_contests(id) on delete cascade,
  body            text not null check (char_length(btrim(body)) between 1 and 1000),
  choices         text[] not null check (cardinality(choices) = 4 and array_ndims(choices) = 1),
  correct_choice  smallint not null check (correct_choice between 1 and 4),
  approved        boolean not null default false,
  criterion       text not null default '' check (char_length(criterion) <= 1000),        -- 추가: 판단 기준
  evidence        text not null default '' check (char_length(evidence) <= 2000),         -- 추가: 근거 문장
  evidence_source text not null default '' check (char_length(evidence_source) <= 500),  -- 추가: 근거의 출처
  origin          text not null default 'manual' check (origin in ('manual', 'ai')),      -- 추가: 만든 방법
  created_at      timestamptz not null default now()
);
create index qz_questions_contest_idx on public.qz_questions(contest_id);

create table public.qz_attempts (
  id           uuid primary key default gen_random_uuid(),
  contest_id   uuid not null references public.qz_contests(id) on delete cascade,
  player_id    uuid not null references public.qz_profiles(user_id) on delete cascade,
  started_at   timestamptz not null default now(),
  submitted_at timestamptz,
  score        int check (score >= 0),
  is_late      boolean not null default false,                         -- 추가: 지각 제출
  leave_count  int not null default 0 check (leave_count >= 0),        -- 추가: 화면 이탈 횟수
  -- ATT-3: 한 대회에 한 번만 응시
  constraint qz_attempts_one_per_player unique (contest_id, player_id),
  -- 제출 상태의 일관성: 제출 전에는 점수 없음, 제출 후에는 점수 있음
  constraint qz_attempts_submit_consistency check (
    (submitted_at is null and score is null and is_late = false)
    or (submitted_at is not null and score is not null and submitted_at >= started_at)
  ),
  -- 지각이면 0점
  constraint qz_attempts_late_zero check (is_late = false or score = 0)
);
create index qz_attempts_player_idx on public.qz_attempts(player_id);

-- 추가 테이블: 응시마다 섞은 문항 순서와 선택지 순서 (ATT-5)
create table public.qz_attempt_questions (
  attempt_id   uuid not null references public.qz_attempts(id) on delete cascade,
  question_id  uuid not null references public.qz_questions(id) on delete cascade,
  position     smallint not null check (position >= 1),
  choice_order smallint[] not null check (
    cardinality(choice_order) = 4 and choice_order @> array[1,2,3,4]::smallint[]
  ),
  primary key (attempt_id, question_id),
  unique (attempt_id, position)
);

create table public.qz_responses (
  attempt_id  uuid not null,
  question_id uuid not null,
  choice      smallint not null check (choice between 1 and 4),   -- 섞기 전 번호 (ATT-7)
  primary key (attempt_id, question_id),
  -- ATT-8: 이 응시에 나온 문항에만 답할 수 있음
  foreign key (attempt_id, question_id)
    references public.qz_attempt_questions(attempt_id, question_id) on delete cascade
);
