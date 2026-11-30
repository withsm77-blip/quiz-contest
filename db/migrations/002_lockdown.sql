-- 002_lockdown.sql : 테이블 직접 접근 차단 (DESIGN 1.1절 ③)
-- 모든 qz_ 테이블에 RLS를 켜고, anon·authenticated의 직접 권한을 모두 회수한다.
-- 정책은 만들지 않는다: 정책이 없으면 RLS가 모든 행을 거절한다.
-- 데이터 접근은 004 이후의 SECURITY DEFINER 함수로만 한다.

do $$
declare t text;
begin
  foreach t in array array['qz_profiles','qz_contests','qz_questions',
                           'qz_attempts','qz_attempt_questions','qz_responses']
  loop
    execute format('alter table public.%I enable row level security', t);
    execute format('alter table public.%I force row level security', t);
    execute format('revoke all on table public.%I from anon, authenticated, public', t);
  end loop;
end $$;
