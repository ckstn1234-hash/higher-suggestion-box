-- HIGHER 볼링클럽 통합 웹앱 · Supabase 스키마 v8 (2026-12-01)
-- '내 건의함': 익명 건의 1건마다 중복 없는 조회 코드(tracking code)를 발급하고,
--            그 코드를 가진 사람만 자기 건의의 진행 상태·운영진 댓글을 읽는다.
--
--   · 익명성: suggestions 에는 여전히 작성자 계정(id·이름·이메일)을 저장하지 않는다.
--     조회 코드만이 "내 건의"를 가리키는 유일한 열쇠다.
--   · 발급: BEFORE INSERT 트리거가 서버에서 만든다(웹앱·구글 시트 어느 쪽에서 들어와도).
--     형식 HG-XXXXXX (혼동되는 I·O·0·1 을 뺀 32자 알파벳 6자 = 32^6 ≈ 10.7억 가지).
--   · 조회: get_my_suggestions(text[]) — 넘긴 코드와 정확히 일치하는 건의만 돌려준다.
--     anon(비로그인)도 부를 수 있지만 전체 목록·타인 건의를 훑는 경로는 없다.
--   · 운영진 댓글은 이 RPC를 통해서만, 그 건의 것을 그대로(시간순) 보여 준다.

-- ── 1. 조회 코드 열 ───────────────────────────────────────────
alter table public.suggestions add column if not exists tracking_code text;

-- ── 2. 코드 생성기 (private_admin: 앱에서 직접 부를 수 없다) ──
create or replace function private_admin.new_tracking_code()
returns text
language plpgsql
volatile
security definer
set search_path = public, extensions, private_admin
as $$
declare
  v_alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';  -- 32자 (I·O·0·1 제외)
  v_bytes bytea;
  v_code  text;
  i       int;
  v_try   int;
begin
  for v_try in 1..20 loop
    v_bytes := gen_random_bytes(6);
    v_code := 'HG-';
    for i in 0..5 loop
      v_code := v_code || substr(v_alphabet, (get_byte(v_bytes, i) % 32) + 1, 1);
    end loop;
    if not exists (select 1 from public.suggestions s where s.tracking_code = v_code) then
      return v_code;
    end if;
  end loop;
  raise exception 'TRACKING_CODE_GEN_FAILED';
end;
$$;
revoke all on function private_admin.new_tracking_code() from public, anon, authenticated;

-- ── 3. 모든 INSERT에 코드를 붙인다 (웹앱·시트 공통) ────────────
create or replace function public.suggestions_tracking_code_bi()
returns trigger
language plpgsql
security definer
set search_path = public, private_admin
as $$
begin
  if new.tracking_code is null or btrim(new.tracking_code) = '' then
    new.tracking_code := private_admin.new_tracking_code();
  else
    new.tracking_code := upper(btrim(new.tracking_code));
  end if;
  return new;
end;
$$;
revoke all on function public.suggestions_tracking_code_bi() from public, anon, authenticated;

drop trigger if exists suggestions_tracking_code_bi on public.suggestions;
create trigger suggestions_tracking_code_bi
  before insert on public.suggestions
  for each row execute function public.suggestions_tracking_code_bi();

-- ── 4. 기존 건의에도 코드를 발급하고, 열쇠로 못 쓰게 NOT NULL·UNIQUE ──
update public.suggestions
   set tracking_code = private_admin.new_tracking_code()
 where tracking_code is null;

alter table public.suggestions alter column tracking_code set not null;

create unique index if not exists suggestions_tracking_code_key
  on public.suggestions (tracking_code);

-- ── 5. 제출 응답에 발급된 코드를 함께 돌려준다 ────────────────
create or replace function public.submit_suggestion(p_category text, p_content text)
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'private_admin'
as $function$
declare
  v_id      uuid := gen_random_uuid();
  v_created timestamptz;
  v_code    text;
  v_content text;
begin
  v_content := btrim(coalesce(p_content, ''));

  if p_category is null or p_category not in ('정기전 · 정기벙','회비 · 운영','회원 · 분위기','시설 · 기타') then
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
$function$;

revoke all on function public.submit_suggestion(text, text) from public;
grant execute on function public.submit_suggestion(text, text) to anon, authenticated;

-- ── 6. 내 건의함 조회 RPC ────────────────────────────────────
--   p_codes: localStorage 에 저장해 둔 조회 코드 배열 (최대 30개)
--   돌려주는 것: 정확히 일치하는 건의만 + 그 건의 운영진 댓글(시간순) + 못 찾은 코드 목록
--   admin_note(옛 메모)·external_id·sheet_row 같은 운영진 내부 값은 내보내지 않는다.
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

  -- 형식이 다른 값이 섞이면 아예 조회하지 않는다(스캔·오타 방지)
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
revoke all on function public.get_my_suggestions(text[]) from public;
grant execute on function public.get_my_suggestions(text[]) to anon, authenticated;
