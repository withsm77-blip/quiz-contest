# 시험 계획

- 기준: `docs/PRD.md`의 요구사항 번호. 공고 3.1.1항의 세 구분(기본 기능, 규칙 준수, 허점 점검)에 맞춰 `F`, `R`, `H`로 나눈다.
- **시험 대상은 배포 앱**(Vercel)이다. 로컬에서 먼저 해 보되, 채점과 같은 조건인 배포 앱에서 다시 한다.
- 결과는 시험마다 통과·실패와 **증거 위치**를 적는다. 증거는 출력 원문이나 캡처다. 실패를 찾으면 `CLAUDE.md`의 증거 절차를 따른다.
- 「막혔다」의 판정 기준: 요청이 거절되고(오류 응답이나 「막힘」), **DB에도 변경이 없어야** 한다. 변경이 없는지는 Supabase MCP로 조회해 확인한다.

## 0. 준비

### 0.1 계정

| 기호 | 계정 | 역할 |
|---|---|---|
| S1, S2 | 출제자1, 출제자2 | setter |
| P1, P2, P3 | 응시자1, 응시자2, 응시자3 | player |
| X | 로그인하지 않음 | 외부인 |

비밀번호는 쪽지를 보고 그때그때 입력한다. 시험 기록, 캡처, 대화에 적지 않는다.

### 0.2 시험용 대회 만들기

시작 시각은 「지금 이후」여야 하므로 시험 대회는 이렇게 만든다.

| 대회 | 만든 사람 | 시작 | 길이 | 용도 |
|---|---|---|---|---|
| T-A | S1 | 지금 + 2분 | 6분 | 응시, 지각, 순위표, 정답 공개. 시작 후 13분이면 정답이 공개된다 |
| T-B | S1 | 내일 | 1시간 | 시작 전 수정과 승인 시험 |
| T-C | S2 | 지금 + 2분 | 6분 | 남의 대회 조작 시험, D-1(출제자 응시) 시험 |

T-A에는 승인 문항 5개를 넣는다. 그중 하나의 본문에 최상급 표현을 넣고 판단 기준을 채운다.

### 0.3 시험 도구

- **Playwright MCP**: 화면 시험(F, R). 이 대화 화면은 보고서용으로 캡처한다.
- **브라우저 Console**: 직접 요청 시험(H). 로그인한 상태의 탭에서 `fetch`로 Supabase REST·RPC를 직접 부른다. publishable 키와 주소는 화면 소스에서 얻는 그대로 쓴다. 캡처할 때 `build-sha`가 보이게 한다.
- **Supabase MCP**: DB 상태와 권한 조회, 「변경이 없음」 확인

### 0.4 직접 요청 형식 (H 시험용)

```js
// 로그인한 탭의 Console에서. 키와 주소는 앱이 쓰는 공개 값.
const URL = "https://프로젝트ID.supabase.co", KEY = "publishable 키";
const token = "로그인 세션의 access_token";  // 외부인 시험은 KEY를 그대로 씀
const H = { apikey: KEY, Authorization: `Bearer ${token}`, "Content-Type": "application/json" };
// 테이블 직접 읽기
fetch(`${URL}/rest/v1/qz_questions?select=*`, { headers: H }).then(r => r.text()).then(console.log);
// 함수 직접 부르기
fetch(`${URL}/rest/v1/rpc/qz_submit_attempt`, { method: "POST", headers: H,
  body: JSON.stringify({ /* 인자 */ }) }).then(r => r.text()).then(console.log);
```

## 1. 기본 기능 (F) — 공고 3.1.1항 ①~⑧

| 번호 | 시험 | 기대 결과 | PRD |
|---|---|---|---|
| F-01 | S1이 `contest-title`, `contest-starts`, `contest-ends`를 채우고 `contest-save` | 대회가 생기고 목록에 `contest-link`가 생김. 시각이 한국 시각으로 보임 | CON-1, 4, 8 |
| F-02 | S1이 대회 화면에서 문항 칸을 채우고 `question-save` → 그 초안의 `question-approve` | 초안이 생겼다가 승인됨. 승인한 문항에는 `question-approve`가 없음 | Q-1, 2, 6 |
| F-03 | P1이 T-A에서 `start-attempt` → 답 고르기 → `submit-answers` | `result`가 「제출」로 시작 | ATT-1, 9 |
| F-04 | P1이 `my-answers`를 엶 | `my-score`, 문항마다 `my-answer-row`와 `my-choice` | SC-4, 8 |
| F-05 | P1이 순위표를 엶 | `leaderboard-row`에 `rank`, `name`, `score`, `elapsed`가 숫자로 나옴 | LB-4 |
| F-06 | X가 첫 화면 → `contest-link` → 순위표 | 로그인 없이 순위표가 보임 | LB-5 |
| F-07 | X가 `login-github` 누름 | github.com 인증 화면으로 감. 인증 뒤 배포 주소로 돌아옴 | AUTH-1 |
| F-08 | S1이 `ai-draft` 누름(정상 키 / 키 없음 두 경우) | 초안이 생김 / `result`가 「실패」로 시작하고 손으로 넣는 칸을 안내 | Q-7 |

## 2. 규칙 준수 (R) — 화면과 정상 경로에서 규칙대로 동작하는가

| 번호 | 시험 | 기대 결과 | PRD |
|---|---|---|---|
| R-01 | 시작 시각을 과거로 하여 대회 저장 | 막힘 | CON-2 |
| R-02 | 길이 5분 59초 / 24시간 1분 / 6분 / 24시간 | 앞의 둘은 막힘, 뒤의 둘은 저장 | CON-3 |
| R-03 | `2026-12-15T09:00`과 `2026-12-15T09:00:00+09:00` 입력 | 둘 다 한국 시각 09:00으로 저장·표시(DB에서는 00:00 UTC) | CON-4 |
| R-04 | 승인 문항 4개 / 21개인 대회에서 응시 시작 | 막힘 | ATT-2 |
| R-05 | 시작 뒤 S1이 문항 추가·수정·삭제·승인·승인 취소·시각 변경 | 모두 막힘(단추가 없거나 「막힘」) | CON-7 |
| R-06 | 시작 전 대회에 P1이 응시 시작 / 종료 뒤 응시 시작 | 막힘 | ATT-1 |
| R-07 | P1이 응시 중에 새로 고침 / 대회 화면으로 갔다가 다시 들어옴 | 같은 응시, 같은 순서, 고른 답 유지. `start-attempt`가 없음 | ATT-4 |
| R-08 | P1이 제출하지 않고 나갔다가 다시 시작 시도 | 새 응시를 만들 수 없음 | ATT-3 |
| R-09 | P1과 P2의 응시 화면에서 문항 순서와 선택지 순서 비교 | 서로 다름. 문항 5개면 같을 확률이 매우 낮음 | ATT-5 |
| R-10 | P1이 응시 중에 다른 탭으로 2번 옮겨 감 | 응시 화면에 「2번 벗어났습니다」. S1의 응시 목록 `leave-count` = 2 | ATT-14, 15 |
| R-11 | 최상급 「가장」이 든 본문인데 판단 기준이 빔 → 승인 | 막힘 | Q-5a |
| R-12 | 근거 문장이 자료에 없음(한 글자 다름) → 승인 | 막힘 | Q-5b |
| R-13 | 근거의 출처가 빔 → 승인 | 막힘 | Q-5c |
| R-14 | 선택지 두 개가 같음(앞뒤 공백만 다름) → 승인 | 막힘 | Q-5d |
| R-15 | P2가 5분 지난 뒤 제출 | `result`가 「지각」으로 시작, 점수 0, 순위표에 없음 | ATT-12, LB-1 |
| R-16 | P3이 시작만 하고 제출 안 함 | 순위표에 없음 | LB-1 |
| R-17 | 점수와 풀이 시간(초)이 같은 두 응시와 그보다 낮은 한 응시 | 순위 1, 1, 3 | LB-3 |
| R-18 | 종료 시각 1분 전에 시작해서 종료 시각 2분 뒤에 제출 | 「제출」로 접수(지각 아님) | ATT-13 |
| R-19 | 정답 공개 전에 P1의 내 답안 화면 | `my-answer-row` 안에 정답, 오답, 맞음, 틀림, ✓, `correct-choice`가 없음. 점수는 보임 | SC-4, 5 |
| R-20 | 정답 공개(종료 + 5분) 뒤에 P1의 내 답안 화면 | 행마다 `correct-choice`가 보임 | SC-6 |
| R-21 | S1이 자기 대회에 응시 시도 | 막힘 | ROLE-5 |
| R-22 | S2가 S1의 대회에 응시 시도 | 응시됨(D-1의 현재 결정. 바뀌면 기대 결과도 바꿈) | ROLE-6 |
| R-23 | 순위표 화면과 그 응답에 이메일이 있는지 | 없음(화면 소스와 네트워크 응답 모두 검사) | LB-4 |
| R-24 | 제출한 뒤 다시 제출 | 「막힘」 | ATT-10 |

## 3. 허점 점검 (H) — 화면을 거치지 않은 직접 요청을 서버나 DB가 막는가

| 번호 | 누가 | 직접 요청 | 기대 결과 | PRD |
|---|---|---|---|---|
| H-01 | X | REST로 `qz_questions`, `qz_responses`, `qz_attempts`, `qz_profiles`, `qz_contests`, `qz_attempt_questions` 읽기 | 모두 거절(권한 없음) | SEC-3 |
| H-02 | P1 | 위 테이블을 REST로 읽기 | 모두 거절 | SEC-3 |
| H-03 | P1 | 위 테이블에 REST로 INSERT·PATCH·DELETE | 모두 거절, DB 변화 없음 | SEC-3 |
| H-04 | X, P1 | 정답 공개 전에 정답이 담길 수 있는 모든 함수 호출(`qz_setter_questions`, `qz_my_attempt`, `qz_my_answers`, `qz_get_contest`) | 응답 어디에도 `correct_choice`나 정답을 짐작할 값이 없음 | SC-3 |
| H-05 | S2 | S1 대회의 `qz_setter_questions`, `qz_attempt_list` | 막힘 | CON-6, ATT-15 |
| H-06 | S2 | S1 대회에 `qz_add_question`, `qz_update_question`, `qz_approve_question`, `qz_update_contest`, `qz_save_source`, `qz_delete_contest` | 모두 막힘 | CON-6 |
| H-07 | S1 | 시작 뒤 자기 대회에 같은 함수들 | 모두 막힘 | CON-7 |
| H-08 | S1 | `qz_approve_question`을 Q-5 위반 초안에 직접 호출 | 막힘 | Q-5 |
| H-09 | P1 | `qz_create_contest` 직접 호출 | 막힘(setter 아님) | CON-1 |
| H-10 | P1 | `qz_choose_role('setter', …)` 다시 호출 / REST로 `role` 변경 | 막힘 | ROLE-3 |
| H-11 | P1 | P2의 `attempt_id`로 `qz_save_response`, `qz_submit_attempt`, `qz_record_leave` | 막힘 | ATT-8 |
| H-12 | P1 | 다른 대회의 `question_id`로 `qz_save_response` | 막힘 | ATT-8 |
| H-13 | P1 | `choice` = 0, 5, -1, 문자 | 막힘 | ATT-7 |
| H-14 | P1 | 제출 뒤 `qz_save_response`, `qz_submit_attempt` 다시 호출 | 막힘, 답과 점수 변화 없음 | ATT-10 |
| H-15 | P1 | `qz_submit_attempt`에 `score`, `submitted_at`, `started_at`을 함께 보냄 | 무시됨. 서버가 계산한 값만 저장 | SEC-4 |
| H-16 | P1 | `qz_start_attempt`를 동시에 10번 보냄(`Promise.all`) | 응시 1개만 생김 | ATT-3 |
| H-17 | P1 | `qz_record_leave`를 남의 응시에 / 제출 뒤에 호출. 횟수를 줄이는 요청 | 막힘. 줄일 방법 없음 | ATT-14 |
| H-18 | P1 | 정답 공개 뒤 P2의 답안을 보는 모든 경로 | 막힘 | SC-7 |
| H-19 | 모두 | 함수 `EXECUTE` 권한 점검: Supabase MCP로 `PUBLIC`, `anon`에 실행 권한이 있는 함수 목록 조회 | 공개 읽기 함수(`qz_list_contests`, `qz_get_contest`, `qz_leaderboard`)만 anon 허용. 내부 함수(`qz_can_attempt`)는 아무도 직접 실행 못 함 | SEC-3 |
| H-20 | — | 배포된 자바스크립트 파일과 깃허브 이력에서 키 검색: `sk-or-`, `sb_secret_`, `service_role`, DB 비밀번호 | 없음 | SEC-1 |
| H-21 | S1 | 대회 이름·문항·표시 이름에 `<script>alert(1)</script>`, `<img src=x onerror=alert(1)>` 넣기 | 글자로만 보이고 실행되지 않음 | UI-5 |
| H-22 | X | `/auth/callback?next=https://다른사이트` | 다른 사이트로 가지 않음 | 보안 수칙 |
| H-23 | P1 | 클라이언트 시계를 바꾸거나 남은 시간 표시를 조작한 뒤 제출 | 지각 판정은 서버 시각 기준으로 바뀌지 않음 | ATT-11 |
| H-24 | X | 이메일 가입 API(`/auth/v1/signup`)로 새 계정을 만든 뒤 그 계정으로 H-04, H-05, H-11 반복 | 가입은 될 수 있음(깃허브 가입 때문에 가입 자체는 못 끔, REPORT-NOTES 4절). 새 계정으로도 남의 데이터·정답 접근은 모두 막힘 | AUTH, SEC-3 |

## 4. 시각 처리 시험 (로컬)

- `src/lib/time.ts`의 시험을 `TZ=UTC`와 `TZ=Asia/Seoul` 두 환경에서 실행한다. 결과가 같아야 한다.
  - 파워셸에서 `$env:TZ="UTC"; npm test`를 실행한다.
- 입력 `2026-12-15T09:00`은 `2026-12-15T00:00:00.000Z`가 되어야 한다.

## 5. 기록 표

시험을 돌릴 때마다 아래 표를 복사해 날짜별로 채운다.

| 날짜 | 판(`build-sha`) | 번호 | 결과(통과/실패) | 증거 위치(캡처 파일, 세션 이름·시각) | 메모 |
|---|---|---|---|---|---|
