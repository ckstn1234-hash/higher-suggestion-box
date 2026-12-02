-- HIGHER 볼링클럽 통합 웹앱 · Supabase 스키마 v15 (2026-12-03) — 신입 회원가입 운영진 승인제
--
-- 1) profiles.approval_status ('pending' | 'approved' | 'rejected')
--    · 기존 계정은 전부 'approved' 로 백필한다(마이그레이션 시 한 번).
--    · 새 계정(handle_new_user)은 'pending' 으로 만들고, 운영진이 승인해야 정상 회원이 된다.
-- 2) 승인 대기 화면을 위한 RPC: my_profile 이 approval_status 를 돌려준다.
-- 3) 운영진 승인/거절 RPC: admin_pending_accounts(), admin_set_approval(uuid, text)
-- 4) RLS: 클럽 내부 테이블은 '승인된 회원'만 읽고 쓸 수 있다(public.is_approved()).
-- 5) SECURITY DEFINER RPC(테이블 RLS 를 우회하는 함수)에도 같은 가드를 넣는다.
-- 6) (보안 보강) sheet_sync_items 의 anon/authenticated 실행 권한 회수 — service_role 전용.

-- ── 1. 프로필 승인 상태 ────────────────────────────────────────
alter table public.profiles
  add column if not exists approval_status text,
  add column if not exists approval_decided_at timestamptz,
  add column if not exists approval_decided_by uuid,
  add column if not exists approval_notified_at timestamptz;

-- 기존 계정은 모두 정상 승인 상태로 백필 (아직 값이 없는 행만)
update public.profiles set approval_status = 'approved' where approval_status is null;

alter table public.profiles alter column approval_status set default 'approved';

alter table public.profiles drop constraint if exists profiles_approval_status_chk;
alter table public.profiles
  add constraint profiles_approval_status_chk
  check (approval_status in ('pending','approved','rejected'));

alter table public.profiles alter column approval_status set not null;

-- 새 계정은 승인 대기로 시작한다
alter table public.profiles alter column approval_status set default 'pending';

create index if not exists profiles_approval_status_idx
  on public.profiles (approval_status, created_at desc);

-- ── 2. 도우미 함수 ──────────────────────────────────────────────
create or replace function public.is_approved()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.profiles
     where id = auth.uid() and approval_status = 'approved'
  );
$$;
revoke all on function public.is_approved() from public, anon;
grant execute on function public.is_approved() to authenticated;

-- 승인되지 않은 로그인 사용자면 예외를 던진다(anon 은 통과 — 익명 건의 등 비로그인 기능 보존)
create or replace function public.assert_approved()
returns void
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if auth.uid() is not null and not public.is_approved() then
    raise exception 'APPROVAL_PENDING' using errcode = '42501';
  end if;
end;
$$;
revoke all on function public.assert_approved() from public, anon;
grant execute on function public.assert_approved() to authenticated;

-- ── 3. 가입 트리거: 새 계정은 승인 대기 ─────────────────────────
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_username text;
  v_member   text;
begin
  v_username := btrim(coalesce(new.raw_user_meta_data->>'username', split_part(new.email, '@', 1)));
  if v_username = '' then
    v_username := split_part(new.email, '@', 1);
  end if;
  if exists (select 1 from public.profiles where username = v_username) then
    v_username := v_username || '_' || substr(new.id::text, 1, 4);
  end if;

  v_member := nullif(btrim(coalesce(new.raw_user_meta_data->>'member_name', '')), '');

  begin
    insert into public.profiles (id, username, role, member_name, approval_status)
    values (new.id, v_username, 'member', v_member, 'pending')
    on conflict (id) do nothing;
  exception when unique_violation then
    -- 이름이 다른 계정에 이미 연결돼 있으면 이름만 비우고 계정은 만든다(가입 실패로 막지 않는다)
    insert into public.profiles (id, username, role, approval_status)
    values (new.id, v_username, 'member', 'pending')
    on conflict (id) do nothing;
  end;

  return new;
end;
$$;

-- ── 4. 내 정보: 승인 상태 포함 ─────────────────────────────────
create or replace function public.my_profile()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (select jsonb_build_object('id', id, 'username', username, 'role', role,
                               'member_name', member_name, 'avatar_url', avatar_url,
                               'birthday', birthday, 'phone', phone,
                               'approval_status', approval_status,
                               'approval_decided_at', approval_decided_at,
                               'created_at', created_at)
       from public.profiles where id = auth.uid()),
    '{}'::jsonb);
$$;
revoke all on function public.my_profile() from public, anon;
grant execute on function public.my_profile() to authenticated;

-- ── 5. 운영진: 계정 목록(승인 상태 포함) ────────────────────────
create or replace function public.admin_list_accounts()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_items jsonb;
begin
  if not public.is_admin() then
    raise exception 'FORBIDDEN';
  end if;

  select coalesce(jsonb_agg(j order by j->>'created_at'), '[]'::jsonb) into v_items
  from (
    select jsonb_build_object(
      'id', p.id,
      'username', p.username,
      'role', p.role,
      'member_name', p.member_name,
      'birthday', p.birthday,
      'phone', p.phone,
      'created_at', p.created_at,
      'last_sign_in_at', u.last_sign_in_at,
      'approval_status', p.approval_status,
      'approval_decided_at', p.approval_decided_at
    ) as j
    from public.profiles p
    left join auth.users u on u.id = p.id
  ) x;

  return jsonb_build_object('ok', true, 'items', v_items);
end;
$$;
revoke all on function public.admin_list_accounts() from public, anon;
grant execute on function public.admin_list_accounts() to authenticated;

-- 승인 대기 목록 (오래 기다린 순)
create or replace function public.admin_pending_accounts()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_items jsonb;
begin
  if not public.is_admin() then
    raise exception 'FORBIDDEN';
  end if;

  select coalesce(jsonb_agg(j order by j->>'created_at'), '[]'::jsonb) into v_items
  from (
    select jsonb_build_object(
      'id', p.id,
      'username', p.username,
      'member_name', p.member_name,
      'created_at', p.created_at,
      'last_sign_in_at', u.last_sign_in_at
    ) as j
    from public.profiles p
    left join auth.users u on u.id = p.id
    where p.approval_status = 'pending'
  ) x;

  return jsonb_build_object('ok', true, 'count', jsonb_array_length(v_items), 'items', v_items);
end;
$$;
revoke all on function public.admin_pending_accounts() from public, anon;
grant execute on function public.admin_pending_accounts() to authenticated;

-- 승인 / 거절 / 대기 되돌리기
create or replace function public.admin_set_approval(p_user_id uuid, p_status text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_role text;
  v_cur  text;
begin
  if auth.uid() is null then
    raise exception 'UNAUTHORIZED';
  end if;
  if not public.is_admin() then
    raise exception 'FORBIDDEN';
  end if;
  if p_status not in ('approved','rejected','pending') then
    raise exception 'BAD_STATUS';
  end if;
  if p_user_id = auth.uid() then
    raise exception 'SELF_CHANGE_NOT_ALLOWED';
  end if;

  select role, approval_status into v_role, v_cur
    from public.profiles where id = p_user_id;
  if v_role is null then
    raise exception 'NOT_FOUND';
  end if;
  if v_role = 'admin' then
    -- 운영진 계정은 승인 대기/거절로 잠글 수 없다(운영진 잠금 사고 방지)
    raise exception 'ADMIN_NOT_ALLOWED';
  end if;

  update public.profiles
     set approval_status = p_status,
         approval_decided_at = case when p_status = 'pending' then null else now() end,
         approval_decided_by = case when p_status = 'pending' then null else auth.uid() end
   where id = p_user_id;

  return jsonb_build_object('ok', true, 'id', p_user_id, 'approval_status', p_status);
end;
$$;
revoke all on function public.admin_set_approval(uuid, text) from public, anon;
grant execute on function public.admin_set_approval(uuid, text) to authenticated;

-- 운영진 역할 변경은 승인된 계정에만
create or replace function public.admin_set_role(p_user_id uuid, p_role text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_admins int;
  v_current text;
  v_appr text;
begin
  if not public.is_admin() then
    raise exception 'FORBIDDEN';
  end if;
  if p_role not in ('member','admin') then
    raise exception 'BAD_ROLE';
  end if;
  if p_user_id = auth.uid() then
    raise exception 'SELF_CHANGE_NOT_ALLOWED';
  end if;

  select role, approval_status into v_current, v_appr
    from public.profiles where id = p_user_id;
  if v_current is null then
    raise exception 'NOT_FOUND';
  end if;
  if v_appr <> 'approved' then
    raise exception 'NOT_APPROVED';
  end if;

  if v_current = 'admin' and p_role = 'member' then
    select count(*) into v_admins from public.profiles where role = 'admin';
    if v_admins <= 1 then
      raise exception 'LAST_ADMIN';
    end if;
  end if;

  update public.profiles set role = p_role where id = p_user_id;
  return jsonb_build_object('ok', true, 'id', p_user_id, 'role', p_role);
end;
$$;
revoke all on function public.admin_set_role(uuid, text) from public, anon;
grant execute on function public.admin_set_role(uuid, text) to authenticated;

-- 이미 다른 계정이 연결한 이름: 승인된 계정만 (거절·대기 계정이 명단을 막지 않게)
create or replace function public.get_taken_member_names()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(jsonb_agg(member_name order by member_name), '[]'::jsonb)
    from public.profiles
   where member_name is not null and btrim(member_name) <> ''
     and approval_status = 'approved';
$$;

-- ── 6. RLS: 승인된 회원만 ──────────────────────────────────────
-- club_meetings
drop policy if exists club_meetings_select on public.club_meetings;
create policy club_meetings_select on public.club_meetings
  for select to authenticated using (public.is_approved());
drop policy if exists club_meetings_insert on public.club_meetings;
create policy club_meetings_insert on public.club_meetings
  for insert to authenticated with check (created_by = auth.uid() and public.is_approved());
drop policy if exists club_meetings_update on public.club_meetings;
create policy club_meetings_update on public.club_meetings
  for update to authenticated
  using ((created_by = auth.uid() or public.is_admin()) and public.is_approved())
  with check ((created_by = auth.uid() or public.is_admin()) and public.is_approved());
drop policy if exists club_meetings_delete on public.club_meetings;
create policy club_meetings_delete on public.club_meetings
  for delete to authenticated
  using ((created_by = auth.uid() or public.is_admin()) and public.is_approved());

-- club_meeting_likes
drop policy if exists club_meeting_likes_select on public.club_meeting_likes;
create policy club_meeting_likes_select on public.club_meeting_likes
  for select to authenticated using (public.is_approved());
drop policy if exists club_meeting_likes_insert on public.club_meeting_likes;
create policy club_meeting_likes_insert on public.club_meeting_likes
  for insert to authenticated with check (user_id = auth.uid() and public.is_approved());
drop policy if exists club_meeting_likes_delete on public.club_meeting_likes;
create policy club_meeting_likes_delete on public.club_meeting_likes
  for delete to authenticated using ((user_id = auth.uid() or public.is_admin()) and public.is_approved());

-- club_meeting_comments
drop policy if exists club_meeting_comments_select on public.club_meeting_comments;
create policy club_meeting_comments_select on public.club_meeting_comments
  for select to authenticated using (public.is_approved());
drop policy if exists club_meeting_comments_insert on public.club_meeting_comments;
create policy club_meeting_comments_insert on public.club_meeting_comments
  for insert to authenticated with check (user_id = auth.uid() and public.is_approved());
drop policy if exists club_meeting_comments_delete on public.club_meeting_comments;
create policy club_meeting_comments_delete on public.club_meeting_comments
  for delete to authenticated using ((user_id = auth.uid() or public.is_admin()) and public.is_approved());

-- meeting_rsvps
drop policy if exists meeting_rsvps_select on public.meeting_rsvps;
create policy meeting_rsvps_select on public.meeting_rsvps
  for select to authenticated using (public.is_approved());
drop policy if exists meeting_rsvps_insert on public.meeting_rsvps;
create policy meeting_rsvps_insert on public.meeting_rsvps
  for insert to authenticated with check (user_id = auth.uid() and public.is_approved());
drop policy if exists meeting_rsvps_update on public.meeting_rsvps;
create policy meeting_rsvps_update on public.meeting_rsvps
  for update to authenticated
  using (user_id = auth.uid() and public.is_approved())
  with check (user_id = auth.uid() and public.is_approved());
drop policy if exists meeting_rsvps_delete on public.meeting_rsvps;
create policy meeting_rsvps_delete on public.meeting_rsvps
  for delete to authenticated using ((user_id = auth.uid() or public.is_admin()) and public.is_approved());

-- meeting_scores
drop policy if exists meeting_scores_select on public.meeting_scores;
create policy meeting_scores_select on public.meeting_scores
  for select to authenticated using (public.is_approved());
drop policy if exists meeting_scores_insert on public.meeting_scores;
create policy meeting_scores_insert on public.meeting_scores
  for insert to authenticated with check (user_id = auth.uid() and public.is_approved());
drop policy if exists meeting_scores_update on public.meeting_scores;
create policy meeting_scores_update on public.meeting_scores
  for update to authenticated
  using ((user_id = auth.uid() or public.is_admin()) and public.is_approved())
  with check ((user_id = auth.uid() or public.is_admin()) and public.is_approved());
drop policy if exists meeting_scores_delete on public.meeting_scores;
create policy meeting_scores_delete on public.meeting_scores
  for delete to authenticated using ((user_id = auth.uid() or public.is_admin()) and public.is_approved());

-- club_polls
drop policy if exists club_polls_select on public.club_polls;
create policy club_polls_select on public.club_polls
  for select to authenticated using (public.is_approved());
drop policy if exists club_polls_insert on public.club_polls;
create policy club_polls_insert on public.club_polls
  for insert to authenticated with check (created_by = auth.uid() and public.is_admin() and public.is_approved());
drop policy if exists club_polls_update on public.club_polls;
create policy club_polls_update on public.club_polls
  for update to authenticated
  using (public.is_admin() and public.is_approved())
  with check (public.is_admin() and public.is_approved());
drop policy if exists club_polls_delete on public.club_polls;
create policy club_polls_delete on public.club_polls
  for delete to authenticated using (public.is_admin() and public.is_approved());

-- club_poll_options
drop policy if exists club_poll_options_select on public.club_poll_options;
create policy club_poll_options_select on public.club_poll_options
  for select to authenticated using (public.is_approved());
drop policy if exists club_poll_options_insert on public.club_poll_options;
create policy club_poll_options_insert on public.club_poll_options
  for insert to authenticated with check (public.is_admin() and public.is_approved());
drop policy if exists club_poll_options_update on public.club_poll_options;
create policy club_poll_options_update on public.club_poll_options
  for update to authenticated
  using (public.is_admin() and public.is_approved())
  with check (public.is_admin() and public.is_approved());
drop policy if exists club_poll_options_delete on public.club_poll_options;
create policy club_poll_options_delete on public.club_poll_options
  for delete to authenticated using (public.is_admin() and public.is_approved());

-- club_poll_votes
drop policy if exists club_poll_votes_select on public.club_poll_votes;
create policy club_poll_votes_select on public.club_poll_votes
  for select to authenticated using (user_id = auth.uid() and public.is_approved());
drop policy if exists club_poll_votes_insert on public.club_poll_votes;
create policy club_poll_votes_insert on public.club_poll_votes
  for insert to authenticated with check (user_id = auth.uid() and public.is_approved());
drop policy if exists club_poll_votes_delete on public.club_poll_votes;
create policy club_poll_votes_delete on public.club_poll_votes
  for delete to authenticated using (user_id = auth.uid() and public.is_approved());

-- highroll_posts
drop policy if exists highroll_posts_select on public.highroll_posts;
create policy highroll_posts_select on public.highroll_posts
  for select to authenticated using (public.is_approved());
drop policy if exists highroll_posts_insert on public.highroll_posts;
create policy highroll_posts_insert on public.highroll_posts
  for insert to authenticated with check (auth.uid() = user_id and public.is_approved());
drop policy if exists highroll_posts_update on public.highroll_posts;
create policy highroll_posts_update on public.highroll_posts
  for update to authenticated
  using (auth.uid() = user_id and public.is_approved())
  with check (auth.uid() = user_id and public.is_approved());
drop policy if exists highroll_posts_delete on public.highroll_posts;
create policy highroll_posts_delete on public.highroll_posts
  for delete to authenticated using ((auth.uid() = user_id or public.is_admin()) and public.is_approved());

-- highroll_comments
drop policy if exists highroll_comments_select on public.highroll_comments;
create policy highroll_comments_select on public.highroll_comments
  for select to authenticated using (public.is_approved());
drop policy if exists highroll_comments_insert on public.highroll_comments;
create policy highroll_comments_insert on public.highroll_comments
  for insert to authenticated with check (auth.uid() = user_id and public.is_approved());
drop policy if exists highroll_comments_delete on public.highroll_comments;
create policy highroll_comments_delete on public.highroll_comments
  for delete to authenticated using ((auth.uid() = user_id or public.is_admin()) and public.is_approved());

-- highroll_likes
drop policy if exists highroll_likes_select on public.highroll_likes;
create policy highroll_likes_select on public.highroll_likes
  for select to authenticated using (public.is_approved());
drop policy if exists highroll_likes_insert on public.highroll_likes;
create policy highroll_likes_insert on public.highroll_likes
  for insert to authenticated with check (auth.uid() = user_id and public.is_approved());
drop policy if exists highroll_likes_delete on public.highroll_likes;
create policy highroll_likes_delete on public.highroll_likes
  for delete to authenticated using (auth.uid() = user_id and public.is_approved());

-- highroll_stories (24시간 스토리)
drop policy if exists highroll_stories_select on public.highroll_stories;
create policy highroll_stories_select on public.highroll_stories
  for select to authenticated using (expires_at > now() and public.is_approved());
drop policy if exists highroll_stories_insert on public.highroll_stories;
create policy highroll_stories_insert on public.highroll_stories
  for insert to authenticated with check (auth.uid() = user_id and public.is_approved());
drop policy if exists highroll_stories_delete on public.highroll_stories;
create policy highroll_stories_delete on public.highroll_stories
  for delete to authenticated using ((auth.uid() = user_id or public.is_admin()) and public.is_approved());

-- highroll_story_likes
drop policy if exists highroll_story_likes_select on public.highroll_story_likes;
create policy highroll_story_likes_select on public.highroll_story_likes
  for select to authenticated using (
    public.is_approved() and
    exists (select 1 from public.highroll_stories s where s.id = highroll_story_likes.story_id and s.expires_at > now())
  );
drop policy if exists highroll_story_likes_insert on public.highroll_story_likes;
create policy highroll_story_likes_insert on public.highroll_story_likes
  for insert to authenticated with check (
    user_id = auth.uid() and public.is_approved() and
    exists (select 1 from public.highroll_stories s where s.id = highroll_story_likes.story_id and s.expires_at > now())
  );
drop policy if exists highroll_story_likes_delete on public.highroll_story_likes;
create policy highroll_story_likes_delete on public.highroll_story_likes
  for delete to authenticated using (user_id = auth.uid() and public.is_approved());

-- highroll_story_views
drop policy if exists highroll_story_views_select on public.highroll_story_views;
create policy highroll_story_views_select on public.highroll_story_views
  for select to authenticated using (viewer_id = auth.uid() and public.is_approved());
drop policy if exists highroll_story_views_insert on public.highroll_story_views;
create policy highroll_story_views_insert on public.highroll_story_views
  for insert to authenticated with check (
    viewer_id = auth.uid() and public.is_approved() and
    exists (select 1 from public.highroll_stories s where s.id = highroll_story_views.story_id and s.expires_at > now())
  );
drop policy if exists highroll_story_views_delete on public.highroll_story_views;
create policy highroll_story_views_delete on public.highroll_story_views
  for delete to authenticated using (viewer_id = auth.uid() and public.is_approved());

-- highroll_notifications (🔔 알림함)
drop policy if exists highroll_notifications_select on public.highroll_notifications;
create policy highroll_notifications_select on public.highroll_notifications
  for select to authenticated using (auth.uid() = recipient_user_id and public.is_approved());
drop policy if exists highroll_notifications_update on public.highroll_notifications;
create policy highroll_notifications_update on public.highroll_notifications
  for update to authenticated
  using (auth.uid() = recipient_user_id and public.is_approved())
  with check (auth.uid() = recipient_user_id and public.is_approved());
drop policy if exists highroll_notifications_delete on public.highroll_notifications;
create policy highroll_notifications_delete on public.highroll_notifications
  for delete to authenticated using (auth.uid() = recipient_user_id and public.is_approved());

-- ── 7. SECURITY DEFINER RPC 가드 (테이블 RLS 를 우회하는 함수) ──
create or replace function public.today_birthdays()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v jsonb;
begin
  perform public.assert_approved();
  select coalesce(jsonb_agg(nm order by nm), '[]'::jsonb) into v
  from (
    select distinct coalesce(nullif(btrim(p.member_name), ''), nullif(btrim(p.username), ''), '회원') as nm
      from public.profiles p
     where p.birthday is not null
       and p.approval_status = 'approved'
       and to_char(p.birthday, 'MM-DD') = to_char((now() at time zone 'Asia/Seoul')::date, 'MM-DD')
  ) s;
  return v;
end;
$$;

create or replace function public.highroll_unread_count()
returns integer
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v int;
begin
  perform public.assert_approved();
  select count(*)::int into v
    from public.highroll_notifications n
   where n.recipient_user_id = auth.uid()
     and n.is_read = false;
  return coalesce(v, 0);
end;
$$;

create or replace function public.member_avatars()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v jsonb;
begin
  perform public.assert_approved();
  select coalesce(
    jsonb_agg(jsonb_build_object('name', member_name, 'avatar_url', avatar_url) order by member_name),
    '[]'::jsonb) into v
    from public.profiles
   where member_name is not null and btrim(member_name) <> ''
     and avatar_url is not null
     and approval_status = 'approved';
  return v;
end;
$$;

create or replace function public.meeting_member_list()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v jsonb;
begin
  perform public.assert_approved();
  select coalesce(
    jsonb_agg(jsonb_build_object(
      'id', p.id,
      'name', coalesce(nullif(btrim(p.member_name), ''), nullif(btrim(p.username), ''), '회원'),
      'avatar_url', p.avatar_url
    ) order by coalesce(nullif(btrim(p.member_name), ''), nullif(btrim(p.username), ''), '회원')),
    '[]'::jsonb) into v
    from public.profiles p
   where p.approval_status = 'approved';
  return v;
end;
$$;

create or replace function public.highroll_author_names()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v jsonb;
begin
  perform public.assert_approved();
  select coalesce(
    jsonb_agg(jsonb_build_object('username', username,
                                 'member_name', member_name,
                                 'avatar_url', avatar_url) order by username),
    '[]'::jsonb) into v
    from public.profiles
   where ((member_name is not null and btrim(member_name) <> '')
      or avatar_url is not null)
     and approval_status = 'approved';
  return v;
end;
$$;

create or replace function public.highroll_story_viewers(p_story_id uuid)
returns TABLE(viewer_id uuid, username text, member_name text, avatar_url text, viewed_at timestamp with time zone)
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
  perform public.assert_approved();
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

create or replace function public.poll_option_stats()
returns TABLE(poll_id uuid, option_id uuid, votes integer, voters integer)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  perform public.assert_approved();
  return query
    select v.poll_id,
           v.option_id,
           count(*)::int as votes,
           (select count(distinct x.user_id)::int
              from public.club_poll_votes x where x.poll_id = v.poll_id) as voters
      from public.club_poll_votes v
     where auth.uid() is not null
     group by v.poll_id, v.option_id;
end;
$$;

create or replace function public.poll_voters(p_poll_id uuid)
returns TABLE(option_id uuid, display_name text)
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  is_anon boolean;
begin
  if auth.uid() is null then
    return;
  end if;
  perform public.assert_approved();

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

create or replace function public.get_my_suggestions(p_codes text[])
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_codes   text[];
  v_items   jsonb;
  v_missing jsonb;
begin
  perform public.assert_approved();

  if p_codes is null or coalesce(array_length(p_codes, 1), 0) = 0 then
    return jsonb_build_object('ok', true, 'items', '[]'::jsonb, 'missing', '[]'::jsonb);
  end if;
  if array_length(p_codes, 1) > 30 then
    raise exception '한 번에 30개까지 조회할 수 있습니다.' using errcode = '22023';
  end if;

  select array_agg(distinct upper(btrim(c)))
    into v_codes
    from unnest(p_codes) as c
   where c is not null and btrim(c) <> '';

  if v_codes is null then
    return jsonb_build_object('ok', true, 'items', '[]'::jsonb, 'missing', '[]'::jsonb);
  end if;

  if exists (
    select 1 from unnest(v_codes) as c
     where c !~ '^HG-[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{4,10}$'
  ) then
    raise exception '조회 코드 형식이 올바르지 않습니다.' using errcode = '22023';
  end if;

  select coalesce(jsonb_agg(j order by ts desc), '[]'::jsonb)
    into v_items
    from (
      select jsonb_build_object(
               'id', s.id,
               'tracking_code', s.tracking_code,
               'category', s.category,
               'content', s.content,
               'status', s.status,
               'created_at', s.created_at,
               'updated_at', s.updated_at,
               'comments', coalesce((
                 select jsonb_agg(jsonb_build_object(
                          'id', c.id,
                          'author_name', c.author_name,
                          'author_avatar_url', p.avatar_url,
                          'content', c.content,
                          'created_at', c.created_at
                        ) order by c.created_at, c.id)
                   from public.suggestion_comments c
                   left join public.profiles p on p.id = c.author_id
                  where c.suggestion_id = s.id
               ), '[]'::jsonb)
             ) as j,
             s.created_at as ts
        from public.suggestions s
       where s.tracking_code = any (v_codes)
    ) x;

  select coalesce(jsonb_agg(c), '[]'::jsonb)
    into v_missing
    from unnest(v_codes) as c
   where not exists (select 1 from public.suggestions s where s.tracking_code = c);

  return jsonb_build_object('ok', true, 'items', v_items, 'missing', v_missing);
end;
$$;

create or replace function public.delete_my_suggestion(p_code text)
returns jsonb
language plpgsql
security definer
set search_path = public, private_admin
as $$
declare
  v_code    text;
  v_deleted integer := 0;
begin
  perform public.assert_approved();

  v_code := upper(btrim(coalesce(p_code, '')));

  if v_code !~ '^HG-[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{4,10}$' then
    raise exception '조회 코드 형식이 올바르지 않습니다.' using errcode = '22023';
  end if;

  delete from public.suggestions s
   where s.tracking_code = v_code;
  get diagnostics v_deleted = row_count;

  return jsonb_build_object('ok', true, 'deleted', v_deleted);
end;
$$;

-- 익명 건의 제출: 비로그인(anon)은 그대로, 로그인 사용자는 승인된 회원만
create or replace function public.submit_suggestion(p_category text, p_content text)
returns jsonb
language plpgsql
security definer
set search_path = public, private_admin
as $$
declare
  v_id      uuid := gen_random_uuid();
  v_created timestamptz;
  v_code    text;
  v_content text;
begin
  perform public.assert_approved();

  v_content := btrim(coalesce(p_content, ''));

  if p_category is null or p_category not in ('정기전 · 정기벙','회비 · 운영','회원 · 분위기','시설 · 기타','앱 기능 추가') then
    raise exception '구분을 선택해 주세요.' using errcode = '22023';
  end if;
  if v_content = '' then
    raise exception '건의 내용을 입력해 주세요.' using errcode = '22023';
  end if;
  if char_length(v_content) > 2000 then
    raise exception '건의 내용은 2,000자까지 쓸 수 있습니다.' using errcode = '22023';
  end if;

  insert into public.suggestions (id, category, content, source, external_id)
  values (v_id, p_category, v_content, 'web', v_id::text)
  returning created_at, tracking_code into v_created, v_code;

  begin
    perform private_admin.notify_telegram(p_category, v_content, v_created);
  exception when others then
    null;
  end;

  return jsonb_build_object('ok', true, 'id', v_id, 'created_at', v_created,
                            'tracking_code', v_code);
end;
$$;

-- ── 8. 보안 보강: 시트 동기화 RPC 는 service_role 전용 ─────────
revoke all on function public.sheet_sync_items(text[], uuid[]) from public, anon, authenticated;
grant execute on function public.sheet_sync_items(text[], uuid[]) to service_role;

revoke all on function public.sheet_sync_index() from public, anon, authenticated;
grant execute on function public.sheet_sync_index() to service_role;
revoke all on function public.sheet_sync_push(jsonb) from public, anon, authenticated;
grant execute on function public.sheet_sync_push(jsonb) to service_role;
revoke all on function public.sheet_sync_set_rows(jsonb) from public, anon, authenticated;
grant execute on function public.sheet_sync_set_rows(jsonb) to service_role;
revoke all on function public.sheet_sync_delete(text[]) from public, anon, authenticated;
grant execute on function public.sheet_sync_delete(text[]) to service_role;

-- PostgREST 스키마 캐시 갱신
notify pgrst, 'reload schema';
