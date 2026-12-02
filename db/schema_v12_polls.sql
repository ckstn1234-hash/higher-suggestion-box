-- HIGHER 볼링클럽 · v38 모임 탭 사진 투표(Poll)
-- 대상 프로젝트: knsvyoofwzivcfpmcpet (Supabase)
-- 2026-12-02
--
-- 구성
--   public.club_polls        투표 (제목·설명·마감·익명·복수선택)
--   public.club_poll_options 투표 항목 (텍스트 + 사진 URL, 최대 10개)
--   public.club_poll_votes   투표 기록 (poll_id, option_id, user_id) — 선택 항목마다 한 행
--
-- 권한 원칙 (2026-12-02 사용자 지시)
--   · 투표 만들기는 운영진(role = 'admin') 전용 — 일반 회원은 API 로도 INSERT 불가.
--   · 투표 참여·결과 확인은 로그인 회원 전원.
--   · 마감·삭제도 운영진 전용.
--   · 익명 투표는 본인 행만 조회되고, 득표수는 SECURITY DEFINER 함수로만 집계된다.
--     (회원 명단은 익명이 아닌 투표에서만 poll_voters() 로 노출 — 익명이면 빈 결과)
--   · 비로그인(anon)은 표·함수 모두 접근 불가.
--
-- 클라이언트 규격
--   GET  /rest/v1/club_polls?select=*,club_poll_options(*)&order=created_at.desc
--   GET  /rest/v1/club_poll_votes?select=poll_id,option_id          (RLS: 내 행만)
--   POST /rest/v1/rpc/poll_option_stats  {}                         (전체 득표수·투표자 수)
--   POST /rest/v1/rpc/poll_voters        {"p_poll_id":"<uuid>"}     (익명이 아닌 투표만)

-- ──────────────────────────── 1. 표 ────────────────────────────
create table if not exists public.club_polls (
  id            uuid primary key default gen_random_uuid(),
  title         text not null check (char_length(btrim(title)) between 1 and 80),
  description   text check (description is null or char_length(description) <= 1000),
  created_by    uuid not null default auth.uid() references auth.users(id) on delete cascade,
  author_name   text,
  is_anonymous  boolean not null default false,
  allow_multiple boolean not null default false,
  closes_at     timestamptz,
  is_closed     boolean not null default false,
  push_sent_at  timestamptz,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);

create index if not exists club_polls_created_idx on public.club_polls (created_at desc);

create table if not exists public.club_poll_options (
  id         uuid primary key default gen_random_uuid(),
  poll_id    uuid not null references public.club_polls(id) on delete cascade,
  title      text not null default '' check (char_length(title) <= 100),
  image_url  text check (image_url is null or char_length(image_url) <= 500),
  sort_order int not null default 0 check (sort_order between 0 and 9),
  created_at timestamptz not null default now(),
  check (char_length(btrim(title)) > 0 or image_url is not null)
);

create index if not exists club_poll_options_poll_idx on public.club_poll_options (poll_id, sort_order);

create table if not exists public.club_poll_votes (
  id           uuid primary key default gen_random_uuid(),
  poll_id      uuid not null references public.club_polls(id) on delete cascade,
  option_id    uuid not null references public.club_poll_options(id) on delete cascade,
  user_id      uuid not null default auth.uid() references auth.users(id) on delete cascade,
  display_name text,
  created_at   timestamptz not null default now(),
  unique (poll_id, option_id, user_id)
);

create index if not exists club_poll_votes_poll_idx on public.club_poll_votes (poll_id, option_id);
create index if not exists club_poll_votes_user_idx on public.club_poll_votes (user_id);

-- ──────────────────────────── 2. 트리거 ────────────────────────────
-- 만든 사람은 바꿀 수 없고, 작성자 표시 이름은 서버가 profiles 에서 찍는다.
create or replace function public.club_polls_stamp()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  if tg_op = 'UPDATE' then
    new.created_by := old.created_by;
    new.created_at := old.created_at;
    new.updated_at := now();
  else
    select coalesce(nullif(btrim(p.member_name), ''), nullif(btrim(p.username), ''), '회원')
      into new.author_name
      from public.profiles p where p.id = new.created_by;
  end if;
  return new;
end;
$$;

drop trigger if exists club_polls_stamp_trg on public.club_polls;
create trigger club_polls_stamp_trg
  before insert or update on public.club_polls
  for each row execute function public.club_polls_stamp();

-- 투표 기록 검증: 항목이 그 투표의 것인지, 마감되지 않았는지 확인하고
-- 단일 선택이면 같은 사람의 이전 선택을 지운 뒤 새 선택을 넣는다. 표시 이름도 서버가 찍는다.
create or replace function public.club_poll_vote_guard()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  pol record;
  opt record;
  nm  text;
begin
  select p.id, p.is_closed, p.closes_at, p.allow_multiple
    into pol
    from public.club_polls p where p.id = new.poll_id;
  if pol.id is null then
    raise exception '투표를 찾을 수 없습니다.' using errcode = '22023';
  end if;

  select o.id, o.poll_id into opt
    from public.club_poll_options o where o.id = new.option_id;
  if opt.id is null or opt.poll_id <> pol.id then
    raise exception '투표 항목이 올바르지 않습니다.' using errcode = '22023';
  end if;

  if pol.is_closed or (pol.closes_at is not null and pol.closes_at <= now()) then
    raise exception '마감된 투표입니다.' using errcode = '22023';
  end if;

  if not pol.allow_multiple then
    delete from public.club_poll_votes v
     where v.poll_id = new.poll_id and v.user_id = new.user_id;
  end if;

  select coalesce(nullif(btrim(p.member_name), ''), nullif(btrim(p.username), ''), '회원')
    into nm
    from public.profiles p where p.id = new.user_id;

  new.poll_id      := opt.poll_id;
  new.display_name := nm;
  new.created_at   := coalesce(new.created_at, now());
  return new;
end;
$$;

drop trigger if exists club_poll_votes_guard_trg on public.club_poll_votes;
create trigger club_poll_votes_guard_trg
  before insert on public.club_poll_votes
  for each row execute function public.club_poll_vote_guard();

-- ──────────────────────────── 3. 권한 ────────────────────────────
alter table public.club_polls        enable row level security;
alter table public.club_poll_options enable row level security;
alter table public.club_poll_votes   enable row level security;

revoke all on public.club_polls        from anon;
revoke all on public.club_poll_options from anon;
revoke all on public.club_poll_votes   from anon;

grant select, insert, update, delete on public.club_polls        to authenticated;
grant select, insert, update, delete on public.club_poll_options to authenticated;
grant select, insert, delete         on public.club_poll_votes   to authenticated;

-- club_polls: 읽기는 전원, 만들기·마감·삭제는 운영진만
drop policy if exists club_polls_select on public.club_polls;
create policy club_polls_select on public.club_polls
  for select to authenticated using (true);

drop policy if exists club_polls_insert on public.club_polls;
create policy club_polls_insert on public.club_polls
  for insert to authenticated
  with check (created_by = auth.uid() and public.is_admin());

drop policy if exists club_polls_update on public.club_polls;
create policy club_polls_update on public.club_polls
  for update to authenticated
  using (public.is_admin())
  with check (public.is_admin());

drop policy if exists club_polls_delete on public.club_polls;
create policy club_polls_delete on public.club_polls
  for delete to authenticated using (public.is_admin());

-- club_poll_options: 읽기는 전원, 쓰기는 운영진만
drop policy if exists club_poll_options_select on public.club_poll_options;
create policy club_poll_options_select on public.club_poll_options
  for select to authenticated using (true);

drop policy if exists club_poll_options_insert on public.club_poll_options;
create policy club_poll_options_insert on public.club_poll_options
  for insert to authenticated with check (public.is_admin());

drop policy if exists club_poll_options_update on public.club_poll_options;
create policy club_poll_options_update on public.club_poll_options
  for update to authenticated using (public.is_admin()) with check (public.is_admin());

drop policy if exists club_poll_options_delete on public.club_poll_options;
create policy club_poll_options_delete on public.club_poll_options
  for delete to authenticated using (public.is_admin());

-- club_poll_votes: 읽기도 내 행만(익명 보장), 쓰기도 내 것만
drop policy if exists club_poll_votes_select on public.club_poll_votes;
create policy club_poll_votes_select on public.club_poll_votes
  for select to authenticated using (user_id = auth.uid());

drop policy if exists club_poll_votes_insert on public.club_poll_votes;
create policy club_poll_votes_insert on public.club_poll_votes
  for insert to authenticated with check (user_id = auth.uid());

drop policy if exists club_poll_votes_delete on public.club_poll_votes;
create policy club_poll_votes_delete on public.club_poll_votes
  for delete to authenticated using (user_id = auth.uid());

-- ──────────────────────────── 4. 집계 함수 ────────────────────────────
-- 득표수와 투표자 수. 익명 여부와 상관없이 숫자만 돌려준다(누가 찍었는지는 없음).
create or replace function public.poll_option_stats()
returns table (poll_id uuid, option_id uuid, votes int, voters int)
language sql
security definer
set search_path to 'public'
stable
as $$
  select v.poll_id,
         v.option_id,
         count(*)::int as votes,
         (select count(distinct x.user_id)::int
            from public.club_poll_votes x where x.poll_id = v.poll_id) as voters
    from public.club_poll_votes v
   where auth.uid() is not null
   group by v.poll_id, v.option_id;
$$;

revoke all on function public.poll_option_stats() from public;
revoke all on function public.poll_option_stats() from anon;
grant execute on function public.poll_option_stats() to authenticated;

-- 항목별 투표자 이름. 익명 투표에서는 아무것도 돌려주지 않는다.
create or replace function public.poll_voters(p_poll_id uuid)
returns table (option_id uuid, display_name text)
language plpgsql
security definer
set search_path to 'public'
stable
as $$
declare
  is_anon boolean;
begin
  if auth.uid() is null then
    return;
  end if;

  select coalesce(p.is_anonymous, true) into is_anon
    from public.club_polls p where p.id = p_poll_id;

  if is_anon is null or is_anon then
    return;
  end if;

  return query
    select v.option_id, coalesce(v.display_name, '회원')
      from public.club_poll_votes v
     where v.poll_id = p_poll_id
     order by v.created_at;
end;
$$;

revoke all on function public.poll_voters(uuid) from public;
revoke all on function public.poll_voters(uuid) from anon;
grant execute on function public.poll_voters(uuid) to authenticated;
