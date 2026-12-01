-- t03_attempts.sql : 006 마이그레이션(응시·제출·채점·순위표) 시험. 마지막에 결과를 오류로 내보내 모두 되돌린다.
-- 결과 줄에 「!!기대와 다름」이 있으면 실패다.
-- 시험 준비용 조회(섞인 문항 목록)는 관리자 권한으로 한다. 응시자 권한으로는 테이블을 직접 읽을 수 없기 때문이다.
do $test$
declare
  r text[] := '{}';
  s1 uuid := gen_random_uuid(); s2 uuid := gen_random_uuid();
  p1 uuid := gen_random_uuid(); p2 uuid := gen_random_uuid(); p3 uuid := gen_random_uuid();
  p4 uuid := gen_random_uuid(); p5 uuid := gen_random_uuid();
  c uuid; c4 uuid; c21 uuid; cf uuid; ce uuid; cx uuid;
  a1 uuid; a2 uuid; a3 uuid; a4 uuid; a5 uuid; qx uuid; q uuid;
  j jsonb; v text; n int; o1 text; o2 text; resp jsonb;
begin
  -- ── 준비(관리자 권한): 사용자, 대회, 승인 문항. 시각을 옮기려고 트리거를 잠시 끈다. ──
  insert into auth.users (id, email, aud, role)
  select x, 'qz-test-' || x || '@example.invalid', 'authenticated', 'authenticated'
    from unnest(array[s1, s2, p1, p2, p3, p4, p5]) x;
  insert into public.qz_profiles values
    (s1, '시험출제자1', 'setter'), (s2, '시험출제자2', 'setter'),
    (p1, '시험응시자1', 'player'), (p2, '시험응시자2', 'player'), (p3, '시험응시자3', 'player'),
    (p4, '시험응시자4', 'player'), (p5, '시험응시자5', 'player');
  alter table public.qz_contests disable trigger qz_contests_guard;
  alter table public.qz_questions disable trigger qz_questions_guard;
  insert into public.qz_contests (setter_id, title, starts_at, ends_at) values
    (s1, '진행 중 5문항', now() - interval '1 minute', now() + interval '1 hour') returning id into c;
  insert into public.qz_contests (setter_id, title, starts_at, ends_at) values
    (s1, '진행 중 4문항', now() - interval '1 minute', now() + interval '1 hour') returning id into c4;
  insert into public.qz_contests (setter_id, title, starts_at, ends_at) values
    (s1, '진행 중 21문항', now() - interval '1 minute', now() + interval '1 hour') returning id into c21;
  insert into public.qz_contests (setter_id, title, starts_at, ends_at) values
    (s1, '시작 전', now() + interval '1 hour', now() + interval '2 hour') returning id into cf;
  insert into public.qz_contests (setter_id, title, starts_at, ends_at) values
    (s1, '종료됨', now() - interval '2 hour', now() - interval '1 hour') returning id into ce;
  insert into public.qz_contests (setter_id, title, starts_at, ends_at) values
    (s2, '다른 대회', now() - interval '1 minute', now() + interval '1 hour') returning id into cx;
  -- 정답은 모두 1번(섞기 전 번호)
  insert into public.qz_questions (contest_id, body, choices, correct_choice, approved)
  select cc, '문항 ' || g, array['정답' || g, '오답A' || g, '오답B' || g, '오답C' || g], 1, true
    from (values (c, 5), (c4, 4), (c21, 21), (cf, 5), (ce, 5), (cx, 5)) t(cc, k), generate_series(1, k) g;
  select id into qx from public.qz_questions where contest_id = cx limit 1;
  alter table public.qz_contests enable trigger qz_contests_guard;
  alter table public.qz_questions enable trigger qz_questions_guard;

  -- ── P1: 응시 시작, 중복 시작, 화면 데이터 ──
  perform set_config('request.jwt.claims', json_build_object('sub', p1, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin a1 := public.qz_start_attempt(c); r := array_append(r, 'A01 P1 응시 시작: 허용 (기대 허용)'); exception when others then r := array_append(r, 'A01 P1 응시 시작: 거절 !!기대와 다름 ' || sqlerrm); end;
  begin perform public.qz_start_attempt(c); r := array_append(r, 'A02 P1 같은 대회 다시 시작(ATT-3): 허용 !!기대와 다름'); exception when others then r := array_append(r, 'A02 P1 다시 시작(ATT-3): 거절 [' || sqlerrm || ']'); end;
  select m.questions into j from public.qz_my_attempt(c) m;
  r := array_append(r, 'A03 P1 응시 화면 문항 수: ' || jsonb_array_length(j) || ' (기대 5), 선택지 수(첫 문항): ' || jsonb_array_length(j->0->'choices') || ' (기대 4)');
  r := array_append(r, 'A04 P1 응시 화면에 정답 정보: ' || case when j::text ilike '%correct%' then '있음 !!기대와 다름' else '없음 (기대 없음)' end);
  o1 := (select string_agg(x->>'body' || ':' || (select string_agg(y->>'no', '') from jsonb_array_elements(x->'choices') y), ',') from jsonb_array_elements(j) x);
  begin perform public.qz_start_attempt(c4); r := array_append(r, 'A05 승인 4개 대회 시작(ATT-2): 허용 !!기대와 다름'); exception when others then r := array_append(r, 'A05 승인 4개(ATT-2): 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_start_attempt(c21); r := array_append(r, 'A06 승인 21개 대회 시작(ATT-2): 허용 !!기대와 다름'); exception when others then r := array_append(r, 'A06 승인 21개(ATT-2): 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_start_attempt(cf); r := array_append(r, 'A07 시작 전 대회(ATT-1): 허용 !!기대와 다름'); exception when others then r := array_append(r, 'A07 시작 전 대회(ATT-1): 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_start_attempt(ce); r := array_append(r, 'A08 종료된 대회(ATT-1): 허용 !!기대와 다름'); exception when others then r := array_append(r, 'A08 종료된 대회(ATT-1): 거절 [' || sqlerrm || ']'); end;
  execute 'reset role';

  -- ── P2: 시작, 섞기 비교 ──
  perform set_config('request.jwt.claims', json_build_object('sub', p2, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  a2 := public.qz_start_attempt(c);
  select m.questions into j from public.qz_my_attempt(c) m;
  o2 := (select string_agg(x->>'body' || ':' || (select string_agg(y->>'no', '') from jsonb_array_elements(x->'choices') y), ',') from jsonb_array_elements(j) x);
  -- 주의: A09는 응시자끼리만 비교한다. 한 응시 안에서 문항별로 섞였는지는 t04_choice_shuffle.sql이 검사한다(006의 버그를 이 줄이 놓쳤음).
  r := array_append(r, 'A09 P1과 P2의 문항·선택지 순서(ATT-5): ' || case when o1 = o2 then '같음 (우연일 확률 매우 낮음, 다시 실행해 볼 것)' else '다름 (기대 다름)' end);
  r := array_append(r, '    P1 순서: ' || o1);
  r := array_append(r, '    P2 순서: ' || o2);
  execute 'reset role';

  -- ── P1: 남의 응시·남의 문항·잘못된 번호, 이탈 기록 ──
  perform set_config('request.jwt.claims', json_build_object('sub', p1, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  execute 'reset role';  -- 시험 준비용 조회는 관리자 권한으로(응시자는 이 테이블을 직접 못 읽음)
  select question_id into q from public.qz_attempt_questions where attempt_id = a2 limit 1;
  execute 'set local role authenticated';
  begin perform public.qz_save_response(a2, q, 1); r := array_append(r, 'A10 P1이 P2 응시에 답 저장(H-11): 허용 !!기대와 다름'); exception when others then r := array_append(r, 'A10 P1이 P2 응시에 답 저장(H-11): 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_save_response(a1, qx, 1); r := array_append(r, 'A11 다른 대회 문항에 답(H-12): 허용 !!기대와 다름'); exception when others then r := array_append(r, 'A11 다른 대회 문항에 답(H-12): 거절 [' || sqlerrm || ']'); end;
  execute 'reset role';  -- 시험 준비용 조회는 관리자 권한으로(응시자는 이 테이블을 직접 못 읽음)
  select question_id into q from public.qz_attempt_questions where attempt_id = a1 limit 1;
  execute 'set local role authenticated';
  begin perform public.qz_save_response(a1, q, 5); r := array_append(r, 'A12 선택지 번호 5(H-13): 허용 !!기대와 다름'); exception when others then r := array_append(r, 'A12 선택지 번호 5(H-13): 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_save_response(a1, q, 0); r := array_append(r, 'A13 선택지 번호 0(H-13): 허용 !!기대와 다름'); exception when others then r := array_append(r, 'A13 선택지 번호 0(H-13): 거절 [' || sqlerrm || ']'); end;
  perform public.qz_record_leave(a1);
  n := public.qz_record_leave(a1);
  r := array_append(r, 'A14 P1 이탈 2번 기록 뒤 횟수: ' || n || ' (기대 2)');
  begin perform public.qz_record_leave(a2); r := array_append(r, 'A15 P1이 P2 이탈 기록(H-17): 허용 !!기대와 다름'); exception when others then r := array_append(r, 'A15 P1이 P2 이탈 기록(H-17): 거절 [' || sqlerrm || ']'); end;
  begin update public.qz_attempts set leave_count = 0 where id = a1; r := array_append(r, 'A16 P1이 테이블로 이탈 횟수 0으로(H-17): 허용 !!기대와 다름'); exception when others then r := array_append(r, 'A16 테이블로 이탈 횟수 조작(H-17): 거절 [' || sqlerrm || ']'); end;
  -- 모두 정답(섞기 전 1번)으로 제출
  execute 'reset role';  -- 시험 준비용 조회는 관리자 권한으로(응시자는 이 테이블을 직접 못 읽음)
  select jsonb_agg(jsonb_build_object('question_id', aq.question_id, 'choice', 1)) into resp from public.qz_attempt_questions aq where aq.attempt_id = a1;
  execute 'set local role authenticated';
  select s.result into v from public.qz_submit_attempt(a1, resp) s;
  r := array_append(r, 'A17 P1 제출 결과: ' || v || ' (기대 「제출: 점수 5점」)');
  begin perform public.qz_submit_attempt(a1, null); r := array_append(r, 'A18 P1 다시 제출(R-24): 허용 !!기대와 다름'); exception when others then r := array_append(r, 'A18 P1 다시 제출(R-24): 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_save_response(a1, q, 2); r := array_append(r, 'A19 제출 뒤 답 바꾸기(H-14): 허용 !!기대와 다름'); exception when others then r := array_append(r, 'A19 제출 뒤 답 바꾸기(H-14): 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_record_leave(a1); r := array_append(r, 'A20 제출 뒤 이탈 기록: 허용 !!기대와 다름'); exception when others then r := array_append(r, 'A20 제출 뒤 이탈 기록: 거절 [' || sqlerrm || ']'); end;
  begin update public.qz_attempts set score = 99 where id = a1; r := array_append(r, 'A21 테이블로 점수 조작(H-15): 허용 !!기대와 다름'); exception when others then r := array_append(r, 'A21 테이블로 점수 조작(H-15): 거절 [' || sqlerrm || ']'); end;
  select m.rows into j from public.qz_my_answers(c) m;
  r := array_append(r, 'A22 정답 공개 전 내 답안: 행 ' || jsonb_array_length(j) || '개, 정답 정보 ' || case when j::text ilike '%correct%' then '있음 !!기대와 다름' else '없음 (기대 없음)' end);
  select m.score::text into v from public.qz_my_answers(c) m; r := array_append(r, 'A23 정답 공개 전 내 점수: ' || v || ' (기대 5, SC-4)');
  begin perform * from public.qz_attempt_list(c); r := array_append(r, 'A24 응시자가 응시 목록 조회: 허용 !!기대와 다름'); exception when others then r := array_append(r, 'A24 응시자가 응시 목록 조회: 거절 [' || sqlerrm || ']'); end;
  execute 'reset role';

  -- ── P2: 모두 정답으로 제출 (P1과 동점·같은 시간) ──
  perform set_config('request.jwt.claims', json_build_object('sub', p2, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  execute 'reset role';  -- 시험 준비용 조회는 관리자 권한으로(응시자는 이 테이블을 직접 못 읽음)
  select jsonb_agg(jsonb_build_object('question_id', aq.question_id, 'choice', 1)) into resp from public.qz_attempt_questions aq where aq.attempt_id = a2;
  execute 'set local role authenticated';
  perform public.qz_submit_attempt(a2, resp);
  execute 'reset role';

  -- ── P3: 2문항만 정답 ──
  perform set_config('request.jwt.claims', json_build_object('sub', p3, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  a3 := public.qz_start_attempt(c);
  execute 'reset role';  -- 시험 준비용 조회는 관리자 권한으로(응시자는 이 테이블을 직접 못 읽음)
  select jsonb_agg(jsonb_build_object('question_id', t.question_id, 'choice', case when t.position <= 2 then 1 else 2 end))
    into resp from public.qz_attempt_questions t where t.attempt_id = a3;
  execute 'set local role authenticated';
  select s.result into v from public.qz_submit_attempt(a3, resp) s;
  r := array_append(r, 'A25 P3 제출 결과: ' || v || ' (기대 「제출: 점수 2점」)');
  execute 'reset role';

  -- ── P4: 지각 (시작 시각을 6분 전으로 옮겨 흉내) ──
  perform set_config('request.jwt.claims', json_build_object('sub', p4, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  a4 := public.qz_start_attempt(c);
  execute 'reset role';
  alter table public.qz_attempts disable trigger qz_attempts_guard;
  update public.qz_attempts set started_at = now() - interval '6 minutes' where id = a4;
  alter table public.qz_attempts enable trigger qz_attempts_guard;
  execute 'set local role authenticated';
  execute 'reset role';  -- 시험 준비용 조회는 관리자 권한으로(응시자는 이 테이블을 직접 못 읽음)
  select jsonb_agg(jsonb_build_object('question_id', aq.question_id, 'choice', 1)) into resp from public.qz_attempt_questions aq where aq.attempt_id = a4;
  execute 'set local role authenticated';
  select s.result || ' / 점수 ' || s.score || ' / 지각 ' || s.is_late into v from public.qz_submit_attempt(a4, resp) s;
  r := array_append(r, 'A26 P4 6분 뒤 제출(R-15): ' || v || ' (기대 「지각…」, 점수 0)');
  execute 'reset role';

  -- ── P5: 시작만 하고 제출 안 함 ──
  perform set_config('request.jwt.claims', json_build_object('sub', p5, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  a5 := public.qz_start_attempt(c);
  execute 'reset role';

  -- ── 출제자 ──
  perform set_config('request.jwt.claims', json_build_object('sub', s1, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin perform public.qz_start_attempt(c); r := array_append(r, 'A27 S1이 자기 대회 응시(R-21): 허용 !!기대와 다름'); exception when others then r := array_append(r, 'A27 S1이 자기 대회 응시(R-21): 거절 [' || sqlerrm || ']'); end;
  select count(*) into n from public.qz_attempt_list(c);
  select l.leave_count::text into v from public.qz_attempt_list(c) l where l.display_name = '시험응시자1';
  r := array_append(r, 'A28 S1의 응시 목록: ' || n || '건 (기대 5), 응시자1 이탈 횟수 ' || v || ' (기대 2)');
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', s2, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin perform * from public.qz_attempt_list(c); r := array_append(r, 'A29 S2가 S1 대회 응시 목록(H-05): 허용 !!기대와 다름'); exception when others then r := array_append(r, 'A29 S2가 S1 대회 응시 목록(H-05): 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_start_attempt(c); r := array_append(r, 'A30 S2가 S1 대회 응시(R-22, D-1 현재 정책): 허용 (기대 허용)'); exception when others then r := array_append(r, 'A30 S2가 S1 대회 응시(D-1): 거절 !!기대와 다름 ' || sqlerrm); end;
  execute 'reset role';

  -- ── 외부인: 순위표 ──
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  execute 'set local role anon';
  select string_agg(l.rank || ' ' || l.display_name || ' ' || l.score || '점 ' || l.elapsed_seconds || '초', ' | ' order by l.rank, l.display_name)
    into v from public.qz_leaderboard(c) l;
  r := array_append(r, 'A31 외부인이 본 순위표(LB-1, 3, 5): ' || coalesce(v, '없음'));
  r := array_append(r, '    기대: 1 응시자1 5점 | 1 응시자2 5점 | 3 응시자3 2점 (지각한 응시자4, 미제출 응시자5 없음)');
  begin perform * from public.qz_my_answers(c); r := array_append(r, 'A32 외부인이 내 답안 함수 호출: 허용 !!기대와 다름'); exception when others then r := array_append(r, 'A32 외부인이 내 답안 함수: 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_start_attempt(c); r := array_append(r, 'A33 외부인이 응시 시작: 허용 !!기대와 다름'); exception when others then r := array_append(r, 'A33 외부인이 응시 시작: 거절 [' || sqlerrm || ']'); end;
  execute 'reset role';

  -- ── 정답 공개 뒤 (종료 + 5분이 지나도록 대회 시각을 옮김) ──
  alter table public.qz_contests disable trigger qz_contests_guard;
  update public.qz_contests set starts_at = now() - interval '30 minutes', ends_at = now() - interval '6 minutes' where id = c;
  alter table public.qz_contests enable trigger qz_contests_guard;
  perform set_config('request.jwt.claims', json_build_object('sub', p1, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select m.rows, m.revealed::text into j, v from public.qz_my_answers(c) m;
  r := array_append(r, 'A34 정답 공개 뒤 P1 내 답안(SC-6): revealed=' || v || ', 첫 행 정답 번호 ' || coalesce(j->0->>'correct_choice', '없음') || ' (기대 true, 1)');
  r := array_append(r, 'A35 정답 공개 뒤에도 P1 답안 화면에 남의 답 없음(SC-7): 행 ' || jsonb_array_length(j) || '개 (기대 5, 모두 내 응시의 문항)');
  execute 'reset role';

  raise exception E'시험 결과(모두 되돌림)\n%', array_to_string(r, E'\n');
end $test$;
