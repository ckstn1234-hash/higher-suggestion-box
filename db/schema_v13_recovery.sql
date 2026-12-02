-- HIGHER 볼링클럽 · v13 본인 확인 기반 아이디 찾기 / 비밀번호 재설정 (2026-12-02)
-- 네이티브 앱·웹앱 공통 계약. 로그인 없이(anon) 호출할 수 있는 두 RPC 와,
-- 운영진이 회원 비밀번호를 초기화하는 RPC, 계정 연락처(phone) 저장 RPC 를 만든다.
--
-- 안전장치
--  · 이름 + (전화 또는 생일) / 이름 + 아이디 + 생일(+ 저장된 전화) 이 모두 맞아야 한다.
--  · 같은 대상에 10분에 5회까지만 시도할 수 있다(public.auth_recovery_attempts).
--  · 실패는 어느 항목이 틀렸는지 알려 주지 않고 NOT_MATCHED 하나로 응답한다.
--  · 비밀번호는 Supabase Auth 와 같은 bcrypt(crypt/gen_salt)로 auth.users.encrypted_password 를 바꾼다.

alter table public.profiles add column if not exists phone text;

create or replace function public.normalize_phone(p text)
returns text language sql immutable as $$
  select nullif(regexp_replace(coalesce(p, ''), '[^0-9]', '', 'g'), '');
$$;

-- ── 내 프로필: phone 포함 ──
create or replace function public.my_profile()
returns jsonb language sql stable security definer set search_path to 'public' as $$
  select coalesce(
    (select jsonb_build_object('id', id, 'username', username, 'role', role,
                               'member_name', member_name, 'avatar_url', avatar_url,
                               'birthday', birthday, 'phone', phone)
       from public.profiles where id = auth.uid()),
    '{}'::jsonb);
$$;
revoke all on function public.my_profile() from public, anon;
grant execute on function public.my_profile() to authenticated;

-- ── 계정 연락처 저장 ──
create or replace function public.set_my_phone(p_phone text)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare
  v_uid uuid := auth.uid();
  v_phone text := public.normalize_phone(p_phone);
begin
  if v_uid is null then raise exception 'UNAUTHORIZED'; end if;
  if v_phone is not null and (length(v_phone) < 9 or length(v_phone) > 11) then
    raise exception 'BAD_PHONE';
  end if;
  update public.profiles set phone = v_phone where id = v_uid;
  if not found then raise exception 'NOT_FOUND'; end if;
  return jsonb_build_object('ok', true, 'phone', v_phone);
end;
$$;
revoke all on function public.set_my_phone(text) from public;
grant execute on function public.set_my_phone(text) to authenticated;

create or replace function public.admin_set_phone(p_user_id uuid, p_phone text)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare
  v_phone text := public.normalize_phone(p_phone);
begin
  if not public.is_admin() then raise exception 'FORBIDDEN'; end if;
  if p_user_id is null then raise exception 'BAD_USER'; end if;
  if v_phone is not null and (length(v_phone) < 9 or length(v_phone) > 11) then
    raise exception 'BAD_PHONE';
  end if;
  update public.profiles set phone = v_phone where id = p_user_id;
  if not found then raise exception 'NOT_FOUND'; end if;
  return jsonb_build_object('ok', true, 'phone', v_phone);
end;
$$;
revoke all on function public.admin_set_phone(uuid, text) from public;
grant execute on function public.admin_set_phone(uuid, text) to authenticated;

-- ── 운영진 계정 목록에 phone 포함 ──
create or replace function public.admin_list_accounts()
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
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

-- ── 시도 기록(읽기·쓰기는 definer 함수만) ──
create table if not exists public.auth_recovery_attempts (
  id          bigserial primary key,
  kind        text not null,
  identifier  text not null,
  created_at  timestamptz not null default now()
);
alter table public.auth_recovery_attempts enable row level security;
revoke all on table public.auth_recovery_attempts from public, anon, authenticated;
create index if not exists auth_recovery_attempts_idx
  on public.auth_recovery_attempts (identifier, created_at desc);

create or replace function public.recovery_attempt(p_kind text, p_identifier text)
returns boolean language plpgsql security definer set search_path to 'public' as $$
declare
  v_count int;
begin
  select count(*) into v_count
    from public.auth_recovery_attempts
   where identifier = p_identifier
     and created_at > now() - interval '10 minutes';
  if v_count >= 5 then
    return false;
  end if;
  insert into public.auth_recovery_attempts (kind, identifier) values (p_kind, p_identifier);
  -- 오래된 기록 정리(가끔)
  if random() < 0.05 then
    delete from public.auth_recovery_attempts where created_at < now() - interval '2 days';
  end if;
  return true;
end;
$$;
revoke all on function public.recovery_attempt(text, text) from public, anon, authenticated;

-- ── 아이디 찾기: 이름 + (전화 또는 생일) ──
create or replace function public.find_login_id(
  p_name text,
  p_phone text default null,
  p_birthday date default null
) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare
  v_name  text := btrim(coalesce(p_name, ''));
  v_phone text := public.normalize_phone(p_phone);
  v_username text;
  v_ident text;
begin
  perform pg_sleep(0.35);
  if v_name = '' or (v_phone is null and p_birthday is null) then
    return jsonb_build_object('ok', false, 'error', 'INVALID_INPUT');
  end if;

  v_ident := 'id:' || lower(v_name) || ':' || coalesce(v_phone, '') || ':' || coalesce(p_birthday::text, '');
  if not public.recovery_attempt('find_id', v_ident) then
    return jsonb_build_object('ok', false, 'error', 'TOO_MANY_ATTEMPTS');
  end if;

  select p.username into v_username
    from public.profiles p
   where btrim(coalesce(p.member_name, '')) = v_name
     and (
       (v_phone is not null and public.normalize_phone(p.phone) = v_phone)
       or (p_birthday is not null and p.birthday = p_birthday)
     )
   order by p.created_at
   limit 1;

  if v_username is null then
    return jsonb_build_object('ok', false, 'error', 'NOT_MATCHED');
  end if;
  return jsonb_build_object('ok', true, 'username', v_username);
end;
$$;
revoke all on function public.find_login_id(text, text, date) from public;
grant execute on function public.find_login_id(text, text, date) to anon, authenticated;

-- ── 비밀번호 재설정: 이름 + 아이디 + 생일 (+ 저장된 전화가 있으면 전화까지) ──
create or replace function public.reset_password_with_identity(
  p_username text,
  p_name text,
  p_phone text,
  p_birthday date,
  p_new_password text
) returns jsonb language plpgsql security definer set search_path to 'public', 'auth', 'extensions' as $$
declare
  v_username text := lower(btrim(coalesce(p_username, '')));
  v_name  text := btrim(coalesce(p_name, ''));
  v_phone text := public.normalize_phone(p_phone);
  v_uid   uuid;
  v_stored_phone text;
begin
  perform pg_sleep(0.5);
  if v_username = '' or v_name = '' or p_birthday is null or p_new_password is null then
    return jsonb_build_object('ok', false, 'error', 'INVALID_INPUT');
  end if;
  if length(p_new_password) < 8 or length(p_new_password) > 72 then
    return jsonb_build_object('ok', false, 'error', 'WEAK_PASSWORD');
  end if;
  if not public.recovery_attempt('reset_password', 'pw:' || v_username) then
    return jsonb_build_object('ok', false, 'error', 'TOO_MANY_ATTEMPTS');
  end if;

  select p.id, public.normalize_phone(p.phone)
    into v_uid, v_stored_phone
    from public.profiles p
   where lower(p.username) = v_username
     and btrim(coalesce(p.member_name, '')) = v_name
     and p.birthday = p_birthday
   limit 1;

  if v_uid is null then
    return jsonb_build_object('ok', false, 'error', 'NOT_MATCHED');
  end if;
  -- 계정에 전화번호가 저장돼 있으면 전화도 맞아야 한다.
  if v_stored_phone is not null and v_stored_phone <> coalesce(v_phone, '') then
    return jsonb_build_object('ok', false, 'error', 'NOT_MATCHED');
  end if;

  update auth.users
     set encrypted_password = extensions.crypt(p_new_password, extensions.gen_salt('bf', 10)),
         updated_at = now()
   where id = v_uid;
  if not found then
    return jsonb_build_object('ok', false, 'error', 'NOT_MATCHED');
  end if;

  return jsonb_build_object('ok', true);
end;
$$;
revoke all on function public.reset_password_with_identity(text, text, text, date, text) from public;
grant execute on function public.reset_password_with_identity(text, text, text, date, text) to anon, authenticated;

-- ── 운영진: 회원 비밀번호 초기화 ──
create or replace function public.admin_reset_password(p_user_id uuid, p_new_password text)
returns jsonb language plpgsql security definer set search_path to 'public', 'auth', 'extensions' as $$
begin
  if not public.is_admin() then raise exception 'FORBIDDEN'; end if;
  if p_user_id is null then raise exception 'BAD_USER'; end if;
  if p_new_password is null or length(p_new_password) < 8 or length(p_new_password) > 72 then
    raise exception 'WEAK_PASSWORD';
  end if;
  update auth.users
     set encrypted_password = extensions.crypt(p_new_password, extensions.gen_salt('bf', 10)),
         updated_at = now()
   where id = p_user_id;
  if not found then raise exception 'NOT_FOUND'; end if;
  return jsonb_build_object('ok', true);
end;
$$;
revoke all on function public.admin_reset_password(uuid, text) from public, anon;
grant execute on function public.admin_reset_password(uuid, text) to authenticated;

-- 확인용
select proname, pg_get_function_identity_arguments(oid) as args
  from pg_proc
 where proname in ('find_login_id','reset_password_with_identity','admin_reset_password','set_my_phone','admin_set_phone')
 order by proname;
