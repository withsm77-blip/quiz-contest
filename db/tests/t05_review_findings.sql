-- t05_review_findings.sql : 리뷰어 에이전트 지적(2026-12-11) 1·2·4번을 직접 재현하는 시험. 결과를 오류로 내보내 모두 되돌린다.
-- 고치기 전(2026-12-11 02:1x KST) 결과: R1 5개 / 0개, R2 승인됨, R2b 승인됨, R4 저장됨·승인됨  → 모두 규칙 위반
-- 고친 뒤(008 마이그레이션, 2026-12-11 02:1x KST) 결과: R1 0개 / 0개, R2 거절(기준·근거·출처·중복 네 가지 모두), R2b 거절(근거가 너무 짧음), R4 저장 거절
-- 회귀 시험: t02_questions.sql 28건 다시 실행, 모두 기대대로
do $test$
declare
  r text[] := '{}';
  s uuid := gen_random_uuid(); p uuid := gen_random_uuid();
  c uuid; q uuid; i int; v text;
begin
  insert into auth.users (id, email, aud, role) values
    (s, 'qz-test-s@example.invalid', 'authenticated', 'authenticated'),
    (p, 'qz-test-p@example.invalid', 'authenticated', 'authenticated');
  insert into public.qz_profiles values (s, '시험출제자', 'setter'), (p, '시험응시자', 'player');
  perform set_config('request.jwt.claims', json_build_object('sub', s, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  c := public.qz_create_contest('리뷰 재현', now() + interval '1 hour', now() + interval '2 hour');

  -- 지적 1: 승인한 뒤 자료를 비우면 승인 문항이 그대로 남는가
  perform public.qz_save_source(c, '한라산은 1,947m이다.');
  for i in 1..5 loop
    q := public.qz_add_question(c, '문항' || i, array['가'||i,'나'||i,'다'||i,'라'||i], 1, '', '한라산은 1,947m이다.', '시험용', 'manual');
    perform public.qz_approve_question(q);
  end loop;
  perform public.qz_save_source(c, '');
  select count(*) into i from public.qz_setter_questions(c) x where x.approved;
  r := array_append(r, 'R1 자료를 비운 뒤에도 승인 상태로 남은 문항: ' || i || '개 (규칙상 0이어야 함)');
  select count(*) into i from public.qz_setter_questions(c) x where x.approved and x.problem is not null;
  r := array_append(r, 'R1 출제자 화면에 문제로 표시되는 승인 문항: ' || i || '개');

  -- 지적 2: 줄바꿈·탭·전각 공백만 든 칸
  perform public.qz_save_source(c, E'첫 줄\n둘째 줄');
  q := public.qz_add_question(c, '가장 높은 산은?', array['한라산','지리산','설악산', '한라산' || chr(12288)], 1, E'\n', E'\n', E'\t', 'manual');
  begin perform public.qz_approve_question(q); r := array_append(r, 'R2 기준=\n, 근거=\n, 출처=\t, 선택지 「한라산」과 「한라산+전각공백」: 승인됨 (규칙 위반)');
  exception when others then r := array_append(r, 'R2 거절 [' || sqlerrm || ']'); end;
  q := public.qz_add_question(c, '보통 문항', array['A','B','C','D'], 1, '', '.', '시험용', 'manual');
  perform public.qz_save_source(c, E'첫 줄. 둘째 줄');
  begin perform public.qz_approve_question(q); r := array_append(r, 'R2b 근거가 마침표 「.」 한 글자: 승인됨');
  exception when others then r := array_append(r, 'R2b 거절 [' || sqlerrm || ']'); end;

  -- 지적 4: 0부터 시작하는 선택지 배열
  begin
    q := public.qz_add_question(c, '배열 번호 시험', '[0:3]={가,나,다,라}'::text[], 1, '', '첫 줄', '시험용', 'manual');
    v := (select array_to_string(x.choices, '|') || ' / choices[4]=' || coalesce(x.choices[4], 'NULL') from public.qz_setter_questions(c) x where x.id = q);
    r := array_append(r, 'R4 [0:3] 배열 저장됨: ' || v);
    begin perform public.qz_approve_question(q); r := array_append(r, 'R4 그 문항 승인됨');
    exception when others then r := array_append(r, 'R4 승인 거절 [' || sqlerrm || ']'); end;
  exception when others then r := array_append(r, 'R4 저장 거절 [' || sqlerrm || ']'); end;
  execute 'reset role';
  raise exception E'재현 결과(모두 되돌림)\n%', array_to_string(r, E'\n');
end $test$;
