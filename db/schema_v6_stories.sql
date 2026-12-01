-- HIGHER 볼링클럽 통합 웹앱 · HighRoll 인스타그램 스타일 24시간 스토리 (v27, 2026-12-01)
-- 대상 Supabase 프로젝트: knsvyoofwzivcfpmcpet
-- 전제: db/highroll_schema.sql 적용됨 (public.profiles · public.is_admin() · highroll-images 버킷)
--
-- 구성
--   1) public.highroll_stories        스토리 한 칸(사진 1장 + 짧은 캡션), 만료는 created_at + 24시간(트리거가 강제)
--   2) public.highroll_story_views    누가 어느 스토리를 봤는지(복합 PK, 다시 봐도 1행)
--   3) RLS                            활성 스토리만 조회 · 작성자 본인만 INSERT · 본인/운영진만 DELETE
--   4) public.highroll_story_viewers  내 스토리를 본 회원 목록(이름·사진) — 작성자/운영진만 호출
--   5) Storage                        기존 highroll-images 정책 그대로(<uid>/... 경로는 이미 본인만 쓰기 가능)

create extension if not exists pgcrypto with schema extensions;

-- ════════════════════════════════════════════════════════════════
-- 1. 스토리
-- ════════════════════════════════════════════════════════════════
create table if not exists public.highroll_stories (
  id              uuid primary key default gen_random_uuid(),
  user_id         uuid not null references auth.users(id) on delete cascade,
  author_username text not null default '',
  image_url       text not null,
  caption         text not null default '',
  created_at      timestamptz not null default now(),
  expires_at      timestamptz not null default (now() + interval '24 hours'),
  constraint highroll_stories_image_url_len check (char_length(image_url) between 1 and 2048),
  constraint highroll_stories_caption_len   check (char_length(caption) <= 200)
);

create index if not exists highroll_stories_expires_idx on public.highroll_stories (expires_at desc);
create index if not exists highroll_stories_user_idx    on public.highroll_stories (user_id, created_at desc);

-- 만료 시각은 클라이언트가 보낸 값을 믿지 않고 항상 created_at + 24시간으로 확정한다
create or replace function public.highroll_stories_set_expiry()
returns trigger
language plpgsql
as $$
begin
  new.expires_at := new.created_at + interval '24 hours';
  return new;
end;
$$;

drop trigger if exists highroll_stories_expiry on public.highroll_stories;
create trigger highroll_stories_expiry
  before insert on public.highroll_stories
  for each row execute function public.highroll_stories_set_expiry();

-- 작성자 아이디는 기존 게시글과 같은 규칙으로 profiles.username 에서 채운다
drop trigger if exists highroll_stories_fill_author on public.highroll_stories;
create trigger highroll_stories_fill_author
  before insert on public.highroll_stories
  for each row execute function public.highroll_fill_author_username();

-- ════════════════════════════════════════════════════════════════
-- 2. 조회 기록
-- ════════════════════════════════════════════════════════════════
create table if not exists public.highroll_story_views (
  story_id  uuid not null references public.highroll_stories(id) on delete cascade,
  viewer_id uuid not null references auth.users(id) on delete cascade,
  viewed_at timestamptz not null default now(),
  primary key (story_id, viewer_id)
);

create index if not exists highroll_story_views_viewer_idx on public.highroll_story_views (viewer_id);

-- ════════════════════════════════════════════════════════════════
-- 3. 권한(GRANT) + RLS
-- ════════════════════════════════════════════════════════════════
revoke all on table public.highroll_stories, public.highroll_story_views from anon;
grant select, insert, delete on table public.highroll_stories     to authenticated;
grant select, insert, delete on table public.highroll_story_views to authenticated;

alter table public.highroll_stories      enable row level security;
alter table public.highroll_story_views  enable row level security;

-- ── 스토리: 살아 있는(expires_at > now()) 스토리만 보인다 ──
drop policy if exists highroll_stories_select on public.highroll_stories;
create policy highroll_stories_select on public.highroll_stories
  for select to authenticated
  using (expires_at > now());

drop policy if exists highroll_stories_insert on public.highroll_stories;
create policy highroll_stories_insert on public.highroll_stories
  for insert to authenticated
  with check (auth.uid() = user_id);

drop policy if exists highroll_stories_delete on public.highroll_stories;
create policy highroll_stories_delete on public.highroll_stories
  for delete to authenticated
  using (auth.uid() = user_id or public.is_admin());

-- ── 조회 기록: 내 기록만 읽고, 내 이름으로만 남긴다 ──
drop policy if exists highroll_story_views_select on public.highroll_story_views;
create policy highroll_story_views_select on public.highroll_story_views
  for select to authenticated
  using (viewer_id = auth.uid());

drop policy if exists highroll_story_views_insert on public.highroll_story_views;
create policy highroll_story_views_insert on public.highroll_story_views
  for insert to authenticated
  with check (
    viewer_id = auth.uid()
    and exists (select 1 from public.highroll_stories s where s.id = story_id and s.expires_at > now())
  );

drop policy if exists highroll_story_views_delete on public.highroll_story_views;
create policy highroll_story_views_delete on public.highroll_story_views
  for delete to authenticated
  using (viewer_id = auth.uid());

-- ════════════════════════════════════════════════════════════════
-- 4. 내 스토리를 본 회원 목록 (작성자·운영진만)
-- ════════════════════════════════════════════════════════════════
create or replace function public.highroll_story_viewers(p_story_id uuid)
returns table (
  viewer_id   uuid,
  username    text,
  member_name text,
  avatar_url  text,
  viewed_at   timestamptz
)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_owner uuid;
begin
  if auth.uid() is null then
    raise exception 'UNAUTHORIZED';
  end if;
  select s.user_id into v_owner from public.highroll_stories s where s.id = p_story_id;
  if v_owner is null then
    raise exception 'NOT_FOUND';
  end if;
  if v_owner <> auth.uid() and not public.is_admin() then
    raise exception 'FORBIDDEN';
  end if;
  return query
    select w.viewer_id,
           coalesce(p.username, '')                                  as username,
           coalesce(nullif(btrim(p.member_name), ''), p.username, '회원') as member_name,
           p.avatar_url,
           w.viewed_at
      from public.highroll_story_views w
      left join public.profiles p on p.id = w.viewer_id
     where w.story_id = p_story_id
     order by w.viewed_at desc;
end;
$$;

revoke all on function public.highroll_story_viewers(uuid) from anon;
grant execute on function public.highroll_story_viewers(uuid) to authenticated;

-- ════════════════════════════════════════════════════════════════
-- 5. Storage
--    기존 highroll-images 정책이 (storage.foldername(name))[1] = auth.uid() 만 허용하므로
--    스토리 사진도 <uid>/story-... 경로로 올린다(정책 변경 없음).
-- ════════════════════════════════════════════════════════════════
