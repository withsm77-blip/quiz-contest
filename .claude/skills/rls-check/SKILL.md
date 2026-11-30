---
name: rls-check
description: Supabase의 qz_ 테이블 RLS 상태, 테이블 직접 권한, 함수 EXECUTE 권한을 Supabase MCP로 조회해 설계(DESIGN 1.1절)와 맞는지 점검한다. DB를 바꾼 뒤와 배포 전에 쓴다.
---

# rls-check: 접근 설정 점검

Supabase MCP의 SQL 실행 도구로 아래 **조회만** 실행한다. 이 스킬은 아무것도 바꾸지 않는다. 결과는 표 원문 그대로 보여 준다.

## 1. RLS가 켜져 있는가
```sql
select c.relname as table_name, c.relrowsecurity as rls_on, c.relforcerowsecurity as rls_forced
from pg_class c join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public' and c.relkind = 'r' and c.relname like 'qz\_%'
order by 1;
```
기대: 모든 행의 `rls_on = true`

## 2. anon·authenticated에 테이블 직접 권한이 남아 있는가
```sql
select table_name, grantee, privilege_type
from information_schema.role_table_grants
where table_schema = 'public' and table_name like 'qz\_%'
  and grantee in ('anon', 'authenticated', 'PUBLIC')
order by 1, 2, 3;
```
기대: **0행**

## 3. RLS 정책 목록
```sql
select tablename, policyname, roles, cmd, qual, with_check
from pg_policies where schemaname = 'public' and tablename like 'qz\_%'
order by 1, 2;
```

## 4. 함수를 누가 실행할 수 있는가
```sql
select p.proname,
       p.prosecdef as security_definer,
       p.proconfig as config,
       has_function_privilege('anon', p.oid, 'EXECUTE') as anon_exec,
       has_function_privilege('authenticated', p.oid, 'EXECUTE') as auth_exec
from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public' and p.proname like 'qz\_%'
order by 1;
```
기대
- `anon_exec = true`는 `qz_list_contests`, `qz_get_contest`, `qz_leaderboard`뿐이다.
- 내부 함수(`qz_can_attempt` 등)와 트리거 함수는 `anon_exec`와 `auth_exec`가 모두 false다.
- `security_definer = true`인 함수는 `config`에 `search_path=""`가 있다.

## 보고
- 항목마다 기대와 다른 행을 따로 뽑아 보여 준다.
- 기대와 다르면 「통과」라고 쓰지 않는다. 어느 마이그레이션 파일을 고쳐야 하는지 제안만 한다.
