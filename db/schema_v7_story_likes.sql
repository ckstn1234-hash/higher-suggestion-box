-- HIGHER 볼링클럽 통합 웹앱 · HighRoll 스토리 좋아요 (v30, 2026-12-01)
-- 대상 Supabase 프로젝트: knsvyoofwzivcfpmcpet
-- 전제: db/schema_v6_stories.sql 적용됨 (public.highroll_stories)
--
-- 구성
--   1) public.highroll_story_likes   누가 어느 스토리에 좋아요를 눌렀는지(복합 PK, 다시 눌러도 1행)
--   2) RLS                           로그인 회원은 살아 있는 스토리의 좋아요를 읽고(숫자·내 상태),
--                                    본인 것만 추가/취소할 수 있다
--   3) 스토리가 지워지거나(작성자 삭제·만료 후 정리) 계정이 지워지면 좋아요도 함께 사라진다(on delete cascade)

create table if not exists public.highroll_story_likes (
  story_id   uuid not null references public.highroll_stories(id) on delete cascade,
  user_id    uuid not null references auth.users(id)          on delete cascade,
  created_at timestamptz not null default now(),
  primary key (story_id, user_id)
);

create index if not exists highroll_story_likes_user_idx on public.highroll_story_likes (user_id);

-- ════════════════════════════════════════════════════════════════
-- 권한(GRANT) + RLS
-- ════════════════════════════════════════════════════════════════
revoke all on table public.highroll_story_likes from anon;
grant select, insert, delete on table public.highroll_story_likes to authenticated;

alter table public.highroll_story_likes enable row level security;

-- ── 읽기: 로그인 회원은 살아 있는 스토리의 좋아요를 모두 볼 수 있다(하트 숫자·내 상태 표시) ──
drop policy if exists highroll_story_likes_select on public.highroll_story_likes;
create policy highroll_story_likes_select on public.highroll_story_likes
  for select to authenticated
  using (exists (
    select 1 from public.highroll_stories s
     where s.id = story_id and s.expires_at > now()
  ));

-- ── 추가: 내 이름으로만, 살아 있는 스토리에만 ──
drop policy if exists highroll_story_likes_insert on public.highroll_story_likes;
create policy highroll_story_likes_insert on public.highroll_story_likes
  for insert to authenticated
  with check (
    user_id = auth.uid()
    and exists (
      select 1 from public.highroll_stories s
       where s.id = story_id and s.expires_at > now()
    )
  );

-- ── 취소: 내 것만 ──
drop policy if exists highroll_story_likes_delete on public.highroll_story_likes;
create policy highroll_story_likes_delete on public.highroll_story_likes
  for delete to authenticated
  using (user_id = auth.uid());
