-- HIGHER 볼링클럽 · v41 모임 상세(칠텐 상세 화면)
-- 대상 프로젝트: knsvyoofwzivcfpmcpet (Supabase)
-- 2026-12-03
--
-- 구성
--   public.club_meeting_likes     모임 좋아요 — (meeting_id, user_id) 한 행
--   public.club_meeting_comments  모임 댓글 — 글 + 사진 1장(선택)
--   public.club_meetings          lanes(레인배치 결과 JSONB) · remind_count · remind_sent_at 추가
--   public.meeting_set_rsvp_admin / meeting_clear_rsvp_admin  운영진·주최자의 참석자 수동 변경
--
-- 권한 원칙(v37~ 동일)
--   · 로그인 회원(authenticated)은 읽기, 쓰기는 자기 것만.
--   · 운영진(is_admin) 또는 모임을 만든 사람(created_by)은 참석자를 대신 바꿀 수 있다(RPC).
--   · 비로그인(anon)은 접근 불가.
--   · 표시 이름은 클라이언트가 보낸 값을 믿지 않고 서버 트리거가 profiles 에서 찍는다.

-- ──────────────────────────── 1. 모임 좋아요 ────────────────────────────
create table if not exists public.club_meeting_likes (
  meeting_id uuid not null references public.club_meetings(id) on delete cascade,
  user_id    uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (meeting_id, user_id)
);
create index if not exists club_meeting_likes_user_idx on public.club_meeting_likes (user_id);

-- ──────────────────────────── 2. 모임 댓글 ────────────────────────────
create table if not exists public.club_meeting_comments (
  id           uuid primary key default gen_random_uuid(),
  meeting_id   uuid not null references public.club_meetings(id) on delete cascade,
  user_id      uuid not null references auth.users(id) on delete cascade,
  display_name text,
  content      text check (content is null or char_length(content) <= 1000),
  image_url    text,
  created_at   timestamptz not null default now(),
  constraint club_meeting_comments_body_ck
    check ((content is not null and btrim(content) <> '') or (image_url is not null and btrim(image_url) <> ''))
);
create index if not exists club_meeting_comments_meeting_idx on public.club_meeting_comments (meeting_id, created_at);

-- 표시 이름은 서버가 정한다(참불·점수와 같은 트리거 함수를 그대로 쓴다)
drop trigger if exists club_meeting_comments_stamp_trg on public.club_meeting_comments;
create trigger club_meeting_comments_stamp_trg
  before insert or update on public.club_meeting_comments
  for each row execute function public.meeting_stamp_display_name();

-- ──────────────────────────── 3. club_meetings 추가 컬럼 ────────────────────────────
alter table public.club_meetings add column if not exists lanes jsonb;
alter table public.club_meetings add column if not exists remind_count int not null default 0;
alter table public.club_meetings add column if not exists remind_sent_at timestamptz;

-- ──────────────────────────── 4. 권한 ────────────────────────────
alter table public.club_meeting_likes    enable row level security;
alter table public.club_meeting_comments enable row level security;

revoke all on public.club_meeting_likes    from anon;
revoke all on public.club_meeting_comments from anon;

grant select, insert, delete on public.club_meeting_likes    to authenticated;
grant select, insert, delete on public.club_meeting_comments to authenticated;

drop policy if exists club_meeting_likes_select on public.club_meeting_likes;
create policy club_meeting_likes_select on public.club_meeting_likes
  for select to authenticated using (true);

drop policy if exists club_meeting_likes_insert on public.club_meeting_likes;
create policy club_meeting_likes_insert on public.club_meeting_likes
  for insert to authenticated with check (user_id = auth.uid());

drop policy if exists club_meeting_likes_delete on public.club_meeting_likes;
create policy club_meeting_likes_delete on public.club_meeting_likes
  for delete to authenticated using (user_id = auth.uid() or public.is_admin());

drop policy if exists club_meeting_comments_select on public.club_meeting_comments;
create policy club_meeting_comments_select on public.club_meeting_comments
  for select to authenticated using (true);

drop policy if exists club_meeting_comments_insert on public.club_meeting_comments;
create policy club_meeting_comments_insert on public.club_meeting_comments
  for insert to authenticated with check (user_id = auth.uid());

drop policy if exists club_meeting_comments_delete on public.club_meeting_comments;
create policy club_meeting_comments_delete on public.club_meeting_comments
  for delete to authenticated using (user_id = auth.uid() or public.is_admin());

-- ──────────────────────────── 5. 참석자 수동 변경 RPC ────────────────────────────
-- v37 정책은 meeting_rsvps 쓰기를 '본인 것만'으로 좁혀 두었다(남의 참불은 삭제만 운영진 가능).
-- 모임 상세의 '참석자 변경'은 운영진·모임 주최자가 남의 참불을 바꾸는 기능이라 RPC로 열어 준다.
create or replace function public.meeting_can_manage(p_meeting_id uuid)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $$
  select exists (
    select 1 from public.club_meetings m
     where m.id = p_meeting_id
       and (m.created_by = auth.uid() or public.is_admin())
  );
$$;

create or replace function public.meeting_set_rsvp_admin(p_meeting_id uuid, p_user_id uuid, p_status text)
returns json
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  nm text;
begin
  if auth.uid() is null then
    raise exception 'UNAUTHORIZED' using errcode = '42501';
  end if;
  if not public.meeting_can_manage(p_meeting_id) then
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;
  if p_status is null or p_status not in ('going', 'absent') then
    raise exception 'BAD_STATUS' using errcode = '22023';
  end if;
  if not exists (select 1 from public.profiles p where p.id = p_user_id) then
    raise exception 'MEMBER_NOT_FOUND' using errcode = '22023';
  end if;

  insert into public.meeting_rsvps (meeting_id, user_id, status)
  values (p_meeting_id, p_user_id, p_status)
  on conflict (meeting_id, user_id) do update
    set status = excluded.status, updated_at = now();

  select display_name into nm from public.meeting_rsvps
   where meeting_id = p_meeting_id and user_id = p_user_id;

  return json_build_object('meeting_id', p_meeting_id, 'user_id', p_user_id,
                           'status', p_status, 'display_name', nm);
end;
$$;

create or replace function public.meeting_clear_rsvp_admin(p_meeting_id uuid, p_user_id uuid)
returns json
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  if auth.uid() is null then
    raise exception 'UNAUTHORIZED' using errcode = '42501';
  end if;
  if not public.meeting_can_manage(p_meeting_id) then
    raise exception 'FORBIDDEN' using errcode = '42501';
  end if;

  delete from public.meeting_rsvps
   where meeting_id = p_meeting_id and user_id = p_user_id;

  return json_build_object('meeting_id', p_meeting_id, 'user_id', p_user_id, 'status', null);
end;
$$;

revoke all on function public.meeting_can_manage(uuid) from public;
revoke all on function public.meeting_set_rsvp_admin(uuid, uuid, text) from public;
revoke all on function public.meeting_clear_rsvp_admin(uuid, uuid) from public;
grant execute on function public.meeting_set_rsvp_admin(uuid, uuid, text) to authenticated;
grant execute on function public.meeting_clear_rsvp_admin(uuid, uuid) to authenticated;

-- ──────────────────────────── 6. 참석자 변경·레인 배치용 회원 목록 ────────────────────────────
-- profiles 는 '본인 또는 운영진'만 읽을 수 있어, 모임 주최자(일반 회원)가 참석자를 바꿀 때
-- 회원 id 를 얻을 길이 없다. 이름·사진·id 만 돌려주는 좁은 RPC 를 둔다.
create or replace function public.meeting_member_list()
returns jsonb
language sql
stable
security definer
set search_path to 'public'
as $$
  select coalesce(
    jsonb_agg(jsonb_build_object(
      'id', p.id,
      'name', coalesce(nullif(btrim(p.member_name), ''), nullif(btrim(p.username), ''), '회원'),
      'avatar_url', p.avatar_url
    ) order by coalesce(nullif(btrim(p.member_name), ''), nullif(btrim(p.username), ''), '회원')),
    '[]'::jsonb)
    from public.profiles p;
$$;
revoke all on function public.meeting_member_list() from public, anon;
grant execute on function public.meeting_member_list() to authenticated;

-- v41 후속: 게임·팀 세팅(게임시작) — 게임별 팀/핸디 구성
alter table public.club_meetings add column if not exists game_setup jsonb;

-- ──────────────────────────── 7. 게임 점수 대신 입력(운영진·주최자) ────────────────────────────
create or replace function public.meeting_set_score_admin(p_meeting_id uuid, p_user_id uuid, p_game_no int, p_score int)
returns json
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  nm text;
begin
  if auth.uid() is null then raise exception 'UNAUTHORIZED' using errcode = '42501'; end if;
  if not public.meeting_can_manage(p_meeting_id) then raise exception 'FORBIDDEN' using errcode = '42501'; end if;
  if p_game_no is null or p_game_no < 1 or p_game_no > 10 then raise exception 'BAD_GAME' using errcode = '22023'; end if;
  if p_score is null or p_score < 0 or p_score > 300 then raise exception 'BAD_SCORE' using errcode = '22023'; end if;
  if not exists (select 1 from public.profiles p where p.id = p_user_id) then
    raise exception 'MEMBER_NOT_FOUND' using errcode = '22023';
  end if;

  insert into public.meeting_scores (meeting_id, user_id, game_no, score)
  values (p_meeting_id, p_user_id, p_game_no, p_score)
  on conflict (meeting_id, user_id, game_no) do update
    set score = excluded.score, updated_at = now();

  select display_name into nm from public.meeting_scores
   where meeting_id = p_meeting_id and user_id = p_user_id and game_no = p_game_no;

  return json_build_object('meeting_id', p_meeting_id, 'user_id', p_user_id, 'game_no', p_game_no,
                           'score', p_score, 'display_name', nm);
end;
$$;

create or replace function public.meeting_clear_score_admin(p_meeting_id uuid, p_user_id uuid, p_game_no int)
returns json
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  if auth.uid() is null then raise exception 'UNAUTHORIZED' using errcode = '42501'; end if;
  if not public.meeting_can_manage(p_meeting_id) then raise exception 'FORBIDDEN' using errcode = '42501'; end if;
  delete from public.meeting_scores
   where meeting_id = p_meeting_id and user_id = p_user_id and game_no = p_game_no;
  return json_build_object('meeting_id', p_meeting_id, 'user_id', p_user_id, 'game_no', p_game_no, 'score', null);
end;
$$;

revoke all on function public.meeting_set_score_admin(uuid, uuid, int, int) from public;
revoke all on function public.meeting_clear_score_admin(uuid, uuid, int) from public;
grant execute on function public.meeting_set_score_admin(uuid, uuid, int, int) to authenticated;
grant execute on function public.meeting_clear_score_admin(uuid, uuid, int) to authenticated;

-- 댓글도 참불·점수와 같은 표시이름 트리거를 쓰므로 updated_at 컬럼이 필요하다
alter table public.club_meeting_comments add column if not exists updated_at timestamptz not null default now();
