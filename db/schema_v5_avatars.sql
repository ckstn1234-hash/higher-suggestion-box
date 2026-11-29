-- HIGHER 볼링클럽 통합 웹앱 · 계정 프로필 사진 (2026-11-29, v21)
-- 대상 Supabase 프로젝트: knsvyoofwzivcfpmcpet
-- 전제: db/schema_v2.sql, db/schema_v3_signup.sql, db/schema_v4_suggestion_comments.sql 적용됨
--
-- 구성
--   1) profiles.avatar_url 컬럼
--   2) Storage 버킷 avatars (public read) + 본인 폴더만 쓰기 가능한 RLS
--   3) update_my_avatar(p_avatar_url): 본인 사진 URL만 저장/초기화 (auth.uid() 검증 + 우리 버킷·본인 폴더만 허용)
--   4) my_profile(): avatar_url 포함
--   5) highroll_author_names(): avatar_url 포함 (HighRoll 글·댓글 아바타)
--   6) member_avatars(): 회원 명단용 이름→사진 (member_name 이 연결된 계정만)
--   7) admin_suggestions(): 운영진 의견(comments[])에 author_avatar_url 포함

-- ── 1) 컬럼 ───────────────────────────────────────────────────
alter table public.profiles add column if not exists avatar_url text;

-- ── 2) Storage 버킷 + RLS ────────────────────────────────────
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('avatars', 'avatars', true, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update
   set public = excluded.public,
       file_size_limit = excluded.file_size_limit,
       allowed_mime_types = excluded.allowed_mime_types;

-- 누구나 읽기(public URL) — 프로필 사진은 앱 화면에 그대로 그려진다
drop policy if exists avatars_public_read on storage.objects;
create policy avatars_public_read on storage.objects
  for select to public
  using (bucket_id = 'avatars');

-- 로그인 사용자는 자기 auth.uid() 폴더에만 올릴 수 있다
drop policy if exists avatars_own_insert on storage.objects;
create policy avatars_own_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists avatars_own_update on storage.objects;
create policy avatars_own_update on storage.objects
  for update to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  )
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists avatars_own_delete on storage.objects;
create policy avatars_own_delete on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

-- ── 3) 내 프로필 사진 저장 / 기본 이미지로 초기화 ─────────────
create or replace function public.update_my_avatar(p_avatar_url text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid    uuid := auth.uid();
  v_url    text;
  v_prefix text;
  v_rest   text;
begin
  if v_uid is null then
    raise exception 'UNAUTHORIZED';
  end if;

  v_url := nullif(btrim(coalesce(p_avatar_url, '')), '');

  if v_url is not null then
    if char_length(v_url) > 500 then
      raise exception 'BAD_AVATAR_URL';
    end if;
    v_prefix := 'https://knsvyoofwzivcfpmcpet.supabase.co/storage/v1/object/public/avatars/' || v_uid::text || '/';
    if left(v_url, char_length(v_prefix)) <> v_prefix then
      raise exception 'BAD_AVATAR_URL';
    end if;
    v_rest := substr(v_url, char_length(v_prefix) + 1);
    -- 파일명 한 칸만 허용한다(하위 경로·상위 이동·공백 금지)
    if v_rest = '' or position('/' in v_rest) > 0 or v_url ~ '\s' then
      raise exception 'BAD_AVATAR_URL';
    end if;
  end if;

  update public.profiles set avatar_url = v_url where id = v_uid;
  if not found then
    raise exception 'NOT_FOUND';
  end if;

  return jsonb_build_object('ok', true, 'avatar_url', v_url);
end;
$$;
revoke all on function public.update_my_avatar(text) from public, anon;
grant execute on function public.update_my_avatar(text) to authenticated;

-- ── 4) 내 정보에 avatar_url 포함 ─────────────────────────────
create or replace function public.my_profile()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (select jsonb_build_object('id', id, 'username', username, 'role', role,
                               'member_name', member_name, 'avatar_url', avatar_url)
       from public.profiles where id = auth.uid()),
    '{}'::jsonb);
$$;
revoke all on function public.my_profile() from public, anon;
grant execute on function public.my_profile() to authenticated;

-- ── 5) HighRoll 작성자 표시 이름 + 사진 ─────────────────────
create or replace function public.highroll_author_names()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    jsonb_agg(jsonb_build_object('username', username,
                                 'member_name', member_name,
                                 'avatar_url', avatar_url) order by username),
    '[]'::jsonb)
    from public.profiles
   where (member_name is not null and btrim(member_name) <> '')
      or avatar_url is not null;
$$;
revoke all on function public.highroll_author_names() from public, anon;
grant execute on function public.highroll_author_names() to authenticated;

-- ── 6) 회원 명단용 이름 → 사진 ──────────────────────────────
create or replace function public.member_avatars()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    jsonb_agg(jsonb_build_object('name', member_name, 'avatar_url', avatar_url) order by member_name),
    '[]'::jsonb)
    from public.profiles
   where member_name is not null and btrim(member_name) <> ''
     and avatar_url is not null;
$$;
revoke all on function public.member_avatars() from public, anon;
grant execute on function public.member_avatars() to authenticated;

-- ── 7) 운영진 의견에 작성자 사진 포함 ────────────────────────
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

  select coalesce(jsonb_agg(j order by ts desc), '[]'::jsonb) into v_items
  from (
    select to_jsonb(s) || jsonb_build_object(
             'comments', coalesce((
               select jsonb_agg(jsonb_build_object(
                        'id', c.id,
                        'author_id', c.author_id,
                        'author_name', c.author_name,
                        'author_avatar_url', (select p.avatar_url from public.profiles p where p.id = c.author_id),
                        'content', c.content,
                        'created_at', c.created_at
                      ) order by c.created_at, c.id)
                 from public.suggestion_comments c
                where c.suggestion_id = s.id
             ), '[]'::jsonb)
           ) as j,
           s.created_at as ts
      from public.suggestions s
  ) x;

  return jsonb_build_object('ok', true, 'items', v_items);
end;
$$;
revoke all on function public.admin_suggestions() from public, anon;
grant execute on function public.admin_suggestions() to authenticated;

-- ── 8) 운영진 의견 등록 응답에도 작성자 사진 포함 ───────────────
--    (등록 직후 화면에 바로 사진이 보이도록 admin_suggestion_comment_add 반환값을 맞춘다)
create or replace function public.admin_suggestion_comment_add(p_suggestion_id uuid, p_content text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_row jsonb;
  v_ava text;
begin
  if not public.is_admin() then
    raise exception 'FORBIDDEN';
  end if;
  if p_suggestion_id is null or not exists (select 1 from public.suggestions where id = p_suggestion_id) then
    raise exception 'NOT_FOUND';
  end if;

  insert into public.suggestion_comments (suggestion_id, author_id, author_name, content)
  values (p_suggestion_id, auth.uid(), '', p_content)
  returning jsonb_build_object(
    'id', id, 'author_id', author_id, 'author_name', author_name,
    'content', content, 'created_at', created_at
  ) into v_row;

  select p.avatar_url into v_ava from public.profiles p where p.id = auth.uid();
  v_row := v_row || jsonb_build_object('author_avatar_url', v_ava);

  return jsonb_build_object('ok', true, 'comment', v_row);
end;
$$;
revoke all on function public.admin_suggestion_comment_add(uuid, text) from public, anon;
grant execute on function public.admin_suggestion_comment_add(uuid, text) to authenticated;
