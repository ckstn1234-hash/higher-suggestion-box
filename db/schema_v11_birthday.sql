-- HIGHER 볼링클럽 · v37 생일 축하 (2026-12-02)
-- profiles 에 생일(date)을 더하고, 본인·운영진이 채울 수 있게 하며,
-- 오늘(KST) 생일인 가입 회원의 이름만 모두에게 알려 주는 RPC 를 만든다.
-- 생년까지는 아무에게도 공개하지 않는다(today_birthdays 는 이름만 돌려준다).

alter table public.profiles add column if not exists birthday date;

-- ── my_profile: 생일 포함 ──
create or replace function public.my_profile()
returns jsonb language sql stable security definer set search_path to 'public' as $$
  select coalesce(
    (select jsonb_build_object('id', id, 'username', username, 'role', role,
                               'member_name', member_name, 'avatar_url', avatar_url,
                               'birthday', birthday)
       from public.profiles where id = auth.uid()),
    '{}'::jsonb);
$$;

-- ── 본인 생일 저장(지우기는 null) ──
create or replace function public.set_my_birthday(p_birthday date)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare
  v_uid uuid := auth.uid();
  v_today date := (now() at time zone 'Asia/Seoul')::date;
begin
  if v_uid is null then raise exception 'UNAUTHORIZED'; end if;
  if p_birthday is not null and (p_birthday < date '1900-01-01' or p_birthday > v_today) then
    raise exception 'BAD_BIRTHDAY';
  end if;
  update public.profiles set birthday = p_birthday where id = v_uid;
  if not found then raise exception 'NOT_FOUND'; end if;
  return jsonb_build_object('ok', true, 'birthday', p_birthday);
end;
$$;
revoke all on function public.set_my_birthday(date) from public;
grant execute on function public.set_my_birthday(date) to authenticated;

-- ── 운영진이 회원 계정의 생일을 채워 준다 ──
create or replace function public.admin_set_birthday(p_user_id uuid, p_birthday date)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare
  v_today date := (now() at time zone 'Asia/Seoul')::date;
begin
  if not public.is_admin() then raise exception 'FORBIDDEN'; end if;
  if p_user_id is null then raise exception 'BAD_USER'; end if;
  if p_birthday is not null and (p_birthday < date '1900-01-01' or p_birthday > v_today) then
    raise exception 'BAD_BIRTHDAY';
  end if;
  update public.profiles set birthday = p_birthday where id = p_user_id;
  if not found then raise exception 'NOT_FOUND'; end if;
  return jsonb_build_object('ok', true, 'birthday', p_birthday);
end;
$$;
revoke all on function public.admin_set_birthday(uuid, date) from public;
grant execute on function public.admin_set_birthday(uuid, date) to authenticated;

-- ── 오늘(KST) 생일인 가입 회원의 표시 이름만 ──
create or replace function public.today_birthdays()
returns jsonb language sql stable security definer set search_path to 'public' as $$
  select coalesce(jsonb_agg(nm order by nm), '[]'::jsonb)
  from (
    select distinct coalesce(nullif(btrim(p.member_name), ''), nullif(btrim(p.username), ''), '회원') as nm
      from public.profiles p
     where p.birthday is not null
       and to_char(p.birthday, 'MM-DD') = to_char((now() at time zone 'Asia/Seoul')::date, 'MM-DD')
  ) s;
$$;
revoke all on function public.today_birthdays() from public;
grant execute on function public.today_birthdays() to authenticated;

-- ── 운영진 계정 목록에 생일 표시 ──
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
      'created_at', p.created_at,
      'last_sign_in_at', u.last_sign_in_at
    ) as j
    from public.profiles p
    left join auth.users u on u.id = p.id
  ) x;

  return jsonb_build_object('ok', true, 'items', v_items);
end;
$$;
