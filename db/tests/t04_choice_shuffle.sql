-- t04_choice_shuffle.sql : 007(문항별 선택지 섞기 수정) 시험. 결과를 오류로 내보내 모두 되돌린다.
-- t03의 A09는 「응시자끼리 순서가 다른가」만 비교해서, 한 응시 안의 모든 문항이 같은 순서인 버그를 놓쳤다.
-- 이 시험은 한 응시 안에서 문항마다 선택지 순서(원래 번호만 이어 붙인 문자열)가 2가지 이상인지 본다.
-- 문항 5개가 모두 우연히 같은 순서일 확률은 (1/24)^4 ≈ 0.0000003 이다.
-- 2026-12-01 실행: 응시자1 5가지, 응시자2 4가지 (통과)
do $test$
declare
  r text[] := '{}';
  s1 uuid := gen_random_uuid(); p1 uuid := gen_random_uuid(); p2 uuid := gen_random_uuid();
  c uuid; a uuid; j jsonb; n_q int; n_distinct int; o text; pl uuid;
begin
  insert into auth.users (id, email, aud, role)
  select x, 'qz-test-' || x || '@example.invalid', 'authenticated', 'authenticated' from unnest(array[s1, p1, p2]) x;
  insert into public.qz_profiles values (s1, '시험출제자1', 'setter'), (p1, '시험응시자1', 'player'), (p2, '시험응시자2', 'player');
  alter table public.qz_contests disable trigger qz_contests_guard;
  alter table public.qz_questions disable trigger qz_questions_guard;
  insert into public.qz_contests (setter_id, title, starts_at, ends_at)
  values (s1, '섞기 시험', now() - interval '1 minute', now() + interval '1 hour') returning id into c;
  insert into public.qz_questions (contest_id, body, choices, correct_choice, approved)
  select c, '문항 ' || g, array['가' || g, '나' || g, '다' || g, '라' || g], 1, true from generate_series(1, 5) g;
  alter table public.qz_contests enable trigger qz_contests_guard;
  alter table public.qz_questions enable trigger qz_questions_guard;

  foreach pl in array array[p1, p2] loop
    perform set_config('request.jwt.claims', json_build_object('sub', pl, 'role', 'authenticated')::text, true);
    execute 'set local role authenticated';
    a := public.qz_start_attempt(c);
    select m.questions into j from public.qz_my_attempt(c) m;
    execute 'reset role';
    -- 선택지 순서는 원래 번호(no)만 이어 붙인 문자열(예: 2143)로 비교한다.
    -- (선택지 글자까지 비교하면 문항마다 글자가 달라 항상 「다름」이 되어 버그를 못 잡는다)
    with ord as (
      select (x->>'position')::int as pos, x->>'body' as body,
             (select string_agg(y->>'no', '' order by k) from jsonb_array_elements(x->'choices') with ordinality as e(y, k)) as nos
        from jsonb_array_elements(j) x
    )
    select count(*), count(distinct nos), string_agg(body || ':' || nos, ', ' order by pos)
      into n_q, n_distinct, o from ord;
    r := array_append(r, case when pl = p1 then 'S01 응시자1' else 'S02 응시자2' end
                         || ' 문항 ' || n_q || '개, 서로 다른 선택지 순서(번호만 비교) ' || n_distinct || '가지'
                         || case when n_distinct > 1 then ' (기대: 2가지 이상)' else ' !!기대와 다름(문항별로 섞이지 않음)' end);
    r := array_append(r, '    보이는 순서대로: ' || o);
  end loop;

  raise exception E'시험 결과(모두 되돌림)\n%', array_to_string(r, E'\n');
end $test$;
