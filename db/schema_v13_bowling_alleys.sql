-- HIGHER 볼링클럽 · 전국 볼링장 검색 DB (v13)
-- 대상 프로젝트: knsvyoofwzivcfpmcpet (Supabase)
-- 2026-12-02
--
-- 목적: 웹앱·네이티브 앱의 "모임 장소(볼링장) 검색"을 외부 지도 이동 없이 앱 안에서 처리.
-- 원천: 소상공인시장진흥공단 상가(상권)정보 (공공데이터포털 15012005, 이용허락범위 제한 없음)
--       → boim.io /vendors/k/R10309/ 시군구별 목록 225개 페이지, 2026-12-02 수집, 1,025곳
--       · 원천이 제공하는 것은 상호·시도·시군구·행정동뿐. 도로명 주소는 없는 행이 대부분이다.
--       · 아리테 볼링장(시흥 능곡동, HIGHER 홈 볼링장)은 원천에 옛 상호 '카르도볼링장'으로
--         올라 있어 상호를 현재 이름으로 고치고 주소·특징(is_featured)을 채웠다.
--
-- 권한 원칙(다른 표와 동일)
--   · 로그인 회원(authenticated): SELECT 만. 이 표는 참조용 공용 목록이라 쓰기는 열지 않는다.
--   · 비로그인(anon): 권한 회수(다른 표와 같은 기조). 필요해지면 select 정책만 열면 된다.
--   · 쓰기는 service_role(관리 API)만. 신규 장소 등록을 회원에게 열지 않는다(중복·스팸 방지).
--
-- 네이티브 앱(Repo.kt searchAlleys)이 쓰는 규격
--   GET /rest/v1/bowling_alleys?select=id,name,sido,sigungu,dong,address,is_featured
--       &or=(name.ilike.*q*,sido.ilike.*q*,sigungu.ilike.*q*,dong.ilike.*q*,address.ilike.*q*)
--       &order=is_featured.desc,name.asc&limit=40

-- ──────────────────────────── 1. 표 ────────────────────────────
create table if not exists public.bowling_alleys (
  id          bigserial primary key,
  name        text not null check (char_length(btrim(name)) between 1 and 120),
  sido        text,
  sigungu     text,
  dong        text,
  address     text,
  is_featured boolean not null default false,
  source      text not null default 'boim_sbiz_R10309',
  source_url  text,
  note        text,
  created_at  timestamptz not null default now()
);

comment on table  public.bowling_alleys is '전국 볼링장 목록(상가정보 R10309). 모임 장소 검색용 참조 표.';
comment on column public.bowling_alleys.is_featured is '클럽 추천(아리테 볼링장·뉴스타볼링장 등) — 검색 결과 상단 노출';
comment on column public.bowling_alleys.address is '도로명 주소. 원천에 없으면 null (시도·시군구·행정동으로만 표시)';
comment on column public.bowling_alleys.source is 'boim_sbiz_R10309(상가정보) | manual(수동 보강)';

-- ──────────────────────────── 2. 인덱스 ────────────────────────────
create index if not exists bowling_alleys_name_idx        on public.bowling_alleys (name);
create index if not exists bowling_alleys_sido_idx        on public.bowling_alleys (sido);
create index if not exists bowling_alleys_sigungu_idx     on public.bowling_alleys (sigungu);
create index if not exists bowling_alleys_sido_sigungu_idx on public.bowling_alleys (sido, sigungu);
create index if not exists bowling_alleys_featured_idx    on public.bowling_alleys (is_featured desc, name);

-- 부분일치(ilike '%..%') 검색이 느려지지 않도록 trigram 인덱스
create extension if not exists pg_trgm;
create index if not exists bowling_alleys_name_trgm_idx    on public.bowling_alleys using gin (name gin_trgm_ops);
create index if not exists bowling_alleys_dong_trgm_idx    on public.bowling_alleys using gin (dong gin_trgm_ops);
create index if not exists bowling_alleys_address_trgm_idx on public.bowling_alleys using gin (address gin_trgm_ops);

-- ──────────────────────────── 3. 권한 ────────────────────────────
alter table public.bowling_alleys enable row level security;

revoke all on public.bowling_alleys from anon;
grant select on public.bowling_alleys to authenticated;
grant all on public.bowling_alleys to service_role;
grant usage, select on sequence public.bowling_alleys_id_seq to service_role;

drop policy if exists bowling_alleys_select on public.bowling_alleys;
create policy bowling_alleys_select on public.bowling_alleys
  for select to authenticated using (true);
