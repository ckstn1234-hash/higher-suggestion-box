-- HIGHER 볼링클럽 통합 웹앱 · Supabase 스키마 v2 (2026-11-29)
-- 기존 익명 건의함(suggestions / submit_suggestion / ping)은 그대로 두고,
-- 회원 계정·역할(profiles)과 운영진 전용 RPC를 추가한다.

-- ── 회원 프로필 / 역할 ────────────────────────────────────────
create table if not exists public.profiles (
  id         uuid primary key references auth.users(id) on delete cascade,
  username   text not null unique,
  role       text not null default 'member' check (role in ('member','admin')),
  created_at timestamptz not null default now()
);

alter table public.profiles enable row level security;
revoke all on table public.profiles from anon, authenticated;
grant select on table public.profiles to authenticated;

-- 호출자가 운영진인지 확인 (security definer 라 RLS 를 우회해 재귀가 없다)
create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin');
$$;
revoke all on function public.is_admin() from public, anon;
grant execute on function public.is_admin() to authenticated;

drop policy if exists profiles_select_self on public.profiles;
create policy profiles_select_self on public.profiles
  for select to authenticated using (id = auth.uid());

drop policy if exists profiles_select_admin on public.profiles;
create policy profiles_select_admin on public.profiles
  for select to authenticated using (public.is_admin());

-- auth.users 에 계정이 생기면 프로필을 자동 생성한다 (기본 역할 member)
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_username text;
begin
  v_username := btrim(coalesce(new.raw_user_meta_data->>'username', split_part(new.email, '@', 1)));
  if v_username = '' then
    v_username := split_part(new.email, '@', 1);
  end if;
  if exists (select 1 from public.profiles where username = v_username) then
    v_username := v_username || '_' || substr(new.id::text, 1, 4);
  end if;
  insert into public.profiles (id, username, role)
  values (new.id, v_username, 'member')
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ── 내 정보 ─────────────────────────────────────────────────
create or replace function public.my_profile()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (select jsonb_build_object('id', id, 'username', username, 'role', role)
       from public.profiles where id = auth.uid()),
    '{}'::jsonb);
$$;
revoke all on function public.my_profile() from public, anon;
grant execute on function public.my_profile() to authenticated;

-- ── 운영진: 계정 목록 / 역할 변경 ────────────────────────────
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
      'created_at', p.created_at,
      'last_sign_in_at', u.last_sign_in_at
    ) as j
    from public.profiles p
    left join auth.users u on u.id = p.id
  ) x;

  return jsonb_build_object('ok', true, 'items', v_items);
end;
$$;
revoke all on function public.admin_list_accounts() from public, anon;
grant execute on function public.admin_list_accounts() to authenticated;

create or replace function public.admin_set_role(p_user_id uuid, p_role text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_admins int;
  v_current text;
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

  select role into v_current from public.profiles where id = p_user_id;
  if v_current is null then
    raise exception 'NOT_FOUND';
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

-- ── 운영진: 건의함 관리 (구 비밀번호 방식 admin_api 대체) ─────
create or replace function public.admin_suggestions()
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
  select coalesce(jsonb_agg(to_jsonb(s) order by s.created_at desc), '[]'::jsonb) into v_items
  from public.suggestions s;
  return jsonb_build_object('ok', true, 'items', v_items);
end;
$$;
revoke all on function public.admin_suggestions() from public, anon;
grant execute on function public.admin_suggestions() to authenticated;

create or replace function public.admin_suggestion_update(p_id uuid, p_status text default null, p_note text default null, p_delete boolean default false)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_item jsonb;
begin
  if not public.is_admin() then
    raise exception 'FORBIDDEN';
  end if;

  if p_delete then
    delete from public.suggestions where id = p_id returning to_jsonb(suggestions) into v_item;
    if v_item is null then raise exception 'NOT_FOUND'; end if;
    return jsonb_build_object('ok', true, 'deleted', p_id);
  end if;

  if p_status is not null and p_status not in ('received','reviewing','done') then
    raise exception 'BAD_STATUS';
  end if;
  if p_note is not null and char_length(p_note) > 2000 then
    raise exception 'NOTE_TOO_LONG';
  end if;

  update public.suggestions
     set status = coalesce(p_status, status),
         admin_note = case when p_note is null then admin_note else nullif(btrim(p_note), '') end,
         updated_at = now()
   where id = p_id
  returning to_jsonb(suggestions) into v_item;

  if v_item is null then raise exception 'NOT_FOUND'; end if;
  return jsonb_build_object('ok', true, 'item', v_item);
end;
$$;
revoke all on function public.admin_suggestion_update(uuid, text, text, boolean) from public, anon;
grant execute on function public.admin_suggestion_update(uuid, text, text, boolean) to authenticated;

-- 구 비밀번호 기반 운영진 RPC 는 제거한다 (역할 기반 RPC 로 대체)
drop function if exists public.admin_api(text, text, jsonb);
delete from private_admin.settings where key = 'admin_password_hash';
