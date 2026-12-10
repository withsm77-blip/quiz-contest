# 설계 — 공정한 온라인 퀴즈 대회 웹 앱

- 기준: `docs/PRD.md`(커밋 `cc1244f`), `docs/assignment-notice.md`(커밋 `bbdad1a`)
- 요구사항 번호(`ATT-3` 등)는 PRD의 번호이다.

## 1. 전체 구조

```mermaid
flowchart LR
  B[브라우저] -- "페이지 요청 / 서버 액션" --> N[Next.js 서버<br/>Vercel]
  B -- "로그인만<br/>(깃허브 OAuth, 이메일)" --> SA[Supabase Auth]
  N -- "사용자 JWT로 RPC 호출" --> DB[(Supabase Postgres<br/>qz_ 테이블 + RLS + 함수)]
  N -- "서버 환경 변수의 키로 호출" --> OR[오픈라우터 AI]
```

### 1.1 접근 제한 방식: **두 가지를 함께 씀** (강의 7장 방식 + 8장 방식)

| 층 | 하는 일 |
|---|---|
| ① Next.js 서버 (7장 방식) | 페이지와 서버 액션이 로그인 사용자에게 보여 줄 데이터만 골라 브라우저로 보낸다. 정답(`correct_choice`)은 공개 조건을 만족할 때만 응답에 넣는다. |
| ② DB 함수 (규칙의 실제 집행) | 모든 읽기·쓰기는 `qz_`로 시작하는 Postgres 함수(RPC)로만 한다. 함수가 `auth.uid()`와 서버 시각 `now()`로 역할, 소유권, 시각, 상태를 검사한다. |
| ③ 테이블 권한 + RLS (8장 방식, 마지막 방어선) | 모든 `qz_` 테이블에 **RLS를 켜고**, `anon`·`authenticated` 역할의 테이블 직접 권한(SELECT/INSERT/UPDATE/DELETE)을 **모두 회수**한다. 브라우저가 publishable 키로 `/rest/v1/qz_questions`를 직접 불러도 거절된다. |
| ④ 제약·트리거 (데이터 무결성) | `UNIQUE`, `CHECK`, 외래 키, 변경 금지 트리거로 함수에 버그가 있어도 규칙이 깨지지 않게 한다. |

**이렇게 정한 까닭**
- RLS는 **행** 단위로만 막는다. 같은 행의 `correct_choice` **열**만 숨기기 어렵고, 「시작 뒤 수정 금지」나 「5분 제한」 같은 시각 규칙을 정책식으로 쓰면 실수하기 쉽다.
- 그래서 규칙은 함수 한 곳에 모으고, 테이블은 직접 접근 자체를 닫는다.
- Next.js 서버만 믿으면 브라우저가 Supabase로 직접 보내는 요청을 막을 수 없다. 반대로 DB만 믿으면 서버가 실수로 데이터를 더 보낼 수 있다. 그래서 두 층을 함께 쓴다.

**주의(허점이 생기기 쉬운 곳)**
- Postgres는 새 함수의 `EXECUTE` 권한을 기본으로 `PUBLIC`에 준다. 모든 함수에서 `REVOKE EXECUTE ... FROM PUBLIC, anon, authenticated`를 먼저 하고, 필요한 역할에만 다시 `GRANT`한다.
- `SECURITY DEFINER` 함수에는 `SET search_path = ''`를 주고, 테이블을 `public.qz_...`처럼 스키마와 함께 쓴다.
- 함수 안의 오류는 `막힘: …` 형식의 메시지로 통일한다. 서버가 그대로 `result`에 보여 준다.

### 1.2 키와 환경 변수

| 이름 | 위치 | 브라우저 노출 |
|---|---|---|
| `NEXT_PUBLIC_SUPABASE_URL` | `.env.local`, Vercel | 허용 |
| `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` | `.env.local`, Vercel | 허용 (publishable 키) |
| `OPENROUTER_API_KEY` | `.env.local`, Vercel (서버 전용) | **금지** |
| `OPENROUTER_MODEL` | `.env.local`, Vercel | — |
| `NEXT_PUBLIC_VERCEL_GIT_COMMIT_SHA` | Vercel이 자동으로 넣음 | 허용 |

- **Supabase secret 키는 앱에서 쓰지 않는다.** 채점용 계정은 Supabase 대시보드에서 만든다. 그러면 키가 샐 경로 자체가 없다.
- `.env.example`에 이름만 적고 값은 비운다.

### 1.3 Next.js 설정

- `next.config.ts`에서 `cacheComponents`와 `partialPrefetching`을 **켜지 않는다**(Next.js 16의 기본값이 꺼짐).
  - 까닭: 이 앱의 거의 모든 화면은 로그인 사용자와 현재 시각에 따라 달라진다. 캐시된 화면이 다른 사용자에게 보이면 정답이나 남의 데이터가 샐 수 있다.
  - 모든 페이지를 요청할 때마다 서버에서 새로 만든다.
- Supabase 연결은 `@supabase/ssr`로 쿠키 세션을 쓴다. Next.js 16에서는 `middleware.ts` 대신 `src/proxy.ts`에서 세션을 갱신한다.
- 권한 판단은 `proxy.ts`가 아니라 DB 함수가 한다. `proxy.ts`는 세션 갱신만 한다.

## 2. DB 설계

### 2.1 ER 다이어그램

```mermaid
erDiagram
  auth_users ||--o| qz_profiles : "user_id"
  qz_profiles ||--o{ qz_contests : "setter_id"
  qz_contests ||--o{ qz_questions : "contest_id"
  qz_contests ||--o{ qz_attempts : "contest_id"
  qz_profiles ||--o{ qz_attempts : "player_id"
  qz_attempts ||--o{ qz_attempt_questions : "attempt_id"
  qz_questions ||--o{ qz_attempt_questions : "question_id"
  qz_attempts ||--o{ qz_responses : "attempt_id"
  qz_questions ||--o{ qz_responses : "question_id"

  qz_profiles {
    uuid user_id PK
    text display_name
    text role "setter | player"
  }
  qz_contests {
    uuid id PK
    uuid setter_id FK
    text title
    timestamptz starts_at
    timestamptz ends_at
    text source_text "추가: 대회의 자료"
  }
  qz_questions {
    uuid id PK
    uuid contest_id FK
    text body
    text_arr choices "4개"
    smallint correct_choice "1~4"
    boolean approved
    text criterion "추가: 판단 기준"
    text evidence "추가: 근거 문장"
    text evidence_source "추가: 근거의 출처"
    text origin "추가: manual | ai"
  }
  qz_attempts {
    uuid id PK
    uuid contest_id FK
    uuid player_id FK
    timestamptz started_at
    timestamptz submitted_at
    int score
    boolean is_late "추가"
    int leave_count "추가"
  }
  qz_attempt_questions {
    uuid attempt_id PK
    uuid question_id PK
    smallint position "추가 테이블: 섞은 문항 순서"
    smallint_arr choice_order "섞은 선택지 순서"
  }
  qz_responses {
    uuid attempt_id PK
    uuid question_id PK
    smallint choice "1~4"
  }
```

### 2.2 테이블 정의 (공고 2.7.3항 필수 열 + 추가 열)

**`qz_profiles`**
- `user_id uuid PK` → `auth.users(id)` ON DELETE CASCADE
- `display_name text NOT NULL`, 1~30자
- `role text NOT NULL CHECK (role IN ('setter','player'))`
- 행은 역할을 고를 때 처음 만들어진다. 행이 없으면 「역할 미정」으로 본다.
- 트리거로 `role` 변경을 막는다(`ROLE-3`).

**`qz_contests`**
- `id uuid PK DEFAULT gen_random_uuid()`
- `setter_id uuid NOT NULL` → `qz_profiles(user_id)`
- `title text NOT NULL`, 1~100자
- `starts_at timestamptz NOT NULL`, `ends_at timestamptz NOT NULL`
- `CHECK (ends_at - starts_at BETWEEN interval '6 minutes' AND interval '24 hours')` (`CON-3`)
- 추가 열: `source_text text NOT NULL DEFAULT ''` (`Q-4`), `created_at timestamptz DEFAULT now()`
- 「시작 시각이 지금보다 뒤」(`CON-2`)는 CHECK로 쓸 수 없다. 시간이 지나면 거짓이 되기 때문이다. 그래서 함수가 검사한다.

**`qz_questions`**
- `id uuid PK`, `contest_id uuid NOT NULL` → `qz_contests(id)` ON DELETE CASCADE
- `body text NOT NULL`
- `choices text[] NOT NULL CHECK (cardinality(choices) = 4)`
- `correct_choice smallint NOT NULL CHECK (correct_choice BETWEEN 1 AND 4)`
- `approved boolean NOT NULL DEFAULT false`
- 추가 열: `criterion text NOT NULL DEFAULT ''`, `evidence text NOT NULL DEFAULT ''`, `evidence_source text NOT NULL DEFAULT ''`, `origin text NOT NULL DEFAULT 'manual' CHECK (origin IN ('manual','ai'))`, `created_at`
- 트리거: 대회 시작 시각이 지난 뒤의 INSERT/UPDATE/DELETE를 막는다(`CON-7`). 함수에 이어 두 번째 방어선이다.

**`qz_attempts`**
- `id uuid PK`, `contest_id` → `qz_contests(id)`, `player_id` → `qz_profiles(user_id)`
- `started_at timestamptz NOT NULL DEFAULT now()`
- `submitted_at timestamptz` (NULL이면 미제출)
- `score int` (NULL이면 미제출), `CHECK (score >= 0)`
- 추가 열: `is_late boolean NOT NULL DEFAULT false`, `leave_count int NOT NULL DEFAULT 0 CHECK (leave_count >= 0)`
- `UNIQUE (contest_id, player_id)`: 동시에 요청해도 응시는 1개뿐이다(`ATT-3`).
- 트리거: 한 번 채워진 `submitted_at`·`score`·`is_late`는 바꿀 수 없다(`ATT-10`, `SC-1`).

**`qz_attempt_questions`** (추가 테이블, `ATT-5`)
- `attempt_id` → `qz_attempts(id)` ON DELETE CASCADE, `question_id` → `qz_questions(id)`, `PK (attempt_id, question_id)`
- `position smallint NOT NULL`: 이 응시에서 보여 줄 순서(1부터)
- `choice_order smallint[] NOT NULL`: 예 `{3,1,4,2}`는 화면의 첫 선택지가 원래 3번이라는 뜻이다.
- 응시를 시작할 때 서버가 한 번 만들고 다시 바꾸지 않는다. 새로 고침해도 같은 순서가 보인다(`ATT-4`).
- 이 응시에 쓸 문항 목록 자체이기도 하다. 응답은 이 테이블에 있는 문항에만 저장할 수 있다(`ATT-8`).

**`qz_responses`**
- `attempt_id` → `qz_attempts(id)`, `question_id` → `qz_questions(id)`, `PK (attempt_id, question_id)`
- `choice smallint NOT NULL CHECK (choice BETWEEN 1 AND 4)`: 섞기 전 번호(`ATT-7`)
- 복합 외래 키 `(attempt_id, question_id)` → `qz_attempt_questions`: 남의 대회 문항에는 답할 수 없다.

## 3. DB 함수 (RPC)

모든 함수는 `SECURITY DEFINER`, `SET search_path = ''`이다. 위반하면 `RAISE EXCEPTION '막힘: …'`을 낸다.

| 함수 | 실행 권한 | 검사·동작 | 요구사항 |
|---|---|---|---|
| `qz_my_profile()` | authenticated | 내 프로필(없으면 NULL) | ROLE-4 |
| `qz_choose_role(role, display_name)` | authenticated | 프로필이 이미 있으면 막힘. 아니면 생성 | ROLE-2, 3 |
| `qz_list_contests()` | anon, authenticated | id, 제목, 시각, 출제자 이름, 상태 | CON-8 |
| `qz_get_contest(id)` | anon, authenticated | 공개 정보 + 승인 문항 수 + 내 응시 상태. **문항 본문·정답 없음** | CON-5 |
| `qz_create_contest(title, starts, ends)` | authenticated | setter인가, starts > now(), 길이 6분~24시간 | CON-1~3 |
| `qz_update_contest(id, title, starts, ends)` | authenticated | 내 대회인가, 아직 시작 전인가, 새 시각도 조건을 지키는가 | CON-6, 7 |
| `qz_delete_contest(id)` | authenticated | 내 대회, 시작 전 | D-3 |
| `qz_save_source(id, text)` | authenticated | 내 대회, 시작 전 | Q-4, D-3 |
| `qz_setter_questions(contest_id)` | authenticated | 내 대회일 때만 정답 포함 전체 문항 | Q-6 |
| `qz_add_question(contest_id, body, choices, correct, criterion, evidence, evidence_source, origin)` | authenticated | 내 대회, 시작 전. `approved = false`로 저장 | Q-1~3 |
| `qz_update_question(id, …)` / `qz_delete_question(id)` | authenticated | 내 대회, 시작 전. 수정하면 다시 초안이 됨 | CON-7 |
| `qz_approve_question(id)` | authenticated | 내 대회, 시작 전, 초안인가, **Q-5a~d 검사** | Q-5 |
| `qz_unapprove_question(id)` | authenticated | 내 대회, 시작 전 | CON-7 |
| `qz_can_attempt(contest_id, user_id)` | (내부 전용) | **응시 자격 판단의 유일한 곳**: player이거나, 남의 대회의 setter인가 | ROLE-5, 6, D-1 |
| `qz_start_attempt(contest_id)` | authenticated | 자격, 시작 ≤ now() < 종료, 승인 문항 5~20개, 기존 응시 없음 → 응시와 섞은 순서 생성 | ATT-1~3, 5 |
| `qz_my_attempt(contest_id)` | authenticated | 내 응시와 섞인 문항·선택지(정답 제외), 남은 시간(서버 계산), 이탈 횟수, 저장된 답 | ATT-4, 6, 11 |
| `qz_save_response(attempt_id, question_id, choice)` | authenticated | 내 응시, 미제출, 이 응시의 문항 | ATT-7, 8 |
| `qz_submit_attempt(attempt_id, responses jsonb)` | authenticated | 내 응시, 미제출 → 답 저장, `submitted_at = now()`, 지각 판정, 점수 계산 | ATT-9~13, SC-1, 2 |
| `qz_record_leave(attempt_id)` | authenticated | 내 응시, 미제출 → `leave_count + 1` | ATT-14 |
| `qz_my_answers(contest_id)` | authenticated | 내 답, 점수, 지각 여부. **정답은 now() ≥ 종료 + 5분일 때만** | SC-3~7 |
| `qz_leaderboard(contest_id)` | anon, authenticated | 제출, 지각 아님만. `RANK()`로 순위. 이름·점수·시간만, 이메일 없음 | LB-1~4 |
| `qz_attempt_list(contest_id)` | authenticated | 내 대회일 때만. 응시자 이름, 시작·제출 시각, 점수, 지각, 이탈 횟수 | ATT-15 |

**채점 규칙 세부**
- 지각: `submitted_at - started_at > interval '5 minutes'`이면 지각이다(D-4: 300초 이하는 제때). 지각이면 `score = 0`, `is_late = true`.
- 풀이 시간: `floor(extract(epoch FROM submitted_at - started_at))::int`
- 순위: `RANK() OVER (ORDER BY score DESC, elapsed ASC)`. 같은 점수·같은 초는 같은 순위가 되고, 다음 순위는 건너뛴다(1, 1, 3).
- 정답 공개 시각: `ends_at + interval '5 minutes'`
- 승인 검사(Q-5):
  - 최상급: `body`나 `choices`의 어느 하나가 `'가장|최초|최고|제일|최대|최소'`와 맞으면, `btrim(criterion) <> ''`여야 한다.
  - 근거: `btrim(evidence) <> ''`이고, `strpos(source_text, btrim(evidence)) > 0`이어야 한다.
  - 출처: `btrim(evidence_source) <> ''`
  - 선택지: 4개 모두 `btrim(x) <> ''`이고, `btrim`한 값의 서로 다른 개수가 4여야 한다.

## 4. 화면 설계

### 4.1 화면 목록과 흐름

```mermaid
flowchart TD
  H["/ 첫 화면<br/>대회 목록, 로그인"] --> C["/contests/[id] 대회 화면"]
  H --> L["/login"]
  L --> O["/onboarding 역할 선택(첫 로그인)"]
  H --> N["/contests/new 대회 개최(출제자)"]
  N --> C
  C --> A["/contests/[id]/attempt 응시 화면"]
  A --> M["/contests/[id]/my-answers 내 답안"]
  C --> M
  C --> R["/contests/[id]/leaderboard 순위표"]
  C --> P["/contests/[id]/attempts 응시 목록(출제자)"]
```

- 모든 화면 아래에 공통 바닥글이 있다: `build-sha`, `submitter`, 첫 화면 링크.
- 모든 화면 위에 공통 머리글이 있다: 앱 이름(첫 화면 링크), 로그인 상태, `logout`.
- 깃허브 로그인 복귀 주소는 `/auth/callback`이다. 여기서 세션을 만든 뒤 프로필이 없으면 `/onboarding`으로, 있으면 `/`로 간다.
  - 복귀 뒤 이동할 주소는 **같은 사이트 안의 경로만** 허용한다(열린 리디렉트 방지).

### 4.2 `data-testid` 배치 (공고 2.6절)

| 화면 | 표지 |
|---|---|
| 공통 머리글·바닥글 | `logout`(로그인 시), `build-sha`, `submitter` |
| `/` 첫 화면 | `login-email`, `login-password`, `login-submit`, `login-github`(로그아웃 상태), `contest-link`(대회마다), `contest-new`(출제자) |
| `/contests/new` | `contest-title`, `contest-starts`, `contest-ends`, `contest-save`, `result` |
| `/contests/[id]` 출제자(내 대회) | 시각 수정 칸(시작 전, 표지 없음: 대회 개최 화면의 표지와 겹치지 않게 함), `source-text`, `source-save`, `ai-draft`, `question-body`, `question-choice-1~4`, `question-correct`, `question-criterion`, `question-evidence`, `question-evidence-source`, `question-save`, 초안마다 `question-approve`, 「응시 목록」 링크, `leaderboard-link`, `result` |
| `/contests/[id]` 응시 가능한 사용자 | `start-attempt`(응시 전에만), 이어 풀기 링크(**표지 없음**), `my-answers-link`(제출 후), `leaderboard-link`, `result` |
| `/contests/[id]` 외부인 | 대회 정보, `leaderboard-link` |
| `/contests/[id]/attempt` | `attempt-question`(보이는 순서), 문항마다 `answer-choice` 4개, 이탈 횟수 안내, 남은 시간, `submit-answers`, `result` |
| `/contests/[id]/my-answers` | `my-answers` 안에 `my-score`, 문항마다 `my-answer-row`(그 안에 `my-choice`, 공개 뒤에만 `correct-choice`) |
| `/contests/[id]/leaderboard` | `leaderboard-row`(그 안에 `rank`, `name`, `score`, `elapsed`) |
| `/contests/[id]/attempts` | 응시마다 `leave-count` |

- `result`에 쓰는 첫 낱말은 「제출」, 「지각」, 「막힘」, 「실패」 넷 중 하나이다(공고 2.6.6).
- `rank`, `score`, `elapsed` 안에는 숫자만 쓴다. 단위는 바깥 머리글에 쓴다.
- `my-answer-row` 안에는 정답 공개 전에 「정답」, 「오답」, 「맞음」, 「틀림」, ✓를 쓰지 않는다. 열 머리글도 행 바깥에 둔다.

### 4.3 시각 처리 (`CON-4`)

- 서버 액션이 시각 칸의 글을 받아 이렇게 처리한다.
  - `2026-12-15T09:00`처럼 오프셋이 없으면 `+09:00`을 붙여 해석한다.
  - `2026-12-15T09:00:00+09:00`처럼 오프셋이 있으면 그대로 해석한다.
  - 그 밖의 형식은 「막힘: 시각 형식」으로 처리한다.
- DB에는 `timestamptz`(UTC 기준)로 저장한다. 화면에는 `Asia/Seoul`로 바꿔 보여 준다.
- Vercel 서버의 시간대(UTC)와 상관없이 결과가 같아야 한다. 시험 계획에서 `TZ=UTC`로 확인한다.

### 4.4 응시 화면 동작

- 서버가 `qz_my_attempt` 결과로 화면을 만든다. 남은 시간은 **서버가 계산한 초**를 받아 브라우저에서 표시만 줄여 간다.
- 선택지를 누를 때마다 `qz_save_response`로 저장한다. 새로 고침해도 고른 답이 남는다.
- `visibilitychange`(숨김)와 `blur`가 일어나면 `qz_record_leave`를 부르고, 안내 문구의 횟수를 갱신한다.
  - 한 번의 이탈에 두 사건이 함께 일어날 수 있다. 짧은 간격(1초) 안의 중복은 1번으로 센다.
- 제출하면 `qz_submit_attempt`를 부르고 `result`에 서버가 정한 결과를 보여 준다. 「제출: 점수 N점」이나 「지각: 0점 처리」 같은 식이다.
- 남은 시간이 0이 되어도 자동 제출하지 않는다. 그 뒤에 누른 제출은 지각으로 접수한다(`ATT-12`).

## 5. AI 문항 초안 (`Q-7`)

- 서버 액션 `generateDrafts(contestId)`가 동작한다.
  1. 내 대회이고 시작 전인지 확인한다. 실제 확인은 `qz_setter_questions`로 한다.
  2. DB에 저장된 `source_text`를 읽는다. 화면의 값을 믿지 않는다.
  3. 오픈라우터 `chat/completions`를 시간 제한 20초로 부른다. JSON으로 `[{body, choices[4], correct_choice, criterion, evidence, evidence_source}]`을 달라고 요청한다.
  4. 응답을 검사한다. 배열인지, 선택지가 4개인지, 정답이 1~4인지 본다. 통과한 것만 `qz_add_question(..., origin='ai')`로 **초안** 저장한다.
- 다음 경우는 모두 실패로 본다.
  - 키 없음
  - 네트워크 오류
  - 시간 초과
  - HTTP 오류
  - JSON 오류
  - 유효한 문항 0개
- 실패하면 `result`에 「실패: AI 초안을 만들지 못했습니다. 아래 칸에 문항을 직접 입력하세요.」를 보여 준다.
- AI가 만든 초안도 승인할 때 똑같이 Q-5 검사를 받는다. 근거 문장이 자료에 그대로 없으면 승인이 막힌다.

## 6. 저장소 구조 (예정)

```
src/
  app/
    layout.tsx, page.tsx            # 첫 화면
    login/  onboarding/  auth/callback/route.ts
    contests/new/
    contests/[id]/page.tsx  attempt/  my-answers/  leaderboard/  attempts/
  components/                       # 머리글, 바닥글, 양식
  lib/
    supabase/server.ts, client.ts   # @supabase/ssr
    time.ts                         # 한국 시각 해석
    ai.ts                           # 오픈라우터 호출
  proxy.ts                          # 세션 갱신만
db/
  schema.sql                        # 마감 판 DB 정의 (MCP로 내보냄)
  migrations/                       # 단계별 SQL
.claude/
  agents/  skills/  commands/
docs/
```
