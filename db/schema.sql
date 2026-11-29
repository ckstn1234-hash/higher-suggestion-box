-- [구버전 · 2026-11-29 이전] 비밀번호 방식 운영진 RPC(admin_api)를 쓰던 초기 스키마.
-- 지금 운영 중인 구조는 db/schema_v2.sql (계정·역할 기반) 이며, admin_api 는 제거되었다.
-- HIGHER 볼링클럽 익명 건의함 · Supabase 스키마
-- 모든 접근은 public 스키마의 RPC 두 개(submit_suggestion, admin_api)로만 이루어진다.
-- suggestions 테이블은 RLS로 anon/authenticated 직접 접근이 전면 차단된다.

create extension if not exists pgcrypto with schema extensions;
create extension if not exists pg_net with schema extensions;

create schema if not exists private_admin;
revoke all on schema private_admin from public, anon, authenticated;

-- ── 건의 테이블 ─────────────────────────────────────────────
create table if not exists public.suggestions (
  id          uuid primary key default gen_random_uuid(),
  category    text not null check (category in ('정기전 · 정기벙','회비 · 운영','회원 · 분위기','시설 · 기타')),
  content     text not null check (char_length(content) between 1 and 2000),
  status      text not null default 'received' check (status in ('received','reviewing','done')),
  admin_note  text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create index if not exists suggestions_created_at_idx on public.suggestions (created_at desc);

alter table public.suggestions enable row level security;
-- 정책을 하나도 만들지 않는다 → anon/authenticated 는 어떤 행도 읽거나 쓸 수 없다.
revoke all on table public.suggestions from anon, authenticated;

-- ── 운영진 설정 (비밀번호 해시) ───────────────────────────────
create table if not exists private_admin.settings (
  key   text primary key,
  value text not null
);
revoke all on table private_admin.settings from public, anon, authenticated;

-- ── 텔레그램 알림 ────────────────────────────────────────────
create or replace function private_admin.notify_telegram(p_category text, p_content text, p_created timestamptz)
returns void
language plpgsql
security definer
set search_path = public, private_admin, net, extensions
as $$
declare
  v_token text;
  v_chat  text;
  v_text  text;
begin
  select decrypted_secret into v_token from vault.decrypted_secrets where name = 'telegram_bot_token';
  select decrypted_secret into v_chat  from vault.decrypted_secrets where name = 'telegram_chat_id';
  if v_token is null or v_chat is null then
    raise notice 'telegram secret missing';
    return;
  end if;

  v_text := '[HIGHER 익명 건의함] 새 건의가 도착했습니다.' || chr(10)
         || '· 구분: ' || p_category || chr(10)
         || '· 접수: ' || to_char(p_created at time zone 'Asia/Seoul', 'YYYY-MM-DD HH24:MI') || chr(10)
         || chr(10) || left(p_content, 3500);

  perform net.http_post(
    url     := 'https://api.telegram.org/bot' || v_token || '/sendMessage',
    body    := jsonb_build_object('chat_id', v_chat, 'text', v_text, 'disable_web_page_preview', true),
    headers := jsonb_build_object('Content-Type', 'application/json'),
    timeout_milliseconds := 8000
  );
end;
$$;

revoke all on function private_admin.notify_telegram(text, text, timestamptz) from public, anon, authenticated;

-- ── 회원 제출 RPC ────────────────────────────────────────────
create or replace function public.submit_suggestion(p_category text, p_content text)
returns jsonb
language plpgsql
security definer
set search_path = public, private_admin
as $$
declare
  v_id      uuid;
  v_created timestamptz;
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

  insert into public.suggestions (category, content)
  values (p_category, v_content)
  returning id, created_at into v_id, v_created;

  begin
    perform private_admin.notify_telegram(p_category, v_content, v_created);
  exception when others then
    -- 알림 실패가 접수 자체를 막지 않는다
    null;
  end;

  return jsonb_build_object('ok', true, 'id', v_id, 'created_at', v_created);
end;
$$;

-- ── 운영진 API RPC ───────────────────────────────────────────
create or replace function public.admin_api(p_password text, p_action text, p_payload jsonb default '{}'::jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public, private_admin
as $$
declare
  v_hash  text;
  v_items jsonb;
  v_item  jsonb;
  v_id    uuid;
  v_note  text;
  v_status text;
  v_new   text;
begin
  select value into v_hash from private_admin.settings where key = 'admin_password_hash';

  if v_hash is null or coalesce(p_password, '') = '' or extensions.crypt(p_password, v_hash) <> v_hash then
    perform pg_sleep(0.4);
    raise exception '비밀번호가 올바르지 않습니다.' using errcode = '28P01';
  end if;

  if p_action = 'check' then
    return jsonb_build_object('ok', true);

  elsif p_action = 'list' then
    select coalesce(jsonb_agg(j order by ts desc), '[]'::jsonb) into v_items
    from (
      select to_jsonb(s) as j, s.created_at as ts
      from public.suggestions s
      order by s.created_at desc
      limit 500
    ) x;
    return jsonb_build_object(
      'ok', true,
      'items', v_items,
      'server_time', now()
    );

  elsif p_action = 'set_status' then
    v_id := nullif(p_payload->>'id','')::uuid;
    v_status := p_payload->>'status';
    if v_status not in ('received','reviewing','done') then
      raise exception '잘못된 상태값입니다.' using errcode = '22023';
    end if;
    update public.suggestions
       set status = v_status, updated_at = now()
     where id = v_id
    returning to_jsonb(suggestions) into v_item;
    if v_item is null then
      raise exception '해당 건의를 찾을 수 없습니다.' using errcode = 'P0002';
    end if;
    return jsonb_build_object('ok', true, 'item', v_item);

  elsif p_action = 'set_note' then
    v_id := nullif(p_payload->>'id','')::uuid;
    v_note := nullif(btrim(coalesce(p_payload->>'note','')), '');
    if v_note is not null and char_length(v_note) > 2000 then
      raise exception '메모는 2,000자까지 쓸 수 있습니다.' using errcode = '22023';
    end if;
    update public.suggestions
       set admin_note = v_note, updated_at = now()
     where id = v_id
    returning to_jsonb(suggestions) into v_item;
    if v_item is null then
      raise exception '해당 건의를 찾을 수 없습니다.' using errcode = 'P0002';
    end if;
    return jsonb_build_object('ok', true, 'item', v_item);

  elsif p_action = 'delete' then
    v_id := nullif(p_payload->>'id','')::uuid;
    delete from public.suggestions where id = v_id returning to_jsonb(suggestions) into v_item;
    if v_item is null then
      raise exception '해당 건의를 찾을 수 없습니다.' using errcode = 'P0002';
    end if;
    return jsonb_build_object('ok', true, 'deleted', v_id);

  elsif p_action = 'change_password' then
    v_new := p_payload->>'new_password';
    if v_new is null or char_length(v_new) < 6 then
      raise exception '새 비밀번호는 6자 이상이어야 합니다.' using errcode = '22023';
    end if;
    insert into private_admin.settings (key, value)
    values ('admin_password_hash', extensions.crypt(v_new, extensions.gen_salt('bf', 10)))
    on conflict (key) do update set value = excluded.value;
    return jsonb_build_object('ok', true);

  else
    raise exception '알 수 없는 요청입니다.' using errcode = '22023';
  end if;
end;
$$;

revoke all on function public.admin_api(text, text, jsonb) from public;
revoke all on function public.submit_suggestion(text, text) from public;
grant execute on function public.admin_api(text, text, jsonb) to anon, authenticated;
grant execute on function public.submit_suggestion(text, text) to anon, authenticated;
