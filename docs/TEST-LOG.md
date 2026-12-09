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
