-- HIGHER 볼링클럽 통합 웹앱 · Supabase 스키마 v4 (2026-11-29)
-- 건의함 관리: 건의 1건마다 운영진이 각자 의견(댓글)을 남기는 기능.
--   · 일반 회원·비로그인은 이 테이블에 아예 접근할 수 없다(권한 회수 + RLS: 운영진만).
--   · 작성자 표시명은 작성 시점의 profiles.member_name(없으면 username, 그것도 없으면 '운영진').
--   · 기존 suggestions.admin_note(단일 메모)는 지우지 않고 그대로 둔다(과거 메모 보존).

create table if not exists public.suggestion_comments (
  id            uuid primary key default gen_random_uuid(),
  suggestion_id uuid not null references public.suggestions(id) on delete cascade,
  author_id     uuid not null references auth.users(id) on delete cascade,
  author_name   text not null,
  content       text not null check (char_length(btrim(content)) between 1 and 1000),
  created_at    timestamptz not null default now()
);

create index if not exists suggestion_comments_sug_idx
  on public.suggestion_comments (suggestion_id, created_at);

-- ── 권한: anon 은 접근 불가, 로그인 사용자도 RLS(운영진)만 통과 ──
alter table public.suggestion_comments enable row level security;
revoke all on table public.suggestion_comments from anon, authenticated;
grant select, insert, delete on table public.suggestion_comments to authenticated;

drop policy if exists suggestion_comments_select_admin on public.suggestion_comments;
create policy suggestion_comments_select_admin on public.suggestion_comments
  for select to authenticated using (public.is_admin());

drop policy if exists suggestion_comments_insert_admin on public.suggestion_comments;
create policy suggestion_comments_insert_admin on public.suggestion_comments
  for insert to authenticated
  with check (public.is_admin() and author_id = auth.uid());

-- 삭제는 본인 댓글만 (운영진이라도 남의 의견은 지우지 않는다)
drop policy if exists suggestion_comments_delete_own on public.suggestion_comments;
create policy suggestion_comments_delete_own on public.suggestion_comments
  for delete to authenticated
  using (public.is_admin() and author_id = auth.uid());

-- ── 작성 시점에 작성자·표시명·본문을 서버가 확정한다 ──
-- 클라이언트가 author_id/author_name 을 임의로 보내도 무시하고 auth.uid() 기준으로 다시 채운다.
create or replace function public.suggestion_comments_stamp()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'FORBIDDEN';
  end if;
  if new.author_id is distinct from auth.uid() then
    raise exception 'FORBIDDEN';
  end if;
  if not public.is_admin() then
    raise exception 'FORBIDDEN';
  end if;

  new.content := btrim(coalesce(new.content, ''));
  if char_length(new.content) = 0 then
    raise exception 'EMPTY_CONTENT' using errcode = '22023';
  end if;
  if char_length(new.content) > 1000 then
    raise exception 'CONTENT_TOO_LONG' using errcode = '22023';
  end if;

  select coalesce(nullif(btrim(p.member_name), ''), nullif(btrim(p.username), ''), '운영진')
    into new.author_name
    from public.profiles p
   where p.id = new.author_id;
  if new.author_name is null then
    new.author_name := '운영진';
  end if;

  new.created_at := now();
  return new;
end;
$$;
revoke all on function public.suggestion_comments_stamp() from public, anon, authenticated;

drop trigger if exists suggestion_comments_stamp_bi on public.suggestion_comments;
create trigger suggestion_comments_stamp_bi
  before insert on public.suggestion_comments
  for each row execute function public.suggestion_comments_stamp();

-- ── 운영진: 건의함 목록에 댓글을 함께 담아 돌려준다 ──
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

-- ── 운영진: 의견 등록 / 삭제 RPC (앱이 쓰는 경로) ──
create or replace function public.admin_suggestion_comment_add(p_suggestion_id uuid, p_content text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_row jsonb;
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

  return jsonb_build_object('ok', true, 'comment', v_row);
end;
$$;
revoke all on function public.admin_suggestion_comment_add(uuid, text) from public, anon;
grant execute on function public.admin_suggestion_comment_add(uuid, text) to authenticated;

create or replace function public.admin_suggestion_comment_delete(p_comment_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_deleted uuid;
begin
  if not public.is_admin() then
    raise exception 'FORBIDDEN';
  end if;

  delete from public.suggestion_comments
   where id = p_comment_id and author_id = auth.uid()
  returning id into v_deleted;

  if v_deleted is null then
    raise exception 'NOT_FOUND';
  end if;
  return jsonb_build_object('ok', true, 'deleted', v_deleted);
end;
$$;
revoke all on function public.admin_suggestion_comment_delete(uuid) from public, anon;
grant execute on function public.admin_suggestion_comment_delete(uuid) to authenticated;
