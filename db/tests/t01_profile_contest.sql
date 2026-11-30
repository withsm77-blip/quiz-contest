-- t01_profile_contest.sql : 003·004 마이그레이션 시험 (Supabase SQL 편집기나 MCP execute_sql로 실행)
-- 가짜 사용자 2명을 만들어 역할을 바꿔 가며 함수를 부르고, 마지막에 결과를 오류로 내보내
-- 모든 변경을 되돌린다(시험 데이터가 DB에 남지 않음).
-- 결과 줄에 「!!기대와 다름」이 있으면 실패다.
-- 2026-11-30 첫 실행: T01~T24 모두 기대대로 (Claude 세션 대화 기록에 원문 있음)
do $test$
declare
  r text[] := '{}';
  a uuid := gen_random_uuid();
  b uuid := gen_random_uuid();
  c1 uuid; c_started uuid; v text;
begin
  insert into auth.users (id, email, aud, role) values
    (a, 'qz-test-a@example.invalid', 'authenticated', 'authenticated'),
    (b, 'qz-test-b@example.invalid', 'authenticated', 'authenticated');

  -- ── 외부인(anon) ──
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  execute 'set local role anon';
  begin perform * from public.qz_list_contests(); r := array_append(r, 'T01 anon list_contests: 허용 (기대 허용)'); exception when others then r := array_append(r, 'T01 anon list_contests: 거절 ' || sqlerrm); end;
  begin perform public.qz_create_contest('x', now()+interval '1 hour', now()+interval '2 hour'); r := array_append(r, 'T02 anon create_contest: 허용 !!기대와 다름'); exception when others then r := array_append(r, 'T02 anon create_contest: 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_can_attempt(gen_random_uuid(), a); r := array_append(r, 'T03 anon qz_can_attempt 직접: 허용 !!기대와 다름'); exception when others then r := array_append(r, 'T03 anon qz_can_attempt 직접: 거절 [' || sqlerrm || ']'); end;
  execute 'reset role';

  -- ── A (프로필 없음 → 출제자) ──
  perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin perform public.qz_create_contest('x', now()+interval '1 hour', now()+interval '2 hour'); r := array_append(r, 'T04 역할 없는 A create: 허용 !!기대와 다름'); exception when others then r := array_append(r, 'T04 역할 없는 A create: 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_choose_role('setter', '시험출제자'); r := array_append(r, 'T05 A setter 선택: 허용 (기대 허용)'); exception when others then r := array_append(r, 'T05 A setter 선택: 거절 ' || sqlerrm); end;
  begin perform public.qz_choose_role('player', '바꾸기'); r := array_append(r, 'T06 A 역할 다시 선택: 허용 !!기대와 다름'); exception when others then r := array_append(r, 'T06 A 역할 다시 선택: 거절 [' || sqlerrm || ']'); end;
  begin update public.qz_profiles set role = 'player' where user_id = a; r := array_append(r, 'T07 A 테이블 직접 role 변경: 허용 !!기대와 다름'); exception when others then r := array_append(r, 'T07 A 테이블 직접 role 변경: 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_create_contest('과거 시작', now()-interval '1 minute', now()+interval '10 minute'); r := array_append(r, 'T08 과거 시작: 허용 !!기대와 다름'); exception when others then r := array_append(r, 'T08 과거 시작: 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_create_contest('5분59초', now()+interval '1 hour', now()+interval '1 hour 5 minutes 59 seconds'); r := array_append(r, 'T09 길이 5분59초: 허용 !!기대와 다름'); exception when others then r := array_append(r, 'T09 길이 5분59초: 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_create_contest('24시간1분', now()+interval '1 hour', now()+interval '25 hours 1 minute'); r := array_append(r, 'T10 길이 24시간1분: 허용 !!기대와 다름'); exception when others then r := array_append(r, 'T10 길이 24시간1분: 거절 [' || sqlerrm || ']'); end;
  begin c1 := public.qz_create_contest('정확히6분', now()+interval '1 hour', now()+interval '1 hour 6 minutes'); r := array_append(r, 'T11 길이 정확히 6분: 허용 (기대 허용)'); exception when others then r := array_append(r, 'T11 길이 6분: 거절 ' || sqlerrm); end;
  begin perform public.qz_create_contest('정확히24시간', now()+interval '1 hour', now()+interval '25 hours'); r := array_append(r, 'T12 길이 정확히 24시간: 허용 (기대 허용)'); exception when others then r := array_append(r, 'T12 길이 24시간: 거절 ' || sqlerrm); end;
  begin perform public.qz_save_source(c1, '자료 본문입니다.'); r := array_append(r, 'T13 A 자기 대회 자료 저장: 허용 (기대 허용)'); exception when others then r := array_append(r, 'T13 자료 저장: 거절 ' || sqlerrm); end;
  select g.source_text into v from public.qz_get_contest(c1) g; r := array_append(r, 'T14 A가 본 자기 대회 자료: ' || coalesce(v, 'NULL') || ' (기대 보임)');
  execute 'reset role';

  -- ── B (응시자) ──
  perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  perform public.qz_choose_role('player', '시험응시자');
  begin perform public.qz_create_contest('B가 개최', now()+interval '1 hour', now()+interval '2 hour'); r := array_append(r, 'T15 응시자 create: 허용 !!기대와 다름'); exception when others then r := array_append(r, 'T15 응시자 create: 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_update_contest(c1, '탈취', now()+interval '1 hour', now()+interval '2 hour'); r := array_append(r, 'T16 B가 A 대회 수정: 허용 !!기대와 다름'); exception when others then r := array_append(r, 'T16 B가 A 대회 수정: 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_save_source(c1, '덮어쓰기'); r := array_append(r, 'T17 B가 A 대회 자료 저장: 허용 !!기대와 다름'); exception when others then r := array_append(r, 'T17 B가 A 대회 자료 저장: 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_delete_contest(c1); r := array_append(r, 'T18 B가 A 대회 삭제: 허용 !!기대와 다름'); exception when others then r := array_append(r, 'T18 B가 A 대회 삭제: 거절 [' || sqlerrm || ']'); end;
  select g.source_text into v from public.qz_get_contest(c1) g; r := array_append(r, 'T19 B가 본 A 대회 자료: ' || coalesce(v, 'NULL') || ' (기대 NULL)');
  begin update public.qz_contests set title = '직접' where id = c1; r := array_append(r, 'T20 B 테이블 직접 수정: 허용 !!기대와 다름'); exception when others then r := array_append(r, 'T20 B 테이블 직접 수정: 거절 [' || sqlerrm || ']'); end;
  execute 'reset role';

  -- ── 외부인이 본 A 대회 자료 ──
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  execute 'set local role anon';
  select g.source_text into v from public.qz_get_contest(c1) g; r := array_append(r, 'T21 외부인이 본 A 대회 자료: ' || coalesce(v, 'NULL') || ' (기대 NULL)');
  execute 'reset role';

  -- ── 트리거(두 번째 방어선): postgres 권한으로도 막히는가 ──
  insert into public.qz_contests (setter_id, title, starts_at, ends_at)
  values (a, '이미 시작', now()-interval '1 minute', now()+interval '10 minute') returning id into c_started;
  begin update public.qz_contests set ends_at = ends_at + interval '1 minute' where id = c_started; r := array_append(r, 'T22 시작한 대회 수정(트리거): 허용 !!기대와 다름'); exception when others then r := array_append(r, 'T22 시작한 대회 수정(트리거): 거절 [' || sqlerrm || ']'); end;
  begin insert into public.qz_questions (contest_id, body, choices, correct_choice) values (c_started, 'q', array['1','2','3','4'], 1); r := array_append(r, 'T23 시작한 대회 문항 추가(트리거): 허용 !!기대와 다름'); exception when others then r := array_append(r, 'T23 시작한 대회 문항 추가(트리거): 거절 [' || sqlerrm || ']'); end;
  begin update public.qz_profiles set role = 'player' where user_id = a; r := array_append(r, 'T24 role 변경(트리거): 허용 !!기대와 다름'); exception when others then r := array_append(r, 'T24 role 변경(트리거): 거절 [' || sqlerrm || ']'); end;

  raise exception E'시험 결과(모두 되돌림)\n%', array_to_string(r, E'\n');
end $test$;
