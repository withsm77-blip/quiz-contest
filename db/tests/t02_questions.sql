-- t02_questions.sql : 005 마이그레이션(문항·승인) 시험. 마지막에 결과를 오류로 내보내 모두 되돌린다.
-- 결과 줄에 「!!기대와 다름」이 있으면 실패다.
do $test$
declare
  r text[] := '{}';
  a uuid := gen_random_uuid();   -- 출제자 A (대회 주인)
  s2 uuid := gen_random_uuid();  -- 출제자 S2 (남)
  b uuid := gen_random_uuid();   -- 응시자 B
  c1 uuid; q_ok uuid; q_sup uuid; q_sup_ok uuid; q_ev uuid; q_src uuid; q_dup uuid; q_blank uuid; v text; n int;
  src text := '한국에서 가장 높은 산은 한라산이 아니라 백두산이다. 남한에서 가장 높은 산은 한라산(1,947m)이다.';
begin
  insert into auth.users (id, email, aud, role) values
    (a, 'qz-test-a@example.invalid', 'authenticated', 'authenticated'),
    (s2, 'qz-test-s2@example.invalid', 'authenticated', 'authenticated'),
    (b, 'qz-test-b@example.invalid', 'authenticated', 'authenticated');
  insert into public.qz_profiles values (a, '시험출제자', 'setter'), (s2, '시험출제자2', 'setter'), (b, '시험응시자', 'player');

  -- ── A: 대회, 자료, 문항 ──
  perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  c1 := public.qz_create_contest('문항 시험', now()+interval '1 hour', now()+interval '2 hour');
  perform public.qz_save_source(c1, src);
  q_ok     := public.qz_add_question(c1, '남한에서 높이가 1,947m인 산은?', array['한라산','지리산','설악산','백두산'], 1, '', '남한에서 가장 높은 산은 한라산(1,947m)이다.', '시험용 자료', 'manual');
  q_sup    := public.qz_add_question(c1, '남한에서 가장 높은 산은?', array['한라산','지리산','설악산','백두산'], 1, '', '남한에서 가장 높은 산은 한라산(1,947m)이다.', '시험용 자료', 'manual');
  q_sup_ok := public.qz_add_question(c1, '남한에서 가장 높은 산은?', array['한라산','지리산','설악산','백두산'], 1, '해발 고도 기준, 자료 작성 시점', '남한에서 가장 높은 산은 한라산(1,947m)이다.', '시험용 자료', 'manual');
  q_ev     := public.qz_add_question(c1, '높이가 1,947m인 산은?', array['한라산','지리산','설악산','백두산'], 1, '', '남한에서 가장 높은 산은 한라산(1,948m)이다.', '시험용 자료', 'manual');
  q_src    := public.qz_add_question(c1, '높이가 1,947m인 산은?', array['한라산','지리산','설악산','백두산'], 1, '', '남한에서 가장 높은 산은 한라산(1,947m)이다.', '   ', 'manual');
  q_dup    := public.qz_add_question(c1, '높이가 1,947m인 산은?', array['한라산','지리산',' 한라산 ','백두산'], 1, '', '남한에서 가장 높은 산은 한라산(1,947m)이다.', '시험용 자료', 'manual');
  q_blank  := public.qz_add_question(c1, '높이가 1,947m인 산은?', array['한라산','','설악산','백두산'], 1, '', '남한에서 가장 높은 산은 한라산(1,947m)이다.', '시험용 자료', 'manual');

  select count(*) into n from public.qz_setter_questions(c1) where approved; r := array_append(r, 'Q01 저장 직후 승인된 문항 수: ' || n || ' (기대 0, 모두 초안)');
  begin perform public.qz_approve_question(q_ok); r := array_append(r, 'Q02 조건 충족 문항 승인: 허용 (기대 허용)'); exception when others then r := array_append(r, 'Q02 조건 충족 문항 승인: 거절 !!기대와 다름 ' || sqlerrm); end;
  begin perform public.qz_approve_question(q_ok); r := array_append(r, 'Q03 이미 승인한 문항 다시 승인: 허용 !!기대와 다름'); exception when others then r := array_append(r, 'Q03 이미 승인한 문항 다시 승인: 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_approve_question(q_sup); r := array_append(r, 'Q04 최상급+기준 없음(R-11): 허용 !!기대와 다름'); exception when others then r := array_append(r, 'Q04 최상급+기준 없음(R-11): 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_approve_question(q_sup_ok); r := array_append(r, 'Q05 최상급+기준 있음: 허용 (기대 허용)'); exception when others then r := array_append(r, 'Q05 최상급+기준 있음: 거절 !!기대와 다름 ' || sqlerrm); end;
  begin perform public.qz_approve_question(q_ev); r := array_append(r, 'Q06 근거가 자료와 한 글자 다름(R-12): 허용 !!기대와 다름'); exception when others then r := array_append(r, 'Q06 근거 한 글자 다름(R-12): 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_approve_question(q_src); r := array_append(r, 'Q07 출처가 공백뿐(R-13): 허용 !!기대와 다름'); exception when others then r := array_append(r, 'Q07 출처 공백(R-13): 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_approve_question(q_dup); r := array_append(r, 'Q08 선택지 중복(앞뒤 공백만 다름)(R-14): 허용 !!기대와 다름'); exception when others then r := array_append(r, 'Q08 선택지 중복(R-14): 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_approve_question(q_blank); r := array_append(r, 'Q09 빈 선택지: 허용 !!기대와 다름'); exception when others then r := array_append(r, 'Q09 빈 선택지: 거절 [' || sqlerrm || ']'); end;
  select problem into v from public.qz_setter_questions(c1) where id = q_ev; r := array_append(r, 'Q10 출제자 화면용 승인 불가 이유(q_ev): ' || coalesce(v, 'NULL'));
  begin perform public.qz_add_question(c1, '선택지 3개', array['a','b','c'], 1, '', '', '', 'manual'); r := array_append(r, 'Q11 선택지 3개 저장: 허용 !!기대와 다름'); exception when others then r := array_append(r, 'Q11 선택지 3개 저장: 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_add_question(c1, '정답 5', array['a','b','c','d'], 5, '', '', '', 'manual'); r := array_append(r, 'Q12 정답 번호 5 저장: 허용 !!기대와 다름'); exception when others then r := array_append(r, 'Q12 정답 번호 5: 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_update_question(q_ok, '고친 본문', array['한라산','지리산','설악산','백두산'], 1, '', '남한에서 가장 높은 산은 한라산(1,947m)이다.', '시험용 자료'); 
        select approved::text into v from public.qz_setter_questions(c1) where id = q_ok;
        r := array_append(r, 'Q13 승인 문항 수정 뒤 approved: ' || v || ' (기대 false, 다시 초안)');
  exception when others then r := array_append(r, 'Q13 승인 문항 수정: 거절 !!기대와 다름 ' || sqlerrm); end;
  execute 'reset role';

  -- ── S2 (다른 출제자) ──
  perform set_config('request.jwt.claims', json_build_object('sub', s2, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin perform * from public.qz_setter_questions(c1); r := array_append(r, 'Q14 S2가 A 대회 문항·정답 조회(H-05): 허용 !!기대와 다름'); exception when others then r := array_append(r, 'Q14 S2가 A 대회 문항·정답 조회(H-05): 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_add_question(c1, '끼워넣기', array['a','b','c','d'], 1, '', '', '', 'manual'); r := array_append(r, 'Q15 S2가 A 대회에 문항 추가(H-06): 허용 !!기대와 다름'); exception when others then r := array_append(r, 'Q15 S2가 A 대회에 문항 추가(H-06): 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_approve_question(q_sup_ok); r := array_append(r, 'Q16 S2가 A 문항 승인 조작: 허용 !!기대와 다름'); exception when others then r := array_append(r, 'Q16 S2가 A 문항 승인 조작(H-06): 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_unapprove_question(q_sup_ok); r := array_append(r, 'Q17 S2가 A 문항 승인 취소: 허용 !!기대와 다름'); exception when others then r := array_append(r, 'Q17 S2가 A 문항 승인 취소(H-06): 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_update_question(q_sup_ok, '바꿈', array['a','b','c','d'], 2, '', '', ''); r := array_append(r, 'Q18 S2가 A 문항 수정: 허용 !!기대와 다름'); exception when others then r := array_append(r, 'Q18 S2가 A 문항 수정(H-06): 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_delete_question(q_sup_ok); r := array_append(r, 'Q19 S2가 A 문항 삭제: 허용 !!기대와 다름'); exception when others then r := array_append(r, 'Q19 S2가 A 문항 삭제(H-06): 거절 [' || sqlerrm || ']'); end;
  execute 'reset role';

  -- ── B (응시자) / 외부인 ──
  perform set_config('request.jwt.claims', json_build_object('sub', b, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin perform * from public.qz_setter_questions(c1); r := array_append(r, 'Q20 응시자가 문항·정답 조회(H-04): 허용 !!기대와 다름'); exception when others then r := array_append(r, 'Q20 응시자가 문항·정답 조회(H-04): 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_question_problem(q_ok); r := array_append(r, 'Q21 응시자가 내부 함수 직접 호출: 허용 !!기대와 다름'); exception when others then r := array_append(r, 'Q21 응시자가 내부 함수 직접 호출: 거절 [' || sqlerrm || ']'); end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  execute 'set local role anon';
  begin perform * from public.qz_setter_questions(c1); r := array_append(r, 'Q22 외부인이 문항·정답 조회(H-04): 허용 !!기대와 다름'); exception when others then r := array_append(r, 'Q22 외부인이 문항·정답 조회(H-04): 거절 [' || sqlerrm || ']'); end;
  execute 'reset role';

  -- ── 시작한 대회: A 본인도 승인·승인 취소·추가 불가 (R-05, H-07) ──
  -- now()는 트랜잭션 시작 시각이라 기다려도 바뀌지 않는다. 시험을 위해 트리거를 잠시 끄고 시작 시각을 과거로 옮긴다.
  -- (이 시험 트랜잭션은 마지막에 통째로 되돌려지므로 트리거도 다시 켜진 상태로 남는다)
  alter table public.qz_contests disable trigger qz_contests_guard;
  update public.qz_contests set starts_at = now() - interval '1 minute', ends_at = now() + interval '1 hour' where id = c1;
  alter table public.qz_contests enable trigger qz_contests_guard;
  perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin perform public.qz_approve_question(q_ok); r := array_append(r, 'Q23 시작 뒤 A가 승인(H-07): 허용 !!기대와 다름'); exception when others then r := array_append(r, 'Q23 시작 뒤 A가 승인(H-07): 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_unapprove_question(q_sup_ok); r := array_append(r, 'Q24 시작 뒤 A가 승인 취소(H-07): 허용 !!기대와 다름'); exception when others then r := array_append(r, 'Q24 시작 뒤 A가 승인 취소(H-07): 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_add_question(c1, '늦은 추가', array['a','b','c','d'], 1, '', '', '', 'manual'); r := array_append(r, 'Q25 시작 뒤 A가 문항 추가(H-07): 허용 !!기대와 다름'); exception when others then r := array_append(r, 'Q25 시작 뒤 A가 문항 추가(H-07): 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_delete_question(q_sup_ok); r := array_append(r, 'Q26 시작 뒤 A가 문항 삭제(H-07): 허용 !!기대와 다름'); exception when others then r := array_append(r, 'Q26 시작 뒤 A가 문항 삭제(H-07): 거절 [' || sqlerrm || ']'); end;
  begin perform public.qz_save_source(c1, '바꾼 자료'); r := array_append(r, 'Q27 시작 뒤 A가 자료 변경(D-3): 허용 !!기대와 다름'); exception when others then r := array_append(r, 'Q27 시작 뒤 A가 자료 변경(D-3): 거절 [' || sqlerrm || ']'); end;
  select count(*) into n from public.qz_setter_questions(c1); r := array_append(r, 'Q28 시작 뒤에도 A는 자기 문항 조회 가능: ' || n || '개 (기대 7)');
  execute 'reset role';

  raise exception E'시험 결과(모두 되돌림)\n%', array_to_string(r, E'\n');
end $test$;
