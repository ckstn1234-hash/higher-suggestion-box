-- HIGHER 볼링클럽 · v37 모임(정모·벙개) · 참불 · 기록
-- 대상 프로젝트: knsvyoofwzivcfpmcpet (Supabase)
-- 2026-12-02
--
-- 구성
--   public.club_meetings   모임 일정 (kind: regular=정모, flash=벙개)
--   public.meeting_rsvps   참석/불참(참불) 투표 — (meeting_id, user_id) 한 행
--   public.meeting_scores  모임별 게임 점수 — (meeting_id, user_id, game_no) 한 행
--
-- 권한 원칙
--   · 로그인 회원(authenticated)은 읽기 전용 범위를 넓게, 쓰기는 자기 것만.
--   · 비로그인(anon)은 표·정책 모두 접근 불가(권한 회수).
--   · 모임 수정·삭제는 만든 사람(created_by) 또는 운영진(is_admin).
--   · 표시 이름은 클라이언트가 보낸 값을 믿지 않고 서버 트리거가 profiles 에서 찍는다.
--
-- 네이티브 앱(Kotlin)에서도 이 세 표를 그대로 쓸 수 있도록 REST 규격만으로 동작하게 했다.
--   GET  /rest/v1/club_meetings?select=*&order=meeting_date.desc
--   POST /rest/v1/club_meetings                (kind,title,meeting_date,meeting_time,place,fee_text,games,capacity,note)
--   POST /rest/v1/meeting_rsvps?on_conflict=meeting_id,user_id
--   POST /rest/v1/meeting_scores?on_conflict=meeting_id,user_id,game_no

-- ──────────────────────────── 1. 표 ────────────────────────────
create table if not exists public.club_meetings (
  id             uuid primary key default gen_random_uuid(),
  kind           text not null check (kind in ('regular', 'flash')),
  title          text not null check (char_length(btrim(title)) between 1 and 60),
  meeting_date   date not null,
  meeting_time   time,
  place          text not null default '아리테 볼링장' check (char_length(btrim(place)) between 1 and 120),
  fee_text       text check (fee_text is null or char_length(fee_text) <= 200),
  games          int  not null default 4 check (games between 1 and 10),
  capacity       int  check (capacity is null or capacity between 1 and 200),
  note           text check (note is null or char_length(note) <= 1000),
  host_user_id   uuid references auth.users(id) on delete set null,
  host_name      text,
  created_by     uuid not null default auth.uid() references auth.users(id) on delete cascade,
  push_sent_at   timestamptz,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);

create index if not exists club_meetings_date_idx on public.club_meetings (meeting_date desc, meeting_time desc nulls last);
create index if not exists club_meetings_kind_idx on public.club_meetings (kind, meeting_date desc);

create table if not exists public.meeting_rsvps (
  meeting_id   uuid not null references public.club_meetings(id) on delete cascade,
  user_id      uuid not null references auth.users(id) on delete cascade,
  status       text not null check (status in ('going', 'absent')),
  display_name text,
  updated_at   timestamptz not null default now(),
  primary key (meeting_id, user_id)
);

create index if not exists meeting_rsvps_user_idx on public.meeting_rsvps (user_id);

create table if not exists public.meeting_scores (
  id           uuid primary key default gen_random_uuid(),
  meeting_id   uuid not null references public.club_meetings(id) on delete cascade,
  user_id      uuid not null references auth.users(id) on delete cascade,
  display_name text,
  game_no      int not null check (game_no between 1 and 10),
  score        int not null check (score between 0 and 300),
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  unique (meeting_id, user_id, game_no)
);

create index if not exists meeting_scores_meeting_idx on public.meeting_scores (meeting_id, user_id);
create index if not exists meeting_scores_user_idx on public.meeting_scores (user_id);

-- ──────────────────────────── 2. 트리거 ────────────────────────────
create or replace function public.club_meetings_stamp()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  nm text;
begin
  select coalesce(nullif(btrim(p.member_name), ''), nullif(btrim(p.username), ''), '회원')
    into nm
    from public.profiles p where p.id = coalesce(new.created_by, auth.uid());

  -- 벙개 주최자 = 만든 사람(로그인 사용자). 정모는 주최자 개념 없이 만든 사람만 남긴다.
  if new.kind = 'flash' then
    new.host_user_id := coalesce(new.host_user_id, new.created_by);
    if new.host_name is null or btrim(new.host_name) = '' then
      new.host_name := coalesce(nm, '회원');
    end if;
  else
    new.host_user_id := null;
    new.host_name := null;
  end if;

  if tg_op = 'UPDATE' then
    new.updated_at := now();
    new.created_by := old.created_by;   -- 만든 사람은 바꿀 수 없다
    new.created_at := old.created_at;
  end if;
  return new;
end;
$$;

drop trigger if exists club_meetings_stamp_trg on public.club_meetings;
create trigger club_meetings_stamp_trg
  before insert or update on public.club_meetings
  for each row execute function public.club_meetings_stamp();

-- 참불·점수의 표시 이름은 서버가 정한다(클라이언트가 남의 이름을 적을 수 없다)
create or replace function public.meeting_stamp_display_name()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  select coalesce(nullif(btrim(p.member_name), ''), nullif(btrim(p.username), ''), '회원')
    into new.display_name
    from public.profiles p where p.id = new.user_id;
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists meeting_rsvps_stamp_trg on public.meeting_rsvps;
create trigger meeting_rsvps_stamp_trg
  before insert or update on public.meeting_rsvps
  for each row execute function public.meeting_stamp_display_name();

drop trigger if exists meeting_scores_stamp_trg on public.meeting_scores;
create trigger meeting_scores_stamp_trg
  before insert or update on public.meeting_scores
  for each row execute function public.meeting_stamp_display_name();

-- ──────────────────────────── 3. 권한 ────────────────────────────
alter table public.club_meetings  enable row level security;
alter table public.meeting_rsvps  enable row level security;
alter table public.meeting_scores enable row level security;

revoke all on public.club_meetings  from anon;
revoke all on public.meeting_rsvps  from anon;
revoke all on public.meeting_scores from anon;

grant select, insert, update, delete on public.club_meetings  to authenticated;
grant select, insert, update, delete on public.meeting_rsvps  to authenticated;
grant select, insert, update, delete on public.meeting_scores to authenticated;

-- club_meetings
drop policy if exists club_meetings_select on public.club_meetings;
create policy club_meetings_select on public.club_meetings
  for select to authenticated using (true);

drop policy if exists club_meetings_insert on public.club_meetings;
create policy club_meetings_insert on public.club_meetings
  for insert to authenticated with check (created_by = auth.uid());

drop policy if exists club_meetings_update on public.club_meetings;
create policy club_meetings_update on public.club_meetings
  for update to authenticated
  using (created_by = auth.uid() or public.is_admin())
  with check (created_by = auth.uid() or public.is_admin());

drop policy if exists club_meetings_delete on public.club_meetings;
create policy club_meetings_delete on public.club_meetings
  for delete to authenticated
  using (created_by = auth.uid() or public.is_admin());

-- meeting_rsvps
drop policy if exists meeting_rsvps_select on public.meeting_rsvps;
create policy meeting_rsvps_select on public.meeting_rsvps
  for select to authenticated using (true);

drop policy if exists meeting_rsvps_insert on public.meeting_rsvps;
create policy meeting_rsvps_insert on public.meeting_rsvps
  for insert to authenticated with check (user_id = auth.uid());

drop policy if exists meeting_rsvps_update on public.meeting_rsvps;
create policy meeting_rsvps_update on public.meeting_rsvps
  for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists meeting_rsvps_delete on public.meeting_rsvps;
create policy meeting_rsvps_delete on public.meeting_rsvps
  for delete to authenticated using (user_id = auth.uid() or public.is_admin());

-- meeting_scores
drop policy if exists meeting_scores_select on public.meeting_scores;
create policy meeting_scores_select on public.meeting_scores
  for select to authenticated using (true);

drop policy if exists meeting_scores_insert on public.meeting_scores;
create policy meeting_scores_insert on public.meeting_scores
  for insert to authenticated with check (user_id = auth.uid());

drop policy if exists meeting_scores_update on public.meeting_scores;
create policy meeting_scores_update on public.meeting_scores
  for update to authenticated
  using (user_id = auth.uid() or public.is_admin())
  with check (user_id = auth.uid() or public.is_admin());

drop policy if exists meeting_scores_delete on public.meeting_scores;
create policy meeting_scores_delete on public.meeting_scores
  for delete to authenticated using (user_id = auth.uid() or public.is_admin());
