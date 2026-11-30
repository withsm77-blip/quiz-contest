---
name: testid-check
description: 화면마다 공고 2.6절의 data-testid가 있어야 할 곳에 있는지 점검한다. 화면을 만들거나 바꾼 뒤, 배포 전에 쓴다.
---

# testid-check: 채점용 표지 점검

## 1. 코드에서 찾기
`src/`에서 `data-testid="..."` 값을 모두 모은다. 공고 2.6.11의 `ALL` 목록에 없는 이름(오타 의심)을 따로 뽑는다.

## 2. 화면에서 확인하기
Playwright MCP로 아래 화면을 열고, 각 화면에서 공고 2.6.11의 점검 코드(`docs/assignment-notice.md` 311~334줄)를 `browser_evaluate`로 실행한다. 콘솔 출력 원문을 보여 준다.

| 화면 | 상태 | 있어야 할 표지 |
|---|---|---|
| `/` | 로그아웃 | login-email, login-password, login-submit, login-github, contest-link, build-sha, submitter |
| `/` | 출제자 로그인 | logout, contest-new(또는 개최 칸), contest-link, build-sha, submitter |
| `/contests/new` | 출제자 | contest-title, contest-starts, contest-ends, contest-save |
| `/contests/[id]` | 내 대회, 시작 전 | source-text, ai-draft, question-body, question-choice-1~4, question-correct, question-criterion, question-evidence, question-evidence-source, question-save, question-approve(초안이 있을 때), leaderboard-link |
| `/contests/[id]` | 응시 가능, 응시 전 | start-attempt, leaderboard-link |
| `/contests/[id]/attempt` | 응시 중 | attempt-question, answer-choice(문항마다 4개), submit-answers |
| `/contests/[id]/my-answers` | 제출 후 | my-answers, my-score, my-answer-row, my-choice |
| `/contests/[id]/leaderboard` | 외부인 | leaderboard-row, rank, name, score, elapsed |
| 응시 목록 | 출제자 | leave-count |

## 3. 추가 확인
- `answer-choice`가 문항마다 정확히 4개인가
- `rank`, `score`, `elapsed`의 글이 숫자만으로 되어 있는가(`/^\d+$/`)
- 정답 공개 전 `my-answer-row` 안에 「정답」, 「오답」, 「맞음」, 「틀림」, ✓, `correct-choice`가 없는가
- 이어 풀기 링크에 `start-attempt`가 붙어 있지 않은가

결과는 화면별로 「있어야 할 표지 중 빠진 것」, 「오타 의심」, 「추가 확인 실패」로 나눠 보고한다. 실행하지 못한 화면은 「실행 못 함」이라고 적는다.
