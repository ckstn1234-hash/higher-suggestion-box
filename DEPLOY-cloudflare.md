# Cloudflare Pages 배포 정보

2026-11-29 배포 (Direct Upload, 무료 플랜). **최신: 앱 v42.10 (2026-12-05 08:39 KST) · 개인정보처리방침 v2.1**

## v42.10에 들어간 변경 (2026-12-05 08:39 KST) — 시트 동기화 큐가 모임 한 건에서 멈추던 문제 · 운영진 화면 인라인 핸들러 따옴표 주입 차단

인수인계: `attachments/2026-12-05/HIGHER 웹앱 v42.9 점검 결과 인수인계 (2026-12-05)-596453e8…md` 의 수정 항목을 반영했다(변경 21줄: index.html +13/−8, sw.js 1, version.json 1).

1. **시트 동기화 큐** — `sheetSyncFlush()` 가 큐를 돌다 첫 실패에서 `break` 하던 것을, 오류 코드가 없거나 `UNAUTHORIZED` 일 때만 멈추고 그 모임만의 오류(지워진 모임 등)면 그 항목을 큐에 남긴 채 다음 모임을 계속 맞추게 바꿨다(큐 상한 40건 그대로).
   - Apps Script `meeting_score_sync` 는 **지워진 모임이면 오류가 아니라 성공**(그 모임의 시트 행만 삭제)으로 끝나고, 잘못된 id 만 `BAD_MEETING`, 토큰 없음·무효는 `UNAUTHORIZED`, Supabase 읽기 실패는 `SB_<코드>` 를 `error` 로 돌려준다. 앱은 `err.code = j.error` 로 받으므로 "코드 없는 오류=네트워크, `UNAUTHORIZED`=로그인" 구분이 성립한다.
   - 남은 한계: 요청 도중 토큰이 만료돼 `SB_401` 이 오면 코드가 있으므로 건너뛰기로 가고, 그 항목은 큐에 남아 다음 실행에서 성공한다(모임 40건이면 그만큼 재시도). 영구 실패 항목을 일정 횟수 뒤 버리는 로직은 넣지 않았다.
2. **인라인 핸들러 7곳** — `esc()` 가 `'` 를 `&#39;` 로 바꿔도 브라우저가 속성값을 읽을 때 `'` 로 되돌아가 JS 문자열이 끊기던 문제(저장형 XSS). 값을 `data-u` 에 넣고 핸들러는 `this.dataset.u` 로 읽는다.

   | 핸들러 | 넘기는 값 | 위치 |
   | --- | --- | --- |
   | `rcFillLoginId` | `username` / `uid` | 아이디 찾기 결과, 비밀번호 재설정 완료 모달 |
   | `adminPwReset`, `deleteAccount` | `a.username` | 회원관리 계정 버튼 |
   | `adminBdayEdit` | `member_name \|\| username` | 회원관리 카드·표 |
   | `adminPwResetDo` | `username` | 비밀번호 초기화 모달 |

   - uuid 만 넘기던 `adminBdaySave`·`setApproval`·`toggleRole` 등은 그대로.
   - 전수 스캔(`on*="…"` 300종)에서 같은 모양은 더 없었다. `dropMySug`·`deleteMySug`·`copySugCode`(조회 코드)도 같은 형태지만 `MY_SUG_RE = ^HG-[A-Z0-9]{4,10}$` 가 저장·렌더 모든 경로에 걸려 코드에 `'` 가 들어올 수 없다. 팀 이름(`mtTeamRender`)은 `MT_TEAM_NAMES` 상수에서만 오고 `fab.fn`·`esc(onchg)` 도 상수·정적 문자열이다.
3. **버전** — `sw.js` `VERSION` `higher-v42.10-2026-12-05`, `index.html` 첫 줄에 버전 주석, `version.json` 에 `"webVersion": "v42.10"` 한 줄 추가(네이티브 스키마 `versionCode 4 / versionName 2.0.0` 은 그대로 — 이 파일은 웹 버전이 아니라 APK 업데이트용이다).

### 검증 (2026-12-05 08:20~08:39 KST, Playwright+Chromium 격리 실행)

- **24/24 PASS** — `work/v4210-qa.py`. 로컬 파일을 http.server 로 띄우고 Supabase·auth·Apps Script 응답을 전부 가짜로 대체, `/functions/v1/`(푸시)와 그 밖의 외부 요청은 차단. 실제 서버·실제 계정 미사용.
  - **큐** — `[bad-1, good-2, good-3]` 에서 서버가 bad-1 만 `BAD_MEETING` → 시도 순서 `bad-1→good-2→good-3`, 남은 큐 `["bad-1"]`. 네트워크 단절 → 1회 시도 후 중단·큐 그대로. `UNAUTHORIZED` → 1회 시도 후 중단·큐 그대로. 성공 → 큐에서 제거.
  - **주입** — 아이디 `x');window.__pwned=(window.__pwned||0)+1;//` 로 회원관리 화면(390 카드·1200 표)을 그리고 `비밀번호 초기화`·`탈퇴`·`입력/변경` 8개 버튼을 누름 → `window.__pwned` **0**. 대조군(수정 전 마크업을 그대로 만들어 클릭)은 1회 실행되어 탐지기가 동작함을 확인.
  - **모달** — 초기화·생일 모달이 `data-u` 에 원문을 보존하고 아이디/이름을 글자로 표시, `onclick` 에는 값이 없다. 아이디 찾기 → `로그인에 채우기` → 로그인 칸에 `o'brien` 그대로(따옴표 포함) 들어감.
  - **수정 전** v42.9(`attachments/2026-12-05/higher-index-v42.9.html`, md5 `e3edeee5…`=운영본)에 같은 하네스: 큐 테스트 실패(bad-1 만 시도하고 멈춤), `data-u` 0개.
- **문법** — 단일 `<script>`(489,665자) Esprima 파싱 통과(이 환경에 node 가 없어 대신 사용), 브라우저 실행 오류 0건.
- **Apps Script** — 라이브 `GET /exec` → `version 10.1.0`. 편집기 원본은 로그인 없이 볼 수 없어 워크스페이스 사본(`work/higher-suggestion-webapp/apps-script-sheet-sync/Code.gs`, zip `backend/apps-script/Code.gs`)과 라이브 버전으로 확인.
- **운영 반영** — `https://higher-club.pages.dev/` index **749,184 bytes md5 `4bbe34c3…`**, `/sw.js` 5,222 bytes md5 `e9250f9b…` `VERSION` `higher-v42.10-2026-12-05`, `/version.json` 197 bytes, `/manifest.json` 1,035 bytes, `/privacy` 200·20,595 bytes, `/README.md` — 로컬과 여섯 파일 모두 같은 바이트. Cloudflare 배포 **`7a45787d.higher-club.pages.dev`**(문서(README)까지 맞춰 같은 파일로 한 번 더 올렸다. 앱 파일이 같은 직전 배포는 `27fb96d0`). GitHub `33639a1`.
- **푸시** — `send-highroll-push` 호출 **0회**. 운영진 `admin`·`wnsgod7079`·`lwh7079` 로그인 없음. Supabase 쓰기·가입·계정 생성 없음.
- **정리** — 미리보기 `v4210qa`(배포 `652f65a2`) 삭제 → **404**, 운영 `/` 200.
- **확인하지 못한 것** — ① 아이폰 홈 화면 앱·갤럭시 실기기 확인은 사용자 폰에서 필요하다(앱을 완전히 닫았다 열어 버전이 바뀌는지). ② Apps Script 편집기 원본(10.1.0)은 보지 못했다. ③ 서버 아이디 형식 가드는 아직 없다 — `handle_new_user` 가 `raw_user_meta_data->>'username'` 을 그대로 저장하므로, 이번 앱 수정과 별개로 아래 SQL 초안을 사용자가 Supabase SQL 편집기에서 적용해야 서버에서도 막힌다.

```sql
-- (초안·미직용) 아이디 형식 가드 — 앱의 클라이언트 검사 ^[a-z0-9_-]{3,20}$ 를 서버에서도 강제한다.
--  적용 전에 실제 DB의 함수 정의(select prosrc from pg_proc where proname='handle_new_user';)를 먼저 보고,
--  기존 행이 규칙을 어기는지(select username from public.profiles where username !~ '^[a-z0-9_-]{3,20}$';) 확인한다.
-- 1) 테이블 제약 — 기존 행은 검사하지 않는 NOT VALID 로 걸고, 위 조회가 0건일 때만 validate 한다.
alter table public.profiles
  add constraint profiles_username_chk check (username ~ '^[a-z0-9_-]{3,20}$') not valid;

-- 2) 가입 트리거 — 앱이 보낸 username 이 규칙을 어기면 가입을 거부하고,
--    이메일 앞자리로 대신 채우는 경우에는 허용 문자만 남긴다(소셜 가입이 막히지 않게).
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_username text;
  v_member   text;
  v_raw      text := nullif(btrim(coalesce(new.raw_user_meta_data->>'username', '')), '');
begin
  if v_raw is not null and v_raw !~ '^[a-z0-9_-]{3,20}$' then
    raise exception 'INVALID_USERNAME' using errcode = '22023';
  end if;

  v_username := coalesce(v_raw, regexp_replace(lower(split_part(new.email, '@', 1)), '[^a-z0-9_-]', '', 'g'));
  if v_username = '' then v_username := 'user'; end if;
  v_username := left(v_username, 20);
  if exists (select 1 from public.profiles where username = v_username) then
    v_username := left(v_username, 15) || '_' || substr(new.id::text, 1, 4);
  end if;

  v_member := nullif(btrim(coalesce(new.raw_user_meta_data->>'member_name', '')), '');

  begin
    insert into public.profiles (id, username, role, member_name, approval_status)
    values (new.id, v_username, 'member', v_member, 'pending')
    on conflict (id) do nothing;
  exception when unique_violation then
    insert into public.profiles (id, username, role, approval_status)
    values (new.id, v_username, 'member', 'pending')
    on conflict (id) do nothing;
  end;
  return new;
end;
$$;
```

## v42.9에 들어간 변경 (2026-12-05 00:20 KST) — 모임·기록 점수 ↔ 시트 `점수관리` 자동 동기화

사용자 요청: "모임이랑 기록은 시트랑 연동되어있어?" → `club_meetings · meeting_rsvps · meeting_scores` 가 Supabase 에만 저장된다고 안내하자 **"응 부탁해"** 로 `점수관리` 탭 자동 연동을 요청.

1. **앱(Supabase)이 원본, 시트는 사본** — 클라이언트는 모임 id 만 보내고 Apps Script `meeting_score_sync` 가 **요청자 토큰으로 `club_meetings`·`meeting_scores` 를 다시 읽어** 시트에 옮긴다(값을 직접 보내지 않으므로 회원이 시트에 임의 점수를 넣을 수 없다). 반영이 실패해도 점수 저장은 그대로 두고 모임 id 를 `localStorage`(`higher.sheetSync.v1`, 최대 40건)에 남겨 앱 복귀·다음 실행 때 자동 재시도한다.
2. **행 매칭** — 회원 1명 = `점수관리` 1행. **R열 모임ID·S열 회원ID**로 찾아 고쳐 쓰고(같은 모임·회원이 중복으로 쌓이지 않음), DB 에 없는 행은 지우며, 모임이 지워지면 그 모임 행을 모두 지운다. 예전 손으로 적은 행(R열 비어 있음)은 이름으로 한 번만 맞춰 본다.
3. **열 구성** — A~K(날짜·행사명·회원명·게임1~4·총점·평균점수·최고단일게임·비고)는 그대로, **L~Q 게임5~게임10 · R 모임ID · S 회원ID · T 동기화시각** 추가. H/I/J 는 행마다 수식으로 다시 채운다(4게임 이하는 기존 수식 그대로, 5게임 이상은 L~Q 까지 합산). K(비고)는 손으로 적는 칸이라 건드리지 않는다. 통계요약·랭킹보드·티어의 수식은 변경 없음.
4. **회원명 드롭다운** — `점수관리` C열은 `코드!F` 목록만 허용하는 strict 데이터 확인이 걸려 있다. 앱에서 온 이름이 목록에 없으면(`관리자`·신입 등) 목록 끝에 자동으로 보태 규칙을 깨지 않는다.
5. **연결 지점** — `나의 기록`(`rcScoreSave`), 모임 상세 `G1~GN`·`전체 수정`(`mtGameScoreSave`), 모임 삭제(`mtDeleteDo`), 모임 수정(날짜·이름, `mtSubmit`). 앱 복귀(`appResume`)에서 밀린 동기화를 다시 맞춘다.
6. **백엔드** — Apps Script `Code.gs` **10.1.0**, 배포 **버전 11**(2026-12-05 00:22 KST, 배포 ID·URL 유지). `meeting_score_sync` 는 `WRITE_ACTIONS` 라 `scores`·`tiers` 조회 캐시를 즉시 비운다. 승인 가드·`all`(운영진 전용 전체 재정렬) 유지.
7. **`sw.js`** — `VERSION` `higher-v42.9-2026-12-05`.

### 검증 (2026-12-05 00:12~00:40, 미리보기 `v429qa` + 임시 계정)

- **백엔드 E2E** `work/v429-sheet-e2e.py` **28/28 PASS** — 임시 승인 회원 2명·운영진 1명으로 ① 6게임 점수 입력 → 시트 행 2개(게임1~4는 D~G, 게임5~6은 L~M, 총점 1057·평균 176.17·최고 201, 모임ID·회원ID) ② 수정 → 행 수 그대로·`updated=2, inserted=0`, 값·수식 갱신(총점 1128·평균 188) ③ 회원 한 명 점수 전부 삭제 → 그 행만 삭제 ④ 모임 삭제 → 그 모임 행 0 ⑤ H/I/J 가 수식인지 확인 ⑥ 비로그인 `UNAUTHORIZED`·승인 대기 `APPROVAL_PENDING`·일반 회원 `all` `FORBIDDEN`·운영진 `all` 성공·잘못된 id `BAD_MEETING` ⑦ 검증 후 점수관리 데이터 행 0, 확장 머리글 L~T 확인.
- **UI E2E(미리보기 `v429qa`)** — 임시 회원으로 실제 화면 조작: `기록 → 모임별 기록 → 점수 입력(176/188/204/159) → 저장` → 시트에 행 생성(총점 727·평균 181.75·최고 204). `점수 수정`(190/200) → **같은 행이 갱신**(754·188.5·200, 행 1개 유지). 게임칸을 모두 비우고 저장 → 시트 행 삭제. 다시 3게임(155/167/178) 입력 → 행 생성 후 `모임 메뉴 → 삭제` → 시트 행 삭제.
- **운영 반영** — `https://higher-club.pages.dev/` index **748,571 bytes md5 `e3edeee5…`**, `/sw.js` 5,221 bytes md5 `0bbdd2b1…` (`VERSION` `higher-v42.9-2026-12-05`), `/manifest.json` 1,035 bytes — 로컬과 모두 같은 바이트, `/privacy` 200·20,595 bytes.
- **푸시** — `send-highroll-push` 호출 **0회**. 운영진 `admin`·`wnsgod7079`·`lwh7079` 로그인 없음.
- **정리** — 임시 계정 4명·임시 모임 3건 삭제, 점수관리 데이터 행 0 복구, `코드!F` 에 보탠 테스트 이름 삭제(21개 = 명단 19 + `운영진` 그대로), 미리보기 `v429qa` 배포 삭제.
- **확인하지 못한 것** — Apps Script 편집기에서 붙여넣은 코드는 `doGet` 실행으로 구문 확인만 했고, 개별 함수의 장시간 실행(모임이 수백 건인 전체 재정렬)은 실측하지 않았다. 현재 모임 수(수십 건)에서는 문제 없다.

## v42.8에 들어간 변경 (2026-12-04 23:55 KST) — 아이폰 상태바가 위로 갈수록 하얗게 뿌옇게 비치던 문제

사용자 제보: v42.7 배포 직후 `https://higher-club.pages.dev` 를 열어 보고 **"그대로인데?"**. v42.7 은 `html` 과 fixed `header` 를 남색으로 맞췄지만 `body` 는 밝은 회색이었다.

1. **`body` 배경까지 남색** — iOS 26+ 홈 화면 앱·Safari 는 상단 상태바·엣지 블러 색을 `theme-color` 가 아니라 **`html`/`body` 의 `background-color`** 에서 읽는다(v42.7 은 `theme-color`·헤더 색만 맞춰 효과가 없었다). `html`·`body` 를 모두 `#0f1e3d` 로 통일했다.
   - v35 디자인 레이어의 `body{background:radial-gradient(900px 420px at 50% -180px,#e9eef9,…) , var(--v-bg)}`(**나중에 선언돼 실제 화면을 덮던 규칙**)를 단색 `#0f1e3d` 로 교체 — v42.7 의 헤더 그라데이션과 같은 종류의 함정이 하나 더 있었다.
   - `body.tab-meetings, body.tab-records{background:var(--t-bg)}` 도 `body` 는 남색 유지로 바꾸고, `main`·`footer` 에 `var(--t-bg)`(#F5F6F8)를 칠했다. 모임·기록 탭에서도 상태바 색이 밝아지지 않는다.
2. **밝은 바탕은 `main`·`footer` 로 분리** — `main{background:#f4f6fa}`(flex:1 이라 짧은 화면에서도 남는 높이를 모두 채운다), `body>footer.foot{background:#f4f6fa}`(모임 상세 안의 `.mt-dt-foot` 는 흰 바탕 그대로라 `body>` 자손 선택자로 제한). 문서가 밝게 덮여 하단 스크롤 끝·safe-area 가 어두워지지 않고, 남색은 헤더 뒤(화면 밖)에만 남는다.
3. **`apple-mobile-web-app-status-bar-style` 메타 제거** — iOS 26 부터 무시되고, `black-translucent` 는 상태바 자리에 시스템 반투명 레이어를 그려 흰 번짐의 원인이 된다. `apple-mobile-web-app-capable`·`mobile-web-app-capable`·`theme-color(#0f1e3d)`·`viewport-fit=cover` 는 유지.
4. **`sw.js`** — `VERSION` `higher-v42.8-2026-12-04`(문서·정적 파일 모두 네트워크 우선이라 그대로, 새 버전이 바로 받아진다).

### 검증 (2026-12-04 23:50~23:59, 미리보기 `v428qa` + QA 하니스 `v428qa.html`)

- **색(운영 도메인 실측)** — `html` `rgb(15,30,61)`, `body` `rgb(15,30,61)` / `background-image: none`, `main` `rgb(244,246,250)`, `body>footer.foot` `rgb(244,246,250)`. y=6 지점 요소 `header.top` → `rgb(15,30,61)`. 스크린샷 픽셀도 상단이 `(15,30,61)`, 본문 `(244,246,250)`.
- **모임·기록 탭(클래스 주입 측정)** — `body.tab-meetings`/`body.tab-records` 에서 `body` `rgb(15,30,61)` 유지, `main`·`footer` `rgb(245,246,248)`(#F5F6F8).
- **390×844** — inset 0: 헤더 **55**, `--hdr` 55, `main` 69, 첫 카드 top 69 → 여유 **14px**, 가로 넘침 0. inset 59px 흉내: 헤더 **117**, `--hdr` 117, `main` **131**, 첫 카드 131 → 여유 **14px**. **360×760** inset 0: 55 / 69 / 여유 14, 넘침 0. **768×1024** inset 59: 헤더 **170**, `--hdr` 170, `main` **192**, 여유 **22px**, 넘침 0. **1200×900** inset 0: 헤더 110, `main` 132, 여유 22, 넘침 0.
- **하단(스크롤 끝)** — 390×844에서 `main` 패딩을 끝까지 스크롤: `footer.foot` bottom 777.5, 그 아래는 `body` 하단 패딩(66px)이며 하단 탭 바(`rgba(255,255,255,.95)`)가 덮는다. 탭 바 영역 픽셀 `(242,244,246)` — 남색 기운 없음. `y=바닥-4` 요소: 모바일 `nav.tabs`, 768·1200 `footer.foot`(244,246,250).
- **화면** — `work/v428-screenshots/`: `v428-top-390-…`, `v428-top-390-safe59-…`, `v428-top-360-…`, `v428-bottom-390b-…`, `v428-top-1200-…`.
- **운영 반영** — `https://higher-club.pages.dev/` index **745,550 bytes md5 `fcebef32…`**, `/sw.js` 5,221 bytes md5 `4f67d0e5…`, `/manifest.json` 1,035 bytes md5 `7825d976…`, `/privacy` 200·20,595 bytes — 로컬과 네 파일 모두 같은 바이트. `/sw.js` `VERSION` `higher-v42.8-2026-12-04`. GitHub `9c6fa0c`.
- **푸시** — `send-highroll-push` 호출 **0회**. 운영진 `admin`·`wnsgod7079`·`lwh7079` 계정은 로그인하지 않았다(비로그인 공개 화면만 열었다).
- **확인하지 못한 것** — ① 아이폰 실기기의 상태바는 이 자동화 브라우저(Chrome/Windows)에서 재현되지 않아 **실물 확인은 사용자 폰에서 필요**하다. ② WebKit 버그 보고(301994)에 따르면 iOS 26.1+ 홈 화면 앱은 상태바 자리를 시스템이 그리며 그 색은 페이지 배경에서 한 번 캐시되고 **앱을 다시 켜야 반영**된다 — 앱을 완전히 종료했다가 다시 열어 확인이 필요하다. ③ `apple-mobile-web-app-status-bar-style` 은 iOS 가 설치 시점에 읽으므로, 홈 화면 앱을 지웠다가 다시 추가하면 확실하다.
- **정리** — 미리보기 `v428qa` 배포 삭제 → `https://dc0e4f26.higher-club.pages.dev` 삭제 통지, `v428qa.higher-club.pages.dev` 접근 불가(500/404), 운영 `/` 200. 계정에 남아 있던 옛 미리보기 `v411qa` 2건은 이번 작업 것이 아니어서 건드리지 않았다.

## v42.7에 들어간 변경 (2026-12-04 23:47 KST) — 아이폰 홈 화면 앱 상단 상태바 흰 번짐

사용자 제보: 아이폰 실화면 상단 캡처(`attachments/2026-12-04/IMG_8120-0dd34f4b401d4d22b3c895f1613a8416.jpg`)와 함께 "아이폰에서 이거 위로 갈수록 하얗게 뿌연거 없앨수없어?". 캡처의 상태바 자리 픽셀은 `rgb(148,154,168)` 의 흰 회색 — 그 아래 헤더는 남색이었다.

1. **헤더 단색** — iOS 26 홈 화면 앱은 맨 위 fixed 박스에 **단색** 배경이 없으면(그라데이션은 `background-color` 가 투명) 상태바 자리에 시스템 번짐(블러)을 그린다. `header.top` 의 그라데이션 두 곳(기본 규칙 + v35 디자인 레이어 `#0c1c3d→#0b1b3a→#0a1834`)을 모두 **`#0f1e3d` 단색**으로 바꿨다.
2. **상태바·테마 색 일치** — `<meta name="theme-color">` `#0b1b3a` → **`#0f1e3d`**, `manifest.json` `theme_color` 도 `#0f1e3d`(이미지 캐시·스플래시용 `background_color` 는 어두운 `#0b1b3a` 그대로 — 흰 화면이 뜨지 않는다). `apple-mobile-web-app-status-bar-style` `black` → **`black-translucent`** 로 웹뷰가 상태바 뒤까지 올라가고 `env(safe-area-inset-top)` 만큼 헤더가 비켜난다.
3. **html 바탕** — `html{background:#0f1e3d}`. `body` 는 기존 밝은 `#f4f6fa` 그대로 두어 하단 safe-area·스크롤 끝이 어두워지지 않게 했다. `header.top::before`(위로 120px, 같은 단색)로 바운스 순간에도 `#0f1e3d` 만 보이게 했다.
4. **헤더 높이 추적 보강** — 상태바 inset 이 padding 으로 들어오므로 `ResizeObserver` 를 `{ box: "border-box" }` 로 관찰하고 `visualViewport` `resize` 에서도 `syncHeaderHeight()` 를 부른다(통화·핫스팟 배너처럼 inset 이 나중에 바뀌어도 `--hdr` 이 따라온다). content-box 관찰이던 v42.6 까지는 padding 만 바뀌면 높이 변화를 놓쳐 본문이 헤더를 48px 파고들었다(아래 QA 에서 실측).
5. **`sw.js`** — `VERSION` `higher-v42.7-2026-12-04`.

### 검증 (2026-12-04 23:40~23:47, 미리보기 `v427qa` + QA 하니스 `v427qa.html`)

- **390×844** — 상태바 inset 0: `header.top` 높이 **55**, `--hdr` **55**, `main` padding-top **69**, 첫 카드 top 69 → 겹침 없음(여유 **14px**), 가로 넘침 **0px**. inset 59px 흉내: 헤더 **117**, `--hdr` **117**, `main` **131**, 여유 **14px**. 360×760 동일. 768×1024: 헤더 **170**, `--hdr` **170**, `main` **192**, 여유 **22px**. 1200×900: 헤더 **170**, `main` **192**, 여유 **22px**, 넘침 0px.
- **색** — `header.top` computed `background-color rgb(15,30,61)` / `background-image none`, `html` `rgb(15,30,61)`, `::before` 120px `rgb(15,30,61)`, y=6 지점 요소도 `header.top`. 스크린샷 픽셀도 상태바 자리가 `(15,30,61)` — 제보 캡처의 `(148,154,168)` 과 대비.
- **화면** — `work/v427-screenshots/`: `v427-topbar-390-final-…`, `v427-topbar-safe59-390-final-…`, `v427-topbar-768-…`, `v427-topbar-1200-…`.
- **운영 반영** — `https://higher-club.pages.dev/` index **744,441 bytes md5 `f4a36dce…`**, `/sw.js` 5,221 bytes md5 `fe98b80b…`, `/manifest.json` 1,035 bytes md5 `7825d976…` (로컬과 세 파일 모두 같은 바이트), `/sw.js` `VERSION` `higher-v42.7-2026-12-04`. GitHub `d70d5d8`.
- **푸시** — `send-highroll-push` 호출 **0회**. 운영진 `admin`·`wnsgod7079`·`lwh7079` 계정은 로그인하지 않았다(비로그인 상태의 공개 화면만 열었다).
- **확인하지 못한 것** — ① 아이폰 실기기의 상태바는 이 자동화 브라우저(Chrome/Windows)에서 재현되지 않아 **실물 확인은 사용자 폰에서 필요**하다. ② iOS 는 `apple-mobile-web-app-status-bar-style` 을 설치 시점에 읽는 것으로 알려져 있어, 홈 화면 앱을 지우고 다시 추가해야 상태바 스타일 변경이 반영될 수 있다(단, 헤더 단색·`theme-color` 는 다음 실행부터 적용). ③ 그래도 시스템 번짐이 남으면 애플 권고대로 해당 메타 태그를 아예 지우는 방법이 있다(상태바가 페이지 색을 따라가고 아래에 붙는다).
- **정리** — 미리보기 `v427qa` 배포 삭제 → `v427qa.higher-club.pages.dev` **404**.

## v42.6에 들어간 변경 (2026-12-04 23:20 KST) — 인스타그램식 사진 편집(비율·확대·회전·텍스트) + HighRoll 홈 피드

사용자 요청: "하이롤 사진 업로드 할때 사진 수정해서 올리도록 가능해? 사이즈 조절이라던가 인스타 처럼 세로로 길게 하는버전 정사각형버전", "응 스토리도 인스타랑 동일하게", "전체적으로 인스타랑 시스템 100% 동일하게", "스토리 올릴때 인스타처럼 텍스트도 넣고", "하이롤 홈화면도 전체적으로 인스타와 100% 동일한 시스템으로".

1. **게시글 사진 편집기(전체화면)** — 사진을 고르면 바로 `1:1` / `4:5` / `16:9` 를 고르는 크롭 화면이 열린다. 한 번 고른 비율이 그 글의 사진 전체에 적용되고, 하단 썸네일을 눌러 장마다 구도를 따로 잡는다. 손가락 드래그·두 손가락 핀치(초점 고정)·마우스 휠·`줌` 슬라이더(100~300%)·`↻ 회전`(90°)을 지원하고, `적용`에서 `<canvas>` 로 `1080×1080` / `1080×1350` / `1152×648` 로 잘라 JPEG(품질 0.9)로 올린다. 편집기 미리보기와 업로드가 같은 `pxDraw()` 를 쓰므로 구도가 100% 일치한다.
2. **피드에서 비율 유지** — DB 스키마를 바꾸지 않고 Storage 파일 이름의 `r11-`·`r45-`·`r169-` 표식으로 비율을 읽어(`hrPostRatio`), `.hr-imgs` 의 `aspect-ratio` 로 카드 높이를 정한다. 예전 글은 표식이 없어 지금처럼 1:1 로 보인다.
3. **스토리 9:16 편집기** — `9:16` 프레임에서 같은 드래그·핀치·슬라이더 줌과 회전을 지원하고, 100% 아래로 줄이면 사진이 프레임 안에 다 들어가고 남는 여백은 같은 사진을 축소·확대한 블러 배경(어둡게 42%)으로 채운다. `Aa` 로 글자를 여러 개 올리고 색 8종·배경(없음/검정/흰색/컬러)·정렬(좌/중/우)·크기 슬라이더·복제·삭제, `😊` 이모지 12종을 넣을 수 있다. 글자는 손가락으로 끌어 옮기고, `적용` 시 사진·블러 배경·글자·이모지를 `1080×1920` 캔버스에 그대로 합성해 올린다(글자 크기·위치는 프레임 폭 대비 비율로 저장해 미리보기와 결과가 같다).
4. **HighRoll 홈 = 인스타 피드** — 스토리 트레이(그라데이션 링/회색 링/`+` 배지), 카드 테두리·둥근 모서리 대신 흰 배경 + 얇은 구분선, 사진 좌우 풀블리드, 헤더 아바타·이름·시간·`⋯`(수정/삭제), 우상단 `1/N` 알약, 액션 바(하트·말풍선은 왼쪽, 캐러셀 점은 가운데), `좋아요 N개` → `이름 본문`(`… 더 보기` 접기/펼치기) → `댓글 N개 모두 보기` → 상대 시간. 사진 두 번 터치 = 좋아요 + 가운데 하트 팝.
5. **스토리 뷰어** — 기존 상단 진행 바·꾹 누르면 일시정지·좌/우 탭 이동·좋아요·조회자 목록 위에서, 9:16 으로 합성된 사진이 잘리지 않고 표시되는 것을 확인했다.
6. **`sw.js`** — `VERSION` `higher-v42.6-2026-12-04`.

### 검증 (2026-12-04 22:50~23:20, 미리보기 `v426qa` + 임시 회원 1명)

- **게시글** — 3:4 사진을 4:5 로, 2배 확대 + 90° 회전해서 2장 + (수정에서) 1장을 올려 피드가 `390×487`(4:5)로 표시되고 `1/3`·점 3개·`더 보기`·`5분 전 · 수정됨` 이 정상. 업로드 파일 실측 **1080×1350** (첫 장은 확대·회전이 그대로 반영). 16:9 글은 `390×219` 로 표시되고 파일은 **1152×648**.
- **스토리** — 9:16 사진에 `Aa` 글자(노랑·검정 배경)와 🎳 이모지를 넣어 올렸고, 업로드 파일 **1080×1920** 에 글자·이모지가 픽셀로 합성됨을 원본 파일로 확인. 뷰어에서 9:16 그대로 표시.
- **화면** — 390×844 스크린샷: 피드 전체, 게시글 편집기(4:5·2배), 16:9 편집기, 스토리 편집기(글자·이모지), 스토리 작성 미리보기, 스토리 뷰어. 사본 `work/v426-screenshots/`.
- **운영 반영** — `https://higher-club.pages.dev/` index **742,851 bytes md5 `9affac74…`**(로컬과 같은 바이트), `/sw.js` `VERSION` `higher-v42.6-2026-12-04`.
- **푸시** — `send-highroll-push` 호출 **0회**(글·스토리·댓글·모임 아무것도 만들지 않았다).
- **정리** — 임시 계정 `v426qa651e` 삭제 + Storage 사진 5개 삭제 → `posts 2 · stories 1 · profiles 3 · auth.users 3`(원래 값)로 복구, Storage 잔여 0. 미리보기 배포 5개 삭제 → `v426qa.higher-club.pages.dev` **404**. 운영진 `admin`·`wnsgod7079`·`lwh7079` 계정은 로그인하지 않았다.
- **확인하지 못한 것** — 아이폰 실기기의 핀치 줌·두 손가락 회전 감각은 이 자동화 브라우저(마우스)로 실측하지 못했다. 포인터 이벤트 배선과 좌표 계산은 코드로 확인했고, 실기기 확인은 사용자 폰에서 필요하다.

## v42.5에 들어간 변경 (2026-12-03 19:14 KST) — 스토리 추가 버튼 `+` 정중앙 정렬

사용자 제보: 아이폰 스크린샷과 함께 "스토리 추가 버튼 십자가 모양이 정중앙에 있지않은것같아".

1. **원인** — `.hr-st .plus`(HighRoll `내 스토리` 위 원형 배지)가 텍스트 글리프 `+`를 써서 iOS 폰트 베이스라인·줄높이 때문에 원 안에서 위로 치우쳐 보였다.
2. **아이콘 교체** — 글자 대신 대칭 좌표의 SVG 십자(`viewBox="0 0 12 12"`, `M6 2.2v7.6M2.2 6h7.6`, `stroke-width 2`·`stroke-linecap round`, `stroke:currentColor`)로 바꾸고 공용 헬퍼 `icoPlus()/icoX()`를 추가했다. 배지 버튼은 `display:flex; align-items:center; justify-content:center; padding:0; line-height:1`로 상하좌우 정확히 중앙에 놓는다. 아이콘은 12px — content box(22px 버튼 − 2px 테두리 ×2 = 18px) 안에서 오프셋이 정수 3px가 된다. 11px(오프셋 3.5px)로 두면 반픽셀 래스터화 때문에 실제 십자가 0.5px 오른쪽·아래로 밀리는 것을 5배 확대 픽셀 분석으로 확인해 12px로 확정했다.
3. **같은 방식으로 통일** — `새 글 올리기` 원형 배지(`.hr-newbtn i`, `+`와 `×` 둘 다), 모임 상세 게임 추가 탭(`.mt-gtabs-add`), 투표 항목 사진 placeholder(`.plf-plus`)도 글자 대신 SVG로 바꿨다. `.hr-newbtn i`의 `padding-bottom:1px`(글자를 손으로 올려 두던 보정)은 제거.
4. **`sw.js`** — `VERSION` `higher-v42.5-2026-12-03`.

### 검증 (2026-12-03 19:03~19:12, 미리보기 `v425qa` + 임시 계정 1명)

- **정렬 실측(5배 확대 캡처 픽셀 분석)** — 390×844에서 스토리 `+` 배지: 원 중심 대비 십자 잉크 무게중심 오차 **(-0.00, -0.01) CSS px**, 가로·세로 팔 길이 48px@5x로 동일. `새 글 올리기` `+`: **(-0.00, -0.01)**, 펼친 뒤 `×`: **(-0.00, -0.01)**. 세 배지 모두 버튼 중심과 SVG 중심 좌표가 완전히 일치(레이아웃 값 cx/cy 동일).
- **화면** — 390×844 홈 전체, 360×760 홈 전체에서 배지가 원 안 정중앙, 문서 가로 넘침 없음. 360에서도 `+` 배지 중심·SVG 중심 일치.
- **CSS 확인(모임 상세·투표 화면은 실데이터를 만들지 않아 실제 화면 대신 같은 클래스·마크업을 QA 페이지에 넣어 측정)** — `.mt-gtabs-add` 62×44 버튼 중심 = 18px SVG 중심(오프셋 22/13 정수), `.plf-thumb` 52×52 중심 = 16px SVG 중심.
- **운영 반영** — `https://higher-club.pages.dev/` index **693,018 bytes md5 `3f584f1a…`**(로컬과 같은 바이트), `/sw.js` `VERSION` `higher-v42.5-2026-12-03`, `/privacy` 200·20,595 bytes. 운영 도메인에서 임시 계정으로 홈을 열어 `.hr-st .plus` 안 SVG 존재·중심 일치 확인 후 로그아웃(scope local).
- **푸시** — `send-highroll-push` 호출 **0회**(글·스토리·댓글·모임 아무것도 만들지 않았다).
- **정리** — 미리보기 배포 2건(`39115400`·`662e7c6d`) 삭제 → `v425qa.higher-club.pages.dev` **404**. 임시 계정 `v425qabbdc` 삭제 → `profiles 3 · auth.users 3 · suggestions 1 · suggestion_comments 0 · highroll_posts 2 · club_meetings 0 · highroll_stories 1`(원래 있던 회원 스토리 1건은 그대로). 운영진 `admin`·`wnsgod7079`·`lwh7079` 계정은 로그인하지 않았다.
- **스크린샷** — `browser/`와 사본 `work/v425-screenshots/`: `v425-home-390-final-…`, `v425-home-360-final-…`, `v425-story-plus-zoom5-390-…`, `v425-newbtn-zoom5-390-…`, `v425-newbtn-x-zoom5-390-…`.

## v42.4에 들어간 변경 (2026-12-03 18:39 KST) — 회원 뷰 건의함 탭 통일 · 운영진 건의관리 탭

사용자 요청: "회원뷰에 익명건의랑 내건의가 똑같잖아 하나로 통일하고 건의함으로 해놔", 이어 "운영진뷰에서는 건의탭을 건의관리로 이름변경해줘".

1. **회원 뷰 탭 5개로 통일** — `NAV.member`에서 `my-suggest`(내 건의함) 항목을 빼고 `suggest` 라벨을 `건의함`으로. 하단 탭은 `홈 · 모임 · 기록 · 클럽원 · 건의함`. `NAV.guest`의 `suggest` 라벨도 `건의함`으로 맞췄다(비로그인 하단 탭 `건의함 · 로그인`).
2. **한 탭 안의 두 화면** — `vSuggest()` 머리글의 작은 전환 버튼을 2칸 세그먼트(`✍️ 건의하기` | `🗂 내 건의함 N`)로 바꿔, 지금 어느 화면인지 한눈에 보이게 했다(`.sug-seg`, `role="tablist"`/`aria-selected`). 안내 문구도 화면에 따라 바뀐다(작성: 완전 익명 안내 / 내 건의함: 조회 코드 안내). 세그먼트 전환은 `setSgTab()`이 전체 재렌더 대신 `vSuggest()`만 다시 그린다.
3. **예전 딥링크·히스토리 호환** — `go()`가 `my-suggest`를 받으면 `suggest`로 바꾸고 `S.data.sgTab = "mine"`으로 '내 건의함' 화면을 연다. `hashchange`·부팅(URL `#my-suggest`) 경로도 같은 별칭을 허용해 튕기지 않고, 해시는 `#suggest`로 정규화된다. 탭을 눌러 들어올 때는 지금처럼 `건의하기`부터.
4. **운영진 탭 이름** — `NAV.admin`의 `admin-suggest` 라벨을 `건의함`/`건의` → **`건의관리`**(좁은 화면 `s`도 `건의관리`). 운영진 화면 제목(`건의함 관리`)과 `익명 건의` 탭 동작은 그대로.
5. **`sw.js`** — `VERSION` `higher-v42.4-2026-12-03`.

### 검증 (2026-12-03 18:35~18:41, 미리보기 `v424qa`·`v424qa2` + 임시 계정 2명)

- **회원 뷰 390×844 / 360×760** — 하단 탭 **5개**(`홈·모임·기록·클럽원·건의함`)가 한 줄, 라벨 높이 13px(줄바꿈·잘림 없음), 버튼 폭 73.2px(390)/69.2px(360), `nav.scrollWidth == clientWidth`, 문서 가로 넘침 0px. `건의함` 탭 활성 상태 확인.
- **건의함 화면** — 제목 `건의함`, 세그먼트 `건의하기`/`내 건의함` 전환 양방향 정상(390·360·768·1200). 작성 화면 카테고리·내용·`익명으로 보내기`, 내 건의함 화면 `내가 보낸 건의 0건`·조회 코드 추가·안내 정상.
- **딥링크** — `#my-suggest`로 새로 열면 `건의함` 탭이 활성된 채 `내 건의함` 화면, URL 해시는 `#suggest`로 정리. 다른 탭(클럽원) → `건의함` 탭을 누르면 `건의하기`부터 열린다.
- **운영진 뷰 390×844 / 360×760** — 하단 탭 **6개**(`홈·모임·기록·클럽원·건의관리·익명건의`) 한 줄, 라벨 높이 13px/12.2px, 버튼 폭 60.7px/57.5px, `건의관리` 라벨 폭 40px(38px) < 가용 56.7px, 넘침 0px. 운영진↔회원 뷰 전환 후에도 탭 구성 정상.
- **운영 반영** — `https://higher-club.pages.dev/` index **691,558 bytes md5 `eb8e826b…`**(로컬과 같은 바이트), `/sw.js` `VERSION` `higher-v42.4-2026-12-03`(md5 `b95e9a01…`), `/privacy` 200·20,595 bytes.
- **푸시** — `send-highroll-push` 호출 **0회**(건의·댓글·모임 아무것도 만들지 않았다).
- **정리** — 미리보기 `v424qa`·`v424qa2` 삭제(둘 다 404), 임시 계정 2명(회원 `v424qa0773`·운영진 `v424ad1e49`) 삭제 → `profiles 3 · auth.users 3 · suggestions 1 · suggestion_comments 0 · highroll_posts 2 · club_meetings 0` 원상 복구. 운영진 `admin`·`wnsgod7079`·`lwh7079` 계정은 로그인하지 않았다.
- **스크린샷** — `browser/`와 사본 `work/v424-screenshots/`: `v424-member-suggest-390-…`, `v424-member-mine-390-…`, `v424-member-suggest-360-…`, `v424-member-suggest-768-…`, `v424-admin-suggest-390-…`, `v424-admin-suggest-360-…`.

## v42.3에 들어간 변경 (2026-12-03 15:05 KST) — 모임 상세 댓글 입력바 iOS 키보드 여백 · 상세 푸터 가림

사용자 제보 2건(`IMG_8099`·`IMG_8098`): ① 아이폰에서 댓글 입력창을 누르면 입력바가 키보드 위로 붕 떠 보이고 그 아래 빈 공간에 파란 커서가 따로 놀았다. ② 상세 화면 맨 아래 푸터가 `레인배치`·`↑` 플로팅 버튼에 가렸다.

1. **상세 푸터 가림** — `.mt-dt-scroll` 하단 패딩을 `108px` → `calc(160px + env(safe-area-inset-bottom,0px))`. 플로팅(`bottom:74px+safe`, 높이 48px → 상단 122px+safe)과 입력바(63px+safe)가 모두 `position:absolute`라 스크롤 영역이 화면 맨 아래까지 내려가는데, 108px로는 모자랐다. 390×844에서 푸터 bottom 684 vs 플로팅 top 722 → **38px 여유**, 360×760에서도 38px.
2. **키보드 상태 추적** — `mtDetailOpen`에서 `visualViewport` `resize`·`scroll` 리스너를 붙이고(닫을 때 해제), `#mtCommentInput`의 `focus`/`blur`에 반응하는 `mtKbSync()`를 추가. 키보드가 열린 상태는 `visualViewport.height < innerHeight - 100` **또는** 입력창 포커스로 판단한다.
3. **입력바를 키보드에 딱 붙임** — `.mt-page.mt-dt`가 `position:fixed; inset:0`이라 iOS가 visual viewport를 줄여도 따라가지 못해 생기던 틈을, 키보드가 열리면 `top = visualViewport.offsetTop`, `height = visualViewport.height`, `bottom:auto`로 직접 맞춘다(닫히면 인라인 스타일을 지워 원래 `inset:0` 복원). `.kb-open` 클래스로 `.mt-dt-bar`의 `padding-bottom`을 `9px`만 남겨 safe-area(약 34px) 회색 여백을 없애고, `.mt-dt-float`는 `display:none`, 첨부 미리보기는 `bottom:64px`, 스크롤 패딩은 74px로 줄인다.
4. **입력칸 글자 16px** — 전역 `input[type=text]`(15px) 규칙이 이기고 있어 iOS가 포커스 시 화면을 확대하던 여지가 있었다. `.mt-dt-bar .mt-dt-input{font-size:16px}`로 16px 고정.
5. **iOS 스크롤 보정** — `visualViewport` resize/scroll 마다 `window.scrollY !== 0`이면 `scrollTo(0,0)`으로 되돌려 fixed 레이어와 커서가 어긋나지 않게 했다.
6. **`sw.js`** — `VERSION` `higher-v42.3-2026-12-03`.

### 검증 (2026-12-03 14:58~15:05)

- **미리보기 `v423qa`/`v423qa2` + QA 하니스 `qa/v423qa.html`(390×844 iframe)** — 실제 운영 모임 상세를 임시 회원 계정으로 열어 측정.
- **푸터** — 390×844: 푸터 bottom **684**, 플로팅 top **722**(여유 38px), 스크롤 패딩 `160px`; 360×760: bottom 600 vs top 638(38px), 가로 넘침 없음(360). 스크린샷 `v423-detail-footer-above-float-390`, `v423-detail-footer-clear-360`.
- **키보드(visualViewport 시뮬레이션)** — 원격 Chrome에는 iOS 키보드가 없어 `visualViewport`를 `height 500 / offsetTop 88`로 바꿔 실제 코드 경로(`focus`→`mtKbBind`→`resize`)로 확인: `.mt-page.mt-dt` top **88**·height **500**, 입력바 bottom **588** = `offsetTop+height` → **틈 0px**, `.kb-open` 적용, `padding-bottom 9px`, `.mt-dt-float display:none`, 스크롤 패딩 74px. `offsetTop 0 / height 500`에서도 입력바 bottom 500 = 키보드 상단(틈 0). 스크린샷 `v423-kb-open-flush-final-390`(시뮬레이션 키보드 표시).
- **복원** — blur 후 `.kb-open` 제거, 인라인 top/height/bottom/`--vvh` 비움, 페이지 `inset:0`(top 0·height 844), 플로팅 다시 `flex`, 스크롤 패딩 `160px`. 닫힌 상태의 `padding-bottom`은 `calc(9px + env(safe-area-inset-bottom,0px))` 규칙 그대로(원격 Chrome은 safe-area 0이라 9px로 계산됨 — 실제 34px 차이는 iOS에서 이 규칙으로 적용).
- **운영 반영** — `https://higher-club.pages.dev` index **690,636 bytes md5 `aa63f5c5…`**(로컬과 동일), `/sw.js` `VERSION` `higher-v42.3-2026-12-03`, `/privacy` 200·20,595 bytes. 운영에서 같은 계정으로 상세를 열어 `.kb-open`·`padding-bottom 9px`·`font-size 16px`·플로팅 숨김 확인.
- **푸시** — `send-highroll-push` 호출 **0회**(모임·댓글·참석 모두 만들지 않고 읽기만 했다).
- **정리** — 미리보기 `v423qa`·`v423qa2` 삭제(404), 임시 계정 `v423qa09a4` 삭제(`profiles 3`·`auth 3`), 데이터 그대로(모임 1·참석 1·댓글 1·글 2·건의 1). 운영진 `admin`·`wnsgod7079`·`lwh7079` 로그인 없음.
- **스크린샷** — `browser/`와 사본 `work/v423-screenshots/`: `v423-detail-footer-clear-390-…`, `v423-detail-footer-above-float-390-…`, `v423-detail-footer-clear-360-…`, `v423-kb-open-simulated-390-…`, `v423-kb-open-flush-final-390-…`.

## v42.2에 들어간 변경 (2026-12-03 14:50 KST) — 생일 입력칸 UI · admin→관리자 · 클럽원 출생연도 · HighRoll 탭 hover · 댓글 사진 크게 보기 · 누적회비 제거 · 710→HIGHER · 참석자만 점수 입력

사용자 요청 9건을 한 번에 반영했다.

1. **생일 입력칸 UI** — iOS Safari에서 `appearance:none`인 `input[type=date]`가 빈 값일 때 납작한 빈 줄로 보이던 문제. `.field` 안 날짜칸은 `min-height:46px`를 보장하고, 새 래퍼 `.date-fld`가 값이 없고 포커스도 없을 때만 `연도 - 월 - 일 선택` 안내와 달력 아이콘(SVG, `pointer-events:none`)을 겹쳐 보여 준다. `dateFldHTML()`/`dateFldState()`로 `myBday`·`admBday`·`suBday`·`suBirth`·`mBirth`·`mJoined`·`sDate`·`accRow` 날짜·`duesMonth`(month)에 적용. 모임 만들기 `.t-u`는 자체 자리표시가 있어 제외.
2. **admin 계정 표시 이름 → `관리자`** — Supabase `profiles.member_name`(id `884c0c22…`)과 `auth.users.raw_user_meta_data.member_name`을 `관리자`로 변경. `emailOf()`에 별칭 추가로 로그인 입력 `관리자` → `admin@higher.club`. `profiles.username`은 `admin` 유지, 권한 체크는 `role==='admin'` 그대로.
3. **클럽원 명단에 출생연도** — Apps Script `roster` 응답에 `birth_year`만 추가(v9, 월·일·전화번호는 응답에 없음). `renderRoster()`가 `이름·출생연도·직책` 3열(모바일 `93년생`)로 표시, 출생연도 없는 회원은 `-`. 검색은 `93`·`1993` 모두 매칭. 상단 안내·생일 입력 안내·`privacy.html` v2.1 문구를 실제 동작에 맞게 수정.
4. **HighRoll 탭 hover 버그** — iOS에서 `홈` 탭을 터치하면 남는 `:hover` 때문에 `nav.tabs button.hr.on:hover`의 진한 핑크 그라데이션이 먹혀 핑크 바탕에 핑크 글자가 묻히던 문제. 모바일 하단 탭 규칙에 `nav.tabs button.hr.on:hover{background:none;color:#c81e6e;box-shadow:none}`을 추가.
5. **댓글 사진 크게 보기** — 모임 상세 댓글 사진에 `imgViewerOpen()` 연결. 전체화면 라이트박스(`.img-view`, z 400)로 열리고 × 버튼·사진/배경 탭·Escape·기기 뒤로가기로 닫힌다.
6. **모임 상세 푸터** — `.mt-dt-in` 맨 아래(댓글 아래)에 기본 `footer.foot`과 같은 HIGHER 로고·©·`Designed & Developed by Chancellor`·개인정보처리방침 링크를 넣었다(`.mt-dt-scroll` 하단 패딩 108px로 고정 댓글바와 겹치지 않음).
7. **운영진 회원관리 누적회비 제거** — 모바일 카드 `참석 N · 평균 N`, 데스크톱 표에서 `누적회비` 열과 셀 삭제(시트 데이터는 그대로).
8. **모임·기록 빈 화면 710 → HIGHER** — `t710()` SVG의 `710` 글자를 검은색(`#111827`) `HIGHER`(font-size 11.5, y 48)로 교체.
9. **참석자만 점수 입력** — `mtGoing(id)`/`mtScoreGate(id)` 추가. `rcScoreOpen`·`mtGameMyRecord`가 `rsvp.status==='going'`이 아니면 `모임에 '참석'으로 표시한 회원만 점수를 기록할 수 있습니다` 토스트로 막고, `rcCardHTML`은 `참석자만 입력`(흐림) 버튼을 보여 준다. DB `meeting_scores` RLS의 INSERT/UPDATE/DELETE도 본인 행에 한해 `meeting_rsvps.status='going'`을 요구하도록 교체(운영진 `전체 수정`은 SECURITY DEFINER RPC라 영향 없음).
10. **`sw.js`** — `VERSION` `higher-v42.2-2026-12-03`.

### 검증 (2026-12-03 14:25~14:55)

- **날짜 입력칸(390×844, 임시 미리보기 `v422qa`)** — `bdayEdit`·`adminBdayEdit` 빈 값=안내 문구+달력 아이콘, 값 있음(1990-01-15)=날짜만 표시. 회원가입 `suBday`·신규회원 `suBirth`도 같은 모양. 입력칸 높이 46px, 안내는 `pointer-events:none`.
- **클럽원(회원 뷰)** — 19명 전원 `93년생` 식으로 표시, 검색 `93`·`1993` 모두 3명.
- **HighRoll 홈 탭 hover** — 마우스를 올린 상태에서 버튼 `background-image:none`, 글자 `rgb(200,30,110)`, 아이콘 박스 `rgb(253,241,247)`(연핑크) 확인.
- **댓글 사진** — 모임 상세 댓글 사진 탭 → 전체화면, × 닫기·배경 탭 닫기 확인. **푸터** — 상세 하단에 로고·저작권·Chancellor·개인정보처리방침 링크, 고정 댓글바와 겹침 없음(스크롤 하단 패딩 108px).
- **회원관리** — 390 카드 `참석 0 · 평균 -`(누적회비 없음), 768 표에서 `누적회비` 열 없음.
- **710→HIGHER** — 투표 빈 화면 아이콘에서 `HIGHER` 글자 확인.
- **점수 입력 게이트** — 불참 회원: 기록 카드 `참석자만 입력` → 클릭 시 차단 토스트, REST 직접 INSERT도 **403 RLS**. `참석` 표시 후 같은 화면 `점수 입력` → 1게임 180 저장 성공(클럽 기록 1명 반영). QA 모임·참석·점수는 검증 후 삭제.
- **백엔드** — Apps Script v9 라이브(`GET /exec` → `9.0.0`), 승인 회원 토큰 `roster` 응답 19명 전원 `birth_year`, 키는 `name·position·birth_year·active`뿐.
- **로그인 별칭** — `emailOf('관리자')` → `admin@higher.club`, 공백·일반 아이디·전체 이메일 동작 그대로. **admin 계정 실제 로그인은 하지 않았다**(refresh token 교체로 사용자 폰 세션이 풀릴 수 있어 정책상 금지).
- **운영 반영** — `https://higher-club.pages.dev` index md5 `2d8459e2…`(로컬과 동일), `/sw.js` `VERSION` `higher-v42.2-2026-12-03`, `/privacy` 20,595 bytes(버전 2.1).
- **푸시** — `send-highroll-push` 호출 0회(모임·참석·점수는 REST/UI로만 만들었고 QA 계정에는 구독 기기 없음).
- **정리** — 미리보기 `v422qa` 배포 삭제, 임시 계정 2명 삭제, QA 모임·참석·점수 삭제. 운영진 `admin`·`wnsgod7079`·`lwh7079` 로그인 없음.
- **스크린샷** — `browser/v422-bday-empty-final-390-*.png`, `v422-adminbday-empty-390-*.png`, `v422-adminbday-filled-390-*.png`, `v422-signup-new-member-390-*.png`, `v422-roster-year-390-*.png`, `v422-members-mobile-nofee-390-*.png`, `v422-hr-hover-fixed-390-*.png`, `v422-detail-float-right-390-*.png`(중앙 정렬 되돌리기 전), `v422-detail-footer-390-wide-*.png`, `v422-comment-image-viewer-390-*.png`, `v422-empty-icon-higher-390-*.png`, `v422-record-nonattend-390-*.png`, `v422-record-attend-saved-390-*.png`.
- **알림** — 검증 중이던 12.3·12.4 모임 2건이 14:47 무렵 DB에서 사라졌다(`club_meetings` 0건). 이 작업은 그 모임들을 삭제하지 않았고(필터된 QA 참석/점수 행만 정리), 다른 화면에서 지워진 것으로 보인다.

## v42.1에 들어간 변경 (2026-12-03 14:20 KST) — 회원 뷰 `클럽원` 탭 복구 · 탭 이동 시 스크롤 맨 위로

사용자 요청: ① 회원 뷰에서 `클럽원`(회원 명단) 탭이 사라졌다 ② 탭에서 스크롤을 내리다 다른 탭으로 넘어가면 새 탭이 아래로 스크롤된 채 열린다.

1. **회원 뷰 탭 복구** — `NAV.member`에 `{ k: "roster", t: "클럽원" }`을 `NAV.admin`과 같은 위치(`기록` 다음, `내 건의함` 앞)에 넣어 회원·운영진(회원 뷰) 모두 `홈 · 모임 · 기록 · 클럽원 · 내 건의함 · 익명 건의` 6개 탭을 쓴다. v41 탭 개편에서 이 항목만 빠져 있었다(`NAV_ICONS.roster`·`vRoster()`·`renderRoster()`·`toggleViewMode()`의 `twin = { roster: "members", members: "roster" }`는 이미 있어 코드는 그대로 동작).
2. **탭 이동 시 스크롤 초기화** — `go()`가 쓰던 `window.scrollTo({ top: 0, behavior: "smooth" })`는 새 화면이 그려지며 문서 높이가 바뀌는 사이 멈춰, 이전 탭의 스크롤 위치가 남았다. `resetScrollTop()`을 새로 두고 **애니메이션 없이 즉시** `window.scrollTo(0,0)` + `documentElement.scrollTop` + `body.scrollTop` + `#app` 컨테이너를 0으로 되돌린 뒤, `requestAnimationFrame`과 탭 렌더(`render()` 약속)가 끝난 뒤에 각각 한 번 더 맞춘다. 모임 상세(`mtDetail`)·만들기 폼을 닫고 다른 탭으로 갈 때도 같은 경로다.
3. **`sw.js`** — `VERSION` `higher-v42.1-2026-12-03`.

### 검증 (2026-12-03 14:05~14:25)

- **모바일 레이아웃(390×844 · 360×760, 미리보기 `v421qa` + QA 하니스 `qa/v421qa.html`)** — 하단 탭 6개가 한 줄에 들어가고 라벨 줄바꿈·잘림 없음(버튼 폭 61px씩 균등, 라벨 높이 13px = line-height, `scrollWidth == clientWidth`, 문서 가로 넘침 0px). 390·360 모두 `홈 · 모임 · 기록 · 클럽원 · 내 건의(함) · 익명건의`.
- **`클럽원` 화면** — 회원 명단 19명(모임장·운영진·회원)과 아바타(사진 없으면 이름 첫 글자) 정상 표시, 검색칸·총원 표시 그대로. 일반 회원 로그인과 운영진 `회원 뷰` 전환 양쪽에서 확인.
- **스크롤 초기화** — 실제 UI에서 ① 홈(2,244px) 맨 아래 `scrollY 1,251` → `클럽원` 클릭 → `scrollY 0`(`docTop 0`, `bodyTop 0`) ② 클럽원 `scrollY 500` → `기록`(917px) → `scrollY 0` ③ 홈 `scrollY 865` → `모임`(첫 로딩) → `scrollY 0` ④ 운영진 회원 뷰에서 홈 맨 아래 → `클럽원` → `scrollY 0`. 운영(`higher-club.pages.dev`)에서도 홈 맨 아래 → `클럽원` → `scrollY 0` 확인.
- **운영 반영** — `https://higher-club.pages.dev` index 679,079 bytes md5 `a2eb5bee…`(로컬과 동일), `/sw.js` `VERSION` `higher-v42.1-2026-12-03`, `/privacy` 200.
- **푸시** — 임시 계정은 Supabase Admin API로 직접 만들어(가입 푸시 경로 미호출) 모임·투표·건의·댓글을 만들지 않았다. `send-highroll-push` 실발송 0회.
- **정리** — 임시 회원·운영진 계정 2개 삭제(`profiles 3`), 미리보기 `v421qa` 배포 삭제. 운영진 `admin`·`wnsgod7079`·`lwh7079` 로그인 없음.
- **스크린샷** — `browser/v421-member-roster-390-2026-12-03-141445.png`, `v421-member-roster-360-2026-12-03-141513.png`, `v421-admin-memberview-roster-390-2026-12-03-141611.png`, `v421-memberview-home-390-2026-12-03-141620.png`.

## 개인정보처리방침 v2.0 (2026-12-03 05:08 KST) — 앱 v42 기준 전면 개정

요청: `/privacy`를 v42 실제 서비스 내용에 맞게 업데이트하고 운영(`https://higher-club.pages.dev`) 배포·GitHub 푸시.

1. **`privacy.html` v2.0** — 시행일·공고일 2026-12-03. v37~v42 기능을 반영해 다시 작성:
   - **1. 수집 항목·이용 목적·보관 기간** 10구분 표 — 계정·프로필(아이디, 암호화 비밀번호, 회원 이름, 권한, 프로필 사진, 생년월일·휴대전화번호 선택, 가입일시·최근 로그인), 가입 승인(상태·처리 시각·처리자·알림 시각), 모임·참석(참불 응답·응답 시각, 좋아요·댓글·사진, **레인배치**, 팀·핸디 설정), 게임 점수·기록, 투표(항목 사진·내 선택·시각), HighRoll(글·사진 10장·댓글·좋아요·**24시간 스토리·조회자·조회 시각**·@태그 알림), 익명 건의(내용·분류·상태·운영진 의견·조회 코드), 푸시 알림(웹 푸시 구독·FCM 토큰·기기 정보·알림함), 계정 찾기(입력값·시도 기록 10분 5회), 자동 생성 정보. 수집 방법 별도 표기.
   - **2. 개인정보가 보이는 범위** 신설 — 승인 회원/운영진/본인/비밀번호, 생일은 이름만·연도는 본인과 운영진, 익명 투표는 누가 골랐는지 비공개, 사진은 공개 버킷 URL을 아는 사람이 열람 가능하다는 주의.
   - **3. 보관·파기** — 앱에 **본인 탈퇴 화면이 없다는 실제 동작**대로 “운영진에게 요청 → 운영진이 계정 삭제, 프로필·참석·점수·투표·댓글·스토리·알림·명단 행 함께 삭제(복구 불가)”, 가입 거절 계정 처리, 스토리 24시간 자동 만료.
   - **4. 위탁·국외 이전** — Supabase(DB·로그인·사진), Cloudflare Pages(호스팅), Google Firebase Cloud Messaging(안드로이드 푸시), Google Sheets·Apps Script(회원 이름·성별·생년월일·연락처·가입일·회비·점수), **Telegram(새 익명 건의를 운영진 대화방으로 알림)** 을 실제 연동대로 기재.
   - **5~10** 권리(조회·수정, 탈퇴 요청, 알림 끄기, 조회 코드, 가입 승인 결과), 쿠키·기기 저장소, 아동, 안전성(HTTPS·행 수준 보안·승인제·bcrypt·서버 키 비노출), 문의처, 변경.
   - **모바일** — 560px 이하에서 표를 카드형으로 바꾸고 `data-label`로 항목명을 붙여 읽기 쉽게 정리.
2. **검증(2026-12-03 04:57~05:08)** — 운영 `/privacy` **200**, 20,012 bytes, 로컬과 md5 `6bcc46191de8d2ec96adb001bab7da36` 동일. `/privacy.html` → **308** → `/privacy`. 390×844·360×760·1280×900 렌더 확인(가로 넘침 없음: scrollWidth 375 ≤ 390), 스크린샷 `browser/privacy-v2-390-top-*.png`·`privacy-v2-390-table-*.png`·`privacy-v2-390-final-table-*.png`·`privacy-v2-390-scope-*.png`·`privacy-v2-390-bottom-*.png`·`privacy-v2-1280-top-*.png`. `index.html`은 v42 그대로(md5 `e6b1741d…`), `sw.js` `VERSION` `higher-v42-2026-12-03` 그대로.
3. **배포** — Production `https://a152aefa.higher-club.pages.dev` (alias `higher-club.pages.dev`). 처음 `4c688f18`(19,542 bytes md5 `04190882…`)로 올린 뒤 “레인배치 게스트 이름”(`725616b9`)과 “회원 명단·회비” 수집 항목 행(`a152aefa`)을 보태 두 번 다시 올렸다. 확인용 미리보기 `privacypolicy`·`privacyqa`·`privacycheck` 는 검증 후 모두 삭제(404).
4. **QA 하니스** — `qa/privacyqa.html` 추가(390/360/768/1280 iframe). 배포 zip에는 넣지 않는다.

## v42에 들어간 변경 (2026-12-03 04:35 KST) — 신입 회원가입 운영진 승인제 · 승인 요청 푸시 · 기록 탭 서브탭

사용자 요청: ① 신입이 회원가입하면 운영진이 승인해야 정상 회원이 되게 ② 가입 시 운영진에게 승인 요청 푸시 ③ 기록 탭을 `클럽 순위` / `모임별 기록` 으로 분리.

1. **DB `db/schema_v15_approval.sql`** — `profiles.approval_status`(`pending`/`approved`/`rejected`, 기본값 `pending`, CHECK), `approval_decided_at`, `approval_decided_by`, `approval_notified_at` 추가. **기존 계정 3개(admin·wnsgod7079·lwh7079)는 전부 `approved` 로 백필**. `handle_new_user()` 는 새 계정을 `pending` 으로 만든다. `public.is_approved()` · `public.assert_approved()` 도우미 추가.
2. **운영진 RPC** — `admin_pending_accounts()`(대기 목록·count), `admin_set_approval(uuid, text)`(승인/거절/대기 되돌리기, 본인·운영진 계정은 잠글 수 없음), `admin_list_accounts()` 에 `approval_status`·`approval_decided_at` 추가, `admin_set_role()` 은 승인된 계정만, `my_profile()` 은 `approval_status` 포함, `get_taken_member_names()` 는 승인된 계정만.
3. **RLS** — 클럽 내부 테이블 전부(club_meetings·meeting_rsvps·meeting_scores·club_polls·club_poll_options·club_poll_votes·club_meeting_likes·club_meeting_comments·highroll_posts·highroll_comments·highroll_likes·highroll_stories·highroll_story_likes·highroll_story_views·highroll_notifications)의 SELECT/INSERT/UPDATE/DELETE 정책에 `public.is_approved()` 를 넣어 미승인 계정은 읽기·쓰기 모두 차단(응답은 빈 배열/403).
4. **SECURITY DEFINER RPC 가드** — 테이블 RLS 를 우회하던 `today_birthdays`·`highroll_unread_count`·`highroll_author_names`·`highroll_story_viewers`·`member_avatars`·`meeting_member_list`·`poll_option_stats`·`poll_voters`·`get_my_suggestions`·`delete_my_suggestion`·`submit_suggestion`(로그인 사용자만)에 `assert_approved()` 추가. 회원 목록·생일·아바타는 승인된 회원만 나오게 필터.
5. **보안 보강** — `sheet_sync_items/index/push/set_rows/delete` 의 `anon`·`authenticated` 실행 권한 회수(service_role 전용). 이전에는 anon 키로 `sheet_sync_items` 를 부르면 익명 건의 내용이 그대로 읽혔다.
6. **Apps Script `HIGHER 장부 웹앱 API` v8.0.0** — `auth_()` 가 `approval_status` 를 함께 읽고, 미승인 계정은 캐시하지 않으며, `doPost` 가 `APPROVAL_PENDING` 으로 모든 액션을 막는다(예외: `signup_register_member`). 배포 버전 8, URL 그대로.
7. **Edge Function `send-highroll-push` v1.6.0** — `kind: "signup_request"` 추가. 가입 직후 계정의 JWT 로 호출하면 `profiles` 가 `pending`·가입 24시간 이내일 때만, `approval_notified_at` 조건부 PATCH 로 **계정당 한 번**, 승인된 운영진(role=admin)의 웹 푸시 + FCM 으로 `HIGHER · 새 회원 승인 요청 / {이름}({아이디}) 님이 회원가입했습니다. 클럽원에서 승인해 주세요.` 를 보낸다(누르면 `?tab=members`).
8. **화면** — 가입 완료 직후·로그인 직후·앱을 다시 열 때 `my_profile().approval_status` 를 보고, 미승인 계정은 **"운영진 승인 대기 중입니다"**(거절은 "가입이 승인되지 않았습니다") 전용 화면만 보여 준다. 탭은 그리지 않고, 모든 `go()` 이동을 막고, 20초마다 내 상태를 다시 확인해 승인되면 자동으로 앱으로 넘어간다. 가입 화면 문구를 "운영진 승인 후 이용"으로 수정.
9. **운영진 클럽원** — 상단에 주황 **승인 대기** 카드(인원 배지·이름·아이디·가입 시각, [승인]/[거절]), 하단 `웹앱 계정 역할` 표에 **가입 승인** 열과 승인/대기로 버튼. 클럽원 탭 아이콘에 대기 건수 배지(`dot wait`)를 띄운다(로그인 직후 prefetch 에서도 계산). 푸시 딥링크 `?tab=members` 지원.
10. **기록 탭 분리** — 상단에 `클럽 순위` / `모임별 기록 N` 서브탭(밑줄형, 역할 tab). `클럽 순위` = 기존 통산/연도/전체·정기전·벙개 필터 + 에버·총핀·게임수·모임 랭킹 카드(하단 접이식 `모임별 기록` 토글 제거). `모임별 기록` = 내 기록 4칸(참여 모임·내 게임·내 평균·내 최고) + 모임별 점수 카드가 바로 상단부터. 연도/구분 필터는 두 탭 공통.
11. **`sw.js`** — `VERSION` `higher-v42-2026-12-03`.

### 검증 (2026-12-03 04:10~04:45)

- **백엔드 E2E** `work/v42-approval-e2e.py` **44/44 PASS** — pending/rejected 계정의 테이블 SELECT(빈 배열)·INSERT(403), RPC 8종+submit_suggestion 차단, 승인 회원 정상, 익명 건의 유지, 시트 동기화 RPC anon/회원 차단, 승인 RPC 권한(일반 회원 403·본인/운영진 잠금 차단)·승인→즉시 조회 가능·거절→재차단·대기 복귀, 역할 변경 차단, `signup_request` 푸시 가드(중복·승인됨·비로그인·24시간 경과) 확인 후 임시 계정 5명 삭제.
- **Apps Script E2E** `work/v42-appsscript-e2e.py` **16/16 PASS** — pending/rejected 의 roster·tiers·scores·member_accounting_summary·bootstrap 이 `APPROVAL_PENDING`, `signup_register_member` 는 통과, 승인 회원 roster·승인 운영진 members_full 정상, 일반 회원 members_full FORBIDDEN, 승인 직후 roster 즉시 통과(캐시 없음), 임시 계정 삭제.
- **UI (390×844, 하니스 `qa/v42qa.html`)** — ① 신규 가입(기존 회원 명단 선택) → 승인 대기 화면(이름·아이디·상태·승인 상태 확인·로그아웃), 탭 없음, `#records` 해시로도 같은 화면 ② 운영진 클럽원 → 승인 대기 1건·배지 → [승인] → 대기 카드·배지 사라지고 계정 표에 승인 반영, 승인된 계정으로 다시 로그인하면 홈부터 정상 이용 ③ 다른 계정 [거절] → 그 계정 로그인 시 "가입이 승인되지 않았습니다" 화면 ④ 기록 탭 `클럽 순위`↔`모임별 기록` 전환, 통산/연도/전체 필터, 3게임 231→240 저장 후 카드·요약·순위 즉시 반영. 스크린샷 `browser/v42-pending-gate-390-*.png`, `v42-rejected-gate-390-*.png`.
- **운영 반영** — `https://higher-club.pages.dev` index md5 `e6b1741d…`(로컬과 동일), `/sw.js` `VERSION` `higher-v42-2026-12-03`. 운영에서 임시 운영진/대기 계정으로 클럽원 배지·승인 대기 카드·승인까지 재확인 후 두 계정 삭제(`profiles 3`).
- **정리** — QA 계정·모임·점수·참석 전부 삭제, 미리보기 `v42qa` 배포 삭제.
- **주의(이번 검증 중 있었던 일)** — 백엔드 E2E에서 `signup_request` 를 실제 호출해 **운영진 실제 기기 2대로 테스트 푸시가 한 번 발송**됐다(문구: QApen… 가짜 가입). 이후 검증은 발송 경로를 호출하지 않도록 바꾸고, UI 가입 테스트에서는 `send-highroll-push` fetch 를 스텁으로 막아 추가 발송이 없도록 했다(스텁 호출 1회·실발송 0).
- **남은 것** — 이미 등록된 계정의 승인 상태를 되돌리는 화면은 운영진 계정 표의 `승인/대기로/거절` 버튼뿐이다(정식 감사 로그는 없음). 운영진이 자기 계정을 잠그는 사고는 RPC 가 막는다.


## v41.1에 들어간 변경 (2026-12-03 04:10 KST) — 기록 탭 랭킹 카드·순위표 CSS·점수 연동·아바타

사용자 요청: ① 메인 `기록` 탭을 칠텐(7TEN) 랭킹 카드로 ② 모임 `전체` 순위표 필터 알약·아바타 찌그러짐 ③ `나의 기록`으로 넣은 1~4게임 점수가 G1~G4·전체에 안 보이는 문제 ④ `나의 기록` 버튼이 납작하게 눌린 문제 ⑤ 회원 뷰 `내 건의함` 탭 아이콘 없음 ⑥ 등록한 프로필 사진이 참석자·순위표에서 `이니셜`로만 보이는 문제.

1. **기록 탭 개편** — 상단 `통산기록` 알약 토글 + `2026년 ∨` 연도 + `전체 ∨`(전체/정기전·정기벙/벙개) 필터. 흰 랭킹 카드에 `에버`(선택 시 #D03052 채움)·`총핀`·`게임수`·`모임` 정렬 칩과 순번·원형 아바타·이름·에버(소수 1자리)·총핀·게임수·모임 열. 기존 모임별 기록/내 기록은 카드 아래 `모임별 기록 N` 토글로 접어 둔다.
2. **모임 `전체` 순위표** — 필터 알약 5개를 `flex-wrap:nowrap`+가로 스크롤로 한 줄 배치(글자 세로 꺾임 제거), `↻`는 46×46 정사각. 아바타는 `.mt-rank-row > span`으로 값 열에만 min-width를 주고 `aspect-ratio:1/1; flex:0 0 32px`로 고정(가로 타원 제거).
3. **정렬 실제 동작** — `총핀순`(총핀) / `에버향상`(이 모임을 뺀 기준에버 대비 오차) / `단게임`(최고 단일게임) / `레인별`(레인배치 번호로 묶고 첫 열에 `1L·2L` 표시)로 각각 다르게 정렬.
4. **점수 연동** — `mtGameInit`이 저장된 점수에 있는 게임 번호까지 G 탭을 만들고, `mtGameOne`은 세팅 표시가 없어도 점수가 있으면 세팅 안내 대신 개인순위/개인별을 보여 준다. `mtGameRows`는 참석 표시가 없어도 점수를 넣은 회원을 포함. `전체 수정`은 (게임번호:회원) 키로 G1~GN 값을 모아 한 번에 저장하고, `나의 기록`은 기록 탭과 같은 1~N게임 모달(`rcScoreOpen`)을 연다. 저장 직후 `mtRefreshScores`+`mtDetailRender`로 G탭·전체·기록 탭이 함께 갱신된다.
5. **버튼/레이아웃** — `기록 등록·수정`의 `나의 기록`을 `primary mt-me`(마젠타 알약)로. 게임 탭 줄은 좁은 화면 여백(14px)에 맞춰 `-14px/calc(100%+28px)`(전체 탭 잘림 제거), 하단 버튼은 G 목록을 먼저 만든 뒤 계산(처음 열 때 `참석 현황`으로 잘못 뜨던 문제).
6. **아바타** — `avaUrl(uid, name)`(user_id 우선·이름 보조·본인 프로필 항상) 도입, `loadMemberAvatars`가 `meeting_member_list`(id·name·avatar_url)와 `member_avatars`를 합쳐 `u:<uuid>`·이름 키로 저장, 로그인 직후·모임 상세·기록 탭에서 미리 로드. `applyMyAvatar`도 두 키를 즉시 갱신. 참석자·댓글·레인·팀·점수·순위표가 모두 `avaUrl`을 쓴다.
7. **내 건의함 아이콘** — `NAV_ICONS['my-suggest']`(말풍선+체크) 추가.
8. **`sw.js`** — `VERSION` `higher-v41.1-2026-12-03`.

### 검증 (2026-12-03 03:55~04:12)

- **UI(390×844, QA 하니스 `qa/v411qa.html`, 임시 계정 2명)** — 기록 탭: 통산기록/2026년/2025년/전체·벙개 필터, 에버·총핀·게임수·모임 칩, 모임별 기록 토글, 아바타(사진·이니셜) 확인. 모임 상세: 참석자 사진 표시, 게임 시작 → G1~G4, `점수 입력`(1G 265·2G 185·3G 285·4G 158) 저장 뒤 G1~G4·전체에 즉시 반영. `등록/수정` → `전체 수정`으로 G1~G4에 다른 회원 점수(300×4)를 한 번에 저장 → `G1·G2·G3·G4 기록을 저장했습니다 · 4건 반영`. `나의 기록`으로 1게임 265→250 수정 → G1 즉시 250. 전체 순위표: 총핀순(친구 1200 > 나 893) / 레인별(1L 나 → 2L 친구) 정렬이 서로 다르게 동작, 알약 한 줄·아바타 원형. 내 건의함 탭 아이콘 표시.
- **운영 반영** — `https://higher-club.pages.dev` index md5 `b5201155…`(로컬과 동일), `/sw.js` `VERSION` `higher-v41.1-2026-12-03`. 스크린샷 `browser/v411-final-records-*.png`, `v411-final-tabs3-*.png`, `v411-board-390-b-*.png`, `v411-editmodal-390-*.png`.
- **정리** — 임시 계정 2명·QA 모임 4건·점수 26건·참석·레인/아바타 파일 삭제(`profiles 3`, `scores 10`), 프리뷰 `v411qa` 별칭 배포 삭제. 운영진 `admin`·`wnsgod7079`·`lwh7079` 로그인 없음.
- **남은 것** — 같은 이름(`v411qa`)의 이전 프리뷰 배포 8개는 해시 주소로 남아 있다(별칭은 삭제됨).

## v41에 들어간 변경 (2026-12-03) — 모임 상세(칠텐)·참석자 변경·레인배치·게임/점수·목록 카드·탭

사용자 요청(칠텐 캡처 15장): ① 모임 만들기/수정 `참석인원`을 `무제한·1명~99명`으로 ② 모임 목록 카드·필터(연도·전체/정모/벙개/투표)를 칠텐처럼 ③ 모임 상세 풀스크린(참석/불참 2열·참석자 변경·참불요청 알림·좋아요·댓글·공유) ④ 레인배치(시드별/에버별/직접) ⑤ 게임/팀 세팅과 점수 입력·순위표 ⑥ 탭 이름 `홈`·`클럽원` 정리.

1. **참석인원** — `MT_CAPS`를 1~99로 바꾸고 `#mtCap`을 `참석인원`(비활성 머리글) · `무제한`(value 0 → DB null) · `1명`~`99명`으로. 저장은 `capacity IS NULL` = 무제한.
2. **모임 목록** — 연도 알약 + `전체`(파랑)/`정모`/`벙개`/`투표` 알약. 카드 = 왼쪽 컬러 날짜 패널(정모 연핑크+사람 아이콘·벙개 연민트+번개), 큰 날짜·요일 알약, 제목·🕒일시·📍장소, 우측 `참불`/`참석`/`불참`/`종료` 배지, 미응답 빨간 점. 카드를 누르면 상세.
3. **모임 상세** — z130 풀스크린(`#mtDetailHost`), 뒤로가기(popstate)·공유(Web Share/링크 복사)·⋮(수정/삭제). 시계·핀 줄과 ▼ 정보 펼치기(회비·게임·정원·상세 안내). 회색 영역에 `참석 N명`/`불참 N명` 2열(순번·아바타·이름·응답시각) + 파란 `참석`·검정 `불참`, 주최자·운영진에게 `참석자 변경`(회원별 참석/불참/미응답)과 `참불요청 알림(N회)`. 좋아요·댓글 수·공유, 댓글 목록(사진 1장 첨부), 하단 댓글 입력바.
4. **레인배치** — `사용레인 N개` 1~50 그리드, 도움말, `시드별/에버별/직접` 배치. 결과 화면은 레인별 카드(레인-순번·기준에버·아바타·이름), 빈 레인 삭제 안내, `N레인 선수 추가`(참석자/불참자/게스트 칩), `레인변경`(1~50 모달), `배치 완료` → `club_meetings.lanes`(JSONB) 저장. 레인 요약은 상세에 표시.
5. **게임/점수** — 상세 `게임시작` → `전체·G1·G2·G3·+` 탭. 미세팅 게임은 `게임 세팅을 해주세요!` 안내, 세팅은 팀(개인전/2~8팀)·팀핸디·선수핸디. 점수 입력은 풀스크린(올커버/퍼펙트 토글, `핸디 미포함 점수를 입력해주세요!`, 팀별 카드, 하단 저장). 저장 후 탭은 `개인순위`(1위 메달 카드)+`개인별` 목록, 하단 `등록/수정`(전체 수정/나의 기록). `전체` 탭은 `총핀순·에버향상·단게임·레인별`과 컬럼 `게임수·총핀·핀차·에버·G1..·기준에버·오차·하이로우·단게임` 가로 스크롤 표.
6. **탭** — `HighRoll` → `홈`(첫 화면), `회원관리` → `클럽원`. 운영진 `홈·모임·기록·클럽원·건의함·익명 건의`, 회원 `홈·모임·기록·내 건의함·익명 건의`.
7. **DB** — `db/schema_v14_meeting_detail.sql`: `club_meeting_likes`, `club_meeting_comments`(+표시이름 트리거·updated_at), `club_meetings.lanes·remind_count·remind_sent_at·game_setup`, RPC `meeting_set_rsvp_admin`·`meeting_clear_rsvp_admin`·`meeting_member_list`·`meeting_set_score_admin`·`meeting_clear_score_admin`.
8. **푸시** — `send-highroll-push` v13 에 `meeting_remind`(주최자·운영진, 미응답자에게만) 추가.
9. **`sw.js`** — `VERSION` `higher-v41-2026-12-03`.

### 검증 (2026-12-03 03:30~03:41)

- **백엔드 E2E** `work/v41-meeting-detail-e2e.py` **30/30 PASS** — 좋아요 위조 차단, 남의 댓글 삭제 차단, 참석자 변경 RPC(일반 회원 403·주최자/운영진 200), 미응답 복귀, 잘못된 상태 400, 회원 목록 RPC, 레인/게임 세팅 저장 권한, 대신 점수 입력(403/범위 400), anon 차단, 알림 함수 401/400/403.
- **UI(390×844, 임시 계정 3명)** — 목록·상세·참석자 변경(2명 반영)·레인 선택/에버별 배치/저장·게임 시작·3팀 세팅·핸디·점수 168/150 저장·개인순위·전체 순위표까지 실제 앱에서 확인. 스크린샷 `browser/v41-list-390-*.png`, `v41-detail-390-*.png`, `v41-lane-select-390-*.png`, `v41-game-rank-390-*.png`, `v41-board-390-*.png`.
- **운영 반영** — `https://higher-club.pages.dev` index md5 `c654ed2c…`(로컬과 동일), `/sw.js` `VERSION` `higher-v41-2026-12-03`, GitHub `2307207`.
- **정리** — 임시 계정 3명·QA 모임 2건·좋아요·댓글·점수·레인/게임 세팅 삭제(`profiles 3`), 미리보기 `v41qa` 배포 삭제. 운영진 `admin`·`wnsgod7079`·`lwh7079` 로그인 없음.
- **남은 것** — 사용자가 추가로 보낸 `IMG_8083~8088`(정모 레인별 기록 표·메인 기록 탭 개편)과 게임 올커버/퍼펙트의 실제 점수 규칙은 이번 배포에 넣지 못했다(토글·상태 저장만). `전체` 탭 `레인별` 정렬은 총핀순과 동일하게 보인다.


| 항목 | 값 |
| --- | --- |
| Cloudflare 계정 | ckstn1234@gmail.com (account id `cc950e218fd9f56b4a3563969bddcad5`) |
| 프로젝트 | `higher-club` |
| 운영 주소 | https://higher-club.pages.dev |
| 현재 배포 | v42.4 index + 개인정보처리방침 v2.1 (Production 2026-12-03 18:39 KST, index 691,558 bytes md5 `eb8e826b…`, privacy 20,595 bytes) |
| 배포 확인용 주소 | https://87d1d588.higher-club.pages.dev (v42.4 Production; v42.3은 7ebc2139; v42.2는 81b9732e; v40은 3c4c63ee; v39는 `2fa1c639`; v38은 `fed3585b`·`c832e5e8`, v37은 `f4cf1f25`; v36은 `c7736e09`·`c2c3f839`·`993bb306`; v35는 `af07d2fa`·`1425dcf5`; v34는 `fc5ed0b7`; v33은 `c55eec40`; 자동 정리만 있던 23:43 배포는 `23509296`; v32는 `8decb32f`, v31은 `709f5c78`, v30은 `d80208d9`, v29는 `ce10d105`, v28은 `c4d2b210`, v27은 `2b41735c`, v26은 `40516b9e`, v25는 `09632d0f`, v24는 `f6d3984b`) |
| 캐시 버전 | `higher-v42.4-2026-12-03` |
| 업로드한 파일 | index.html, sw.js, manifest.json, logo.png, logo-mark.png, icon-192.png, icon-512.png, apple-touch-icon.png, README.md, privacy.html (10개) |
| 소스 | `work/higher-suggestion-box-live/`, `work/higher-pages-v42.4.zip` (QA는 `work/higher-pages-v42.4-qa.zip` + 하니스 `qa/v424qa.html`) |
| 검증 | `/` 가 로컬과 같은 바이트(index md5 `eb8e826b…`), `/sw.js` `VERSION` `higher-v42.4-2026-12-03`, `/privacy` 200·20,595 bytes, 활성 배포 `87d1d588` |

## v40에 들어간 변경 (2026-12-03 03:07 KST) — 모임·기록 칠텐(7TEN) UI · 하단 뒤로가기

사용자 요청: “모임/기록 탭을 실제 칠텐 앱이랑 똑같이(빈 화면·플로팅 버튼·풀스크린 만들기 페이지·화이트+마젠타 밑줄 탭) 개편해줘”, 이어 “웹앱 화면 하단 뒤로가기 버튼 누르면 앱이 나가는데” 고쳐 달라.

1. **모임·기록 공통 톤** — 두 탭 배경 `#F5F6F8`, 상단 서브필터는 **화이트 바 + 하단 진한 마젠타 `#D03052` 밑줄** 탭(모임 `전체·정모·벙개·투표`, 기록 `전체·정기전·정기벙·벙개`). 빈 화면은 칠텐의 **710 캘린더 아이콘**(모임은 아이콘만, 기록은 138px 흰 원 안)과 `현재 등록된 모임 일정이 없습니다 / 새로운 모임을 등록해주세요!`, `등록된 기록이 없습니다.` 문구.
2. **하단 플로팅** — `정모 만들기`(`#D03052`)·`벙개`(`#52B28A`) 알약, 원형 `↑`, 운영진 전용 `투표`(흰 바탕·마젠타 테두리)를 화면 하단 중앙에 배치. 360px에서도 한 줄에 들어간다.
3. **정모·벙개 만들기/수정 = 풀스크린 페이지** — `position:fixed` 흰 페이지(z 130)로 헤더·하단탭까지 덮는다. 좌상단 `←`, `정모`(핑크 테두리)/`벙개`(민트 채움) 배지, 우측 `최근 정보 불러오기`, 1px `#E8E9EB` 밑줄 입력칸(placeholder만), 장소 돋보기, 하단 고정 풀폭 **네이비 `#1B3A9B` 테두리 버튼**. 2단계는 `게임 ∨`·`참석인원 ∨` 반폭 드롭다운, `상세 안내 (선택)`, 참불 푸시 토글. 날짜·시간은 값이 없을 때 `년/월/일`·`시간` 자리표시를 겹쳐 보여 주고, 값이 있으면 숨긴다(네이티브 피커 아이콘은 투명 처리).
4. **기록 탭** — 흰 카드 요약 배너(내 기록 4 · 클럽 기록 4, 헤어라인 구분선) + 모임별 기록 카드(흰 배경·얇은 구분선) + 밑줄형 점수 입력 모달. `정기전·정기벙` 표기 유지, 배지 한 줄 고정.
5. **뒤로가기(v40 추가)** — `history.pushState`로 탭 이동·모달·댓글 시트·칠텐 풀스크린 폼을 쌓고 `popstate`에서 위에 열린 것부터 닫는다(정모 2단계는 1단계로). 이전 탭이 있으면 그 탭으로 돌아가고, 첫 화면에서는 `한 번 더 누르면 앱이 종료됩니다` 토스트 뒤 2초 안에 다시 누르면 `history.back()`으로 나간다. 뒤로가기로 바뀐 해시는 `hashchange` 탭 이동으로 재해석하지 않도록 700ms 무시. 스토리·사진 뷰어가 스스로 `history.back()` 할 때는 `tSkipBackPop`으로 popstate 1회를 건너뛴다.
6. **유지** — 투표 탭 분리·사진 투표(운영진 생성/마감/삭제, 미투표 알림)·HEIC 업로드, 볼링장 1,025곳 검색(아리테 1순위·노리마루 2순위), 게임 수 `미정`, HighRoll·익명 건의·회원관리·생일·헤더는 그대로.
7. **`sw.js`** — `VERSION` `higher-v40-2026-12-03`.

### 검증 (2026-12-03 02:55~03:10, 미리보기 `v40qa` + 임시 계정 2명)

- **화면(390×844·360×760, `qa/v40qa.html` iframe)** — 모임 목록, 정모 1단계, 정모 2단계, 벙개, 기록, 빈 화면(벙개 필터) 확인. 360에서 플로팅 4개가 한 줄, 가로 넘침 없음.
- **뒤로가기** — 정모 2단계에서 뒤로 → 1단계 유지, 다시 뒤로 → 폼 닫힘, 다시 뒤로 → 이전 탭, 첫 화면에서 뒤로 → `한 번 더 누르면 앱이 종료됩니다` 토스트 유지. 볼링장 검색 모달·점수 입력 모달·모임 수정 폼도 뒤로가기로 닫힘. 운영(`higher-club.pages.dev`)에서도 같은 순서 확인.
- **기능 유지** — 투표 탭(운영진), `미정 (추후 결정)` 옵션, 볼링장 검색 목록, 참불/수정/삭제, 기록 요약·점수 모달 동작.
- **운영 반영** — `/` 로컬과 같은 바이트(index md5 `dd62cbbf493a6a6a4826674b60acc843`, sw md5 `777b4c39…`), `VERSION` `higher-v40-2026-12-03`, 활성 배포 `3c4c63ee`.
- **스크린샷** — `browser/v40-meetings-390.png`, `v40-form1-390.png`, `v40-form2-390.png`, `v40-form-flash-390.png`, `v40-records-390.png`, `v40-empty-390.png`, `v40-meetings-360.png`.
- **정리** — 임시 계정 2명(`v40ui…`)과 `v40qa` 미리보기 배포 삭제, 운영진 계정(`admin`·`wnsgod7079`·`lwh7079`)은 로그인하지 않았다.

## v39에 들어간 변경 (2026-12-02 22:31) — 인스타식 댓글 바텀시트 · 아이디 찾기/비밀번호 재설정 · 볼링장 검색

사용자 요청: “HighRoll 댓글을 인스타그램처럼(피드엔 최신 1~2개만, 말풍선·`댓글 N개 모두 보기`를 누르면 바텀시트)”, “무료 아이디 찾기·비밀번호 재설정”, “모임 장소에서 전국 볼링장을 앱 안에서 검색”. 추가 지적: “회원관리에서 아래쪽 회원의 `수정`을 누르면 폼이 위에 열리는데 화면이 따라 올라가지 않는다”.

1. **HighRoll 댓글 바텀시트 (`#highroll`)** — 피드 카드는 좋아요·말풍선 바와 **최신 댓글 2개**(`<b>이름</b> 내용`, 한 줄 말줄임)만 남기고, 2개를 넘으면 `댓글 N개 모두 보기`를 붙였다. 말풍선/`모두 보기`/미리보기 줄을 누르면 인스타그램처럼 시트가 아래에서 올라온다(모바일 바텀시트, 641px 이상은 가운데 모달). 시트 = 헤더(`댓글`·×) + 원글 요약(아바타·이름·캡션) + 스크롤 목록(아바타·이름·시간·본문·`@` 하이라이트·본인/운영진 ×) + 하단 고정 입력바(내 아바타·`댓글 달기… (@로 회원 태그)`·`게시`). 댓글이 없으면 “첫 댓글을 남겨보세요!”, `@`를 직접 치면 회원 자동완성 칩(별도 `@` 버튼 없음), 등록 즉시 목록 맨 아래로 스크롤하고 카드의 댓글 수·미리보기도 함께 갱신한다. 댓글이 다른 기기에서 달려도 시트 목록이 따라 갱신된다.
2. **아이디 찾기 / 비밀번호 재설정 (`#login`)** — 로그인 카드의 `회원가입` 스위치 아래에 `아이디 찾기 · 비밀번호 재설정` 링크. 아이디 찾기는 이름 + (생년월일 또는 전화번호)로 `find_login_id`를 부르고, 찾은 아이디를 크게 보여 준 뒤 `로그인에 채우기`로 아이디 칸을 채운다. 비밀번호 재설정은 ① 아이디·이름·생년월일(+ 저장된 전화번호) 본인 확인 → ② 새 비밀번호·확인 2단계이며 `reset_password_with_identity`로 즉시 바꾼다. 생년월일은 숫자만 치면 `1995-07-21`로 자동 정리되는 입력칸이다(모바일 숫자 키패드). 실패는 어느 항목이 틀렸는지 알려 주지 않고, 10분에 5회 제한·8자 이상 규칙을 그대로 안내한다.
3. **회원관리 비밀번호 초기화 (`#admin-members`)** — 계정 목록의 각 회원(본인 제외)에 `비밀번호 초기화` 버튼. 새 비밀번호를 정하면 `admin_reset_password`로 바꾸고, 방금 정한 비밀번호를 큰 글씨로 한 번 보여 준다(닫으면 다시 볼 수 없음).
4. **회원 수정 폼 자동 스크롤** — 목록 아래쪽 회원의 `수정`을 눌러도 폼이 화면에 바로 보이도록 `scrollIntoView({block:'start'})`(헤더 높이만큼 여백) + 1.15초 파란 테두리 강조. 손으로 올릴 필요가 없다.
5. **전국 볼링장 검색 (`#meetings`)** — 모임 만들기 장소칸의 돋보기(지도 새 창)를 **앱 안 볼링장 검색 모달**로 바꿨다. `public.bowling_alleys`(1,025곳, 볼링장 DB 작업에서 적재)에서 250ms 디바운스로 `name`·`dong`·`sigungu`를 `ilike` 검색하고, 지역·주소를 함께 보여 주며 클럽 추천(아리테 볼링장·뉴스타볼링장)은 `추천` 배지로 먼저 나온다. 고르면 장소칸이 상호명으로 채워지고 모달이 닫힌다. 목록을 못 불러와도 “장소는 직접 입력해도 됩니다”로 안내만 한다.
6. **가입 시 전화번호** — 신규 가입은 물론 명단에서 고르는 기존 회원 가입에도 `전화번호(선택)` 칸을 두어 `set_my_phone`으로 저장한다(아이디 찾기·비밀번호 재설정의 본인 확인에 쓰임).
7. **DB** — `db/schema_v13_recovery.sql`(네이티브 앱 계약과 동일): `profiles.phone`, `find_login_id`·`reset_password_with_identity`·`admin_reset_password`·`set_my_phone`·`admin_set_phone`, `auth_recovery_attempts`. `bowling_alleys`는 RLS `authenticated` SELECT.
8. **`sw.js`** — `VERSION` `higher-v39-2026-12-02`.

### 검증 (2026-12-02 22:12~22:32, 미리보기 `v39qa` + 임시 계정 2명 · 끝나고 삭제)

- **댓글 시트(390 실제 UI)** — QA 글로 시트 열기 → “첫 댓글을 남겨보세요!” → 댓글 1개 등록(목록·카드 `댓글 1`·미리보기 즉시 반영) → 2개(미리보기 2줄, `모두 보기` 없음) → 3개(`댓글 3개 모두 보기` + 최신 2줄) → 4개. `게시` 연속 2회(등록 뒤 버튼이 다시 살아남 — 처음엔 비활성으로 남던 버그를 QA에서 잡아 고쳤다). `@` 입력 → 회원 칩 → 칩 선택 시 `@이준행` 삽입(실제 발송 알림을 피해 그 댓글은 지우고 일반 댓글로 시험). 본인 댓글 `×` 삭제 확인창 → 목록·카드 수 즉시 갱신. 시트 닫기(×·바깥 터치·Esc), 다른 탭으로 이동 시 자동 닫힘.
- **레이아웃** — 390·360은 바텀시트, 768은 가운데 모달. 세 폭 모두 가로 넘침 없고 하단 입력바·`게시`가 화면 안에 들어온다.
- **아이디 찾기** — 이름+전화번호(`010-3919-0022`)로 `v39uibfd2b` 찾기 성공 → `로그인에 채우기`로 아이디 칸 자동 입력·비밀번호 포커스. 없는 정보는 “일치하는 계정을 찾지 못했습니다”.
- **비밀번호 재설정** — 2단계로 새 비밀번호(`V39New!2026`) 설정 → 성공 화면 → 그 비밀번호로 실제 로그인까지 확인. 다른 비밀번호 확인·8자 미만은 화면에서 막힌다. 본인 확인이 틀리면 1단계로 돌아가 안내.
- **운영진 비밀번호 초기화** — `admin_reset_password`로 `V39Admin!77` 설정 → 기존 비밀번호 로그인 400(`invalid_credentials`), 새 비밀번호 200 확인. 화면에도 새 비밀번호가 한 번 표시된다.
- **회원 수정 폼** — 목록 맨 아래(김민지) `수정` → 폼으로 자동 스크롤·강조(스크린샷 `browser/v39-member-edit-scroll-390-2026-12-02-222347.png`).
- **볼링장 검색** — `시흥` 검색 결과(주소 포함), `뉴스타` 3건, 추천 우선 정렬. 운영에서 `뉴스타볼링장` 선택 → 장소칸 `뉴스타볼링장` + 토스트 `경기도 시흥시 정왕대로 64 메가쇼핑몰 501~503호`.
- **운영 반영** — `https://higher-club.pages.dev` 활성 배포 `https://2fa1c639.higher-club.pages.dev`, `/sw.js` `VERSION` `higher-v39-2026-12-02`, 운영 HTML에 `hrOpenComments`·`rcDateMask`·`mtAlleyOpen`·`adminPwReset`·`memberFormFocus` 존재.
- **정리** — 임시 계정 2명·QA 글 1건·댓글 4건·본인 확인 시도 기록 삭제 → `profiles 3 · auth.users 3 · highroll_posts 2 · highroll_comments 2 · suggestions 1` 원상 복구. 미리보기 `v39qa` 배포 3개 삭제 → `v39qa.higher-club.pages.dev` **404**. 운영진 `admin`·`wnsgod7079`·`lwh7079` 계정은 로그인하지 않았다.
- **스크린샷** — `browser/v39-comments-sheet-390.png`(댓글 시트), `browser/v39-find-id-390.png`(아이디 찾기), `browser/v39-alley-search-390.png`(볼링장 검색), `browser/v39-comments-sheet-empty-390.png`, `browser/v39-comments-sheet-360.png`, `browser/v39-comments-sheet-768.png`, `browser/v39-member-edit-scroll-390.png`.
- **알아 둘 것** — ①`profiles.phone`은 이제 가입 때만 채워지므로, 예전에 가입한 회원이 전화번호를 넣지 않았으면 아이디 찾기는 생년월일로만 된다(운영진 `admin_set_phone` API는 있으나 웹앱 화면에는 아직 없다). ②생년월일 입력이 `type="date"`가 아니라 숫자 자동 정리 텍스트인 이유: 원격 QA에서 네이티브 날짜 피커 입력이 불안정했고, 숫자 키패드가 더 빨라서다. ③볼링장 검색은 로그인 회원만(테이블 RLS `authenticated`).

## v38에 들어간 변경 (2026-12-02 22:02) — 모임 탭 사진 투표(운영진 전용 생성)

사용자 요청: "HIGHER 웹앱 모임 탭 사진 투표(Poll) 기능 추가" + 추가 지시 "**투표 만들기 권한을 운영진 전용으로 제한**(버튼·모달·DB RLS), 참여·결과 확인은 전원, 마감/삭제도 운영진 전용".

1. **모임 탭 (`#meetings`)** — 상단 세그먼트를 `전체 · 정모 · 벙개 · 투표` 4개로 늘리고, 플로팅 버튼에 보라색 **`투표`**를 추가했다. `투표` 버튼과 만들기 모달은 `role='admin'`에게만 그려진다(회원 화면에는 없음). `전체`는 진행 중인 투표 → 마감된 투표 → 다가오는 정모·벙개 → 지난 모임 순으로 보여 준다.
2. **투표 만들기 모달** — 제목(80자), 설명(선택, 1000자), 마감 일시(선택·비우면 상시, KST +09:00으로 저장), `복수 선택 허용`·`익명 투표`·`클럽원에게 푸시 발송` 토글, 항목 2~10개. 항목마다 텍스트와 사진 1장을 붙일 수 있고, 사진은 기존 `hrPrepImage`(1600px JPEG) → Supabase Storage `highroll-images/<uid>/poll-…` 업로드, 선택 즉시 썸네일 미리보기·변경·빼기가 된다. 사진만 있는 항목도 허용한다.
3. **카카오톡 스타일 카드** — 진행중/마감·익명·복수선택 배지, 작성자(서버가 `profiles`에서 확정), 마감 일시, 참여 인원. 사진 항목은 56px 정사각 썸네일(누르면 크게 보기). 투표 전 라디오/체크박스 선택 후 `투표하기`, 투표 후 **득표율 막대·득표수(표/%)·내 선택 강조**와 `다시 투표하기`(이전 표는 서버가 정리). 익명이 아닌 투표는 득표수를 눌러 **투표한 회원 명단**(항목별 이름 칩)을 보고, 익명 투표는 toast로 안내하고 명단을 주지 않는다. 운영진은 `마감하기`·`삭제`.
4. **푸시** — `send-highroll-push` **v1.4.0**(배포 버전 11)에 `poll_created` kind 추가. JWT 확인 → `club_polls.created_by` 본인 확인 → `push_sent_at` 조건부 PATCH로 1회 클레임 → 본인 제외 전원에게 웹 푸시 + FCM. 문구 `HIGHER · 투표` / `[투표] {제목} 투표가 등록되었어요!`, 누르면 `#meetings`(PWA `sw.js` 기본 이동에도 `poll_created` 추가).
5. **DB** — `db/schema_v12_polls.sql`: `club_polls`·`club_poll_options`·`club_poll_votes` + `poll_option_stats()`·`poll_voters()`. RLS: 투표/항목 INSERT·UPDATE·DELETE는 `public.is_admin()`만, `anon` 전면 차단, 투표 기록 SELECT는 **내 행만**(익명 보장), 득표수는 SECURITY DEFINER 함수가 숫자만 돌려주고 명단은 익명이 아닐 때만. 단일 선택이면 트리거가 같은 사람의 이전 표를 지우고, 마감(시각 포함) 후 INSERT는 `마감된 투표입니다.`(22023)로 거부. 작성자 이름·투표자 표시 이름은 서버 트리거가 `profiles`에서 찍는다.
6. **`sw.js`** — `VERSION` `higher-v38-2026-12-02`.

### 검증 (2026-12-02 21:40~22:05, 미리보기 `v38qa` + 임시 계정 2명 · 끝나고 삭제)

- **백엔드 E2E** `work/v38-polls-e2e.py` **48/48 PASS** — anon 차단, 일반 회원 투표/항목 생성 차단(RLS 403), 운영진 생성·작성자명 서버 확정, 단일 선택 재투표 시 한 행만, 내 행만 조회(운영진도 남의 행 불가), 일반 투표 명단 공개·익명 명단 비공개(운영진 포함), 복수 선택 2행 유지·내 표 삭제, 다른 투표 항목 거부, 회원 마감/수정/삭제/항목 삭제 불가, 마감 후·마감 시각 경과 후 투표 거부, 삭제 cascade, `push_sent_at` 1회 클레임.
- **푸시(발송 없이 검증)** — 토큰 없음 401, 잘못된 id 400, 없는 투표 404, 남의 투표 403 `not_poll_author`, `push_sent_at` 선점 시 200 `skipped: duplicate` 2회. 실제 발송은 클럽원 알림이 가므로 하지 않았다(같은 `sendOne`·FCM 경로는 11-29 테스트 37/37로 검증됨).
- **UI E2E(390)** — 운영진 로그인 → 모임 탭 `투표` FAB → 제목·설명·마감(2026-12-05, 시간 미입력→23:59)·항목 3개(사진 3장 업로드, 3번은 사진만) → 카드에서 썸네일·`0명 참여` 확인. 회원 로그인 → **투표 FAB 없음** 확인 → `아리테 근처 고기집` 투표 → `1표 100% · 내 선택` 막대 → 득표수 눌러 명단(`QA투표회원`) → `다시 투표하기`로 `시흥 브런치 카페`로 변경(이전 항목 0표) → 익명·복수 선택·상시 투표 생성 후 두 항목 선택(각 1표, `내 선택 2개`) → 익명 득표수 누르면 명단 대신 안내 toast → 운영진 `마감하기` → `마감된 투표입니다`·재투표 버튼 사라짐 → `삭제` 2건.
- **레이아웃** — 390·360·768 모두 가로 넘침 없음, 360에서 필터 4칸·플로팅 버튼 3개+위로가 한 줄, 768은 카드 폭·막대가 자연스럽게 늘어난다.
- **운영 반영** — 배포본 `/` sha256 `ff5c8fc2…`, `/sw.js` `69190ca8…` 로컬과 동일, `VERSION` `higher-v38-2026-12-02`, 운영 HTML에 `plCardHTML`·`투표 만들기`·`poll_created` 존재. 활성 배포 `https://fed3585b.higher-club.pages.dev`. GitHub `66da5ac`.
- **정리** — 미리보기 `v38qa` 배포 3개 삭제(`v38qa.higher-club.pages.dev` **404**). 임시 계정 2개·투표 2건·사진 3장 삭제 → `profiles 3 · auth.users 3 · club_polls 0 · club_poll_options 0 · club_poll_votes 0 · highroll_posts 2 · suggestions 1 · push_subscriptions 2 · push_devices 0` 원상 복구(작업 중 실제 회원이 만든 정모 `오늘 나와` 1건은 그대로 두었다). 운영진 `admin`·`wnsgod7079`·`lwh7079` 계정은 로그인하지 않았다.
- **스크린샷** — `browser/v38-poll-create-390.png`, `browser/v38-poll-card-390.png`, `browser/v38-poll-result-390.png`, `browser/v38-poll-voters-390.png`, `browser/v38-poll-360.png`, `browser/v38-poll-768.png`, `browser/v38-poll-create-empty-390.png`, `browser/v38-poll-create-filled-390.png`.
- **알아 둘 것** — ①실제 투표 푸시는 클럽원 알림이 가므로 보내지 않았다(첫 실제 투표 등록 때 확인 필요). ②투표 삭제 시 Storage 사진은 지우지 않는다(DB 행만 cascade) — 필요하면 후속으로 정리. ③득표수는 모임 탭을 열거나 앱으로 돌아올 때 갱신된다(20초 자동 갱신은 화면이 주기적으로 다시 그려지는 문제로 넣지 않았다).


## v37에 들어간 변경 (2026-12-02 21:26) — 모임(정모·벙개)·참불·기록 + 생일 축하 + 3개월 미참석

사용자 요청(칠텐 캡처 5장): "모임 / 기록 탭", "다 때려 넣어" / 추가: "가입 회원 생일 축하 폭죽", "운영진 회원관리에 3개월 미참석", "익명 건의 구분에 앱 기능 추가".

1. **모임 탭** — `정모 만들기`(2단계)·`벙개`(1단계) 플로팅 버튼, 빈 상태 문구, `정모의/벙개의 최근 정보 불러오기`, `오늘/내일/다음 토요일` 빠른 날짜, 장소 추천(아리테 볼링장)+지도 검색, 회비·게임·정원·상세 안내, `클럽원에게 참불 푸시를 발송합니다` 토글. 카드에서 **참석/불참 원터치 투표**(변경·취소), 정원 게이지·참석자 이름·불참 수, 종료 모임은 `기록 보기`, 주최자·운영진은 수정/삭제.
2. **참불 푸시** — Edge Function `send-highroll-push` **v1.3.0**(배포 버전 10). `meeting_invite` kind: JWT 확인 → `club_meetings.created_by` 본인 확인 → `push_sent_at` 조건부 PATCH로 1회 클레임 → 본인 제외 전원에게 웹 푸시 + FCM. 문구 `HIGHER · 정모 참불` / `12/13 19:00 · 아리테 볼링장`, 누르면 `#meetings`.
3. **기록 탭** — 모임별 1~10게임 점수 입력·수정·삭제(빈칸=그 게임 삭제, 0~300), `+ 게임 추가`, 개인(참여 모임·게임·평균·최고)과 클럽(기록·평균·최고·참여 회원), 모임별 순위 접기/펼치기, 빈 상태 문구.
4. **생일 축하** — `profiles.birthday`와 `set_my_birthday`·`admin_set_birthday`·`today_birthdays` RPC. 가입 화면·내 계정·운영진 계정 목록에서 입력/수정, `명단 생년월일로 생일 채우기`(확인창에 대상·날짜 표시). 오늘(KST) 생일이면 로그인 회원 전원에게 폭죽 오버레이 `🎉 OOO 회원님 생일 축하합니다!`, 닫으면 `localStorage`로 당일 재노출 방지, 헤더 🎂 버튼으로 다시 보기.
5. **3개월 미참석** — `meeting_rsvps`(참석)와 `meeting_scores`(점수)로 회원별 마지막 참석일 계산(오늘 이후 모임의 참석 표시는 제외). 활성 회원이 90일 넘게 참석이 없거나 기록이 없으면 `3개월 미참석` 배지 + `마지막 모임 참석 …`/`모임 참석 기록 없음`, 상단 `N 3개월 미참석만 보기` 필터.
6. **익명 건의** — 구분 `📱 앱 기능 추가` 추가(5개, 마지막 홀수 칩은 한 줄 전체). DB CHECK·`submit_suggestion`·푸시 요약 라벨(`앱`) 반영.
7. **DB** — `db/schema_v10_meetings.sql`(club_meetings·meeting_rsvps·meeting_scores, RLS·트리거·표시이름 서버 확정), `db/schema_v11_birthday.sql`(birthday·RPC 3종·admin_list_accounts). `sheet_sync_push`는 시트가 아직 모르는 `앱 기능 추가`를 `기타`로 돌려보내도 카테고리를 보존하도록 보완.
8. **`sw.js`** — `VERSION` `higher-v37-2026-12-02`, `meeting_invite` 기본 이동 `./#meetings`.

### 검증 (2026-12-02 20:50~21:30, 미리보기 `v37qa` + 임시 계정 2명 · 끝나고 삭제)

- **백엔드 E2E** `work/v37-meetings-e2e.py` **34/34 PASS** — anon 차단, 정모/벙개 생성(주최자·표시 이름 서버 확정), 참석↔불참 한 행 갱신, 남의 이름 참불·점수 차단, 점수 upsert/범위(0~300)/삭제 권한, 만든 사람·운영진만 수정/삭제, 모임 삭제 시 참불·점수 cascade.
- **UI E2E(390)** — 실제 앱에서 정모(다음 토요일·회비·정원 20·상세 안내)와 벙개(내일·주최자 자동)를 만들어 등록, `참석 → 불참 → 참석` 토글, 수정(3게임으로 변경·저장), 기록 탭에서 4게임 점수(168/182/155/201) 입력·수정(4게임 삭제 → 평균 168.3).
- **레이아웃** — 390·360·768 모두 문서 가로 넘침 0px. 하단 탭 5개(회원)·6개(운영진)가 360px에서도 한 줄, `회원`·`익명건의`·`건의함` 짧은 이름 사용. 768은 상단 세그먼트 내비 + 표.
- **참불 푸시(발송 없이 검증)** — 토큰 없음 401, 잘못된 id 400, 없는 모임 404, 남의 모임 403 `not_meeting_author`, `push_sent_at` 선점 시 200 `skipped: duplicate`. 실제 발송은 클럽원에게 알림이 가므로 하지 않았다(같은 `sendOne`·FCM 경로는 11-29 테스트 37/37로 검증됨).
- **생일** — 임시 회원 생일을 오늘로 저장 → 로그인 후 폭죽 오버레이·이름 표시, 닫은 뒤 새로고침해도 다시 뜨지 않고 헤더 🎂 버튼으로 재표시, 로그아웃 시 배지 제거. RPC: 본인 저장·미래 날짜 거부(`BAD_BIRTHDAY`)·회원의 `admin_set_birthday` `FORBIDDEN`·anon 401·`today_birthdays` 이름만 반환 확인.
- **3개월 미참석** — 지난 모임(11/15 참석)과 8/1 모임 참석 계정으로 `17일 전 → 배지 없음`, `123일 전 → 배지`, 기록 없는 회원 → `모임 참석 기록 없음` 확인. 운영진 화면 390·768에서 배지·필터·`계정 미연결` 구분 표시.
- **익명 건의** — 구분 5개(앱 기능 추가 포함) 렌더, 390에서 마지막 칩이 한 줄 전체. DB CHECK에 `앱 기능 추가` 허용(insert 성공·rollback), `submit_suggestion` 정의 갱신(실제 제출은 텔레그램이 가므로 하지 않음).
- **운영 반영** — 위 표의 해시가 로컬과 동일, `VERSION` `higher-v37-2026-12-02`, GitHub `3d07600` 푸시. 활성 배포 `https://f4cf1f25.higher-club.pages.dev`.
- **정리** — 미리보기 `v37qa` 별칭 배포 삭제(`v37qa.higher-club.pages.dev` **404**). 해시 전용 예전 v37qa 배포 5개는 대시보드에 남아 있다. 임시 계정 2개·QA 모임 4건·참불 4건·점수 5건 삭제 → `profiles 3 · auth.users 3 · club_meetings 0 · meeting_rsvps 0 · meeting_scores 0 · highroll_posts 2 · suggestions 1 · push_subscriptions 2 · push_devices 0` 원상 복구. 운영진 `admin`·`wnsgod7079`·`lwh7079` 계정은 로그인하지 않았다.
- **스크린샷** — `browser/v37-meetings-390.png`, `browser/v37-records-390.png`, `browser/v37-meetings-empty-390.png`, `browser/v37-정모-1단계-390.png`, `browser/v37-정모-2단계-390.png`, `browser/v37-birthday-overlay-390.png`, `browser/v37-admin-members-miss-390.png`, `browser/v37-admin-members-768.png`, `browser/v37-nav-360.png`, `browser/v37-suggest-cats-390.png`.
- **알아 둘 것** — ①실제 참불 푸시는 클럽원 알림이 가므로 발송하지 않았다(첫 실제 정모 등록 때 확인 필요). ②시트 동기화 스크립트(`apps-script-sheet-sync/Code.gs`)에 `앱 기능 추가` 매핑을 넣었지만 **배포는 하지 않았다**(배포 수단 없음) — DB `sheet_sync_push`가 그동안 카테고리를 보존한다. ③모임 기록은 이번 버전부터 쌓이므로 기존 회원은 대부분 `3개월 미참석`으로 보인다.


## v36에 들어간 변경 (2026-12-02 20:44·20:58) — 안드로이드 FCM 네이티브 푸시 브리지 + 개인정보처리방침

사용자 요청: HIGHER 안드로이드 FCM 푸시 2단계 연동과 Play Console 등록용 개인정보처리방침, 최종 APK·AAB.

1. **네이티브 푸시 브리지(앱에서만 동작)** — `HR_NATIVE = window.Capacitor.isNativePlatform()` 일 때만
   `hrNativeBoot()`·`hrNativeAfterAuth()` 가 PushNotifications 를 사용한다. 앱에 주입되는 `native-bridge.js` 에는
   `registerPlugin`·`PluginHeaders` 가 없어(APK `assets/native-bridge.js` 확인) `cap.nativePromise`·`cap.nativeCallback`
   으로 `checkPermissions`·`requestPermissions`·`register`·`addListener` 프록시를 직접 만든다.
2. **토큰 등록** — `registration` 이벤트의 FCM 토큰을 `localStorage(higher.pushToken)` 에 두고
   `POST /rest/v1/push_devices?on_conflict=token`(merge-duplicates)로 upsert. 로그인 전에는 저장만 하고 로그인 뒤 올린다.
3. **알림 탭 이동** — `pushNotificationActionPerformed` → `data.url`/`post_id`/`type` 으로 앱 안에서 이동
   (`#highroll`, 해당 글, 운영진 `?tab=admin`, 새 익명 건의). 앱이 켜져 있을 때 받은 알림은 토스트로 알린다.
4. **끄기·로그아웃** — 알림 끄기와 로그아웃 시 `DELETE /rest/v1/push_devices?token=eq.<토큰>` 으로 기기 행을 지운다.
   끈 상태(`higher.pushOff=1`)는 앱을 다시 열어도 자동 등록하지 않는다. 처음 로그인 때 한 번만 권한을 묻는다.
5. **알림함 문구 분기** — 앱이면 FCM 상태(켜짐/꺼짐/차단)와 “이 기기에서 알림 받기” 버튼, 브라우저면 기존 웹 푸시 그대로.
6. **privacy.html** — Google Play 등록용 개인정보처리방침(계정·익명 건의(작성자 정보 미저장)·HighRoll 사진·푸시 토큰,
   보관·파기, Supabase/Cloudflare/Google(FCM·Sheets) 위탁, 문의 `ckstn1234@gmail.com`). 푸터에 링크 추가.
7. **`sw.js` v36** — `VERSION` `higher-v36-2026-12-02`, SHELL 에 `./privacy.html` 추가.

### 검증 (2026-12-02 20:40~21:00)

- **v35 UI 유지** — `git diff` 에서 삭제된 줄은 푸터 `Designed &amp; Developed by Chancellor` 한 줄(→ 같은 줄 + 개인정보 링크)뿐. 나머지는 전부 추가.
- **브라우저(웹 푸시 회귀 없음)** — 운영에 임시 회원(`qa36…`)으로 로그인 → 🔔 알림함이 기존 문구·버튼 그대로(스크린샷 `browser/v36-live-inbox-web-2026-12-02-205545.png`), 로그아웃 후 계정 삭제(`profiles 3 · auth.users 3` 원복).
- **앱 분기 단위검사 20/20 PASS** — `scratch/fcm/bridge-test.mjs`: 실제 브리지 모양(`nativePromise`/`nativeCallback`, `registerPlugin` 없음)에서 토큰 저장·upsert 본문·알림 탭 이동(글 id/해시/건의함)·끄기 DELETE·로그인 전 미전송.
- **개인정보처리방침** — `https://higher-club.pages.dev/privacy.html` → `308 /privacy` → **200**, 11,383B, 모바일·데스크톱 레이아웃 확인.
- **정리** — QA 미리보기 `v36qa` 배포 삭제(`3f077af5` → 삭제됨), 임시 계정 전부 삭제.

## v35에 들어간 변경 (2026-12-02 20:28) — “대기업이 만든 앱처럼” 전체 UI/UX 개편

사용자 요청: HIGHER 볼링클럽 웹앱 전체 UI/UX를 더 편리하고 예쁘고 자연스럽게 업그레이드.

1. **디자인 시스템** — `--v-*` 토큰으로 색·여백·라운드·그림자 통일. Pretendard/Apple SD Gothic Neo 타이포 위계, 14~22px 라운드, 얇은 보더 + 소프트 섀도, 네이비/핑크 포인트 정제. 카드·표·입력·버튼·배지·칩 전면 재정의.
2. **내비게이션** — 모바일은 고정 상단 헤더 + **하단 탭 바**(`env(safe-area-inset-bottom)`, 라인 아이콘, 활성 인디케이터, HighRoll 핑크 유지, 미읽음 배지). 768px 이상은 상단 중앙 **세그먼트 내비** + 1040px 중앙 컨테이너. 모바일 헤더는 로고 + `HIGHER` + 아이콘 버튼으로 정리(전체 이름은 스크린리더에 유지).
3. **피드백** — 버튼/카드 `active:scale`, 토스트, 로딩 스켈레톤, 모바일 **바텀시트** 모달(페이드·슬라이드), 포커스 링, `prefers-reduced-motion` 대응.
4. **편의성** — 익명 건의 구분을 아이콘 카드로(선택해도 작성 중인 글 유지) + 2000자 카운터, 비밀번호 보기/숨기기, HighRoll 좋아요·댓글 선 아이콘, 회원관리 메타 줄바꿈, 빈 상태/코드박스/내 건의 카드 정돈, 데스크톱 익명 건의 폼 680px 집중 레이아웃.
5. **유지** — 푸터 `Designed & Developed by Chancellor`, HighRoll(10장 캐러셀·24시간 스토리·더블탭 좋아요·조회자 목록·20초 갱신·핑크 톤), 익명 건의(작성 기본 화면·내 건의·`HG-XXXXXX`·양방향 삭제·시트 동기화), Supabase·Apps Script 연동·익명 보장 로직, 회원 3탭/운영진 4탭.
6. **`sw.js`** — `VERSION` `higher-v35-2026-12-02`.

### 검증 (2026-12-02 20:10~20:30, 미리보기 `v35qa` + 임시 계정 2개 · 끝나고 삭제)

- **레이아웃** — 390×844·360×760·768×1024·1200×800 모두 문서 가로 넘침 **0px**, JS 오류 0건. 모바일 하단 탭 65px·헤더 55px, 768+ 헤더 110px·세그먼트 내비 45px.
- **화면** — 회원: HighRoll(스토리·3장 캐러셀·좋아요·댓글), 회원 명단(19명·검색·아바타), 익명 건의(칩 선택 후에도 입력 유지·카운터 38자), 내 건의 빈 상태, 로그인(비밀번호 보기 전환). 운영진: 건의함 관리(세그먼트 필터·상태·의견), 회원관리(카드·계정 역할). 모달 바텀시트·토스트 확인.
- **운영 반영** — 위 표의 해시가 로컬과 동일, `VERSION` `higher-v35-2026-12-02`, GitHub `b4b96a4` 푸시.
- **정리** — v35qa 미리보기 배포 6개 전부 삭제(`v35qa.higher-club.pages.dev` **404**), 임시 계정 2개 삭제 → `profiles 3 · auth.users 3 · suggestions 1 · comments 0 · posts 2` 원상 복구. 운영진 `admin`·`wnsgod7079`·`lwh7079` 계정은 로그인하지 않았다.
- **스크린샷** — `work/higher-suggestion-webapp/screenshots/higher-v35-*.png` (390 HighRoll·회원 명단·익명 건의·내 건의·로그인·운영진, 360, 768, 1920 데스크톱).

## v34에 들어간 변경 (2026-12-02 00:19) — 회계장부·미납회비·점수·티어·통계요약 탭 제거

사용자 요청: 상단 탭에서 **회계장부 · 미납회비 · 점수 · 티어 · 통계요약** 을 모두 없애기.

1. **탭 목록** — `NAV.member` = `HighRoll · 회원 명단 · 익명 건의`, `NAV.admin` = `건의함 관리 · 회원관리 · 익명 건의 · HighRoll`. 비로그인은 그대로 `익명 건의 · 로그인`.
2. **화면만 내리고 자료는 그대로** — 구글 시트 `HIGHER볼링클럽 장부`(회계장부·미납회비추적·점수관리·티어·통계요약 시트), Apps Script API, DB는 손대지 않았다. 탭이 없어져 앱이 그 자료를 미리 받지도 않는다(`prefetchRole` → `roster`·`members` 만). 점수·티어·회계·통계 화면 함수(`vScores` 등)는 코드에 남아 있지만 `NAV`·`go()` 라우팅에서 빠져 열 수 없다.
3. **없어진 해시는 기본 화면으로** — `#accounting`·`#acc-summary`·`#dues`·`#scores`·`#scores-admin`·`#tiers`·`#tiers-admin`·`#stats` 로 들어와도 오류 없이 기본 화면(운영진 `건의함 관리`, 회원 `HighRoll`, 비로그인 `익명 건의`)으로 가고 주소 해시도 정리된다.
4. **`sw.js`** — `VERSION` `higher-v34-2026-12-02`.

### 검증 (2026-12-02 00:10~00:20, 미리보기 `v34qa` + 임시 계정 2개 · 끝나고 삭제)

- **회원 모드 390·768** — 탭 `HighRoll · 회원 명단 · 익명 건의` 3개, 한 줄, 문서 가로 넘침 0px, 탭 줄 높이 40px(390)/43px(768). 첫 화면 HighRoll.
- **운영진 모드 390·768** — 탭 `건의함 관리 · 회원관리 · 익명 건의 · HighRoll` 4개, 한 줄, 넘침 0px, 우측 끝 342px(390)/539px(768). 첫 화면 `건의함 관리`.
- **없어진 탭 확인** — 두 모드 모두에서 `회계장부`·`미납회비`·`점수`·`티어`·`통계요약`·`회계` 문자열이 탭 목록에 0건, JS 오류 0건.
- **해시 안전 이동** — 하니스 iframe `#accounting`·`#stats` → 운영진은 `#admin-suggest`, 회원은 `#highroll` 로 바뀌고 기본 화면이 그려졌다(오류 화면 없음). 실제 창에서 `#dues` 로 열어도 `#admin-suggest`.
- **남은 기능** — HighRoll 피드·스토리, 회원 명단, 회원관리(19명·계정 목록), 익명 건의 작성 화면, 건의함 관리(2건·운영진 의견), `회원 뷰 ⇄ 운영진 뷰` 전환 모두 정상.
- **정리** — 임시 계정 2개(회원 `v34qada65m`, 운영진 `v34qada65a`) 삭제 → `profiles 3 · auth.users 3 · suggestions 2 · comments 1 · posts 2` 로 원상 복구. 미리보기 `v34qa` 배포 삭제 → `v34qa.higher-club.pages.dev` 접속 불가. 운영진 `admin`·`wnsgod7079`·`lwh7079` 계정은 로그인하지 않았다.
- **스크린샷** — `browser/v34-member-390-2026-12-02-001557.png`, `browser/v34-member-768-2026-12-02-001600.png`, `browser/v34-admin-390-2026-12-02-001737.png`, `browser/v34-admin-768-2026-12-02-001740.png`.

## v33에 들어간 변경 (2026-12-01 23:43 · 양방향 삭제 반영 23:49 재배포) — '내 건의' 자동 정리 · 익명 건의 탭은 항상 작성 화면 · 회원이 직접 삭제

사용자 요청: "조회 안 되는 내 건의 자동 제거" / 추가(23:37 스크린샷): "상단 `익명 건의` 탭을 누를 때마다 항상 기본 건의 작성 화면으로" / 추가(23:52): "회원이 삭제하면 운영진모드에서도 삭제되게 반대로 운영진 모드에서 삭제하면 회원모드에도 삭제되게"

1. **없는 건의만 자동 정리** — `loadMySug()` 가 `get_my_suggestions` **정상 응답**을 받으면 그 응답의 `missing` 코드만 `mySugDropConfirmed()` 로 `localStorage`(`higher.mySuggestions.v1`)에서 지우고, 화면 카드·`내가 보낸 건의 N건`·우측 상단 `내 건의` 숫자 배지를 같은 자리에서 다시 맞춘다(`mySugSyncCount()` — 화면 전체를 다시 그리지 않음). 마지막 건의까지 사라지면 "아직 내 건의가 없습니다" 화면으로 바뀐다. 지운 건이 있으면 `삭제된 건의 N건을 목록에서 정리했습니다` 토스트가 뜬다.
2. **통신 실패에는 지우지 않음** — 네트워크 단절·5xx·RPC 오류는 `catch` 로 빠지므로 정리 함수에 도달하지 않는다. 기존 목록·카드를 그대로 두고 `최신 상태를 받지 못했습니다` 토스트만 띄운다. 지우는 조건은 "정상 응답 + 그 코드가 없음"이 모두 확인된 때뿐이다.
3. **작성 화면에서도 배지 정확** — `익명 건의` 의 작성 화면에 들어오면 `mySugVerifyQuiet()` 가 저장된 코드를 뒤에서 한 번(30초에 한 번) 확인해 삭제된 건의를 정리하고 배지 숫자를 맞춘다. 화면은 그대로 두고 숫자만 고친다. 실패는 조용히 무시한다.
4. **상단 `익명 건의` 탭 = 언제나 작성 화면** — `go("suggest")` 가 탭·해시(`#suggest`)·다른 탭에서 돌아오기로 들어올 때 `S.data.sgTab` 을 `write` 로 되돌린다. `내 건의` 는 카드 안 우측 상단 버튼(`setSgTab`)과 제출 완료 화면의 `내 건의에서 확인`(`openMySug`, `sugKeepTab` 플래그로 초기화를 건너뜀)으로만 열린다.
5. **회원이 직접 삭제(양방향)** — `내 건의` 카드 오른쪽 위에 빨간 `삭제` 버튼 + 확인창. `delete_my_suggestion(p_code)` RPC(SECURITY DEFINER, anon·authenticated)가 **tracking_code 와 정확히 일치하는 행만** 지우고, 댓글은 cascade, 구글 시트 행은 기존 AFTER DELETE 트리거(pg_net → Apps Script deleteRow)가 함께 지운다. 화면·`localStorage`·배지에서도 즉시 사라진다. 형식 오류 `22023`, 없는 코드 `deleted 0`. DB: `db/schema_v9_delete_my_suggestion.sql`.
6. **그대로 둔 것** — 조회 코드 발급·제출·운영진 의견·30초 자동 갱신·앱 복귀 갱신, `목록에서 빼기`(서버 건의는 그대로), 코드로 추가(없는 코드는 "찾을 수 없습니다"로 막힘).
7. **`sw.js`** — `VERSION` `higher-v33-2026-12-01`.

### 검증 (2026-12-01 23:36~23:50, 미리보기 `v33qa` + 임시 건의 8건, 임시 계정 없음)

- **자동 정리(내 건의 화면)** — 임시 건의 2건 중 1건을 DB에서 지운 뒤 `새로고침`·30초 자동 갱신 모두 카드 1건만 남고 `내가 보낸 건의 2건 → 1건`, 토스트 `삭제된 건의 1건을 목록에서 정리했습니다 HG-V862QF`, `localStorage` 2개 → 1개.
- **통신 실패는 유지** — 같은 상태에서 `fetch` 를 `TypeError` 로 실패시킨 뒤 새로고침: 카드 2건·`localStorage` 2개 그대로, `최신 상태를 받지 못했습니다` 토스트. 네트워크 복구 후 자동 갱신에서 그때 정리됨.
- **마지막 건의까지 사라질 때** — 남은 임시 건의를 DB에서 지우고 진입하자마자 `내가 보낸 건의 0건` + "아직 내 건의가 없습니다" 화면, 배지 사라짐, `localStorage` `[]`.
- **진입 시 배지 정정(사용자 화면 재현)** — `localStorage` 에 살아 있는 코드 1 + 삭제된 코드 1 = 배지 2 상태에서 페이지를 새로 열자 **배지 1**로 정정되고 삭제된 코드만 정리됐다(작성 화면 유지).
- **탭 동작** — `내 건의` 보기 → 상단 `익명 건의` 탭 → 작성 화면(배지 1 유지), 카드 안 `내 건의` 버튼 → 목록, `로그인` 탭 → `익명 건의` 탭 → 작성 화면, 제출 완료 화면 경로(`openMySug`) → 목록. 네 경우 모두 의도대로.
- **회원 삭제 버튼(양방향 삭제)** — 임시 건의를 `내 건의` 에 넣고 빨간 `삭제` → 확인창 → 카드·`localStorage`·배지에서 사라지고, DB `suggestions` 행·댓글·구글 시트 행까지 함께 삭제. 시트는 `work/v33-sheet-e2e.py` 로 "넣으면 행 생김(KEY `a035dd17…`) → 삭제하면 행 사라짐"을 차례로 확인했다.
- **삭제 권한(백엔드 E2E `work/v33-e2e-delete.py` 7/7 PASS)** — 형식 오류 400 `22023`, 없는 코드 `deleted 0`, 소문자·공백 코드는 정규화해 정확한 1건만 삭제, 댓글 cascade 0, 다른 건의(`HG-KYREDY`) 그대로, 같은 코드 재호출 `deleted 0`.
- **운영 반영** — 위 표의 해시가 로컬과 동일, `VERSION` `higher-v33-2026-12-01`, 활성 배포 `https://c55eec40.higher-club.pages.dev`(자동 정리까지만 있던 23:43 배포는 `23509296`).
- **정리** — 임시 건의 8건(HG-UDN4Y7·HG-X2GPHQ·HG-V862QF·HG-GUQKUL·HG-NUPZZ9·HG-RQR6YG·HG-QWXQQV·HG-RKXC7B) DB 삭제 → `suggestions` 는 원래 1건(HG-KYREDY)으로 복구, 시트 `HIGHER 건의사항` 도 헤더 + 원래 1행만 남음(pg_net 삭제 전파 확인). 임시 계정·댓글 없음, `profiles 3 · auth.users 3 · highroll_posts 2`. QA 중 텔레그램이 가지 않도록 `submit_suggestion` 을 잠시 알림 없는 판으로 바꿨다가 **검증 직후 원래 정의로 복구**(`has_tg=true` 확인). 미리보기 `v33qa` 배포 삭제 → `v33qa.higher-club.pages.dev` **404**. 운영진 `admin`·`wnsgod7079`·`lwh7079` 계정은 로그인하지 않았다.
- **스크린샷** — `browser/v33-write-badge-390-2026-12-01-234044.png`(작성 화면 + `내 건의 1` 배지), `browser/v33-entry-prune-badge-390-2026-12-01-234135.png`(진입 시 배지 2→1 정정), `browser/v33-mine-delete-btn-390-2026-12-01-234746.png`(카드 오른쪽 `목록에서 빼기` + 빨간 `삭제`), `browser/v33-mine-pruned-390-2026-12-01-234055.png`(정리 후 빈 목록).
- **알아 둘 것** — 검증 중 23:35·23:39에 실제 앱으로 새 익명 건의가 2건 들어와(시트 연동 포함) 그 건의들은 손대지 않았다. 그중 2건은 이후 사용자(운영진) 쪽에서 삭제된 것으로 보이며 최종 DB는 원래 1건이다.


## v32에 들어간 변경 (2026-12-01 23:29) — '내 건의': 조회 코드로 진행 상태·운영진 댓글 확인

사용자 요청: "회원 입장에서 본인 익명 건의의 진행 상태와 운영진 댓글을 확인할 수 있는 '내 건의함' 기능" + 추가 UI: "제목 오른쪽 상단에 '내 건의' 탭/버튼"

1. **조회 코드 발급(서버)** — `suggestions.tracking_code` 추가(`db/schema_v8_tracking.sql`). `private_admin.new_tracking_code()`가 혼동되는 `I·O·0·1`을 뺀 32자 알파벳 6자로 `HG-XXXXXX`를 만들고(32^6 ≈ 10.7억), BEFORE INSERT 트리거가 웹앱·구글 시트 어느 쪽으로 들어온 건의든 코드를 붙인다. 기존 건의 1건도 마이그레이션 때 코드를 받았고(`HG-KYREDY`), `NOT NULL` + UNIQUE 로 열쇠 구실을 하게 했다. `submit_suggestion` 은 응답에 `tracking_code` 를 더해 돌려준다.
2. **조회 RPC** — `get_my_suggestions(p_codes text[])` (SECURITY DEFINER, anon·authenticated 실행 가능). 코드를 대문자로 정규화해 **정확히 일치하는 건의만** 돌려주고, 카테고리·내용·상태·작성/수정시각·운영진 댓글(작성자 이름·사진·시각, 오래된 순)을 담는다. `admin_note`·`external_id`·`sheet_row` 는 내보내지 않는다. 코드는 한 번에 30개까지, 형식(`^HG-[A-Z0-9]{4,10}$`)이 다르면 `22023` 으로 거부. `suggestions`·`suggestion_comments` 직접 접근은 여전히 RLS 로 전면 차단.
3. **화면** — `익명 건의` 카드의 **제목 오른쪽 위에 `🗂 내 건의` 버튼**(목록이 있으면 숫자 배지). 누르면 `✍️ 건의하기` 로 바뀌며 같은 카드 안에서 내 건의 목록을 보여 준다. 카드마다 카테고리·**진행 상태 배지(접수/검토 중/완료)**·작성일시·내용·**조회 코드 + 복사 버튼**·**운영진 처리 내용(댓글)**·`목록에서 빼기`. 아래 `조회 코드로 내 건의 추가` 입력칸으로 다른 기기에서 보낸 건의를 불러오고, 찾을 수 없는 코드는 `조회 안 됨`으로 표시한다.
4. **자동 갱신** — 내 건의 진입 시·새로고침 버튼·30초마다·앱으로 돌아올 때(`appRefreshView`) 서버에서 최신 상태·댓글을 받아 다시 그린다. 30초 자동 갱신은 다른 탭으로 가면 멈춘다.
5. **제출 완료 화면** — 발급된 조회 코드를 크게 보여 주고 `복사` 버튼과 `내 건의에서 확인` 버튼을 둔다. 제출 성공 시 `{ code, id, created_at }` 만 `localStorage`(`higher.mySuggestions.v1`, 최대 30개)에 저장하며 이름·계정·user_id 는 어디에도 남기지 않는다.
6. **기존 기능** — `건의함 관리`의 상태 변경·운영진 댓글·삭제, 구글 시트 양방향 동기화, 운영진 푸시 알림은 그대로. 안내문도 "운영진 의견은 작성자도 조회 코드를 넣은 내 건의에서 본다"로 고쳤다. 익명 안내문(붉은색)은 유지.
7. **`sw.js`** — `VERSION` `higher-v32-2026-12-01`.

### 검증 (2026-12-01, 미리보기 `v32qa` + 임시 운영진·회원 계정)

- **레이아웃(하니스 `v32qa.html`, 같은 오리진 iframe 390×844·768×1024·1024×768)** — 세 폭 모두 문서 가로 넘침 **0px**, 화면 밖 요소 0개, 제목과 오른쪽 위 `내 건의` 버튼이 **한 줄**이고 카드 오른쪽 안에 들어옴(390: 제목 r=202 / 버튼 l=243~r=340, 카드 r=357).
- **익명 제출(390 실제 UI)** — 비로그인으로 `시설 · 기타` 선택 → 내용 입력 → `익명으로 보내기` → `건의가 접수되었습니다` 화면에 `HG-63P3FD` 표시·복사 버튼, DB 행 생성(`source=web`)과 `localStorage` 저장 확인.
- **운영진 처리** — 임시 운영진(`QA운영진32`)으로 `건의함 관리`에서 상태 `접수 → 검토 중 → 완료`, 의견 2건 등록. 시트 `HIGHER 건의사항`에 같은 건의가 `웹앱` 출처·KEY uuid·상태 `완료`·의견 2줄로 동기화되는 것을 확인.
- **회원 내 건의(390)** — 임시 회원(`QA브이삼이`)으로 `익명 건의 → 내 건의`: 상태 배지 `검토 중` → `완료`, 운영진 댓글 2건(이름·시각·내용) 표시. 30초 자동 갱신으로 새로고침 없이 `완료`로 바뀌는 것도 확인.
- **코드 동작** — 잘못된 코드 `HG-ZZZZZZ` → "이 조회 코드의 건의를 찾을 수 없습니다", 형식 오류 `ABC` → "조회 코드 형식이 올바르지 않습니다", 소문자 `hg-63p3fd` 입력 → 대문자로 정규화해 추가, 같은 코드 재입력 → "이미 내 건의함에 있는 코드입니다". `목록에서 빼기`(확인창) 후 코드를 다시 넣어 복원. 운영진이 건의를 삭제한 뒤에는 그 코드가 `조회 안 됨`으로 표시됨.
- **권한** — anon 키로 `get_my_suggestions(['HG-JP28A2'])` 200(해당 1건만), 없는 코드는 `missing`, 형식 오류는 400 `22023`, 빈 배열은 빈 목록. `suggestions` 테이블 직접 REST 조회는 여전히 0행(권한 회수). `submit_suggestion` 응답에 `tracking_code` 포함.
- **운영 반영** — `/` `b34beaf7…`, `/sw.js` `ad0730da…`, `/README.md` `875697c3…`, `/manifest.json` `0400fa65…` 가 로컬과 4개 모두 같은 바이트, `VERSION` `higher-v32-2026-12-01`, 활성 배포 `https://8decb32f.higher-club.pages.dev`. GitHub `8097cdf` 푸시.
- **정리** — 임시 계정 2명(auth.users·profiles)·임시 건의 1건·운영진 댓글 2건 삭제 → `profiles 3 · auth.users 3 · suggestions 1(실제 11-14 건의) · suggestion_comments 0 · highroll_posts 2` 로 원상 복구. 시트에서는 웹앱이 삭제를 전파해 QA 행이 사라지고 원래 행 1개만 남은 것을 확인. 미리보기 `v32qa` 배포 2개 삭제 → `v32qa.higher-club.pages.dev` **404**. 운영진 `admin`·`wnsgod7079`·`lwh7079` 계정은 로그인하지 않았다.
- **스크린샷** — `browser/v32-success-390-2026-12-01-232127.png`(제출 완료·코드), `browser/v32-mine-390-before-2026-12-01-232134.png`(접수 상태), `browser/v32-mine-390-member-2026-12-01-232319.png`(회원·검토 중·댓글 1), `browser/v32-mine-390-done-2026-12-01-232502.png`(완료·댓글 2), `browser/v32-mine-768-2026-12-01-232325.png`(768), `browser/v32-write-390-2026-12-01-232511.png`·`v32-write-1024-2026-12-01-232512.png`(오른쪽 위 버튼), `browser/v32-live-desktop-2026-12-01-232707.png`(운영).
- **알아 둘 것** — QA 중 텔레그램 알림이 실제 클럽 방으로 가지 않도록 `submit_suggestion` 을 알림 없는 판으로 잠시 바꿔 검증했고, 검증 직후 원래 정의(텔레그램 포함)로 되돌렸다(`has_tg=true` 확인). 브라우저 푸시는 QA 페이지에서 `hrNotifyNewSuggestion` 을 비워 보냈다. 다만 구현 전 RPC 확인용으로 `submit_suggestion` 을 한 번 직접 호출해 **[HIGHER 익명 건의함] 새 건의** 텔레그램이 1건 갔을 수 있다(내용은 'v32 submit 테스트 (곧 삭제)').

## v31에 들어간 변경 (2026-12-01 16:04) — 내 스토리에서도 두 번 터치 하트·좋아요 + 태블릿 9탭 한 줄

사용자 요청: "스토리 보는중에 사진 두번 터치하면 좋아요 되면서 하트가 안뜨는데..?" / "태블릿 환경에서도 웹앱 탭들이 잘 보여지게 부탁해"

1. **본인 스토리에서도 두 번 터치 = 좋아요** — `hrStoryBindMedia`의 `if(cur && !cur.g.mine)` 조건을 없애 본인 스토리에서도 큰 하트(`hrStoryHeartPop`)가 뜨고 `hrStoryLikeSet(true)`가 실행된다. 하단 좋아요 버튼(`#hrSvLike`)도 `!g.mine` 조건을 없애 모든 스토리에 그린다. `hrStoryLikeToggle`의 "내 스토리에는 좋아요를 누를 수 없어요" 안내와 `hrStoryLikeSet`의 `cur.g.mine` 반환도 제거.
2. **백엔드** — `highroll_story_likes` RLS는 수정하지 않았다. 원래 정책(select=살아 있는 스토리, insert=`user_id=auth.uid()` + 살아 있는 스토리, delete=본인 것)이 본인 스토리에 본인이 남기는 좋아요를 이미 허용한다(2026-12-01 임시 계정으로 실제 행 생성 확인).
3. **엄지 터치 감도** — 두 번 터치 인정 0.38초·64px(`now - lt.t <= 380`, 거리 `< 64`). 한 번 터치의 이전/다음 이동 지연은 0.28→0.42초로 늘려, 느린 두 번째 터치가 이동으로 새지 않게 했다(지연 > 인정 시간).
4. **하트 가시성** — `.hr-sv-heart` `z-index` 8→20(머리글 6·좋아요 7보다 위), `will-change:transform,opacity`, 터치 지점이 화면 가장자리여도 잘리지 않게 중심을 미디어 안쪽 48px로 붙잡음.
5. **태블릿 한 줄 탭** — `@media(min-width:641px) and (max-width:900px)` 에서 `nav.tabs` 간격 6→5px, 탭 여백 13→11px, 글자 13→12.5px, `lead` 여백 18→12px. 768px 세로에서 운영진 9탭 합계가 1~2px 차이로 마지막 `HighRoll` 만 다음 줄로 떨어져 헤더가 160px 두 줄이 되던 것을 막았다(지금 117px 한 줄).
6. **`sw.js`** — `VERSION` `higher-v31-2026-12-01`. GitHub `500c5d8` 푸시.

### 검증 (2026-12-01, 미리보기 `v31qa` + 임시 회원 1명·그 계정의 스토리 1건)

- **본인 스토리 두 번 터치** — 실제 앱(390×844 iframe)에서 임시 회원으로 `HighRoll` → `내 스토리` 열기: 머리글에 👀·삭제, 하단에 ❤️ 버튼 표시. 0.12초 간격 두 번 터치 → 큰 하트 DOM 표시(`.hr-sv-heart`), 버튼 `on`, 숫자 0→1, 뷰어 유지(다음으로 넘어가지 않음). DB `highroll_story_likes`에 `self_like=true` 행 1개 생성 확인.
- **느린 두 번 터치(0.30초)** — 같은 결과(하트·좋아요). **0.5초 간격**은 두 번 터치로 보지 않고 첫 터치가 다음 스토리로 넘김. **한 번 터치**는 좋아요 변화 없이 다음 스토리로 이동.
- **다른 회원 스토리** — 종전과 동일하게 하트·좋아요 동작(회귀 없음).
- **태블릿 측정(하니스 `tab31.html`, 2026-12-01)** — 세 폭 모두 문서 가로 넘침 0px·탭 안쪽 넘침 0px·탭 1줄·화면 밖 요소 0개(사진 캐러셀 내부 제외). 스토리 바 604px, 피드 600px 중앙 정렬, 카드 2장.

| 폭(CSS) | 헤더 | 탭 | 스토리 바 | 피드 |
| --- | --- | --- | --- | --- |
| 768 세로 (753) | 117px | 9탭 1줄 / 43px · 768에선 736 여유 | 604px | 600px |
| 768 직전(수정 전) | 160px | 9탭 2줄 (HighRoll만 다음 줄) | 604px | 600px |
| 820 세로 (805) | 117px | 9탭 1줄 / 43px | 604px | 600px |
| 1024 가로 (1009) | 119px | 9탭 1줄 / 45px | 604px | 600px |

- **스크린샷** — `work/higher-suggestion-box-live/screenshots/v31-tablet-768-member-2026-12-01-160555.png`(768 세로·회원 6탭), `v31-tablet-768-admin-2026-12-01-160606.png`(768 세로·운영진 9탭), `v31-tablet-1024-member-2026-12-01-160617.png`(1024 가로·회원 6탭), `v31-tablet-1024-admin-2026-12-01-160632.png`(1024 가로·운영진 9탭).
- **운영 반영** — `/` `963b755a…`, `/sw.js` `c30a2e24…`, `/README.md` `e81ba6cf…`, `/manifest.json` `0400fa65…` 가 로컬과 4개 모두 같은 바이트, `VERSION` `higher-v31-2026-12-01`. 활성 배포 `https://709f5c78.higher-club.pages.dev`.
- **정리** — 임시 회원 1명·스토리 1건·좋아요·조회기록·Storage 사진 삭제 → `profiles` 3명·`highroll_posts` 2건·`highroll_stories` 1건(운영진 `admin` 실제 스토리)·좋아요 0·조회 0·`highroll-images` 5개·`auth.users` 3명으로 원상 복구. 운영진 `admin`·`wnsgod7079` 계정은 로그인하지 않았다. 미리보기 6개(`v31qa` 5개, `v31own` 1개) 삭제 → `v31qa.higher-club.pages.dev`·`v31own.higher-club.pages.dev` **404**.
- **남은 것** — 이전 실행들이 남긴 `v30live` 등 미리보기 배포가 대시보드에 남아 있다(해시 주소·별칭 없음, v31 이전 실행분). 홈 화면 앱은 다음 실행 때 새 서비스워커(v31)로 자동 갱신된다.
- **확인하지 못한 것** — 실제 아이폰·아이패드 기기에서의 엄지 두 번 터치 감도(브라우저 하니스는 PointerEvent로 같은 코드를 태워 확인). 실기기에서 스토리를 열어 두 번 터치해 보시면 최종 확인이 된다.

## v30에 들어간 변경 (2026-12-01) — 앱 강제종료 없는 자동 업데이트 · 실시간 갱신 + 스토리 두 번 터치 좋아요

사용자 요청: "변경된 내용을 확인하려면 앱을 백그라운드에서 지웠다가 다시 열어야 업데이트 내용이 확인 되던데" / "하이롤에 새로 올라온 글이나 새 건의 등 새로운 내용이 올라오면 앱 강제종료 없이 실시간으로 확인 되게 부탁해" / "스토리에서 터치 두번하면 이렇게 뜨는데 이렇게 안되게끔 하고 터치 두번하면 좋아요 되게 부탁해" / "갤럭시에서도 동일하게 안뜨도록 하는거지?"

1. **앱 코드 자동 업데이트** — 복귀(`visibilitychange`·`pageshow`·`focus`)와 30분마다(쿨다운 60초) `reg.update()` 로 새 `sw.js` 확인 → `controllerchange`(또는 `caches.keys()` 의 `higher-v…` 이름 변화) 시 `location.reload()` 1회. **무한 반복 가드**는 `sessionStorage.higher.reloadedFor` 에 마지막으로 새로고침한 **버전**을 적어 같은 버전으로는 다시 하지 않는다(다음 버전은 허용).
2. **작성 중 보호** — 입력칸 포커스·작성 중 글자/사진·편집 모달·사진 크게보기·스토리 뷰어가 있으면 새로고침을 미루고 토스트만 띄운다. 작성이 끝나고 약 10초 뒤(또는 앱이 뒤로 간 사이) 자동 적용.
3. **HighRoll 실시간** — 앱을 켜 둔 동안 20초마다 새 글·스토리 확인(이름·사진 60초). 새 글은 맨 위에 부분 삽입, 바뀐 글만 `hrRefreshPost`, 스토리 바만 교체. 아래를 읽는 중이면 상단에 `새 글 N · 눌러서 보기` 칩만 띄우고, 맨 위로 올라오거나 칩을 누르면 반영. 작성 중에는 보류 후 완료 시 반영.
4. **복귀 시 현재 탭 갱신** — 건의함·회원·회계·미납회비·점수·티어·통계·HighRoll 자료를 조용히 다시 받아 달라졌을 때만 다시 그린다(입력 중·모달 열림이면 건드리지 않음). 미읽음 배지는 복귀 시·60초마다.
5. **스토리 좋아요** — 사진을 두 번 터치(0.32초 내 같은 자리)하면 터치한 자리에 큰 하트가 뜨고 좋아요 등록(취소는 우하단 하트 버튼 ❤️/🤍 + 개수). 한 번 터치의 이전/다음 이동은 0.28초 지연해 더블 탭과 섞이지 않게 했다. 어느 화면 폭에서도 넘침 없음.
6. **기본 메뉴 차단(아이폰·갤럭시 공통)** — `.hr-sv *` 에 `user-select:none`·`-webkit-touch-callout:none`, 사진 `img` 는 `pointer-events:none`·`-webkit-user-drag:none`, 미디어 영역 `touch-action:none`, 뷰어에서 `contextmenu`·`selectstart`·`dragstart`·`dblclick` 을 `preventDefault`+`stopPropagation`.
7. **백엔드** — `db/schema_v7_story_likes.sql`: `public.highroll_story_likes`(story_id+user_id 복합 PK, 스토리·계정 삭제 시 cascade) + RLS(로그인 회원은 살아 있는 스토리의 좋아요 조회, 본인 것만 추가/취소). 2026-12-01 적용 확인(정책 3개, 행 0).
8. **`sw.js`** — `VERSION` `higher-v30-2026-12-01`.

### 검증 (2026-12-01, 미리보기 `v30live` + 임시 QA 계정)

- **새 글 자동 반영 3종** — 임시 회원 두 명으로 실제 앱에서 확인: ①맨 위에서 새 글 → 25초 안에 새로고침 없이 맨 위에 표시 ②아래를 읽는 중 → `새 글 1 · 눌러서 보기` 칩만 표시, 누르면 맨 위로 이동해 반영 ③작성칸에 글을 써 둔 상태 → 25초 동안 화면·입력 글자 그대로 보류, 작성칸을 닫자 즉시 반영.
- **자동 업데이트** — 미리보기에서 새 버전을 배포한 뒤 앱으로 돌아오는 신호를 보내 확인: 새 워커가 켜지자 `새 버전이 준비됐습니다` 토스트만 뜨고(작성 중 글 보존), 작성칸을 닫은 뒤 자동으로 새 버전으로 새로고침(제목 QA5→QA6). 서비스워커 캐시도 `higher-v30qa6…`으로 교체됨.
- **스토리 좋아요** — 하니스에서 실제 포인터 이벤트 두 번(0.12초 간격): 큰 하트 표시·버튼 `on`·숫자 0→1·뷰어 유지(이전/다음으로 넘어가지 않음), DB `highroll_story_likes` 1행 생성 확인.
- **기본 메뉴 차단** — 뷰어에서 `contextmenu`·`selectstart`·`dragstart`·`dblclick` 모두 `defaultPrevented`, 사진 `user-select:none`·`pointer-events:none`·`user-drag:none`, 뷰어 `user-select:none`, 미디어 `touch-action:none` 확인.
- **운영 반영** — `/` `c71b3eda…`, `/sw.js` `75e61570…`, `/README.md` `57fff9cf…`, `/manifest.json` `0400fa65…` 가 로컬과 4개 모두 같은 바이트, `VERSION` `higher-v30-2026-12-01`, 서비스워커 캐시 `higher-v30-2026-12-01` 활성. GitHub `024f1db` 푸시.
- **정리** — 임시 계정 2개·글 4건·스토리 1건·좋아요·조회기록·Storage 사진 삭제 → `profiles` 3명(admin·wnsgod7079·lwh7079)·`highroll_posts` 2건·`highroll_stories` 1건(운영진 실제 스토리)·좋아요 0·`highroll-images` 5개로 원상 복구. 운영진 `admin`·`wnsgod7079` 계정은 로그인하지 않았다. 미리보기 `v30live` 최신 배포 삭제(별칭 제거).
- **남은 것** — 이전 미리보기 배포 13개(해시 주소, 별칭 없음)는 대시보드에서 남아 있다. 삭제 필요 시 Deployments 목록에서 각 행 `More actions → Delete deployment`.
- **확인하지 못한 것** — 실제 아이폰·갤럭시 기기에서의 자동 새로고침·두 번 터치·기본 메뉴 차단(브라우저 자동화 환경은 탭 전환 때 `visibilitychange` 를 보내지 않아 복귀 신호를 하니스에서 대신 보냈다). 실기기에서 앱을 열어 두고 새 버전을 배포하면 자동 반영되는지 한 번 확인해 주시면 좋다.

## v29에 들어간 변경 (2026-12-01 15:14) — 익명 건의 안내문 붉은색 강조 + 홈 화면 아이콘 숫자 배지

사용자 요청: "익명건의 탭에 로그인 없이도 쓸 수 있고, 이름·계정은 어디에도 저장되지 않습니다. 이 안내문 붉은 색으로 강조해줘" / "응 숫자배지 뜨게 부탁해"(홈 화면에 추가한 앱 아이콘에 안 읽은 알림 수 배지)

1. **안내문 붉은색 강조** — `vSuggest()`의 `p.sub`를 배지형 안내판 `.anon-note`로 교체. 글자 `#b91c1c`(700, 13.5px), 바탕 `#fef2f2`, 테두리 `#f3cccc`, 왼쪽 기둥 3px `#dc2626`. 대비 5.91:1(흰 카드 위 6.47:1)로 AA 이상, `word-break:keep-all`로 어절 단위 줄바꿈. 비로그인·회원·운영진 모두 같은 함수가 그린다.
2. **홈 화면 아이콘 배지(프론트)** — `hrPaintBadge()`가 `hrSetAppBadge()`를 통해 `navigator.setAppBadge(v)`/`clearAppBadge()`를 함께 호출(미지원·거부는 조용히 무시). 모두 읽음·개별 읽음·로그아웃·세션 만료(`clearSession()`)에서 0으로 지운다.
3. **서비스 워커** — 푸시 수신 시 `registration.setAppBadge`(없으면 `navigator.setAppBadge`)로 아이콘 숫자 갱신. 페이로드 `unread`(또는 `badgeCount`)가 있으면 그 값, 없으면 `getAppBadge()`+1. 알림 표시(`showNotification`)와 배지를 `Promise.all`로 함께 기다린다.
4. **Edge Function `send-highroll-push` v6** — @멘션 푸시에 수신자별 미읽음 `highroll_notifications` 수를 `unread`로 실어 보낸다(한 번의 조회, 실패하면 필드 생략 → 서비스 워커가 +1). 익명 건의 푸시는 종전과 동일(배지는 앱을 열 때 정확해진다).
5. **`sw.js`** — `VERSION` `higher-v29-2026-12-01`.

### 검증 (2026-12-01)

- **레이아웃** — `anonnote-qa.html`(같은 오리진 iframe, 비로그인) 390×844·360×760·1200×800: 안내문 색 `rgb(185,28,28)`·굵기 700·바탕 `rgb(254,242,242)`·왼쪽 기둥 3px, 390·360에서 2줄, 1200에서 1줄, 카드 안에 들어오고 문서 가로 넘침 **0px**, 아래 칩까지 간격 16px.
- **배지 연결** — `appbadge-qa.html`에서 iframe의 Badging API를 스텁으로 바꾸고 실제 함수를 호출: `hrPaintBadge(3)`→`set(3)`, `(0)`→`clear`, `('7')`→`set(7)`, `(150)`→`set(150)`+🔔 `99+`, `(-2)`→`clear`, API를 지운 상태에서도 예외 없음. 서비스워커 등록 활성, `sw.js`에 `paintAppBadge`·`push → Promise.all` 포함.
- **백엔드** — `db/push_e2e_test.py` **37/37 PASS**(멘션 알림 생성·암호문 복호화·payload·중복·권한·RLS·만료 구독 정리), `?action=selftest` 200, `send-highroll-push` v6 ACTIVE. 미읽음 조회 쿼리(`highroll_notifications?recipient_user_id=in.(…)&is_read=eq.false&select=recipient_user_id`)는 PostgREST 200 확인. 테스트 계정·테이블·함수는 스크립트가 스스로 정리.
- **운영 반영** — 위 표의 해시가 로컬과 동일, `/`에서 `.anon-note`·`hrSetAppBadge` 존재, 모바일 390·360은 운영 사이트를 iframe으로 띄운 `live390-qa.html`에서 촬영.
- **정리** — 미리보기 `anonred`·`anonbadge` 배포 4건 삭제(두 주소 모두 404 확인). 운영진 `admin`·`wnsgod7079` 로그인 없음, 임시 회원 계정도 만들지 않았다(기존 회원 이름을 빌리지 않기 위해).
- **스크린샷** — `work/higher-suggestion-webapp/screenshots/higher-v29-390-notice-live.png`, `higher-v29-360-notice-live.png`, `higher-v29-desktop-notice-live.png`, `higher-v29-qa-390-360-1200.png`.
- **확인하지 못한 것** — 실제 아이폰·안드로이드 홈 화면 아이콘의 배지 표시(기기 없음). iOS 16.4+ 홈 화면 앱에서만 뜨고, iOS는 서비스워커 배지 API 지원이 제한적이라 앱을 열 때 정확한 숫자로 맞춰진다.

## v28에 들어간 변경 (2026-12-01 14:51) — 회원모드 메인 탭 = HighRoll · 탭 순서·간격

사용자 요청: "회원모드에서 하이롤 탭을 맨 메인으로 둘수있어? 그리고 익명건의를 맨 뒤 회계 옆으로 옮기고 하이롤이랑 다른탭이랑 살짝 띄어줘"

1. **회원 모드 탭 순서** — `NAV.member`를 `HighRoll · 회원 명단 · 점수 · 티어 · 회계 · 익명 건의`로 바꿔 HighRoll을 맨 앞(메인)에, 익명 건의를 맨 뒤(회계 옆)로 옮겼다.
2. **회원 첫 화면 = HighRoll** — `defaultView()`가 `member`면 `highroll`을 돌려주고, 로그인 직후 이동(`afterAuth()`)도 `defaultView()`를 쓴다. 해시 없이 들어오면 HighRoll, `#roster`처럼 해시를 지정하면 그 탭. 운영진은 첫 화면(건의함 관리)·순서 그대로.
3. **HighRoll과 다른 탭 사이 간격** — HighRoll 탭에 뒤 탭이 있을 때만 `lead` 클래스를 붙이고 `margin-right` 8px(≤640px)·18px(>640px)을 기본 gap 6px 위에 더한다. 회원 모드에서만 적용되고(운영진은 HighRoll이 맨 뒤라 `lead` 없음) 줄바꿈 시에도 넘치지 않는다.
4. **CSS 클래스 충돌 정리** — HighRoll 탭은 같은 이름의 카드 클래스 `.hr{max-width:600px;margin:0 auto}`가 함께 걸려 데스크톱에서 이 탭만 오른쪽으로 밀려 있었다(v25~v27). `nav.tabs button.hr.lead{margin-left:0;max-width:none}`으로 메인 탭일 때 그 자동 여백만 지워, 회원 모드 탭 줄이 HighRoll부터 왼쪽에서 순서대로 읽힌다. 운영진 모드의 배치는 그대로(스크린샷으로 확인).
5. **`sw.js`** — `VERSION` `higher-v28-2026-12-01`.

### 검증 (2026-12-01)

- **레이아웃(미리보기 `higher-navqa`의 `navorder-qa.html`)** — 같은 오리진 iframe(해시 없이 진입) 390×844·360×760·1200×800 실측: 세 폭 모두 첫 화면 `#highroll`, 탭 순서 `HighRoll → 회원 명단 → 점수 → 티어 → 회계 → 익명 건의`, 문서 가로 넘침 **0px**. 390·360은 1줄 5개 + 2줄 `익명 건의`(첫 줄 HighRoll↔회원 명단 **13px**, 다른 이웃 5px, 최우측 317px ≤ 390-16/360-16), 1200은 한 줄(HighRoll 뒤 **24px**, 나머지 6px).
- **앱 동작(임시 회원 계정)** — 미리보기에서 로그인 → `#highroll`로 진입(첫 화면 HighRoll), 탭 6개 순서 위와 동일. 운영 사이트(`higher-club.pages.dev`)에서도 같은 계정으로 로그인해 `#highroll`·같은 순서·간격 24/6px를 확인하고 로그아웃. 계정을 잠시 운영진으로 바꿔 운영진 화면이 기존과 같은지(첫 화면 건의함 관리, 순서 그대로, HighRoll은 맨 뒤)도 확인 후 원복.
- **운영 반영** — 위 표의 해시가 로컬과 동일, `VERSION` v28, 라이브 HTML에 `lead` 클래스·`if(r === "member") return "highroll"` 존재.
- **정리** — 미리보기 프로젝트 `higher-navqa` 삭제(`higher-navqa.pages.dev` → 응답 없음), 임시 회원 계정 1개 삭제 → `profiles 3 · auth.users 3 · highroll_posts 2 · highroll_comments 2`로 원상 복구(운영진 `admin`·`wnsgod7079` 계정은 로그인하지 않았다).
- **스크린샷** — `work/higher-suggestion-webapp/screenshots/higher-v28-390-member.png`, `higher-v28-360-member.png`, `higher-v28-desktop-member.png`, `higher-v28-390-nav-closeup.png`, `higher-v28-live-desktop.png`(운영 1920), `higher-v28-admin-desktop.png`(운영진 화면 그대로).
- **확인하지 못한 것** — 아이폰 실기기에서의 표시(브라우저 iframe·데스크톱 브라우저로만 확인). 폭 계산·줄바꿈은 CSS flex 그대로라 기기 차이는 없을 것으로 본다.

## v27에 들어간 변경 (2026-12-01 13:52) — 인스타 스타일 24시간 스토리 + 사진 1~10장 전부 캐러셀

사용자 요청: "인스타처럼 회원들 스토리 올릴수있게 할수있나?" / "응 인스타 처럼 이쁘고 깔끔하게부탁할게"
추가 피드백: "10장 올리면 한 화면에서 10장이 다 보이는거야? 옆으로 스크롤이 아니야?" / "인스타처럼 하라니까?"

1. **스토리 바** — HighRoll 제목 바로 아래·피드 위 가로 스크롤 원형 아바타(66px)이고, `+ 새 글 올리기` 버튼은 바 아래 오른쪽으로 내려 인스타 피드처럼 제목→스토리→글 순서로 읽힌다. 맨 앞 `내 스토리`(내 사진+파란 `+` 배지, 올린 스토리가 있으면 링을 눌러 보기·`+`는 추가 올리기), 그 뒤 **안 본 회원(핑크·보라 그라데이션 링) → 다 본 회원(회색 링)** 순·같은 묶음은 최근 순. 68px 칸이라 390·360px에서도 가로 넘침이 없다.
2. **올리기 모달** — 사진 한 장(카메라·앨범)을 **1600px JPEG로 자동 압축**하고 짧은 글(200자, 선택)을 붙여 올린다. 경로는 `highroll-images/<uid>/story-…`라 기존 Storage 정책(첫 폴더=본인)을 그대로 쓴다.
3. **전체화면 뷰어** — 그 회원의 스토리 수만큼 나뉜 진행바가 5초씩 자동 진행, **길게 누르면 일시정지**(떼면 이어서), **왼쪽 34% 탭=이전/오른쪽=다음**, 좌우 스와이프·Esc·←·→·×·뒤로가기로 닫기. 작성자 사진·이름·경과시간, 하단 캡션 오버레이, 사진은 `contain` + 같은 사진을 흐리게 깐 배경. 내 스토리는 `👀 N`(본 회원 수) → **본 회원 목록**(이름·사진·시각), 본인·운영진에게 `삭제`(Storage 사진 동시 삭제). 보는 순간 조회 기록이 남아 링이 회색으로 바뀐다.
4. **사진 표시 통일(피드백 반영)** — 5~10장 3열 그리드를 없애고 **1~10장 전부 인스타그램 피드식 정사각 한 칸 좌우 캐러셀**로 통일했다. 2장 이상이면 우상단 `1 / 10` 장수 배지 + 하단 점 인디케이터(5px 점 10개, 스크롤에 맞춰 갱신), 사진 탭 시 기존 전체화면 보기(`3 / 10`) 그대로.
5. **백엔드** — `db/schema_v6_stories.sql`: `public.highroll_stories`(사진 1장+캡션, `expires_at`은 BEFORE INSERT 트리거가 `created_at + 24시간`으로 강제 — 클라이언트가 2099년 만료를 보내도 무시), `public.highroll_story_views`(story_id+viewer_id 복합 PK, 다시 봐도 1행), RLS(활성 스토리만 SELECT · 본인만 INSERT · 본인/운영진 DELETE · 조회기록은 본인 것만 SELECT/INSERT), `highroll_story_viewers(uuid)`(작성자·운영진만, 이름·사진 포함, 회원 FORBIDDEN·비로그인 UNAUTHORIZED). Storage 정책 변경 없음.
6. **`sw.js`** — `VERSION` `higher-v27-2026-12-01`.

### 검증 (2026-12-01)

- **백엔드** `db/stories_e2e_test.py` **28/28 PASS** — 임시 계정 3개(회원2+운영진)로 본인 폴더 업로드/남의 폴더 차단, `expires_at` 24시간 강제(보낸 값 무시), 타인 활성 스토리 조회·비로그인 차단, 중복 조회 무시(1행), 남의 조회기록 INSERT/SELECT 차단, 조회자 RPC 권한 3종, 만료 스토리 비노출·조회기록 차단, 회원의 남의 스토리 삭제 차단/운영진 삭제 허용, 본인 삭제·조회기록 cascade까지 확인 후 계정·스토리·사진 전부 삭제.
- **레이아웃(미리보기 `hrstory`의 `stories-qa.html`, 같은 오리진 iframe)** — 390×844·360×760·1200×800 실측: 문서 가로 넘침 **0px**(세 폭 모두), 스토리 카드 68px·링 66px·바 폭 347/317/604로 넘침 없음, 정렬 `내 스토리 → 안 본 A(그라데이션) → 본 B(회색)`, 사진 10장 글은 **그리드 없음**·`1 / 10` 배지·점 10개·트랙 스크롤 폭 = 폭×10(3410/3110/5980). 트랙을 4번째로 스크롤하면 `4 / 10`·4번째 점 활성, 끝에서는 `10 / 10`.
- **앱 동작(임시 회원 C·A)** — C로 A 스토리 열람 → 진행바 2칸 자동 진행 후 B(2시간 전)로 넘어감, ←로 이전 복귀(1칸 완료·2칸 진행 중), 닫은 뒤 A 링이 회색으로 전환(A 스토리 2건·B 1건 조회기록이 DB에 1행씩). A로 로그인해 스토리 올리기 모달에서 사진 선택→캡션→`올리기` → DB 행(`expires_at`=+24h)·Storage `<uid>/story-….jpg` 생성, 내 스토리 뷰어에서 `👀 1`·조회자 목록(하이롤C·1분 전), `삭제` 확인창 → DB 행·Storage 객체 모두 사라짐.
- **운영 반영** — 위 표의 해시가 로컬과 동일하고 `VERSION` v27, 화면에 `hrStoriesBarHTML`·`highroll_stories`가 있고 `hr-grid`는 없음. GitHub Pages 미러도 같은 바이트.
- **정리** — 미리보기 배포 `hrstory`·`hrs2` 삭제(`hrstory.higher-club.pages.dev`·`hrs2.higher-club.pages.dev` → **404**), 임시 계정 3개(2회분)·데스크톱 확인용 계정 1개·스토리·글·사진·아바타 전부 삭제. `profiles` 3명·`highroll_posts` 2건·`highroll_comments` 2건·`highroll-images` 5개·`avatars` 1개·`highroll_stories` 0·`highroll_story_views` 0으로 **원상 복구**(운영진 `admin`·`wnsgod7079` 계정은 로그인하지 않았다).
- **스크린샷** — `work/higher-suggestion-webapp/screenshots/higher-v27-390-stories.png`, `higher-v27-390-story-viewer.png`, `higher-v27-390-carousel-10.png`, `higher-v27-360-stories.png`, `higher-v27-desktop-live.png`(운영 1920), `higher-v27-story-compose.png`, `higher-v27-story-viewer-mine.png`, `higher-v27-story-viewers.png`.
- **확인하지 못한 것** — 아이폰 실기기에서의 길게 눌러 일시정지 제스처(데스크톱 브라우저·iframe에서만 확인)와 iOS 사진 선택기(HEIC) 동작. 둘 다 기존 사진 올리기와 같은 경로/표준 pointer 이벤트라 차이는 없을 것으로 본다.


## v26에 들어간 변경 (2026-12-01 13:33) — HighRoll 사진 10장 + 5장 이상 그리드·전체화면 보기 + 수정에서 사진 빼기/더하기

사용자 요청: "사진 10장까지 가능하게끔 부탁해" / 추가: "수정 버튼 누르면 올린 사진도 삭제하거나 추가 할수있게 부탁해"

1. **업로드 한도 10장** — `HR_MAX_FILES`를 `4` → `10`으로 올렸다. 작성칸·수정창 문구는 `사진 (선택 · 최대 10장)`이고, 사진 추가 버튼 옆에 `(3/10)`처럼 현재 장수가 보인다. 11장째를 고르면 `사진은 최대 10장까지` 토스트로 막고, 이미 고른 사진은 그대로 둔다. 업로드는 1600px JPEG로 줄여 한 장씩 차례로 올리고 버튼에 `사진 3/10 올리는 중…`을 표시한다.
2. **5장 이상은 3열 그리드** — 1~4장은 기존과 똑같이 좌우 스와이프 캐러셀(정사각 1장 + 점)을 쓰고, **5장부터는 `.hr-grid` 3열 정사각 그리드**로 한눈에 보여 준다. 390px에서 그리드 폭 341px·10장일 때 높이 454px(4줄)이라 세로로 과하게 길어지지 않고, 360px(폭 311px)·1200px(폭 598px)에서도 가로 넘침이 0이다.
3. **전체화면 사진 보기** — 그리드·캐러셀의 사진을 누르면 `.hr-view`가 열린다. 좌우 스와이프 + `3 / 10` 장수 표시, ×·Esc·브라우저 뒤로가기로 닫는다(뒤로가기는 `history.pushState` 한 칸만 되돌려 앱 기록을 망가지 않는다).
4. **수정에서 사진 빼기·더하기** — 내 글의 `수정`이 글(캐션)만 아니라 사진도 다룬다. 기존 사진은 썬네일로 나오고 각 사진의 `×`로 빼며, `📷 사진 추가`로 새 사진을 더한다(새로 고른 사진은 파란 테두리). 남은 사진 + 새 사진 합계 **10장**까지고, 저장 시 새 사진을 먼저 올린 뒤 `image_urls`(전체 배열)·`image_url`(첫 장, 없으면 null)을 함께 PATCH한다. 사진을 모두 빼고 글도 비우면 저장을 막는다.
5. **Storage 정리** — 저장이 **성공한 뒤에** 뺸 사진의 `highroll-images` 파일을 지운다. 지우기가 실패해도 글 수정은 성공으로 두고, 지운 사진의 URL은 `image_urls`에서 먼저 사라지므로 화면에는 남지 않는다.
6. **`sw.js`** — `VERSION` `higher-v26-2026-12-01`.

### 바뀌지 않은 것 (백엔드)

- 라이브 `public.highroll_posts` 제약은 `highroll_posts_image_urls_is_array`(`jsonb_typeof(image_urls) = 'array'`) **하나뿐**이다. RLS는 SELECT `true`, INSERT/UPDATE/DELETE 모두 `auth.uid() = user_id`(또는 `is_admin()`)이고, `image_urls` 길이를 막는 CHECK·트리거·RPC는 없다. **10장 저장·수정에 DB 변경은 필요 없었다.**
- Storage `highroll-images` 정책도 그대로(공개 읽기 · 본인 폴더 쓰기/삭제 · 운영진 삭제).

### 검증 (2026-12-01)

- **레이아웃(미리보기 `hrphotos`의 `photos-qa.html`)** — 같은 오리진 iframe 390×844·360×760·1200×800에서 실제 앱을 띄우고 재었다. 사진 10장 글: 그리드 341×454(셀 110px, 3열)·311×414(셀 100px, 3열)·598×796(셀 195px, 3열), 문서 가로 넘침 **0px**(세 폭 모두). 사진 3장·4장·1장 글은 그대로 캐러셀(점이 3개·4개, `scrollWidth` = 폭×장수)과 단일 사진이었다 → **1~4장 기존 느낌 유지**. 수정창(390px)은 사진 9장이 4열 썬네일 3줄 + `×(9/10)`로 모달 안에 다 들어갔다.
- **앱에서 10장 업로드** — 임시 회원 계정으로 실제 앱에서 사진 10장을 한 장씩 골라(10/10) 글을 올렸다. 11번째를 고르면 `사진은 최대 10장까지` 토스트로 막혔다. DB `image_urls` 10개·`image_url` = 첫 장, Storage `highroll-images/<uid>/`에 10개 추가됨을 확인.
- **수정(사진 빼기 + 더하기)** — 같은 글의 `수정`에서 기존 사진 2장을 ×로 빼고 새 사진 1장을 더해 저장 → `image_urls` 10개 → **9개**, `image_url` = 남은 첫 장, Storage는 20개 → **19개**(-2+1). 참조 URL 19 · 실제 객체 19 · **고아 파일 0 · 빠진 파일 0**으로 확인해 삭제된 두 장이 Storage에서도 지워졌다.
- **정리** — 미리보기 `hrphotos` 배포 삭제(지금 `hrphotos.higher-club.pages.dev` → 404), 임시 계정 `photosqa641b29`·글 3건·사진 19개 삭제 후 `profiles` 3명·`highroll_posts` 2건·`highroll-images` 5개(기존 글 사진)로 원상 복구. 운영진 `admin`·`wnsgod7079` 계정은 로그인하지 않았다.
- **스크린샷** — `work/higher-suggestion-webapp/screenshots/higher-v26-desktop-10photos.png`, `higher-v26-390-10photos.png`, `higher-v26-360-10photos.png`, `higher-v26-viewer-desktop.png`, `higher-v26-390-viewer.png`, `higher-v26-edit-desktop.png`, `higher-v26-390-edit-modal.png`.
- **확인하지 못한 것** — 아이폰 실기기에서 사진 10장을 한 번에 고르는 동작(개발자 도구 iframe으로만 확인). iOS 선택기에서 10장을 고르면 앱이 한 장씩 같은 경로로 처리하므로 차이는 없을 것으로 보지만 실기기 실측은 하지 않았다.

## v25에 들어간 변경 (2026-12-01 13:15) — HighRoll 탭만 핑크색

사용자 요청: "HighRoll 이 탭만 핑크색으로 바꿔줘"

1. **탭 색** — `renderNav()`가 HighRoll 버튼에만 `hr` 클래스를 붙이고, `nav.tabs button.hr` 규칙이 그 버튼만 핑크로 칠한다. 다른 탭과 나머지 화면 색은 그대로다.
   - **비활성** — 반투명 핑크 바탕 `rgba(255,45,135,.18)` + 글자 `#ffd3e6`(헤더 남색 위 실제 대비 13.5:1). 테두리는 `inset box-shadow` 1.5px라 다른 칩과 높이·폭이 같고 390px 줄바꿈에서도 어긋나지 않는다.
   - **활성(`.hr.on`)** — 진한 핑크 그라데이션 `#d81b60 → #c2185b` + 흰 글자(대비 4.96~5.86:1), 핑크 링 `#ff9ecb` + `0 2px 10px rgba(255,45,135,.42)` 그림자. hover는 `#e0206a → #cb1a5f`.
   - `:focus-visible`은 `#ffbfda` 2px 아웃라인.
2. **적용 범위** — 탭바는 `nav.tabs` 하나뿐이라 일반 회원·운영진(회원 뷰 포함) 모두 같은 규칙이 적용된다.
3. **`sw.js`** — `VERSION` `higher-v25-2026-12-01`.

### 검증 (2026-12-01)

- **화면(미리보기 `hrpink`·`hrpinkqa`)** — 임시 회원·임시 운영진 계정으로 실제 앱을 390×844·360×760·1200×800 iframe에 띄워 측정: HighRoll만 핑크(나머지 칩 색 그대로), 칩 높이 30px(모바일)·35px(데스크톱)로 형제와 동일, 문서 가로 넘침 0. HighRoll 활성 상태는 `hr on` + 진한 핑크 그라데이션 + 흰 글자.
- **운영** — `/`·`/sw.js`가 로컬과 같은 바이트(`e079d354…`/`0a96e922…`), `VERSION` v25. GitHub Pages 미러도 같은 바이트. 운영 사이트에서 임시 회원으로 로그인해 HighRoll 칩이 핑크로 그려지는 것을 확인한 뒤 로그아웃(`scope=local`).
- **정리** — 미리보기 배포 `hrpink`·`hrpinkqa` 삭제(현재 404), 임시 계정 2개(`navpink_qa_m`·`navpink_qa_a`) 삭제(`profiles` 3명 원복). 운영진 `admin` 계정은 로그인하지 않았다.
- **스크린샷** — `work/higher-suggestion-webapp/screenshots/higher-v25-nav-desktop-active-1920.png`, `…-inactive-1920.png`, `higher-v25-nav-390-360.png`, `higher-v25-admin-390.png`, `higher-v25-admin-1200.png`, `higher-v25-live-production-1920.png`.

## v24에 들어간 변경 (2026-11-29 22:31) — 회원·점수 삭제 + 양방향 연동 삭제

`회원관리` 회원 삭제, 계정↔회원 양방향 삭제, `점수` 전체·개별 선택 삭제, 모든 삭제 재차 확인, 로딩 화면 없이 제자리 갱신. 자세한 내용은 `work/higher-suggestion-webapp/DEPLOY-cloudflare.md`의 v24 항목 참고.

## v23에 들어간 변경 (2026-11-29 18:36) — 운영진 티어 탭에 '회원별 티어 현황'

사용자 요청: "운영진 티어에서 회원들 티어 확인도 가능하게끔 해야겠다"

1. **운영진 `티어` 탭에 두 번째 카드 `회원별 티어 현황` 추가** — `renderTiersAdmin()` 아래에 회원 목록을 그린다. 기존에는 "회원별 게임수·티어는 회원 뷰 → 티어에서 확인할 수 있습니다" 안내 문구만 있었다.
2. **요약·필터** — 카드 위쪽 통계 6칸(`전체`·`T1`~`T4`·`미정`)은 **누르면 그 티어만** 보이는 필터다(선택된 칸은 네이비 테두리). 그 아래 **이름 검색** 칸(`회원 이름 검색`), 기준 점수 legend.
3. **목록** — 회원명·티어 배지(`T1`~`T4` 색상, 없으면 `미정`)·게임수·평균·하이·승급까지. 정렬은 티어 → 평균 내림차순. **390px 이하 폭은 카드(`.mcards`)**, 641px 이상은 표(`.table-wrap`)로 그려 가림·겹침이 없다. 폭이 바뀌면 화면만 다시 그린다(자료 재요청 없음).
4. **개별 수정** — 각 줄의 `수정` → 모달(현재 티어·평균·하이·게임수 요약 + 게임수 입력칸 + 티어 선택 `T1`~`T4`/`미정`) → `저장` 시 `api("tier_save")` 로 **시트 `티어` D:E열**에 기록. 기존 `saveTier(name,row)` 를 그대로 쓰되 행 번호로 이름을 찾는 `saveTierRow(row)` 를 거쳐 이름에 따옴표가 있어도 안전하다. 저장 후 캐시 무효화·재조회, 모달 자동 닫기.
5. **자동 갱신 대응** — 20초·백그라운드 갱신이 화면을 다시 그려도 검색어와 커서를 보존한다.
6. **문구** — "회원별 게임수·티어는 아래 **회원별 티어 현황**에서 확인하고 바로 고칠 수 있습니다."
7. **`sw.js`** — `VERSION` `higher-v23-2026-11-29`.

### 검증 (2026-11-29)

- **모의 데이터 렌더(임시 QA 페이지)** — 미리보기 배포 `tierv23`에 `tierqa.html`(iframe QA 하니스, 배포본에는 미포함)을 함께 올려 19명 모의 데이터로 확인. 390×844: 통계 6칸이 3열 2행(`96px`씩), 가로 넘침 `docScrollW 375 = clientW 375`, 화면 밖으로 나간 요소 **0개**, 카드 19장 정상. 1200px: 표 7열, 넘침 0개(`table-wrap` 스크롤 폭 = 표시 폭 788).
- **동작** — `T2` 칸 클릭 → 4명만 표시·칸 테두리 켜짐, 검색어 `나` 입력 → 1명(나예린)·입력칸 값·커서 유지. `수정` → 모달에서 게임수 46→50, 티어 T1→T2 후 `저장` → `api` 스텁으로 `tier_save {name:"강민준", games:50, tier:2}` 와 재조회 `tiers` 호출을 확인(실제 시트에는 쓰지 않았다), 모달이 닫히고 toast 표시.
- **회원 뷰** `티어` 화면이 그대로 동작(카드 19장, 변경 없음)임을 같은 하니스에서 확인.
- **배포** — 운영 `/`가 로컬 `index.html`과 같은 바이트(`4d64a014…`), GitHub Pages도 같은 바이트(v22 → v23 반영 확인).
- **정리** — 미리보기 배포 2개(`0484ff7b`·`ba988f4b`, alias `tierv23`) 삭제 → `tierv23.higher-club.pages.dev` **404**. 운영진 `admin` 계정은 로그인하지 않았다(세션 삭제 방지).
- **확인하지 못한 것** — 실제 운영진 계정으로 시트에 `tier_save` 를 써 보지는 않았다(실데이터 변경 방지). 백엔드 `actTierSave` 코드상 `name` 필수·`games`/`tier` 숫자만 반영이며, 화면은 그 규격대로 보낸다.
- **스크린샷** — `work/higher-suggestion-webapp/screenshots/higher-v23-tier-admin-390.png`(첫 화면), `higher-v23-tier-admin-390-list.png`(목록), `higher-v23-tier-admin-390-filter.png`(T2 필터), `higher-v23-tier-admin-390-modal.png`(수정 모달), `higher-v23-tier-admin-desktop.png`(1200px 표). QA 하니스 원본: `work/higher-suggestion-webapp/qa/tier-admin-qa.html`.

## v22에 들어간 변경 (2026-11-29 17:34 · README 반영해 17:42 재배포) — 일반 회원용 회계 요약

사용자 요청: "회원들도 회계장부의 총수입, 총지출, 현재 잔액만 볼수있게 할까?" → "응"

1. **일반 회원 탭에 `회계` 추가** — `NAV.member` 맨 뒤(HighRoll 앞)에 넣었다. 운영진 계정이 `회원 뷰`로 전환했을 때도 같은 목록을 쓰므로 동일하게 보인다. 새 키는 `acc-summary`.
2. **화면** — `클럽 회계` 카드: 390px에서는 `총수입`·`총지출` 두 카드가 나란히, `현재 잔액`은 네이비 카드로 한 줄 더(560px 이상은 3열 한 줄). 금액은 `nfmt` 원화 콤마 표기, 카드 아래 오른쪽에 `기준 2026.11.29 17:27`. 하단 안내문은 "클럽 운영 투명성을 위해 **총수입·총지출·현재 잔액**만 공개되며, 세부 내역은 운영진만 열람합니다." 새로고침 버튼 포함.
3. **데이터** — `api("member_accounting_summary")`. 캐시 키 `acc_summary`(계정별 분리), `viewCacheKey`·`prefetchRole`(회원·운영진 모두 `acc_summary` 포함)·`invalidateLedger()` 에 연결해 탭을 열면 캐시로 즉시 그리고 뒤에서 최신을 확인한다.
4. **`sw.js`** — `VERSION` `higher-v22-2026-11-29`.
5. **백엔드(같은 날 배포)** — Apps Script `HIGHER 장부 웹앱 API` **버전 6**(URL·배포 ID 그대로). 새 액션 `member_accounting_summary` 는 일반 회원·운영진 모두 호출 가능하고 `{totalIncome,totalExpense,balance,asOf}` 4개 값만 돌려준다(개별 내역 없음). bootstrap 조각 이름은 `acc_summary`. 기존 운영진 전용 액션은 그대로 admin 전용. 자세한 것은 `apps-script/DEPLOY.md`.

### 검증 (2026-11-29)

- **백엔드** `db/acc_summary_test.py` **26/26 PASS** — 임시 회원·임시 운영진 계정으로 실제 라이브 API 호출: 요약값이 장부 합계(수입 10,000 / 지출 3,000 / 잔액 7,000)와 일치, 응답 키 4개뿐·내역 필드 0건, 회원 토큰의 accounting/dues/members_full/stats/quick_entry/accounting_add 전부 `FORBIDDEN`, 비로그인 `UNAUTHORIZED`, 쓰기 후 캐시 즉시 무효화(입력 1,000 → 요약 11,000 → 행 삭제 후 원복). 계정·검증 행 모두 정리.
- **화면** — 미리보기 배포 `accsum`(390×844 iframe QA 페이지)에서 임시 회원 로그인 → `회계` 탭에 10,000 / 3,000 / 7,000 표시, 문서 가로 넘침 0px, 넘치는 요소 0개. 임시 운영진 로그인 → `회원 뷰` 전환 → 회계 탭 그대로 표시. 1200px 폭에서 3열 카드 확인.
- **정리** — 미리보기 배포 `accsum` 삭제(지금 `accsum.higher-club.pages.dev` → 404), 임시 계정 2개 삭제(`profiles` 원복), QA 파일·zip 삭제. 운영진 `admin` 계정은 로그인하지 않았다.
- **스크린샷** — `work/higher-suggestion-webapp/screenshots/higher-v22-acc-summary-390.png`(회원·390px), `higher-v22-acc-summary-desktop.png`(1200px).


## v21에 들어간 변경 (2026-11-29 17:00) — 계정 프로필 사진

사용자 요청: "각 계정 프로필 사진 변경 가능하게 할수있어?"

1. **DB** (`db/schema_v5_avatars.sql`) — `profiles.avatar_url` 추가. `update_my_avatar(p_avatar_url)` RPC는 `auth.uid()` 본인 행만 바꾸고 **우리 `avatars` 버킷·본인 uid 폴더 URL만** 허용한다(`BAD_AVATAR_URL`: 남의 폴더·다른 호스트·`../`·하위 경로·공백 거부). `my_profile`·`highroll_author_names`·`admin_suggestions`(의견 `author_avatar_url`)·`admin_suggestion_comment_add` 응답·새 `member_avatars()`에 사진을 포함한다.
2. **Storage** — 버킷 `avatars`(public read, 5MB, jpeg/png/webp) + 정책 4개: 읽기는 공개, 쓰기/수정/삭제는 `(storage.foldername(name))[1] = auth.uid()::text` 인 **자기 폴더만**.
3. **화면** — 헤더 계정 버튼(사진, 560px 이하에서는 사진만+`aria-label`) → 내 정보 모달에 76px 미리보기 · `프로필 사진 올리기`/`사진 변경` · `기본 이미지로`. 올릴 때 **가운데 정사각형 → 최대 512px → WebP(미지원 시 JPEG)** 로 캔버스 압축(검증용 900×700 PNG 5.8KB → 512×512 WebP 4.0KB). 바꾸면 옛 파일 삭제, 초기화하면 DB 비우고 파일 삭제. HighRoll 글·댓글, 건의함 운영진 의견, 회원 명단(이름으로 계정 연결된 회원)에 표시하고, 사진이 없거나 로드 실패면 이름 첫 글자로 폴백.
4. **`sw.js`** — `VERSION` `higher-v21-2026-11-29`.

### 검증 (2026-11-29)

- **백엔드** `db/avatar_e2e_test.py` **29/29 PASS** — 임시 계정 2개로 본인 폴더 업로드·공개 읽기, 남의 폴더 업로드/삭제 차단, `update_my_avatar` 성공/거부 5종, `my_profile`·`highroll_author_names`·`member_avatars`·`admin_suggestions` 반영, 초기화 후 오브젝트 삭제까지 확인하고 계정·사진·글·건의 전부 정리.
- **화면(미리보기 배포 `avatartest`)** — 임시 회원(사진 올리기 → 헤더·HighRoll 글·댓글에 표시) → 임시 운영진(의견 등록 즉시 사진 표시, 20초 자동 갱신 후에도 유지) → `기본 이미지로`(헤더·의견 이니셜 복귀, DB null, 파일 삭제). 390×844 iframe 3개(회원 명단·HighRoll·계정 모달)에서 가로 넘침 0px.
- **운영** — 배포본 `/`·`/sw.js`·`/README.md`·`/manifest.json`이 로컬과 같은 바이트. 임시 계정 2개·사진 파일·QA 글·댓글·건의를 모두 지워 `profiles` 1명(admin)·`highroll_posts` 1건·`suggestions` 3건·`avatars` 0건으로 원상 복구. 미리보기 배포 `avatartest`·`avatartest2`·`avatartest390`은 삭제(현재 404).
- **확인하지 못한 것**: 아이폰 실기기에서 사진 선택기(HEIC 원본)가 어떻게 넘어오는지는 이 자동화 브라우저로 실측하지 못했다. iOS Safari는 파일 선택 시 보통 JPEG로 변환해 주고, 변환되지 않아 열 수 없는 사진은 "JPG로 저장해 다시 올려 주세요" 안내로 막는다.


## v20에 들어간 변경 (2026-11-29 16:32) — 화면 직접 확대(핀치·더블탭) 차단

사용자 요청: "웹앱 직접 확대 못하게 설정 가능해?" / 추가: "박스에 입력할때, 로그인할때 등등 이럴때 빼고는 직접확대 못하도록" → **손가락으로 화면을 직접 확대하는 동작만** 막고, 입력칸 글자 크기·포커스·키보드·커서/선택은 손대지 않았다.

1. **viewport** — `width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no, viewport-fit=cover`. 안드로이드 Chrome·삼성 인터넷은 이 값으로 확대가 막힌다.
2. **CSS** — `html, body { touch-action: pan-x pan-y; -webkit-text-size-adjust: 100% }`. 더블탭 확대를 막고 한 손가락 스크롤은 유지한다.
3. **JS** — iOS Safari는 `user-scalable=no`를 무시하므로 `gesturestart`·`gesturechange`·`gestureend`와 두 손가락 `touchmove`(`e.touches.length > 1`)만 `preventDefault()`로 취소한다. 한 손가락 터치·입력칸 탭/커서/글자 선택/키보드는 건드리지 않는다(예전과 동일).
4. **입력칸 글자 크기는 그대로** — 처음 초안에서는 iOS 자동 확대를 없애려고 입력칸을 16px로 올렸지만, 사용자가 "입력·로그인할 때는 빼고"라고 정정해 **모든 font-size 변경을 되돌렸다**(index.html diff에 폰트 변경 없음). iOS가 입력칸 포커스 때 살짝 확대하는 동작은 그대로 남는다.
5. **로그아웃 `scope=local`** — `logout()`의 `POST /auth/v1/logout`에 `?scope=local`을 붙여 그 기기 세션만 끝낸다(예전에는 scope가 없어 global로 나가 사용자 아이폰 세션까지 끊겼다).
6. **`sw.js` v20** — `VERSION`만 `higher-v20-2026-11-29`로 올림.

### 검증 (2026-11-29)

- 미리보기 배포 `zoomtest`(https://493b8014.higher-club.pages.dev)에 QA 페이지(`work/higher-suggestion-webapp/qa/zoom.html`)를 함께 올려 390×800·360×760 iframe에서 측정 → **모두 통과**: viewport 문자열, `html`/`body` computed `touch-action: pan-x pan-y`, `gesturestart` `preventDefault`됨, 두 손가락 `touchmove` 차단·한 손가락 `touchmove` 통과, 가로 넘침 0px, 입력칸 폰트 15px(변경 없음), 입력칸 포커스 정상, 세로 스크롤 정상. 스크린샷 `browser/v20-zoom-qa-390-2026-11-29-163338.png`.
- 로그인 화면(미리보기)에서 아이디·비밀번호 칸에 실제로 입력·삭제해 **타이핑이 그대로 동작**함을 확인(로그인 시도는 하지 않음, `admin` 계정은 열지 않음).
- 검증 후 `zoomtest` 미리보기는 삭제(지금 `zoomtest.higher-club.pages.dev` → 404). 운영 배포 직후 `/`·`/sw.js`·`/README.md`·`/manifest.json` 바이트 일치 확인.
- **확인하지 못한 것**: 실제 iOS 기기에서의 핀치/더블탭 차단은 이 자동화 브라우저(Chrome/Windows)로는 실측할 수 없다. JS 이벤트 배선과 CSS 값으로만 확인했다. 사용자가 아이폰 홈 화면 앱에서 직접 확인해야 한다.

> **참고(트레이드오프)** — 화면 확대를 막으면 시력이 불편한 사용자는 확대할 수 없다(브라우저/OS의 손쉬운 사용 확대는 별개). 요청대로 적용했고, 되돌리려면 위 1~3(viewport·CSS·JS)만 원복하면 된다.

## v19에 들어간 변경 (2026-11-29 16:23) — 건의함 운영진 의견(댓글)

1. **DB `public.suggestion_comments`** (`db/schema_v4_suggestion_comments.sql`) — 건의 1건에 운영진이 각자 의견을 남긴다. anon 권한 회수 + RLS(`is_admin()`), INSERT는 `author_id = auth.uid()`, DELETE는 본인 것만. BEFORE INSERT 트리거가 `author_id`·`author_name`(=`member_name`→`username`→`'운영진'`)·`content`(1~1,000자)를 서버에서 확정하고 클라이언트가 보낸 값을 덮어쓴다.
2. **RPC** — `admin_suggestion_comment_add(p_suggestion_id, p_content)`, `admin_suggestion_comment_delete(p_comment_id)`, 그리고 `admin_suggestions()`가 각 건의 `comments` 배열(오래된 순)을 함께 반환.
3. **화면** — `건의함 관리` 카드 하단의 단일 메모 입력칸을 의견 영역으로 교체: 의견 목록(이름·시각·내용), 본인 의견만 `삭제`(확인창), 입력창 + `등록`(Enter/Shift+Enter), 기존 `admin_note`는 `이전 메모(읽기 전용)`로 유지. 20초 자동 갱신이 화면을 다시 그려도 **작성 중인 문장과 커서가 유지**된다.
4. **`sw.js` v19** — `VERSION`만 `higher-v19-2026-11-29`로 올림.
5. **검증** — 백엔드 `db/suggestion_comments_e2e_test.py` **31/31 PASS**(임시 운영진 2 + 회원 1 + 건의 2건, 권한·위조·cascade 확인 후 스스로 정리). 화면은 미리보기 배포(`sugcmt`)에서 임시 계정으로 확인: A 의견 → B가 이름·시각·내용 보고 자기 의견 추가 → 본인 것만 삭제(확인창) → 회원 계정에는 운영진 탭·의견 영역 없음 → 390px 가로 스크롤 0(`work/higher-suggestion-webapp/screenshots/v19-sugcmt-comments-390-2026-11-29.png`). 확인 후 `sugcmt` 미리보기는 삭제(현재 404).

> **주의(이번 배포 중 겪은 일)** — 운영 확인을 위해 `https://higher-club.pages.dev`를 열었더니 이 자동화 브라우저 프로필에 **이전 실행이 남긴 `admin` 세션이 자동 복원**됐다(로그인을 하지는 않았다). 그 세션을 지우려고 앱의 `로그아웃` 버튼을 쓰자 앱의 `/auth/v1/logout` 호출에 scope가 없어 **Supabase 기본값(global)로 계정의 모든 세션 − 사용자 아이폰 세션 포함 − 이 해지**됐다(`auth.sessions` 0건).
> - 정리할 때는 반드시 **`POST /auth/v1/logout` 에 `{"scope":"local"}`** 을 붙여 그 세션만 끝낸다. 앱 UI의 로그아웃 버튼을 자동화 브라우저에서 누르면 사용자 기기의 로그인까지 끊긴다.
> - 운영진 계정으로는 로그인하지 않는다는 원칙은 그대로이며, 브라우저에 남은 세션이 있으면 열기 전에 localStorage를 지우거나 위 scope=local로 먼저 정리한다.

## v18·v17에 들어간 변경 (2026-11-29 16:06 v17 → 16:11 v18) — "로그인이 자꾸 풀리는" 문제

1. **토큰 갱신 single-flight** — 모듈 전역 `let refreshPromise = null;`을 두고 `refreshSession()`이 실행 중이면 새로 시작하지 않고 그 약속을 함께 기다린다(`finally`에서 해제). 1시간 이상 지난 뒤 앱을 열면 탭 복귀(`visibilitychange`)·알림 배지(`hrRefreshUnread`)·데이터 조회(`rpc`/`api`)가 동시에 갱신을 요청해, Supabase의 refresh token 재사용 감지로 두 번째 요청이 거절되며 세션이 통째로 날아가던 원인을 없앴다. 다른 탭이 이미 새 토큰을 받아 두었으면 그 토큰을 그대로 쓴다.
2. **일시 오류로 로그아웃하지 않음** — `refreshSession()`이 Auth 서버의 HTTP **400/401/403(토큰 무효·만료)일 때만** `err.invalidToken = true`를 달고, 네트워크 단절(`TypeError`)·5xx·429에서는 세션을 유지한다. `ensureFresh()`·`api()`는 `invalidToken`일 때만 `clearSession()`을 호출한다(지하철·엘리베이터에서 잠깐 끊겨도 로그인 유지, 다음 시도에서 자동 복구).
3. **rpc/sbFetch 안전 처리** — `await ensureFresh()` 뒤 `S.session`이 비었으면 `TypeError` 대신 `UNAUTHORIZED`("로그인이 만료되었습니다") 안내 오류를 던진다. `rpc()`는 응답이 401이면 한 번만 갱신해 재시도한다.
4. **선제 갱신** — 앱으로 돌아올 때(`visibilitychange` → visible) `ensureFresh()`를 먼저 조용히 실행하고, 15분마다 `setInterval`로 점검한다. 앱 시작 중 통신 실패로 세션이 남아 있으면 로그인 화면으로 내보내지 않고 6초 뒤 한 번 더 확인한다.
5. **`sw.js` v18** — `VERSION`을 `higher-v18-2026-11-29`로 올림(그 외 동작 동일).

> v17로 처음 올린 직후, 갱신 함수 안에서 잠금을 `finally`로 풀던 방식이 `NO_SESSION`(refresh token 없음)으로 **동기적으로 실패할 때 잠금이 남는** 문제를 발견해 v18에서 `p.then(release, release)` 방식으로 고쳤다. v17은 같은 날 16:11 v18 배포로 대체됐다.

## 확인한 것 (라이브, 2026-11-29)

- 운영 `https://higher-club.pages.dev/` 응답이 로컬 `index.html`과 **같은 바이트**(v18: sha256 `8ebcddda…`, `sw.js` `61048d5b…`, `README.md` `22862321…`). `Cache-Control: public, max-age=0, must-revalidate`라 기기 서비스 워커가 다음 실행 때 새 버전을 받는다.
- **임시 테스트 계정**(`qa_refresh_bot@higher.club`, 일반 회원)으로 실제 앱에서 v17·v18을 각각 검증하고 계정·세션·프로필을 모두 삭제했다(운영진 `admin` 계정은 로그인하지 않았다). 검증은 미리보기 배포(`authfix.higher-club.pages.dev` → v17, `authfix2.higher-club.pages.dev` → v18, 둘 다 운영과 같은 바이트)에서 했다.
  - 만료 시뮬레이션(`S.session.expires_at = now-1s`) 후 `Promise.all([ensureFresh(), ensureFresh(), ensureFresh()])` → `auth/v1/token` 요청 **1회**, 세션 유지, 새 토큰 발급.
  - 실제 진입점 3개 동시 호출(`rpc('my_profile')` + `rpc('highroll_unread_count')` + `ensureFresh()`) → 토큰 요청 **1회**, 두 RPC 모두 정상 응답.
  - 만료된 세션을 저장한 뒤 **새로고침**(= 앱 다시 열기) → 자동 갱신 후 로그인 유지(회원 명단 화면, 19명).
  - 토큰 요청을 `TypeError`(네트워크 단절)로 실패시킴 → `ensureFresh()` true, 세션·프로필 유지. 5xx(503) 응답 → 역시 세션 유지. 이후 정상 복구 시 갱신 성공.
  - refresh token이 **없는** 세션(`NO_SESSION`) → 잠금이 풀려(`refreshPromise === null`) 다음 갱신이 정상 동작(v18에서 고친 부분).
  - 무효한 refresh token(400) → 그때만 세션 정리, `rpc()`는 `TypeError` 없이 안내 오류.
  - 앱 복귀(`visibilitychange`) 경로: 이 자동화 브라우저는 탭을 바꿔도 `visibilitychange`가 발생하지 않아 이벤트 자체는 실측하지 못했고, 그 핸들러가 실행하는 경로(`ensureFresh()` → `hrRefreshUnread()`)는 위 동시 호출 테스트로 확인했다.
- 테스트용 미리보기 배포는 검증 후 모두 삭제(지금 `authfix`·`authfix2.higher-club.pages.dev` → 404).

## v16에 들어간 변경 (2026-11-29 15:03)

1. **새 익명 건의 → 운영진 폰 푸시 연결** — `submitSuggestion()`이 `submit_suggestion` RPC 응답의 건의 id로 `POST /functions/v1/send-highroll-push`(`{ kind: "new_suggestion", suggestion_id }`)를 anon 키로 호출한다(실패해도 접수는 성공 처리). 서버는 `suggestion_id`가 3분 이내 실제 건인지 확인하고 `suggestion_push_log`로 한 번만 발송한다.
2. **운영진 알림 딥링크** — 서비스 워커가 연 `?tab=admin`(또는 `#admin`)으로 들어오면, 운영진 로그인 상태에서 곧바로 `건의함 관리` 탭으로 이동한다(회원 뷰 중이었어도 운영진 뷰로 복귀). 비로그인은 로그인 화면으로 안내.
3. **`sw.js` v16** — `new_suggestion` 타입 푸시에 `d.url`이 없으면 `./?tab=admin`으로 여는 기본값 추가(기존 `?hrpost=` 로직 그대로).
4. **문구** — `건의함 관리` 안내를 “새 건의는 운영진 폰 알림(🔔에서 켜기)과 텔레그램으로도 갑니다.”로 수정.

## 앞으로 고칠 때 (수동 업로드)

1. `work/higher-suggestion-box-live/`의 파일을 고치고 `sw.js`의 `VERSION`을 올린다.
2. 사이트 루트 기준으로 zip을 만든다 (`index.html`이 zip 루트에 오도록).
3. Cloudflare 대시보드 → Workers & Pages → `higher-club` → Create deployment → zip 업로드 → **Production**이면 Save and deploy.
   - 운영에 올리기 전에 확인하고 싶으면 **Preview**를 고르고 Preview name(예: `authfix`)을 적으면 `<name>.higher-club.pages.dev`로 먼저 배포된다. 확인 후 그 배포의 `More actions → Delete deployment`로 지우면 alias도 함께 사라진다(2026-11-29 v17 검증에 사용).

GitHub Pages(`ckstn1234-hash.github.io/higher-suggestion-box/`)와는 별개 사이트이므로, 홈 화면에 추가한 앱도 기기에서 서로 다른 앱으로 잡힌다(저장 데이터·세션·캐시 공유 안 됨).
