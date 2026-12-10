# 시험 기록 (docs/TEST-PLAN.md의 번호)

## 2026-12-09 20:51~20:53 KST · 배포 앱 `https://quiz-contest-five.vercel.app` · 판(build-sha) `2ad08ed`

도구: Playwright MCP(브라우저에서 화면 조작과 `fetch` 직접 요청). 증거: 이 세션의 대화 기록(Playwright `browser_evaluate` 출력 원문).

| 번호 | 시험 | 결과 | 근거(출력 원문 요약) |
|---|---|---|---|
| (2.6.11) | 로그아웃 첫 화면 표지 점검 코드 | 통과 | ①에 login-email, login-password, login-submit, login-github, contest-link, build-sha, submitter / ② 오타 의심 0개 / build-sha `2ad08ed`, submitter `2492 전수민` |
| F-06 | 외부인: 첫 화면 → 대회 링크 → 순위표 | 통과 | 로그인 안 함(logout 없음), 순위표 행 1개 `1 응시자1 3 97` |
| LB-4 | 순위표 rank·score·elapsed는 숫자만, 이메일 없음 | 통과 | `numbers_only: true`, 화면에 `@` 없음 |
| CON-5 | 배포(UTC 서버)에서도 한국 시각 표시 | 통과 | 시험 대회 3이 20:15~20:30으로 표시(DB는 11:15~11:30 UTC) |
| H-01 | 외부인이 publishable 키로 qz_ 테이블 6개 직접 읽기 | 막힘 | 6개 모두 `401 … 42501 permission denied` |
| H-03 | 외부인이 qz_attempts 점수, qz_profiles 역할을 PATCH | 막힘 | 둘 다 `401 … 42501` |
| H-04 | 외부인이 정답 함수 qz_setter_questions 호출 | 막힘 | `401 permission denied for function qz_setter_questions` |
| H-04 | 외부인용 qz_get_contest 응답에 정답·자료가 있는가 | 없음 | 키 13개 중 정답 관련 없음, `source_text: null` |
| LB-4 | 외부인용 qz_leaderboard 응답 | 통과 | `rank, display_name, score, elapsed_seconds`만, 이메일 없음 |
| H-19 | 외부인이 내부 함수 qz_can_attempt, qz_question_problem 호출 | 막힘 | 둘 다 `401 permission denied for function` |
| H-14 | 외부인이 qz_submit_attempt 호출 | 막힘 | `401 permission denied for function qz_submit_attempt` |
| H-20 | 배포된 JS 9개(약 476KB)와 HTML에서 비밀 값 검색 | 없음 | `sk-or-`, `sb_secret_`, `service_role`, `OPENROUTER_API_KEY`, 채점용 비밀번호 앞부분 검색 결과 0건 |

## 2026-12-09 21:02~21:05 KST · 배포 앱 · 판 `ae1202b` · 출제자1로 로그인(사용자가 Playwright 창에서 직접 로그인)

| 번호 | 시험 | 결과 | 근거(출력 원문 요약) |
|---|---|---|---|
| F-01, R-03 | `contest-new` → 이름·`contest-starts` `2026-12-09T21:20`·`contest-ends` `2026-12-09T21:30` → `contest-save` | 통과 | 대회 화면으로 이동, 「21:20 (한국 시각) ~ 21:30」, 정답 공개 21:35로 표시. Vercel(UTC 서버)에서도 한국 시각으로 해석 |
| F-08 | 자료 입력 → `ai-draft` | 통과(초안 생성) | `result` 「저장: AI 초안 5개를 만들었습니다…」, 초안 5개 |
| R-11 | AI 초안 1번(본문 「가장」, 판단 기준 없음) `question-approve` | 막힘 | `result` 「막힘: 최상급 표현이 있어 판단 기준이 필요합니다」. AI에 판단 기준을 쓰라고 지시했지만 AI가 빠뜨렸고, 앱의 승인 검사가 막음 |
| R-12 | 직접 넣은 초안(근거 `1,948m`, 자료는 `1,947m`) 승인 | 막힘 | 「막힘: 근거 문장이 대회의 자료에 그대로 있지 않습니다」 |
| F-02 | 직접 넣은 문항(한글 창제) 저장 → 승인, AI 초안 4개 승인 | 통과 | 「저장: 승인했습니다」, 「승인한 문항 5개」, 남은 초안 2개(막힌 것) |
| — | 화면의 `result` 개수 | 1개 | 단추가 많아도 result는 하나 |
| H-10 | 출제자1 토큰으로 `qz_choose_role('player')` / 테이블 PATCH로 role 변경 | 막힘 | 「막힘: 역할은 이미 정해졌고 바꿀 수 없습니다」 / `403 42501` |
| H-01 | 로그인 사용자 토큰으로 `qz_questions.correct_choice` 직접 읽기 | 막힘 | `403 42501` |
| R-21 | 출제자1이 자기 대회 `qz_start_attempt` | 막힘 | 「막힘: 자기가 만든 대회에는 응시할 수 없습니다」 (화면에는 `start-attempt` 단추 자체가 없음) |
| CON-2, 3 | 과거 시작 / 길이 5분 대회를 함수로 직접 개최 | 막힘 | 「막힘: 시작 시각은 지금 이후여야 합니다」 / 「막힘: 대회 길이는 6분 이상 24시간 이하여야 합니다」 |
| SEC-4 | `setter_id`를 끼워 넣어 개최 | 막힘 | `404 PGRST202`: 그런 인자를 받는 함수가 없음(출제자는 로그인 정보로만 정해짐) |

## 2026-12-09 21:07 KST · 배포 앱 · 판 `ae1202b` · 응시자1로 로그인, 대회 시작(21:20) 전

| 번호 | 시험 | 결과 | 근거 |
|---|---|---|---|
| R-06 | 시작 전 대회에서 `start-attempt` | 막힘 | `result` 「막힘: 아직 시작하지 않은 대회입니다」 |
| — | 응시자 화면에 출제자용 칸이 있는가 | 없음 | `question-body` 없음 |
| H-04 | 응시자 토큰으로 정답 함수 `qz_setter_questions` | 막힘 | 「막힘: 내 대회가 아닙니다」 |
| H-09 | 응시자 토큰으로 `qz_create_contest` | 막힘 | 「막힘: 출제자만 대회를 개최할 수 있습니다」 |
| H-06 | 응시자 토큰으로 출제자1 대회 자료 변경 | 막힘 | 「막힘: 내 대회가 아닙니다」 |
| H-05 | 응시자 토큰으로 응시 목록(이탈 횟수) 조회 | 막힘 | 「막힘: 내 대회가 아닙니다」 |

## 2026-12-09 21:20~21:23 KST · 배포 앱 · 판 `df9adab` · 응시자1, 대회 「배포 시험 A」 진행 중

| 번호 | 시험 | 결과 | 근거 |
|---|---|---|---|
| F-03 일부 | `start-attempt` | 통과 | 응시 화면으로 이동, `attempt-question` 5개, 문항마다 `answer-choice` 4개, 화면에 정답 정보 없음, 남은 시간 4:58(서버 계산) |
| R-07 | 답 3개 고른 뒤 새로 고침 | 통과 | 같은 문항·선택지 순서, 고른 답 3개 유지, `start-attempt` 없음, 남은 시간 이어짐(4:37) |
| ATT-14 | Playwright로 탭을 새로 열었다 돌아옴 | **시험 방법이 맞지 않음** | 횟수 0. 이때 `document.visibilityState`는 `visible`이었음: Playwright는 탭을 바꿔도 페이지를 숨김 상태로 만들지 않음. 같은 화면에서 `blur` 사건 → 1번, `visibilitychange`(hidden) 사건 → 2번으로 늘어남을 확인. 사용자가 실제 브라우저에서 한 수동 시험(12/09 20:1x)에서는 3번 기록됨 |
| ATT-3, H-16 | 같은 대회 `qz_start_attempt` 5번 동시 요청 | 막힘 | 5개 모두 「막힘: 이 대회에는 이미 응시했습니다」 |
| H-04 | 응시 중 `qz_my_answers`에 정답 | 없음 | 응답에 `correct` 없음 |
| H-15 | `qz_submit_attempt`에 `score` 끼워 넣기 | 막힘 | `404 PGRST202`(그런 인자가 없음) |
| **F-03** | 답 5개(4개 정답) → `submit-answers` | **실패** | `result` 「제출…」이 나오지 않음. 화면이 「응시 완료」로 바뀌고 result 표지가 사라짐 → 사례 2번(EVIDENCE-LOG) |
| SC-4, SC-5 | 내 답안(정답 공개 전) | 통과 | `my-score` 4, `my-answer-row` 5개, 행 안에 정답·오답·맞음·틀림·✓·`correct-choice` 0건, `my-choice` 5개 |

## 2026-12-09 21:30~21:31 KST · 사례 2 수정 배포 확인

| 판 | 시험 | 결과 |
|---|---|---|
| `8edf1df` (수정 전) | 응시자1이 제출한 응시 화면 다시 열기 | `result` 없음, 「응시 완료 / 이미 답안을 제출했습니다…」 |
| `79b475c` (수정 뒤) | 같은 화면 다시 열기 | `result` 「제출: 점수 4점」 |

## 2026-12-11 01:39~01:55 KST · 배포 앱 · 판 `79b475c` · 대회 「배포 시험 B」(01:44~01:50, 정확히 6분)

출제자1·응시자3·응시자2를 Playwright의 서로 다른 격리 세션에서 동시에 로그인(로그인은 사용자가 직접).

| 번호 | 시험 | 결과 | 근거 |
|---|---|---|---|
| CON-3 | 길이 정확히 6분 대회를 화면으로 개최 | 통과 | 01:44~01:50 저장, 정답 공개 01:55 표시 |
| (2.6.4) | 자료를 넣고 `source-save`는 누르지 않은 채 `question-save` → 승인 | 통과 | 근거 검사를 통과해 5개 모두 승인됨(자료가 문항 저장과 함께 저장됨) |
| **F-03 (사례 2 재확인)** | 응시자2가 응시 → 답 5개 → `submit-answers` | **통과** | `getByText('제출:')` 즉시 나타남, `result` 「제출: 점수 4점」 |
| R-15, ATT-12 | 응시자3이 01:45:20에 시작, 01:50:44에 제출(5분 초과, 대회 종료 시각도 지남) | 통과 | 응시 화면 「제한 시간 5분이 지났습니다. 지금 제출하면 지각으로 0점 처리됩니다」, 제출 단추는 눌림, `result` 「지각: 제한 시간 5분이 지나 0점으로 처리했습니다」 |
| ATT-15 | 출제자1의 응시 목록 | 통과 | 응시자3 「지각 제출 / 0」, 응시자2 「제출(13초) / 4」, `leave-count` 칸 2개 |
| LB-1 | 순위표 | 통과 | `1 응시자2 4 13`만 있음(지각한 응시자3 없음) |
| SC-5 | 정답 공개 전(01:51) 응시자2 내 답안 | 통과 | `my-score` 4, 행 5개, `correct-choice` 0개, 행 안의 금지어 0건 |
| SC-6 | 정답 공개 뒤(01:55:16) 같은 화면 | 통과 | 행마다 `correct-choice` 표시: 「내 답 1446년 / 정답 1443년」 등 5행 |

