# 구현 계획

- 기준: `docs/PRD.md`(커밋 `cc1244f`), `docs/DESIGN.md`(커밋 `4aa6339`)
- 마감: **2026-12-14(월) 23:59**. 마감 뒤에는 아무것도 바꾸지 않는다.
- 원칙
  - 단계마다 **작게 커밋**한다. 단계를 마치면 「완료 확인」에 적은 것을 **직접 실행**하고, 결과를 본 뒤 다음 단계로 간다.
  - 클로드가 「됐다」고 하면 그대로 믿지 않는다. 완료 확인 결과를 내 눈으로 본다.
  - 틀린 곳을 찾으면 `CLAUDE.md`의 절차대로 처리한다. 고치기 전에 커밋하고, 증거를 남기고, 고친 뒤 커밋한다. 그리고 `docs/EVIDENCE-LOG.md`에 기록한다.
  - DB 변경은 `db/migrations/번호_이름.sql` 파일로 남기고 Supabase에 적용한다. 화면에서 손으로 고치지 않는다.

## 일정 한눈에 보기

| 날짜 | 단계 | 산출물 |
|---|---|---|
| 12/1(화) | P1 도구 준비, P2 Supabase 기초 | 에이전트·스킬·명령어, 테이블·권한 |
| 12/2(수) | P3 로그인 | 깃허브·이메일 로그인, 역할 선택, 채점용 계정 5개 |
| 12/3(목)~12/4(금) | P4 대회·문항·승인 | 대회 개최, 문항 넣기, 승인 검사 |
| 12/5(토)~12/6(일) | P5 응시·채점·순위표 | 응시 화면, 제출, 내 답안, 순위표, 응시 목록 |
| 12/7(월) | P6 AI 초안, P7 배포 | AI 초안과 실패 처리, Vercel 배포 |
| 12/8(화)~12/11(금) | P8 허점 점검과 수정 | 시험 계획 실행, 증거 수집 (12/10·11 수업 내용 반영) |
| 12/12(토) | P9 마감 문서 | `db/schema.sql`, `README.md` |
| 12/12(토)~12/13(일) | P10 보고서 | `report/` PDF |
| 12/14(월) | P11 제출 | `final` 태그, zip, 대화 기록, e-class 제출 |

일정이 밀리면 P6(AI 초안)은 「실패 처리만 확실히 동작」하는 수준으로 줄인다. P8(허점 점검)은 줄이지 않는다. 배점이 가장 크기 때문이다.

---

## P1. 개발 도구 준비 (공고 3.3절 3번, 3.2절 7번)

1. `.claude/agents/`
   - `reviewer.md`: 보안·규칙 리뷰어. PRD 번호를 기준으로, 다른 사용자의 데이터를 읽거나 고치는 경로가 있는지 본다.
   - `tester.md`: 시험 계획을 실행하는 시험 담당
2. `.claude/skills/`
   - `rls-check`: 테이블 권한, RLS, 함수 `EXECUTE` 권한을 Supabase MCP로 점검하는 절차
   - `testid-check`: 화면마다 `data-testid`를 점검하는 절차(공고 2.6.11의 코드 사용)
3. `.claude/commands/`
   - `evidence.md`: 틀린 곳을 찾았을 때의 기록 절차(커밋 → 캡처 → 증거 → 수정 → `EVIDENCE-LOG.md`)를 안내하는 명령어
4. Supabase MCP와 Playwright MCP 연결 확인

**완료 확인**: 커스텀 명령어를 한 번 실행해 동작을 확인한다. MCP 도구 목록이 보이는지도 확인한다.
**커밋**: `chore: 서브에이전트, 스킬, 커스텀 명령어 추가`

## P2. Supabase 기초: 테이블, 제약, 권한 (DESIGN 2장)

1. Supabase 프로젝트를 정한다. 강의 6장·8장에서 쓰던 것을 써도 된다. 무료 요금제의 활성 프로젝트는 2개까지이다.
2. `db/migrations/001_tables.sql`: 테이블 6개, `CHECK`, `UNIQUE`, 외래 키
3. `db/migrations/002_lockdown.sql`
   - 모든 `qz_` 테이블에 RLS를 켠다.
   - `anon`, `authenticated`의 테이블 권한을 모두 회수한다.
   - 함수 기본 `EXECUTE`를 회수한다(`ALTER DEFAULT PRIVILEGES`).
4. `db/migrations/003_triggers.sql`: 역할 변경 금지, 시작 뒤 문항 변경 금지, 제출 뒤 변경 금지
5. `.env.example`을 작성하고, `.env.local`에 값을 넣는다. `.env.local`은 커밋하지 않는다.

**완료 확인**
- Supabase MCP로 테이블, RLS 상태, 권한 목록을 조회한다. 이 대화 화면은 보고서용으로 캡처한다(공고 3.3절 4번).
- publishable 키로 `/rest/v1/qz_questions`를 직접 요청하면 거절되는지 확인한다(TEST-PLAN `H-01`).

**커밋**: `feat(db): qz_ 테이블과 권한 잠금`

## P3. 로그인과 역할 (PRD 2~3장)

1. `@supabase/ssr` 설치, `src/lib/supabase/server.ts`, `src/proxy.ts`(세션 갱신만)
2. `next.config.ts`에서 `cacheComponents`, `partialPrefetching`을 끈다(DESIGN 1.3).
3. 공통 머리글과 바닥글을 만든다. 바닥글에는 `build-sha`와 `submitter`(「2492 전수민」)가 들어간다.
4. 첫 화면에 이메일 로그인 칸을 둔다(`login-email`, `login-password`, `login-submit`).
5. 깃허브 로그인을 붙인다.
   - 깃허브에서 OAuth App을 만든다.
   - Supabase Auth의 GitHub 제공자를 켠다.
   - `/auth/callback`을 만든다.
   - 이 과정을 캡처해 둔다. 보고서에 「깃허브 로그인을 설정한 과정」으로 들어간다(공고 3.3절 7번).
6. `004_profile_functions.sql`: `qz_my_profile`, `qz_choose_role`. 그리고 `/onboarding` 화면
7. 채점용 계정 5개를 만든다.
   - Supabase 대시보드에서 Auth → Add user를 누르고 **Auto Confirm**을 켠다.
   - 비밀번호는 쪽지의 값을 쓴다. **저장소, 대화, 캡처에 남기지 않는다.**
   - `qz_profiles` 행을 넣는다. SQL은 이메일로 `user_id`를 찾아 넣고, 비밀번호는 쓰지 않는다.
8. 이메일 가입은 끄지 않는다. Supabase의 가입 허용 설정은 깃허브 로그인에도 함께 적용되기 때문이다(REPORT-NOTES 4절). 대신 새로 가입한 계정도 남의 데이터에 접근할 수 없음을 H-24로 확인한다.

**완료 확인**
- 채점용 계정 5개로 모두 로그인되는지 확인한다.
- 깃허브 로그인 → 역할 선택 → 첫 화면 흐름을 확인한다.
- 역할을 바꾸는 직접 요청이 거절되는지 확인한다(`H-10`).

**커밋**: `feat(auth): 깃허브·이메일 로그인과 역할 선택`

## P4. 대회, 자료, 문항, 승인 (PRD 4~5장)

1. `005_contest_functions.sql`: 대회 개최·수정·삭제, 자료 저장
2. `src/lib/time.ts`: 한국 시각 해석(DESIGN 4.3). `TZ=UTC`에서도 같은 결과가 나오는지 확인하는 작은 시험을 함께 만든다.
3. `/contests/new`, 첫 화면의 대회 목록(`contest-link`)
4. `006_question_functions.sql`: 문항 추가·수정·삭제, 승인(Q-5a~d 검사), 승인 취소, `qz_setter_questions`
5. `/contests/[id]` 출제자 화면: 자료 칸, 문항 넣기 칸, 초안 목록과 승인 단추

**완료 확인**
- 대회 개최, 문항 5개 넣기와 승인을 직접 해 본다(`F-01`, `F-02`).
- Q-5a~d 위반 초안의 승인이 막히는지 확인한다(`R-11`~`R-14`).
- 시작 뒤 수정이 막히는지 확인한다(`R-05`, `H-06`).

**커밋**: 기능마다 1개 이상

## P5. 응시, 채점, 내 답안, 순위표 (PRD 6~8장)

1. `007_attempt_functions.sql`: `qz_can_attempt`(응시 자격 판단의 유일한 곳), `qz_start_attempt`, `qz_my_attempt`, `qz_save_response`, `qz_submit_attempt`, `qz_record_leave`
2. `/contests/[id]` 응시 단추(`start-attempt`)와 이어 풀기 링크
3. `/contests/[id]/attempt` 응시 화면: 섞인 순서, 남은 시간, 이탈 기록, 제출
4. `008_result_functions.sql`: `qz_my_answers`, `qz_leaderboard`, `qz_attempt_list`
5. 내 답안, 순위표, 응시 목록 화면

**완료 확인**
- 응시자 계정 3개로 응시와 제출을 해 본다. 지각 1건, 동점 1건을 일부러 만든다.
- 순위표의 순위(1, 1, 3)와 지각 제외를 확인한다(`R-15`~`R-18`).
- 정답 공개 전후로 내 답안 화면을 비교한다(`R-19`, `R-20`).

**커밋**: 기능마다 1개 이상

## P6. AI 문항 초안 (PRD Q-7)

1. 오픈라우터 키를 `.env.local`과 Vercel에 넣는다. 서버 전용이며 `NEXT_PUBLIC_`을 붙이지 않는다.
2. `src/lib/ai.ts`: 시간 제한, 응답 검사, 실패 처리
3. `ai-draft` 단추 → 초안 저장 → 목록에 표시. 실패하면 「실패: …」와 손으로 넣는 칸 안내

**완료 확인**
- 정상 키로 초안이 생기는지 확인한다.
- 키를 비운 상태에서 「실패」가 나오는지 확인한다(`F-08`).
- 빌드 결과물에 키가 없는지 검사한다(`H-20`).

**커밋**: `feat(ai): AI 문항 초안과 실패 처리`

## P7. Vercel 배포

1. Vercel에 깃허브 저장소를 연결하고 Production 브랜치를 `main`으로 둔다.
2. 환경 변수를 넣는다. 공개 값 2개와 서버 전용 값 2개다.
3. Supabase Auth의 Site URL과 Redirect URL에 배포 주소를 넣는다. 깃허브 OAuth App의 콜백도 맞춘다.
4. 배포 화면에서 `build-sha`가 커밋 번호와 같은지 확인한다.

**완료 확인**
- 배포 주소에서 기본 기능 8개(`F-01`~`F-08`)를 Playwright MCP로 시험한다. 대화 화면은 보고서용으로 캡처한다(공고 3.3절 4번).
- 화면마다 공고 2.6.11의 표지 점검 코드를 실행한다.

## P8. 허점 점검과 수정 (12/10·11 수업 뒤 보강)

1. `docs/TEST-PLAN.md`의 R(규칙), H(허점) 시험을 **배포 앱**에서 모두 실행한다.
2. 리뷰어 에이전트에게 코드와 DB 함수를 검토하게 한다. 지적마다 **직접 실행해 확인**한 뒤 받아들일지 정한다. 그 근거를 기록한다(공고 3.3절 3번).
3. 틀린 곳마다 증거 절차를 따른다(`CLAUDE.md`).
4. Supabase MCP로 접근 설정을 바꾸는 작업을 클로드에게 시킨다. 이 대화 화면은 보고서용으로 캡처한다(공고 3.3절 4번 셋째).

## P9. 마감 문서

1. `db/schema.sql`: Supabase MCP로 현재 테이블, 제약, 정책, 함수, 권한을 SQL로 내보낸다(공고 2.7.2).
2. `README.md`에 아래를 적는다(공고 4.2절 2번).
   - 앱 주소
   - 역할별 쓰는 법(각 3줄 안팎)
   - 접근 제한 방식: 「2가지 방식을 함께 씀」
   - 바꾼 DB 구조(추가 테이블 `qz_attempt_questions`, 추가 열)
   - 문서 경로

## P10. 보고서 (공고 3.3절)

- `docs/REPORT-NOTES.md`와 `docs/EVIDENCE-LOG.md`를 재료로 쓴다.
- 「보고서 작성 지침」 형식을 따르고, PDF를 `report/`에 둔다.

## P11. 제출 (공고 4.1절)

1. `git status`가 깨끗한지 확인한다 → `git tag final` → `git push origin main --tags`
2. `git clone . ..\제출용`으로 복사본을 만들고 `tar`로 압축한다. 그 zip 안에 `.git/HEAD`가 있는지 확인한다.
3. 과제에 쓴 클로드 세션을 모두 내보낸다. 1시간에 6회까지 되므로 세션이 많으면 시간을 나눈다. 내보낸 zip들을 하나로 묶는다.
4. e-class 「직접 작성」 칸에 순서대로 3줄을 적는다. 저장소 주소, 배포 주소, 「Supabase 주소 publishable 키」 순이다.
5. 첨부 파일 3개를 낸다.
6. 마감 뒤에 할 일
   - 12/15 08:00 전에 저장소를 공개로 바꾼다.
   - 12/15·16 아침에 DB가 일시정지되지 않았는지 확인한다. 깨우는 것만 허용된다.
   - 그 밖에는 **아무것도 바꾸지 않는다.**
