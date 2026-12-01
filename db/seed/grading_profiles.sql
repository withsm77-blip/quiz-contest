-- grading_profiles.sql : 채점용 계정 5개의 프로필(표시 이름, 역할) (공고 4.2절 1번)
-- 계정(이메일·비밀번호)은 Supabase 대시보드 Authentication → Add user(Auto Confirm)로 만들었다.
-- 비밀번호는 이 저장소에 적지 않는다.
-- 이미 프로필이 있으면 건드리지 않는다(역할은 바꿀 수 없음: 트리거 qz_profiles_guard).
insert into public.qz_profiles (user_id, display_name, role)
select u.id, v.display_name, v.role
  from (values
          ('haewoong150+setter1@gmail.com', '출제자1', 'setter'),
          ('haewoong150+setter2@gmail.com', '출제자2', 'setter'),
          ('haewoong150+player1@gmail.com', '응시자1', 'player'),
          ('haewoong150+player2@gmail.com', '응시자2', 'player'),
          ('haewoong150+player3@gmail.com', '응시자3', 'player')
       ) as v(email, display_name, role)
  join auth.users u on u.email = v.email
on conflict (user_id) do nothing;
